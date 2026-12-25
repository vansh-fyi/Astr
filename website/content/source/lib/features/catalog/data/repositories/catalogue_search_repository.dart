import '../../../../core/data/data_envelope.dart' show FailureReason, Provenance;
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart' show CatalogObject, ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion;
import '../artifacts/catalogue_release_reader.dart';
import '../legacy/legacy_id_table.dart';

// The Objects search repository (docs/catalogue-spec.md section 5).
//
// It answers one typed query from many sources and merges them by stable
// identity. Every source is behind a small interface so a test can supply a
// fake that counts its reads and a later plan can add the live adapters without
// touching the merge, the ranking or the gate on digit-changed suggestions.
//
// Nothing here calls the network. No remote source is registered yet, so a
// route that needs one reports it `unsupported` and the exact identity of that
// route stays unresolved rather than turning into a miss.

/// Something that can answer a catalogue search.
abstract interface class CatalogueSearchSource {
  /// A stable id for status, cursors and the merge (`popular`, `installed`).
  String get id;
}

/// A source that never touches the network, so it can answer at once or from disk.
abstract class CatalogueLocalSource implements CatalogueSearchSource {
  /// Whether [query]'s declared scope needs this source to be complete.
  bool requiredFor(CatalogueSearchQuery query);

  /// Whether this source decides the exact identity of [query].
  bool decidesExact(CatalogueSearchQuery query) => false;

  /// What is available right now, with no I/O. It runs on every keystroke, so a
  /// source with nothing loaded says `pending` and incomplete rather than waiting.
  CatalogueSearchSourceResult project(CatalogueSearchQuery query);

  /// The full answer, which may read disk. [isCurrent] turns false once a newer
  /// query supersedes this one; a source stops early and the answer is dropped.
  /// A [cursorToken] resumes the page this source issued.
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  });

  /// Digit-changed designations near [query], probed only after the exact
  /// identity is a confirmed miss.
  Future<List<CatalogueSearchCandidate>> digitSuggestions(
    CatalogueSearchQuery query, {
    required bool Function() isCurrent,
  }) async =>
      const <CatalogueSearchCandidate>[];
}

/// A source that asks another service. Later plans add Sesame, VizieR, ESA
/// Gaia, JPL and SATCAT behind this; none is registered by this plan.
abstract class CatalogueRemoteSource implements CatalogueSearchSource {
  /// Whether [query] is one this source answers.
  bool handles(CatalogueSearchQuery query);

  /// Asks the service. [cancel] is cancelled when a newer query supersedes this
  /// one; the repository ignores a late answer either way.
  Future<CatalogueSearchSourceResult> search(
    CatalogueSearchQuery query, {
    required CatalogueCancelToken cancel,
    String? cursorToken,
  });
}

/// The exact sources a namespace declares, as groups: a group is satisfied by
/// any one member, so a validated fallback stands in for a failed primary.
///
/// Declared from docs/catalogue-spec.md section 5. Messier, NGC and IC are
/// answered by the installed index alone. Until an adapter is registered a
/// declared source reports `unsupported`, which keeps the exact identity
/// unresolved, so no digit change is ever suggested for these namespaces by a
/// phone that cannot ask the service.
const Map<AliasNamespace, List<Set<String>>> kCatalogueDeclaredExactRemotes = <AliasNamespace, List<Set<String>>>{
  AliasNamespace.gaiaDr3: <Set<String>>[
    <String>{'vizier_gaia_dr3', 'esa_gaia_dr3'},
  ],
  AliasNamespace.norad: <Set<String>>[
    <String>{'celestrak_satcat'},
  ],
  AliasNamespace.satcat: <Set<String>>[
    <String>{'celestrak_satcat'},
  ],
  AliasNamespace.sbdb: <Set<String>>[
    <String>{'jpl_sbdb'},
  ],
  AliasNamespace.pgc: <Set<String>>[
    <String>{'sesame'},
  ],
  AliasNamespace.hip: <Set<String>>[
    <String>{'sesame'},
  ],
};

ObjectFamily? _familyOf(String wire) => ObjectFamily.values.asNameMap()[wire];

