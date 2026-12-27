import '../../../../core/data/data_envelope.dart' show FailureReason, Provenance;
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart' show CatalogObject, ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion, normaliseAliasKey;
import '../artifacts/catalogue_prefix_store.dart';
import '../artifacts/catalogue_release_reader.dart';
import '../legacy/legacy_id_table.dart';

// The Objects search repository (docs/catalogue-spec.md section 5).
//
// It answers one typed query from many sources and merges them by stable
// identity. Every source is behind a small interface so a test can supply a
// fake that counts its reads and a later plan can add the live adapters without
// touching the merge, the ranking or the gate on digit-changed suggestions.
//
// Nothing here calls the network. A remote source is asked only by its adapter,
// through the provider gate; a declared source with no adapter reports
// `unsupported` and one the owner has not cleared reads as not available, so the
// exact identity of that route stays unresolved rather than turning into a miss.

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

  /// The release this source currently serves, or null when it has none open.
  /// A cached absence is valid only while every release it was proved against
  /// is still the one open.
  String? get releaseKey => null;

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

  /// The id of a local source whose exact answer this source may stand in for, or
  /// null. A source named here joins that source's exact group: either one proving a
  /// complete miss for the same namespace and release is enough, so a published
  /// identifier route can settle a designation that a partial installed index cannot.
  String? exactAlternativeTo(CatalogueSearchQuery query) => null;
}

/// A local source that spends the network on its own reads (a static bucket, not a
/// provider) and so must know what the rest of the search has already used.
abstract interface class CatalogueTransferAware {
  /// Like [CatalogueLocalSource.enrich], with [usedBytes] already spent by the other
  /// sources and by this source's earlier pages, so that the whole search stays under
  /// [CatalogueSearchLimits.maxTransferBytes].
  Future<CatalogueSearchSourceResult> enrichWithin(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
    required int usedBytes,
  });
}

/// A source that asks another service. The fixed-sky adapters (Sesame, VizieR
/// and the ESA Gaia backup) are registered behind this by
/// `fixed_sky_discovery.dart`, the JPL small-body adapter by `sbdb_discovery.dart`
/// and the CelesTrak SATCAT adapter by `satcat_discovery.dart`. The active
/// satellites the Sky Map saved are not asked of a service: they are a local source
/// (`catalogue_active_satellites.dart`) that reads the saved copy and never causes
/// a request.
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

/// What an adapter that holds more than one service, or that gives way to a
/// local answer, tells the repository. A plain [CatalogueRemoteSource] need not
/// implement it: it answers under its own id and never yields.
abstract interface class CatalogueRemoteSourcePolicy {
  /// Every source id the adapter may answer under. One adapter that holds a
  /// primary and a backup answers under either id, so a retry of the backup's
  /// id reaches the adapter and no stale placeholder is left for the id that
  /// did not answer.
  Set<String> get memberIds;

  /// Whether a local source's exact hit for [query] makes this source
  /// unnecessary. A source that yields is not asked, and a declared group made
  /// only of such sources is not needed for completeness: local or approved
  /// published exact answers have priority over the network. A name search the
  /// person asked to run online never yields.
  bool yieldsToLocalExact(CatalogueSearchQuery query);
}

Set<String> _memberIdsOf(CatalogueRemoteSource source) =>
    source is CatalogueRemoteSourcePolicy ? (source as CatalogueRemoteSourcePolicy).memberIds : <String>{source.id};

bool _yieldsTo(CatalogueRemoteSource source, CatalogueSearchQuery query) =>
    source is CatalogueRemoteSourcePolicy && (source as CatalogueRemoteSourcePolicy).yieldsToLocalExact(query);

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

  @override
  String? get releaseKey => _release;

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
// Name portions and the exact identifier route
// ---------------------------------------------------------------------------

/// The source id of the name portions and the identifier route in a search snapshot.
const String kCataloguePortionsSourceId = 'catalogue_portions';