/// A source's answer that carries no rows: pending, failed, unsupported or an
/// empty answer with no scope claim. Never a confirmed miss.
CatalogueSearchSourceResult catalogueSourceStatus(
  String sourceId,
  CatalogueSearchQuery query,
  CatalogueSourceState state, {
  FailureReason? reason,
}) =>
    CatalogueSearchSourceResult(
      sourceId: sourceId,
      state: state,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      reason: reason,
    );

// ---------------------------------------------------------------------------
// Exact identity
// ---------------------------------------------------------------------------

/// Exact identity resolution through the installed-first lookup and its legacy
/// fallback, unchanged. The repository adds no second way to resolve an ID.
final class ExactLookupSource extends CatalogueLocalSource {
  ExactLookupSource(this._lookup, {LegacyIdTable? table}) : _table = table ?? LegacyIdTable.genesis;

  static const String sourceId = 'exact_lookup';

  final ICatalogLookup _lookup;
  final LegacyIdTable _table;

  @override
  String get id => sourceId;

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.isExplicitDesignation || query.isRouteEntry;

  @override
  bool decidesExact(CatalogueSearchQuery query) => requiredFor(query);

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) => requiredFor(query)
      ? catalogueSourceStatus(id, query, CatalogueSourceState.pending)
      : catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) async {
    if (!requiredFor(query)) return project(query);
    final CatalogLookup answer;
    try {
      answer = await _resolve(query);
    } on Object {
      // A lookup that throws is a malformed answer, never a miss.
      return catalogueSourceStatus(id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    }
    return _map(query, answer);
  }

  Future<CatalogLookup> _resolve(CatalogueSearchQuery query) {
    if (query.route == CatalogueSearchRoute.canonicalId) return _lookup.resolveId(ObjectId.parse(query.key));
    if (query.route == CatalogueSearchRoute.legacyRoute) {
      final ObjectId? canonical = _table.canonicalFor(AliasNamespace.legacySeed, query.key);
      if (canonical == null) {
        // A key the ledger does not bind: the seed's silence, an incomplete scope.
        return Future<CatalogLookup>.value(
            CatalogNotFound(CoverageScope(sourceReleases: const <String>{}, mode: QueryMode.exact, complete: false)));
      }
      return _lookup.resolveId(canonical);
    }
    final NamespacedAlias? alias = NamespacedAlias.tryCreate(
      namespaceWire: query.namespace!.wire,
      text: query.designation!,
      key: query.aliasKey,
      normaliserVersion: kCatalogueNormaliserVersion,
    );
    if (alias == null) return Future<CatalogLookup>.value(const CatalogUnavailable(FailureReason.unsupportedRequest));
    return _lookup.resolveAlias(alias);
  }

  CatalogueSearchCandidate _fromObject(CatalogCandidate c, CatalogueSearchQuery query) => CatalogueSearchCandidate(
        identityKey: c.id.value,
        id: c.id,
        displayName: c.displayName,
        family: c.family,
        kind: CatalogueMatchKind.exact,
        sourceId: id,
        matchedText: query.designation,
        namespace: query.namespace,
      );

  CatalogueSearchSourceResult _map(CatalogueSearchQuery query, CatalogLookup answer) {
    CatalogueSearchSourceResult build(
      CatalogueSourceState state, {
      List<CatalogueSearchCandidate> candidates = const <CatalogueSearchCandidate>[],
      bool complete = false,
      bool truncated = false,
      String? release,
      QueryMode? mode,
    }) =>
        CatalogueSearchSourceResult(
          sourceId: id,
          state: state,
          mode: mode ?? query.mode,
          queryKey: query.aliasKey,
          namespace: query.namespace,
          release: release,
          complete: complete,
          truncated: truncated,
          candidates: candidates,
        );
    switch (answer) {
      case CatalogResolved(:final CatalogObject object, :final Provenance provenance, :final ResolutionFreshness freshness):
        return build(
          CatalogueSourceState.match,
          candidates: <CatalogueSearchCandidate>[
            CatalogueSearchCandidate(
              identityKey: object.id.value,
              id: object.id,
              displayName: object.displayName,
              family: object.family,
              kind: CatalogueMatchKind.exact,
              sourceId: id,
              matchedText: query.designation,
              namespace: query.namespace,
            ),
          ],
          complete: freshness == ResolutionFreshness.current,
          release: provenance.release,
        );
      case CatalogAmbiguous(:final List<CatalogCandidate> candidates, :final bool truncated):
        return build(
          CatalogueSourceState.match,
          candidates: <CatalogueSearchCandidate>[for (final CatalogCandidate c in candidates) _fromObject(c, query)],
          truncated: truncated,
        );
      case CatalogNotFound(:final CoverageScope scope):
        final List<String> releases = scope.sourceReleases.toList()..sort();
        return build(
          CatalogueSourceState.noMatch,
          complete: scope.complete,
          truncated: scope.truncated,
          release: releases.isEmpty ? null : releases.join(','),
          mode: scope.mode,
        );
      case CatalogUnavailable(:final FailureReason reason):
        return catalogueSourceStatus(
          id,
          query,
          switch (reason) {
            FailureReason.timeout => CatalogueSourceState.timeout,
            FailureReason.rateLimited => CatalogueSourceState.rateLimited,
            FailureReason.malformedResponse => CatalogueSourceState.invalidResponse,
            FailureReason.unsupportedRequest => CatalogueSourceState.unsupported,
            _ => CatalogueSourceState.unavailable,
          },
          reason: reason,
        );
    }
  }
}

// ---------------------------------------------------------------------------
// Installed release
// ---------------------------------------------------------------------------

/// Runs [body] on the active installed index, or answers null when none is
/// installed. Production passes `InstalledCatalogue.withReader`; a test passes a
/// fake index that counts its reads.
typedef CatalogueIndexAccess = Future<T?> Function<T>(Future<T?> Function(CatalogueAliasIndex index) body);

/// The installed catalogue release, read through bounded indexed ranges.
///
/// A keystroke never reads disk: [project] answers from ranges already read
/// (and says `pending` and incomplete for what is not yet read), and [enrich],
/// run for the same query generation only, reads one bounded prefix range of
/// the sorted alias index. A release change drops every cached range.
final class InstalledLocalSource extends CatalogueLocalSource {
  InstalledLocalSource({required CatalogueIndexAccess access, int maxCachedRanges = 32, int rowCap = CatalogueSearchLimits.maxResults})
      : _access = access,
        _maxCachedRanges = maxCachedRanges,
        _rowCap = rowCap;

  static const String sourceId = 'installed';

  final CatalogueIndexAccess _access;
  final int _maxCachedRanges;
  final int _rowCap;

  String? _release;
  bool _complete = false;
  final Map<String, _CachedRange> _ranges = <String, _CachedRange>{};

  @override
  String get id => sourceId;

  /// The release the cached ranges belong to, or null before one was opened.
  String? get openRelease => _release;

  /// How many ranges are held, for tests.
  int get cachedRangeCount => _ranges.length;

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.route == CatalogueSearchRoute.nameCandidates || query.isExplicitDesignation;

  /// Opens the active release so [project] knows which one it serves. Run it
  /// when the Objects screen opens, never from a keystroke.
  Future<void> warm() async {
    await _access<bool>((CatalogueAliasIndex index) async {
      _adopt(index);
      return true;
    });
  }

  void _adopt(CatalogueAliasIndex index) {
    if (_release != index.releaseId) {
      _ranges.clear();
      _release = index.releaseId;
    }
    _complete = index.complete;
  }