/// Name and identifier portions of a published prefix release, read through
/// [CataloguePrefixStore] (docs/catalogue-search-feasibility.md, plan 18-08, D-10, D-11).
///
/// * A name typed in the field is answered from the portions already on the device and, when
///   an origin is enrolled, from at most three more small reads. The words that match the
///   start of a name are prefix rows; only when none does and the release serves one-edit
///   recovery, "Did you mean" candidates are read, labelled as possible spellings, never an
///   identity and never a reason to say the object is absent.
/// * An explicit M, NGC, IC or PGC designation is looked up on the release's sorted identifier
///   fences: one index read (once, then cached) and one block read. A namespace the manifest
///   declares covered answers a complete miss for its upstream release; an alias-only one
///   (PGC) can confirm a hit and never an absence; one it does not list is unsupported.
/// * A portion that is corrupt, truncated, for another release or beyond a limit is a visible
///   state (`invalidResponse`, `unavailable`, or a truncated answer), never a miss.
/// * It never starts a connection by itself. With no origin enrolled, as in production until the
///   cost and rights gates are cleared, nothing is read at all: with no release on the device the
///   answer carries no claim.
final class CataloguePrefixLocalSource extends CatalogueLocalSource implements CatalogueTransferAware {
  CataloguePrefixLocalSource({required CataloguePrefixStore store, int rememberedAnswers = 32})
      : _store = store,
        _remembered = rememberedAnswers;

  static const String sourceId = kCataloguePortionsSourceId;

  /// The namespaces the identifier route can carry.
  static const Set<AliasNamespace> routeNamespaces = <AliasNamespace>{
    AliasNamespace.messier,
    AliasNamespace.ngc,
    AliasNamespace.ic,
    AliasNamespace.pgc,
  };

  final CataloguePrefixStore _store;
  final int _remembered;

  bool _looked = false;
  String? _release;
  Future<void>? _warming;
  final Map<String, CatalogueSearchSourceResult> _answers = <String, CatalogueSearchSourceResult>{};
  final Map<String, ({List<CatalogueSearchCandidate> rows, bool truncated})> _prefixes =
      <String, ({List<CatalogueSearchCandidate> rows, bool truncated})>{};

  @override
  String get id => sourceId;

  /// The release id now served, or null before the first look or with none on the device.
  @override
  String? get releaseKey => _release;

  /// Optional scope: it never makes a search wait and an absent release is not a miss.
  @override
  bool requiredFor(CatalogueSearchQuery query) => false;

  @override
  String? exactAlternativeTo(CatalogueSearchQuery query) =>
      _isDesignation(query) && query.namespace != AliasNamespace.pgc ? ExactLookupSource.sourceId : null;

  /// Looks at the release on the device, cleans what an interrupted update left and, when an origin is
  /// enrolled, asks the bucket whether a newer release exists. The Objects screen runs it once when it
  /// opens, never from a keystroke. A failed check leaves the release already held serving.
  Future<void> warm() => _warming ??= _warm().whenComplete(() => _warming = null);

  Future<void> _warm() async {
    try {
      await _store.recover();
      if (_store.isEnrolled) {
        try {
          await _store.refresh();
        } on Object {
          // the release already held keeps serving
        }
      }
      _adopt(await _store.activeReleaseId());
    } on Object {
      _adopt(null);
    }
    _looked = true;
  }

  void _adopt(String? release) {
    if (_release != release) {
      _answers.clear();
      _prefixes.clear();
    }
    _release = release;
  }