  String? _lookupNamespace(CatalogueSearchQuery query) => switch (query.route) {
        CatalogueSearchRoute.nameCandidates => AliasNamespace.name.wire,
        _ when query.isExplicitDesignation => query.namespace?.wire,
        _ => null,
      };

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) {
    final String? ns = _lookupNamespace(query);
    final String? release = _release;
    if (ns == null) return catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);
    if (release == null) return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
    // The longest cached range whose key the query extends answers it by filtering.
    _CachedRange? base;
    for (final _CachedRange range in _ranges.values) {
      if (range.release != release || range.namespace != ns || !query.aliasKey.startsWith(range.key)) continue;
      if (base == null || range.key.length > base.key.length) base = range;
    }
    if (base == null) return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
    final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[
      for (final _Row row in base.rows)
        if (row.key.startsWith(query.aliasKey)) row.candidate,
    ];
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: rows.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: release,
      complete: base.complete,
      truncated: base.truncated,
      candidates: rows,
    );
  }

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) async {
    final String? ns = _lookupNamespace(query);
    if (ns == null) return catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);
    CatalogueSearchSourceResult? result;
    try {
      result = await _access<CatalogueSearchSourceResult>(
          (CatalogueAliasIndex index) => _read(index, query, ns, cursorToken, isCurrent));
    } on CatalogueReadException {
      return catalogueSourceStatus(id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    } on CatalogueCursorException {
      return catalogueSourceStatus(id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    }
    // A cursor issued for another scope throws CatalogueSearchCursorException through here on purpose.
    return result ?? catalogueSourceStatus(id, query, CatalogueSourceState.unavailable, reason: FailureReason.providerUnavailable);
  }

  Future<CatalogueSearchSourceResult?> _read(
    CatalogueAliasIndex index,
    CatalogueSearchQuery query,
    String ns,
    String? cursorToken,
    bool Function() isCurrent,
  ) async {
    _adopt(index);
    final CatalogueSearchScopeKey scope = CatalogueSearchScopeKey(
      queryKey: query.aliasKey,
      release: index.releaseId,
      mode: query.mode,
      namespace: ns,
      normaliserVersion: index.normaliserVersion,
    );
    CatalogueCursor? resume;
    if (cursorToken != null) {
      // Thrown to the caller on purpose: a replayed cursor is refused, not repaired.
      final CatalogueSearchCursor decoded = CatalogueSearchCursor.decode(cursorToken, expected: scope);
      final List<String> parts = decoded.position.split(':');
      final int? block = parts.length == 2 ? int.tryParse(parts[0]) : null;
      final int? row = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (block == null || row == null) {
        throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.malformed, 'cursor position');
      }
      resume = CatalogueCursor(
        releaseId: index.releaseId,
        normaliserVersion: index.normaliserVersion,
        namespace: ns,
        key: query.aliasKey,
        blockIndex: block,
        rowIndex: row,
      );
    }
    final CatalogueAliasPage page = await index.findAliasPrefix(ns, query.aliasKey, cursor: resume, limit: _rowCap);
    if (!isCurrent()) return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
    final List<_Row> rows = <_Row>[];
    final Set<String> seen = <String>{};
    for (final CatalogueAliasEntry entry in page.entries) {
      if (!seen.add(entry.id)) continue; // one object, however many of its aliases matched
      final CatalogueIdentityRecord? identity = await index.readIdentity(entry.id);
      if (!isCurrent()) return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
      final ObjectId? parsed = ObjectId.tryParse(entry.id);
      final ObjectFamily? family = identity == null ? null : _familyOf(identity.family);
      if (identity == null || parsed == null || family == null) {
        // The index names an object the release does not list: a malformed release, never a miss.
        return catalogueSourceStatus(id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
      }
      rows.add(_Row(
        entry.key,
        CatalogueSearchCandidate(
          identityKey: parsed.value,
          id: parsed,
          displayName: identity.name,
          family: family,
          kind: entry.key == query.aliasKey ? CatalogueMatchKind.exact : CatalogueMatchKind.prefix,
          sourceId: id,
          matchedText: entry.text,
          namespace: AliasNamespace.fromWire(entry.namespace),
        ),
      ));
    }
    CatalogueSearchCursor? next;
    final CatalogueCursor? inner = page.nextCursor;
    if (inner != null) {
      next = CatalogueSearchCursor(scope: scope, sourceId: id, position: '${inner.blockIndex}:${inner.rowIndex}');
    }
    // A resumed page is not the whole range, so only the first page is cached for filtering.
    if (cursorToken == null) {
      _ranges.remove('${index.releaseId}|$ns|${query.aliasKey}');
      _ranges['${index.releaseId}|$ns|${query.aliasKey}'] = _CachedRange(
        release: index.releaseId,
        namespace: ns,
        key: query.aliasKey,
        rows: rows,
        truncated: page.truncated,
        complete: _complete && !page.truncated,
      );
      while (_ranges.length > _maxCachedRanges) {
        _ranges.remove(_ranges.keys.first);
      }
    }
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: rows.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: index.releaseId,
      complete: _complete,
      truncated: page.truncated,
      cursor: next,
      candidates: <CatalogueSearchCandidate>[for (final _Row r in rows) r.candidate],
    );
  }

  @override
  Future<List<CatalogueSearchCandidate>> digitSuggestions(
    CatalogueSearchQuery query, {
    required bool Function() isCurrent,
  }) async {
    final String? ns = _lookupNamespace(query);
    if (ns == null || !query.isExplicitDesignation) return const <CatalogueSearchCandidate>[];
    List<CatalogueSearchCandidate>? found;
    try {
      found = await _access<List<CatalogueSearchCandidate>>((CatalogueAliasIndex index) async {
      final List<CatalogueSearchCandidate> out = <CatalogueSearchCandidate>[];
      for (final String variant in catalogueDigitVariants(query.aliasKey)) {
        if (!isCurrent()) break;
        final CatalogueAliasPage page = await index.findAliases(ns, variant, limit: 1);
        for (final CatalogueAliasEntry entry in page.entries) {
          final CatalogueIdentityRecord? identity = await index.readIdentity(entry.id);
          final ObjectId? parsed = ObjectId.tryParse(entry.id);
          final ObjectFamily? family = identity == null ? null : _familyOf(identity.family);
          if (identity == null || parsed == null || family == null) continue;
          out.add(CatalogueSearchCandidate(
            identityKey: parsed.value,
            id: parsed,
            displayName: identity.name,
            family: family,
            kind: CatalogueMatchKind.typo,
            sourceId: id,
            matchedText: entry.text,
            namespace: AliasNamespace.fromWire(entry.namespace),
            digitChange: true,
          ));
        }
      }
      return out;
      });
    } on CatalogueReadException {
      return const <CatalogueSearchCandidate>[];
    }
    return found ?? const <CatalogueSearchCandidate>[];
  }
}

final class _Row {
  const _Row(this.key, this.candidate);

  final String key;
  final CatalogueSearchCandidate candidate;
}

final class _CachedRange {
  const _CachedRange({
    required this.release,
    required this.namespace,
    required this.key,
    required this.rows,
    required this.truncated,
    required this.complete,
  });

  final String release;
  final String namespace;
  final String key;
  final List<_Row> rows;
  final bool truncated;
  final bool complete;
}

// ---------------------------------------------------------------------------
// The repository
// ---------------------------------------------------------------------------

/// A canonicaliser that follows permanent redirects and legacy seed bindings, so
/// two names for one object are one row and nothing is merged by name.
CatalogueIdentityCanonicaliser catalogueCanonicaliser({LegacyIdTable? table, IdentityRedirectResolver? redirects}) {
  final LegacyIdTable ledger = table ?? LegacyIdTable.genesis;
  return (String key) {
    ObjectId? id = ObjectId.tryParse(key);
    String out = key;
    if (id == null) {
      final ObjectId? bound = ledger.canonicalFor(AliasNamespace.legacySeed, key);
      if (bound == null) return key;
      id = bound;
      out = bound.value;
    }
    if (redirects != null) {
      final RedirectResolution resolution = redirects.resolve(id);
      if (resolution is RedirectFinal) return resolution.id.value;
    }
    return out;
  };
}

CatalogueConnectivity _connectivityUnknown() => CatalogueConnectivity.unknown;

String _sameKey(String key) => key;