  bool _isDesignation(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.fixedCatalogue && query.isExplicitDesignation && routeNamespaces.contains(query.namespace);

  bool _isName(CatalogueSearchQuery query) => query.route == CatalogueSearchRoute.nameCandidates && query.aliasKey.isNotEmpty;

  String _memo(CatalogueSearchQuery query) => '${_release ?? ''}|${query.mode.name}|${query.namespace?.wire ?? ''}|${query.aliasKey}';

  CatalogueSearchSourceResult _status(CatalogueSearchQuery query, CatalogueSourceState state, {FailureReason? reason}) =>
      catalogueSourceStatus(id, query, state, reason: reason);

  /// A remembered answer replayed from memory: no transfer.
  CatalogueSearchSourceResult _replay(CatalogueSearchSourceResult r) => CatalogueSearchSourceResult(
        sourceId: r.sourceId,
        state: r.state,
        mode: r.mode,
        queryKey: r.queryKey,
        namespace: r.namespace,
        release: r.release,
        complete: r.complete,
        truncated: r.truncated,
        cursor: r.cursor,
        reason: r.reason,
        candidates: r.candidates,
      );

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) {
    final bool name = _isName(query);
    if (!name && !_isDesignation(query)) return _status(query, CatalogueSourceState.noMatch);
    if (!_looked) return _status(query, CatalogueSourceState.pending);
    // No release on the device: no scope and no claim.
    if (_release == null) return _status(query, CatalogueSourceState.noMatch);
    final CatalogueSearchSourceResult? held = _answers[_memo(query)];
    if (held != null) return _replay(held);
    if (name) {
      // A whole prefix answer already read holds every longer key that extends it.
      for (final MapEntry<String, ({List<CatalogueSearchCandidate> rows, bool truncated})> e in _prefixes.entries) {
        final List<String> parts = e.key.split('|');
        if (parts.first != _release || parts.length != 2 || e.value.truncated || !query.aliasKey.startsWith(parts.last)) continue;
        final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[
          for (final CatalogueSearchCandidate c in e.value.rows)
            if ((c.matchedText == null ? '' : normaliseAliasKey('name', c.matchedText!)).startsWith(query.aliasKey)) c,
        ];
        return CatalogueSearchSourceResult(
          sourceId: id,
          state: rows.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
          mode: query.mode,
          queryKey: query.aliasKey,
          release: _release,
          candidates: rows,
        );
      }
    }
    return _status(query, CatalogueSourceState.pending);
  }

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) =>
      enrichWithin(query, cursorToken: cursorToken, isCurrent: isCurrent, usedBytes: 0);

  @override
  Future<CatalogueSearchSourceResult> enrichWithin(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
    required int usedBytes,
  }) async {
    final bool name = _isName(query);
    if (!name && !_isDesignation(query)) return _status(query, CatalogueSourceState.noMatch);
    if (!_looked) await warm();
    if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
    final String? release = _release;
    if (release == null) return _status(query, CatalogueSourceState.noMatch);
    final CatalogueSearchSourceResult? held = cursorToken == null ? _answers[_memo(query)] : null;
    if (held != null) return _replay(held);
    final CataloguePrefixBudget budget = CataloguePrefixBudget(usedBytes: usedBytes);
    try {
      final CatalogueSearchSourceResult result =
          name ? await _readName(query, cursorToken, release, budget, isCurrent) : await _readDesignation(query, release, budget, isCurrent);
      if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
      _remember(query, result, name);
      return result;
    } on CataloguePrefixException catch (e) {
      if (e.reason == CataloguePrefixReason.cursorInvalid) {
        throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.malformed, 'cursor position');
      }
      return switch (e.reason) {
        CataloguePrefixReason.sourceFailed => _status(query, CatalogueSourceState.unavailable, reason: FailureReason.providerUnavailable),
        _ => _status(query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse),
      };
    }
  }

  void _remember(CatalogueSearchQuery query, CatalogueSearchSourceResult result, bool name) {
    // Only a settled answer is remembered: a cut, failed or pending one would later read as an answer.
    if (!result.isUsable || result.truncated || result.cursor != null) return;
    _answers.remove(_memo(query));
    _answers[_memo(query)] = result;
    while (_answers.length > _remembered) {
      _answers.remove(_answers.keys.first);
    }
    if (name) {
      final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[
        for (final CatalogueSearchCandidate c in result.candidates)
          if (c.kind != CatalogueMatchKind.typo) c,
      ];
      _prefixes.remove('$_release|${query.aliasKey}');
      _prefixes['$_release|${query.aliasKey}'] = (rows: rows, truncated: false);
      while (_prefixes.length > _remembered) {
        _prefixes.remove(_prefixes.keys.first);
      }
    }
  }

  CatalogueSearchCandidate _candidate(CataloguePrefixRow row, CatalogueMatchKind kind, AliasNamespace namespace, String provenance) =>
      CatalogueSearchCandidate(
        identityKey: row.id.value,
        id: row.id,
        displayName: row.name,
        family: row.family,
        kind: kind,
        sourceId: id,
        matchedText: row.text,
        namespace: namespace,
        provenance: provenance,
      );

  Future<CatalogueSearchSourceResult> _readName(
    CatalogueSearchQuery query,
    String? cursorToken,
    String release,
    CataloguePrefixBudget budget,
    bool Function() isCurrent,
  ) async {
    final CatalogueSearchScopeKey scope = CatalogueSearchScopeKey(
      queryKey: query.aliasKey,
      release: release,
      mode: query.mode,
      namespace: AliasNamespace.name.wire,
      normaliserVersion: kCatalogueNormaliserVersion,
    );
    ({int page, int row})? resume;
    if (cursorToken != null) {
      // Thrown to the caller on purpose: a replayed cursor is refused, not repaired.
      final CatalogueSearchCursor decoded = CatalogueSearchCursor.decode(cursorToken, expected: scope);
      final List<String> parts = decoded.position.split(':');
      final int? page = parts.length == 2 ? int.tryParse(parts[0]) : null;
      final int? row = parts.length == 2 ? int.tryParse(parts[1]) : null;
      if (page == null || row == null) throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.malformed, 'cursor position');
      resume = (page: page, row: row);
    }
    final CataloguePrefixRead read =
        await _store.readPrefix(query.aliasKey, budget: budget, resume: resume, isCurrent: isCurrent);
    if (read.unsupported) return _status(query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest);
    if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
    final String label = 'Name index (${read.sourceLabel})';
    final List<CatalogueSearchCandidate> candidates = <CatalogueSearchCandidate>[
      for (final CataloguePrefixRow r in read.rows)
        _candidate(r, r.key == query.aliasKey ? CatalogueMatchKind.exact : CatalogueMatchKind.prefix, AliasNamespace.name, label),
    ];
    bool truncated = read.truncated;
    // Exact identity first: spelling candidates are read only when the start of no name matches.
    if (cursorToken == null && read.rows.isEmpty && !read.truncated) {
      final CataloguePrefixRead typo = await _store.readTypo(query.aliasKey, budget: budget, isCurrent: isCurrent);
      if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
      if (!typo.unsupported) {
        candidates.addAll(<CatalogueSearchCandidate>[
          for (final CataloguePrefixRow r in typo.rows) _candidate(r, CatalogueMatchKind.typo, AliasNamespace.name, label),
        ]);
        truncated = truncated || typo.truncated;
      }
    }
    CatalogueSearchCursor? next;
    final ({int page, int row})? position = read.next;
    if (position != null && read.truncated) {
      next = CatalogueSearchCursor(scope: scope, sourceId: id, position: '${position.page}:${position.row}');
    }
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: candidates.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      release: read.sourceLabel,
      // A name portion is never the whole catalogue: a miss here proves nothing.
      truncated: truncated,
      cursor: next,
      candidates: candidates,
      bytes: budget.bytes,
    );
  }

  Future<CatalogueSearchSourceResult> _readDesignation(
    CatalogueSearchQuery query,
    String release,
    CataloguePrefixBudget budget,
    bool Function() isCurrent,
  ) async {
    final AliasNamespace namespace = query.namespace!;
    final CataloguePrefixIdentifierRead read =
        await _store.readIdentifier(namespace.wire, query.aliasKey, budget: budget, isCurrent: isCurrent);
    if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
    CatalogueSearchSourceResult build(CatalogueSourceState state, {List<CatalogueSearchCandidate> rows = const <CatalogueSearchCandidate>[], bool truncated = false}) =>
        CatalogueSearchSourceResult(
          sourceId: id,
          state: state,
          mode: query.mode,
          queryKey: query.aliasKey,
          namespace: namespace,
          release: read.upstream,
          complete: read.complete && !truncated,
          truncated: truncated,
          candidates: rows,
          bytes: budget.bytes,
        );
    switch (read.state) {
      case CataloguePrefixIdentifierState.unsupported:
        // The release does not list this namespace: no scope, which is not a miss.
        return _status(query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest);
      case CataloguePrefixIdentifierState.truncated:
        return build(CatalogueSourceState.noMatch, truncated: true);
      case CataloguePrefixIdentifierState.noMatch:
        return build(CatalogueSourceState.noMatch);
      case CataloguePrefixIdentifierState.match:
        final String label = 'Published ${read.upstream} identifiers';
        return build(
          CatalogueSourceState.match,
          rows: <CatalogueSearchCandidate>[for (final CataloguePrefixRow r in read.rows) _candidate(r, CatalogueMatchKind.exact, namespace, label)],
        );
    }
  }
}