/// Answers one typed query from the local sources at once and from the rest as
/// they arrive, merged by stable identity.
final class CatalogueSearchRepository {
  CatalogueSearchRepository({
    required List<CatalogueLocalSource> locals,
    List<CatalogueRemoteSource> remotes = const <CatalogueRemoteSource>[],
    Map<AliasNamespace, List<Set<String>>> exactRemoteGroups = kCatalogueDeclaredExactRemotes,
    Set<String> legacySlugs = const <String>{},
    CatalogueIdentityCanonicaliser canonicalise = _sameKey,
    CatalogueConnectivity Function() connectivity = _connectivityUnknown,
    Duration remoteTimeout = const Duration(seconds: 8),
  })  : _locals = List<CatalogueLocalSource>.unmodifiable(locals),
        _remotes = List<CatalogueRemoteSource>.unmodifiable(remotes),
        _groups = exactRemoteGroups,
        _legacySlugs = legacySlugs,
        _canonicalise = canonicalise,
        _connectivity = connectivity,
        _remoteTimeout = remoteTimeout;

  final List<CatalogueLocalSource> _locals;
  final List<CatalogueRemoteSource> _remotes;
  final Map<AliasNamespace, List<Set<String>>> _groups;
  final Set<String> _legacySlugs;
  final CatalogueIdentityCanonicaliser _canonicalise;
  final CatalogueConnectivity Function() _connectivity;
  final Duration _remoteTimeout;

  /// Classifies [input] with the shared grammar. The text stays as typed.
  CatalogueSearchQuery parse(String input) => CatalogueSearchQuery.parse(input, legacySlugs: _legacySlugs);

  /// The exact groups a provider route declares for [query], empty when none.
  List<Set<String>> _remoteGroups(CatalogueSearchQuery query) {
    if (!query.allowsProviderRequest || query.namespace == null) return const <Set<String>>[];
    return _groups[query.namespace] ?? const <Set<String>>[];
  }

  /// What is available right now, synchronously: no disk, no network.
  CatalogueSearchSnapshot project(CatalogueSearchQuery query) {
    final List<CatalogueSearchSourceResult> results = <CatalogueSearchSourceResult>[
      for (final CatalogueLocalSource source in _locals) source.project(query),
      ..._placeholders(query, const <CatalogueSearchSourceResult>[], pending: query.allowsProviderRequest),
    ];
    return _build(query, results);
  }