// ---------------------------------------------------------------------------
// Bounds, retry and absence
// ---------------------------------------------------------------------------

/// Whether a source's answer may be asked for again by the person: a timeout or
/// an outage. Never a rate limit, a pause, a source the owner has not cleared
/// (`denied`), an unsupported search, a malformed answer or an answer that
/// already stands.
bool catalogueSourceRetryable(CatalogueSearchSourceResult result) => switch (result.state) {
      CatalogueSourceState.timeout => true,
      CatalogueSourceState.unavailable =>
        result.reason == null || result.reason == FailureReason.offline || result.reason == FailureReason.providerUnavailable,
      _ => false,
    };

/// Joins the next page of one source to what the same source already gave, so
/// that continuation stays inside the bounds of the whole search: at most
/// [CatalogueSearchLimits.maxResults] rows from this source and [byteBudget]
/// network bytes (the 100 KB ceiling less what the other sources used).
///
/// A page that failed leaves [earlier] as it was, with its cursor, so the same
/// page can be asked for again. A page that would pass a bound is not added: the
/// earlier rows stay, the answer reads as truncated and no cursor is left, so
/// the person is asked to refine the search instead.
CatalogueSearchSourceResult catalogueAccumulateSourcePage(
  CatalogueSearchSourceResult earlier,
  CatalogueSearchSourceResult page, {
  required int byteBudget,
}) {
  if (!page.isUsable) return earlier;
  final int bytes = earlier.bytes + page.bytes;
  CatalogueSearchSourceResult stopped() => CatalogueSearchSourceResult(
        sourceId: earlier.sourceId,
        state: earlier.state,
        mode: earlier.mode,
        queryKey: earlier.queryKey,
        namespace: earlier.namespace,
        release: earlier.release,
        complete: earlier.complete,
        truncated: true,
        reason: earlier.reason,
        candidates: earlier.candidates,
        bytes: earlier.bytes,
      );
  if (bytes > byteBudget) return stopped();
  final Set<String> have = <String>{for (final CatalogueSearchCandidate c in earlier.candidates) c.identityKey};
  final List<CatalogueSearchCandidate> joined = <CatalogueSearchCandidate>[
    ...earlier.candidates,
    for (final CatalogueSearchCandidate c in page.candidates)
      if (have.add(c.identityKey)) c,
  ];
  final bool cut = joined.length > CatalogueSearchLimits.maxResults;
  final List<CatalogueSearchCandidate> kept = cut ? joined.sublist(0, CatalogueSearchLimits.maxResults) : joined;
  final bool full = kept.length >= CatalogueSearchLimits.maxResults || bytes >= byteBudget;
  return CatalogueSearchSourceResult(
    sourceId: earlier.sourceId,
    state: kept.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
    mode: page.mode,
    queryKey: page.queryKey,
    namespace: page.namespace,
    release: page.release ?? earlier.release,
    complete: page.complete && !cut,
    truncated: page.truncated || cut,
    cursor: full ? null : page.cursor,
    candidates: kept,
    bytes: bytes,
  );
}

/// How long a validated complete miss is remembered (docs/catalogue-spec.md
/// section 5; a proposal).
const Duration kCatalogueAbsenceTtl = Duration(minutes: 15);

/// The absence cache: a validated, complete, untruncated miss is remembered for
/// [ttl], so asking again does no work. Nothing else is ever stored.
///
/// The key holds the normalised query, the namespace, the match mode, the
/// family a name was routed to, the grammar and normaliser versions, and the
/// local release open when the miss was proved, so a release change makes every
/// older entry unreachable and drops it. An outage, a timeout, a rate limit, an
/// unsupported search, a malformed answer, a truncated answer, a source still
/// pending and a spelling guess are never remembered, so none of them can
/// later read as absence.
final class CatalogueAbsenceCache {
  CatalogueAbsenceCache({DateTime Function()? now, this.ttl = kCatalogueAbsenceTtl, this.maxEntries = 64})
      : _now = now ?? DateTime.now;

  final Duration ttl;
  final int maxEntries;
  final DateTime Function() _now;
  final Map<String, ({DateTime at, String localRelease, CatalogueSearchSnapshot snapshot})> _entries =
      <String, ({DateTime at, String localRelease, CatalogueSearchSnapshot snapshot})>{};

  int get length => _entries.length;

  static String _key(CatalogueSearchQuery query, String localRelease) => <String>[
        query.aliasKey,
        query.namespace?.wire ?? '',
        query.mode.name,
        query.onlineFamily?.name ?? '',
        query.askAllFamilies ? 'all' : '',
        kCatalogueSearchGrammarVersion,
        kCatalogueNormaliserVersion,
        localRelease,
      ].join('|');