  /// The full answer for [query], or null when [isCurrent] says a newer query
  /// replaced it (or [cancel] fired), so a late answer can never be shown.
  ///
  /// [onUpdate] receives each intermediate snapshot (a late remote hit, a slow
  /// disk read) for the same query generation. A [cursorToken] resumes the page
  /// of the source that issued it and throws [CatalogueSearchCursorException]
  /// if it was issued for another query, release, mode, namespace or normaliser.
  Future<CatalogueSearchSnapshot?> search(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
    CatalogueCancelToken? cancel,
    void Function(CatalogueSearchSnapshot snapshot)? onUpdate,
  }) async {
    bool live() => isCurrent() && !(cancel?.isCancelled ?? false);
    final Map<String, CatalogueSearchSourceResult> answers = <String, CatalogueSearchSourceResult>{
      for (final CatalogueLocalSource source in _locals) source.id: source.project(query),
    };
    List<CatalogueSearchSourceResult> current() => <CatalogueSearchSourceResult>[
          ...answers.values,
          ..._placeholders(query, answers.values.toList(), pending: query.allowsProviderRequest),
        ];
    void publish() {
      if (live()) onUpdate?.call(_build(query, current()));
    }

    String? resumeSource;
    if (cursorToken != null) {
      resumeSource = CatalogueSearchCursor.peekSourceId(cursorToken);
      if (resumeSource == null) {
        throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.malformed, 'cursor body');
      }
    }
    publish();

    // Local sources first, together, then the services. A source reads disk only
    // for this generation; a superseded one returns a pending answer that is dropped.
    await Future.wait(<Future<void>>[
      for (final CatalogueLocalSource source in _locals)
        if (cursorToken == null || resumeSource == source.id)
          source
              .enrich(query, cursorToken: resumeSource == source.id ? cursorToken : null, isCurrent: live)
              .then((CatalogueSearchSourceResult r) {
            if (!live()) return;
            answers[source.id] = r;
            publish();
          }),
    ]);
    if (!live()) return null;

    if (query.allowsProviderRequest) {
      await Future.wait(<Future<void>>[
        for (final CatalogueRemoteSource source in _remotes)
          if (source.handles(query))
            _askRemote(source, query, cancel ?? CatalogueCancelToken(), cursorToken)
                .then((CatalogueSearchSourceResult r) {
              if (!live()) return;
              answers[source.id] = r;
              publish();
            }),
      ]);
      if (!live()) return null;
    }

    CatalogueSearchSnapshot snapshot = _build(query, current());
    // A digit change is probed only once the exact identity is a confirmed miss.
    if (snapshot.exactState == CatalogueExactState.confirmedMiss && query.isExplicitDesignation) {
      final List<CatalogueSearchCandidate> variants = <CatalogueSearchCandidate>[];
      for (final CatalogueLocalSource source in _locals) {
        variants.addAll(await source.digitSuggestions(query, isCurrent: live));
        if (!live()) return null;
      }
      if (variants.isNotEmpty) {
        answers['digit_suggestions'] = CatalogueSearchSourceResult(
          sourceId: 'digit_suggestions',
          state: CatalogueSourceState.noMatch,
          mode: QueryMode.typo,
          queryKey: query.aliasKey,
          namespace: query.namespace,
          candidates: variants,
        );
        snapshot = _build(query, current());
      }
    }
    return live() ? snapshot : null;
  }

  Future<CatalogueSearchSourceResult> _askRemote(
    CatalogueRemoteSource source,
    CatalogueSearchQuery query,
    CatalogueCancelToken cancel,
    String? cursorToken,
  ) async {
    try {
      return await source.search(query, cancel: cancel, cursorToken: cursorToken).timeout(
            _remoteTimeout,
            onTimeout: () => catalogueSourceStatus(source.id, query, CatalogueSourceState.timeout, reason: FailureReason.timeout),
          );
    } on Object {
      // A source that throws gave a malformed answer; it is never a miss.
      return catalogueSourceStatus(source.id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    }
  }

  /// A declared remote source with no answer yet: `pending` while a request may
  /// still come, `unsupported` when no adapter is registered for it.
  List<CatalogueSearchSourceResult> _placeholders(
    CatalogueSearchQuery query,
    List<CatalogueSearchSourceResult> answered, {
    required bool pending,
  }) {
    final Set<String> have = <String>{for (final CatalogueSearchSourceResult r in answered) r.sourceId};
    final Set<String> registered = <String>{for (final CatalogueRemoteSource s in _remotes) s.id};
    final List<CatalogueSearchSourceResult> out = <CatalogueSearchSourceResult>[];
    for (final Set<String> group in _remoteGroups(query)) {
      for (final String member in group) {
        if (have.contains(member)) continue;
        if (registered.contains(member)) {
          if (pending) out.add(catalogueSourceStatus(member, query, CatalogueSourceState.pending));
        } else if (!group.any(registered.contains)) {
          // No adapter exists for this member: the service cannot be asked, which is not a miss.
          out.add(catalogueSourceStatus(member, query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest));
        }
      }
    }
    return out;
  }

  CatalogueSearchSnapshot _build(CatalogueSearchQuery query, List<CatalogueSearchSourceResult> results) {
    final Map<String, CatalogueSearchSourceResult> byId = <String, CatalogueSearchSourceResult>{
      for (final CatalogueSearchSourceResult r in results) r.sourceId: r,
    };
    final Set<String> required = <String>{
      for (final CatalogueLocalSource s in _locals)
        if (s.requiredFor(query)) s.id,
    };
    final List<Set<String>> exactGroups = <Set<String>>[];
    for (final CatalogueLocalSource s in _locals) {
      if (s.decidesExact(query)) exactGroups.add(<String>{s.id});
    }
    for (final Set<String> group in _remoteGroups(query)) {
      exactGroups.add(group);
      // A group needs one validated member: the first that answered usably, else the first listed.
      final String? usable = group.cast<String?>().firstWhere(
            (String? id) => byId[id]?.isUsable ?? false,
            orElse: () => null,
          );
      required.add(usable ?? group.first);
    }
    return CatalogueSearchSnapshot.merge(
      query: query,
      results: results,
      requiredSources: required,
      exactGroups: exactGroups,
      connectivity: _connectivity(),
      canonicalise: _canonicalise,
    );
  }
}