  /// The remembered miss for [query] under [localRelease], or null.
  CatalogueSearchSnapshot? lookup(CatalogueSearchQuery query, {required String localRelease}) {
    _purge(localRelease);
    final String key = _key(query, localRelease);
    final ({DateTime at, String localRelease, CatalogueSearchSnapshot snapshot})? entry = _entries[key];
    if (entry == null) return null;
    if (!_now().isBefore(entry.at.add(ttl))) {
      _entries.remove(key);
      return null;
    }
    return entry.snapshot;
  }

  /// Remembers [snapshot] if, and only if, it is a validated complete miss.
  /// Returns whether it was stored.
  bool remember(CatalogueSearchSnapshot snapshot, {required String localRelease}) {
    if (!isRememberable(snapshot)) return false;
    _purge(localRelease);
    final String key = _key(snapshot.query, localRelease);
    _entries.remove(key);
    _entries[key] = (at: _now(), localRelease: localRelease, snapshot: snapshot);
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return true;
  }

  /// Whether [snapshot] proves an absence that may be remembered.
  static bool isRememberable(CatalogueSearchSnapshot snapshot) =>
      snapshot.isConfirmedMiss &&
      snapshot.exactState != CatalogueExactState.unresolved &&
      snapshot.sources.every((CatalogueSearchSourceResult r) => r.isUsable) &&
      snapshot.droppedSourceIds.isEmpty;

  void clear() => _entries.clear();

  void _purge(String localRelease) {
    _entries.removeWhere((String _, ({DateTime at, String localRelease, CatalogueSearchSnapshot snapshot}) e) =>
        e.localRelease != localRelease || !_now().isBefore(e.at.add(ttl)));
  }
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
    final List<CatalogueSearchSourceResult> local = <CatalogueSearchSourceResult>[
      for (final CatalogueLocalSource source in _locals) source.project(query),
    ];
    final List<CatalogueSearchSourceResult> results = <CatalogueSearchSourceResult>[
      ...local,
      ..._placeholders(query, local, pending: query.allowsProviderRequest),
    ];
    return _build(query, results);
  }

  /// The release key the local sources serve now, for the absence cache.
  String localReleaseKey() => (<String>[
        for (final CatalogueLocalSource source in _locals)
          if (source.releaseKey != null) '${source.id}=${source.releaseKey}',
      ]..sort())
          .join(',');

  /// The full answer for [query], or null when [isCurrent] says a newer query
  /// replaced it (or [cancel] fired), so a late answer can never be shown.
  ///
  /// [onUpdate] receives each intermediate snapshot (a late remote hit, a slow
  /// disk read) for the same query generation. A [cursorToken] resumes the page
  /// of the source that issued it, joins it to what that source already gave
  /// ([resumeFrom]) inside the bounds of the whole search, and throws
  /// [CatalogueSearchCursorException] if it was issued for another query,
  /// release, mode, namespace or normaliser.
  ///
  /// The work can be done in stages for one query. With [remote] false only the
  /// local sources answer (what a keystroke may start at once); a second call
  /// with [resumeFrom] set to that answer asks the services and leaves the local
  /// answers alone. [only] limits the work to the named sources: a retry of one
  /// failed group keeps every other answer of [resumeFrom].
  Future<CatalogueSearchSnapshot?> search(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
    CatalogueCancelToken? cancel,
    void Function(CatalogueSearchSnapshot snapshot)? onUpdate,
    bool remote = true,
    CatalogueSearchSnapshot? resumeFrom,
    Set<String>? only,
  }) async {
    bool live() => isCurrent() && !(cancel?.isCancelled ?? false);
    // Earlier answers carry over only for the very same query, and the
    // suggestions are always probed again once the exact identity is known.
    final CatalogueSearchSnapshot? base = resumeFrom != null && resumeFrom.query == query ? resumeFrom : null;
    final Map<String, CatalogueSearchSourceResult> answers = <String, CatalogueSearchSourceResult>{
      for (final CatalogueLocalSource source in _locals) source.id: source.project(query),
      if (base != null)
        for (final CatalogueSearchSourceResult r in base.sources)
          if (r.sourceId != _digitSuggestions && !(only?.contains(r.sourceId) ?? false)) r.sourceId: r,
    };
    // What a page is joined to is what the caller already shows, never a projection.
    final Map<String, CatalogueSearchSourceResult> earlier = <String, CatalogueSearchSourceResult>{
      if (base != null)
        for (final CatalogueSearchSourceResult r in base.sources) r.sourceId: r,
    };
    List<CatalogueSearchSourceResult> current() => <CatalogueSearchSourceResult>[
          ...answers.values,
          ..._placeholders(query, answers.values.toList(), pending: query.allowsProviderRequest, answeredKeys: answers.keys),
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
    // A page is joined to what its source already gave, inside the whole search's bounds.
    CatalogueSearchSourceResult settle(String id, CatalogueSearchSourceResult result) {
      final CatalogueSearchSourceResult? before = earlier[id];
      if (cursorToken == null || resumeSource != id || before == null) return result;
      final int others = <int>[
        for (final MapEntry<String, CatalogueSearchSourceResult> e in answers.entries)
          if (e.key != id) e.value.bytes,
      ].fold<int>(0, (int a, int b) => a + b);
      return catalogueAccumulateSourcePage(before, result, byteBudget: CatalogueSearchLimits.maxTransferBytes - others);
    }

    publish();

    // Local sources first, together, then the services. A source reads disk only
    // for this generation; a superseded one returns a pending answer that is dropped.
    Future<CatalogueSearchSourceResult> enrichLocal(CatalogueLocalSource source) {
      final String? resume = resumeSource == source.id ? cursorToken : null;
      if (source is! CatalogueTransferAware) return source.enrich(query, cursorToken: resume, isCurrent: live);
      // What the other sources and this source's earlier pages already transferred is not this source's to spend.
      final int others = <int>[
        for (final MapEntry<String, CatalogueSearchSourceResult> e in answers.entries)
          if (e.key != source.id) e.value.bytes,
      ].fold<int>(0, (int a, int b) => a + b);
      final int own = resume == null ? 0 : (earlier[source.id]?.bytes ?? 0);
      return (source as CatalogueTransferAware).enrichWithin(query, cursorToken: resume, isCurrent: live, usedBytes: others + own);
    }

    bool asked(CatalogueLocalSource source) =>
        cursorToken != null ? resumeSource == source.id : (only != null ? only.contains(source.id) : base == null);
    Future<void> askLocal(CatalogueLocalSource source) => enrichLocal(source).then((CatalogueSearchSourceResult r) {
          if (!live()) return;
          answers[source.id] = settle(source.id, r);
          publish();
        });
    // The sources that spend the network on their own reads go second, so they know what the rest already used.
    await Future.wait(<Future<void>>[
      for (final CatalogueLocalSource source in _locals)
        if (asked(source) && source is! CatalogueTransferAware) askLocal(source),
    ]);
    if (!live()) return null;
    await Future.wait(<Future<void>>[
      for (final CatalogueLocalSource source in _locals)
        if (asked(source) && source is CatalogueTransferAware) askLocal(source),
    ]);
    if (!live()) return null;

    if (remote && query.allowsProviderRequest) {
      // A local or approved published exact answer has priority over the network.
      final bool localExact = _localExact(answers.values);
      await Future.wait(<Future<void>>[
        for (final CatalogueRemoteSource source in _remotes)
          if (source.handles(query) &&
              !(localExact && _yieldsTo(source, query)) &&
              (cursorToken == null || resumeSource == source.id) &&
              (only == null || only.any(_memberIdsOf(source).contains)))
            _askRemote(source, query, cancel ?? CatalogueCancelToken(), cursorToken)
                .then((CatalogueSearchSourceResult r) {
              if (!live()) return;
              answers[source.id] = settle(source.id, r);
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
        answers[_digitSuggestions] = CatalogueSearchSourceResult(
          sourceId: _digitSuggestions,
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

  static const String _digitSuggestions = 'digit_suggestions';

  /// Asks one remote source under the repository's own limit.
  ///
  /// The call gets its own child [CatalogueCancelToken] that follows [cancel]: a
  /// superseded or cleared search still cancels every call, but one source's
  /// timeout never cancels its siblings. When the limit ends the wait, or the
  /// source throws, the child is cancelled, so the exchange the source started
  /// is given up like a superseded one: a request still queued in the gate is
  /// removed and never sent, and one on the wire is aborted. A source the
  /// repository gave up on is never dispatched, counted against a cadence or stop
  /// record, or answered into the void later; Retry asks afresh.
  Future<CatalogueSearchSourceResult> _askRemote(
    CatalogueRemoteSource source,
    CatalogueSearchQuery query,
    CatalogueCancelToken cancel,
    String? cursorToken,
  ) async {
    final CatalogueCancelToken own = CatalogueCancelToken();
    cancel.onCancel(own.cancel);
    try {
      return await source.search(query, cancel: own, cursorToken: cursorToken).timeout(
        _remoteTimeout,
        onTimeout: () {
          own.cancel();
          return catalogueSourceStatus(source.id, query, CatalogueSourceState.timeout, reason: FailureReason.timeout);
        },
      );
    } on Object {
      // A source that throws gave a malformed answer; it is never a miss.
      own.cancel();
      return catalogueSourceStatus(source.id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    }
  }

  /// Whether a local source already found the exact identity of the search.
  bool _localExact(Iterable<CatalogueSearchSourceResult> results) {
    final Set<String> localIds = <String>{for (final CatalogueLocalSource s in _locals) s.id};
    return results.any((CatalogueSearchSourceResult r) =>
        localIds.contains(r.sourceId) && r.candidates.any((CatalogueSearchCandidate c) => c.kind == CatalogueMatchKind.exact));
  }

  /// Whether every member of [group] belongs to an adapter that yields to a
  /// local exact answer, so the group is not needed once one exists.
  bool _groupYields(Set<String> group, CatalogueSearchQuery query) => group.every((String member) =>
      _remotes.any((CatalogueRemoteSource s) => _memberIdsOf(s).contains(member) && _yieldsTo(s, query)));

  /// A declared remote source with no answer yet: `pending` while a request may
  /// still come, `unsupported` when no adapter is registered for it. An adapter
  /// that already answered (under any of its ids, [answeredKeys] being the
  /// adapters' own ids) leaves no placeholder for the id that did not answer.
  List<CatalogueSearchSourceResult> _placeholders(
    CatalogueSearchQuery query,
    List<CatalogueSearchSourceResult> answered, {
    required bool pending,
    Iterable<String> answeredKeys = const <String>[],
  }) {
    final Set<String> have = <String>{
      for (final CatalogueSearchSourceResult r in answered) r.sourceId,
      for (final CatalogueRemoteSource s in _remotes)
        if (answeredKeys.contains(s.id)) ..._memberIdsOf(s),
    };
    final Set<String> registered = <String>{for (final CatalogueRemoteSource s in _remotes) s.id};
    final bool localExact = _localExact(answered);
    final List<CatalogueSearchSourceResult> out = <CatalogueSearchSourceResult>[];
    for (final Set<String> group in _remoteGroups(query)) {
      if (localExact && _groupYields(group, query)) continue;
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
    // A local source that stands in for another's exact answer joins that source's group.
    for (final CatalogueLocalSource s in _locals) {
      final String? peer = s.exactAlternativeTo(query);
      if (peer == null) continue;
      final int at = exactGroups.indexWhere((Set<String> g) => g.contains(peer));
      if (at >= 0) exactGroups[at] = <String>{...exactGroups[at], s.id};
    }
    final bool localExact = _localExact(results);
    for (final Set<String> group in _remoteGroups(query)) {
      exactGroups.add(group);
      if (localExact && _groupYields(group, query)) continue;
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
