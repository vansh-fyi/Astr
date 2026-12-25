import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../data/artifacts/catalogue_manifest.dart' show normaliseAliasKey;
import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/legacy/legacy_id_table.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../data/repositories/catalog_repository_impl.dart'
    show exactIssMatch, kIssName, kIssNoradNumber, kIssObject, kIssObjectId;
import '../../data/repositories/catalogue_search_repository.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import 'catalog_lookup_provider.dart';
import 'catalogue_artifacts_provider.dart';
import 'catalogue_recents_provider.dart';

/// The most rows one group of results holds (the 50-result budget of the
/// Objects search; a labelled proposal, docs/catalogue-spec.md section 10).
const int kCatalogueSearchGroupCap = 50;

/// How well a query matched one object. The lower the better.
enum CatalogueMatchRank {
  /// The whole name, or the whole of a catalogue designation, as typed.
  exact,

  /// The start of the name, or of a catalogue designation.
  prefix,

  /// The start of one word inside the name.
  word,
}

/// One object the Objects search can show: what a row needs and nothing else.
///
/// A hit never carries a visit. Opening it is the screen's explicit action, and
/// the detail route's own entry records the visit.
final class CatalogueSearchHit {
  const CatalogueSearchHit({
    required this.routeKey,
    required this.name,
    required this.family,
    required this.kind,
    this.iconPath,
    this.magnitude,
    this.designation,
    this.matchedAlias,
    this.rank = CatalogueMatchRank.exact,
  });

  /// The route parameter that opens the object: its canonical Astr ID, or the
  /// bundled seed key when the ledger binds none.
  final String routeKey;

  final String name;
  final ObjectFamily family;

  /// What the object is in a word: Galaxy, Star, Satellite.
  final String kind;

  /// The bundled family image, or null for an object that has none.
  final String? iconPath;

  /// The visual magnitude when the source states one.
  final double? magnitude;

  /// The first catalogue designation of the object, such as `M31`.
  final String? designation;

  /// The designation the typed text matched, such as `NGC 224`, when the text
  /// matched a designation and not the name.
  final String? matchedAlias;

  final CatalogueMatchRank rank;

  /// The row's second line: the designation that matched (or the first one),
  /// then the kind.
  String get subtitle {
    final String? lead = matchedAlias ?? designation;
    return lead == null ? kind : '$lead · $kind';
  }

  /// What a screen reader says for the row.
  String get spoken {
    final String? lead = matchedAlias ?? designation;
    final String mag = magnitude == null ? '' : ', magnitude ${magnitude!.toStringAsFixed(1)}';
    return '$name, $kind${lead == null ? '' : ', $lead'}$mag';
  }
}

/// The results of one family, in the order the screen draws them.
final class CatalogueSearchGroup {
  const CatalogueSearchGroup({required this.family, required this.hits});

  final ObjectFamily family;
  final List<CatalogueSearchHit> hits;

  /// The group heading.
  String get label => catalogueFamilyLabel(family);
}

/// The plural heading of a family (UI-SPEC section 4: Stars, Deep sky, Solar
/// system, Small bodies, Satellites; Constellations follows them).
String catalogueFamilyLabel(ObjectFamily family) => switch (family) {
      ObjectFamily.star => 'Stars',
      ObjectFamily.deepSky => 'Deep sky',
      ObjectFamily.solarSystem => 'Solar system',
      ObjectFamily.smallBody => 'Small bodies',
      ObjectFamily.artificialSatellite => 'Satellites',
      ObjectFamily.constellation => 'Constellations',
    };

String _familyKind(ObjectFamily family) => switch (family) {
      ObjectFamily.star => 'Star',
      ObjectFamily.deepSky => 'Deep sky',
      ObjectFamily.solarSystem => 'Solar system',
      ObjectFamily.smallBody => 'Small body',
      ObjectFamily.artificialSatellite => 'Satellite',
      ObjectFamily.constellation => 'Constellation',
    };

/// A designation as people write it: `NGC224` is shown `NGC 224`.
String catalogueAliasDisplay(AliasNamespace namespace, String key) => switch (namespace) {
      AliasNamespace.messier => key,
      AliasNamespace.ngc => _spaced('NGC', key),
      AliasNamespace.ic => _spaced('IC', key),
      AliasNamespace.pgc => _spaced('PGC', key),
      AliasNamespace.hip => 'HIP $key',
      AliasNamespace.norad => 'NORAD $key',
      AliasNamespace.satcat => 'SATCAT $key',
      AliasNamespace.gaiaDr3 => 'Gaia DR3 $key',
      _ => key,
    };

String _spaced(String prefix, String key) =>
    key.startsWith(prefix) ? '$prefix ${key.substring(prefix.length)}' : key;

final class _Alias {
  const _Alias(this.namespace, this.key, this.display);

  final AliasNamespace namespace;

  /// The key as [normaliseAliasKey] writes it, for comparing.
  final String key;
  final String display;
}

final class _Entry {
  _Entry(this.hit, this.nameKey, this.aliases, this.order) : words = _wordsOf(nameKey);

  final CatalogueSearchHit hit;
  final String nameKey;
  final List<String> words;
  final List<_Alias> aliases;

  /// The place in the bundled list, which breaks ties between equal ranks.
  final int order;

  static List<String> _wordsOf(String key) => <String>[
        for (final String word in key.split(' '))
          if (word.replaceAll(RegExp(r'^[(\[]+'), '').isNotEmpty) word.replaceAll(RegExp(r'^[(\[]+'), ''),
      ];
}

/// The Objects screen's search over what is on the device: the bundled Popular
/// metadata, the International Space Station by its exact names, and the
/// Recents ledger. Every call is synchronous and reads no network, so a result
/// can follow each keystroke.
///
/// Scope today, exactly: Popular objects by name (exact, prefix, word prefix)
/// and by the Messier, NGC, IC and PGC designations the owner-approved ID
/// ledger binds to them; the station by `ISS`, `International Space Station`
/// and `NORAD 25544` only. Nothing is fuzzy, nothing is routed to a provider,
/// and no installed index is read yet.
final class CatalogueSearch {
  CatalogueSearch._({
    required this.state,
    required List<_Entry> entries,
    required this.recents,
    this.error,
  }) : _entries = entries;

  /// Nothing loaded yet.
  factory CatalogueSearch.loading() => CatalogueSearch._(
      state: CataloguePopularState.loading, entries: const <_Entry>[], recents: const <CatalogueSearchHit>[]);

  /// The Popular read failed. A failure is never an empty Popular list.
  factory CatalogueSearch.failed(String message) => CatalogueSearch._(
      state: CataloguePopularState.failed,
      entries: const <_Entry>[],
      recents: const <CatalogueSearchHit>[],
      error: message);

  /// Builds the index over [popular] and resolves [recentIds] (newest first).
  ///
  /// A recent is named from the index, then the ledger, then the identity note
  /// kept with it; an ID none of them names has no row, because a row needs a
  /// name.
  factory CatalogueSearch.ready({
    required List<CelestialObject> popular,
    List<ObjectId> recentIds = const <ObjectId>[],
    CatalogueIdentityNotes? notes,
    LegacyIdTable? table,
  }) {
    final LegacyIdTable ledger = table ?? LegacyIdTable.genesis;
    final List<_Entry> entries = <_Entry>[
      for (int i = 0; i < popular.length; i++) _entryFor(popular[i], ledger, i),
      _issEntry(popular.length),
    ];
    final Map<String, CatalogueSearchHit> byRoute = <String, CatalogueSearchHit>{
      for (final _Entry entry in entries) entry.hit.routeKey: entry.hit,
    };
    final List<CatalogueSearchHit> recents = <CatalogueSearchHit>[];
    for (final ObjectId id in recentIds) {
      final CatalogueSearchHit? hit = byRoute[id.value] ?? _recentHit(id, ledger, notes);
      if (hit != null) recents.add(hit);
    }
    return CatalogueSearch._(state: CataloguePopularState.ready, entries: entries, recents: recents);
  }

  /// Whether the Popular metadata the search reads has loaded.
  final CataloguePopularState state;

  /// The Popular read's message when [state] is failed.
  final String? error;

  final List<_Entry> _entries;

  /// The Recents ledger, newest first, up to the ledger's own 40.
  final List<CatalogueSearchHit> recents;

  /// The Popular objects in their families, in the fixed group order.
  List<CatalogueSearchGroup> get popular => _group(<CatalogueSearchHit>[
        for (final _Entry entry in _entries)
          if (entry.hit.routeKey != kIssObjectId) entry.hit
      ]);

  /// The matches for [query], best first inside each family. An empty or blank
  /// query matches nothing: the empty state is [recents] then [popular].
  List<CatalogueSearchGroup> search(String query) {
    final String typed = normaliseAliasKey('name', query);
    if (typed.isEmpty) return const <CatalogueSearchGroup>[];
    final List<({_Entry entry, CatalogueMatchRank rank, String? alias})> found =
        <({_Entry entry, CatalogueMatchRank rank, String? alias})>[];
    for (final _Entry entry in _entries) {
      if (entry.hit.routeKey == kIssObjectId) {
        if (exactIssMatch(query) != null) found.add((entry: entry, rank: CatalogueMatchRank.exact, alias: null));
        continue;
      }
      final ({CatalogueMatchRank rank, String? alias})? match = _match(entry, typed, query);
      if (match != null) found.add((entry: entry, rank: match.rank, alias: match.alias));
    }
    found.sort((({_Entry entry, CatalogueMatchRank rank, String? alias}) a, ({_Entry entry, CatalogueMatchRank rank, String? alias}) b) {
      final int byRank = a.rank.index.compareTo(b.rank.index);
      return byRank != 0 ? byRank : a.entry.order.compareTo(b.entry.order);
    });
    return _group(<CatalogueSearchHit>[
      for (final ({_Entry entry, CatalogueMatchRank rank, String? alias}) match in found)
        CatalogueSearchHit(
          routeKey: match.entry.hit.routeKey,
          name: match.entry.hit.name,
          family: match.entry.hit.family,
          kind: match.entry.hit.kind,
          iconPath: match.entry.hit.iconPath,
          magnitude: match.entry.hit.magnitude,
          designation: match.entry.hit.designation,
          matchedAlias: match.alias,
          rank: match.rank,
        ),
    ]);
  }

  static ({CatalogueMatchRank rank, String? alias})? _match(_Entry entry, String typed, String raw) {
    if (entry.nameKey == typed) return (rank: CatalogueMatchRank.exact, alias: null);
    // A designation matches only text that starts with its letters (M31, NGC 224):
    // a bare number never names an object here.
    final bool letterLed = RegExp('^[A-Za-z]').hasMatch(raw.trim());
    _Alias? prefixed;
    if (letterLed) {
      for (final _Alias alias in entry.aliases) {
        final String key = normaliseAliasKey(alias.namespace.wire, raw);
        if (key == alias.key) return (rank: CatalogueMatchRank.exact, alias: alias.display);
        if (alias.key.startsWith(key)) prefixed ??= alias;
      }
    }
    if (entry.nameKey.startsWith(typed)) return (rank: CatalogueMatchRank.prefix, alias: null);
    if (prefixed != null) return (rank: CatalogueMatchRank.prefix, alias: prefixed.display);
    for (final String word in entry.words) {
      if (word.startsWith(typed)) return (rank: CatalogueMatchRank.word, alias: null);
    }
    return null;
  }

  static List<CatalogueSearchGroup> _group(List<CatalogueSearchHit> all) {
    final List<CatalogueSearchGroup> groups = <CatalogueSearchGroup>[];
    for (final ObjectFamily family in _groupOrder) {
      final List<CatalogueSearchHit> hits = <CatalogueSearchHit>[
        for (final CatalogueSearchHit hit in all)
          if (hit.family == family) hit
      ];
      if (hits.isEmpty) continue;
      groups.add(CatalogueSearchGroup(
          family: family,
          hits: hits.length > kCatalogueSearchGroupCap ? hits.sublist(0, kCatalogueSearchGroupCap) : hits));
    }
    return groups;
  }

  /// The fixed order of the groups. It is not by relevance, so groups do not jump.
  static const List<ObjectFamily> _groupOrder = <ObjectFamily>[
    ObjectFamily.star,
    ObjectFamily.deepSky,
    ObjectFamily.solarSystem,
    ObjectFamily.smallBody,
    ObjectFamily.artificialSatellite,
    ObjectFamily.constellation,
  ];

  static _Entry _entryFor(CelestialObject object, LegacyIdTable ledger, int order) {
    final ObjectId? canonical = ledger.canonicalFor(AliasNamespace.legacySeed, object.id);
    final LegacyIdEntry? ledgerEntry = canonical == null ? null : ledger.entryFor(canonical);
    final List<_Alias> aliases = <_Alias>[
      for (final LegacyKey key in ledgerEntry?.keys ?? const <LegacyKey>[])
        if (!key.namespace.wire.startsWith('legacy_') && key.namespace != AliasNamespace.unknown)
          _Alias(key.namespace, normaliseAliasKey(key.namespace.wire, key.key),
              catalogueAliasDisplay(key.namespace, key.key)),
    ];
    final ObjectFamily family = ledgerEntry?.family ?? _familyOfType(object);
    return _Entry(
        CatalogueSearchHit(
          routeKey: canonical?.value ?? object.id,
          name: object.name,
          family: family,
          kind: _kindOf(object, family),
          iconPath: object.iconPath.isEmpty ? null : object.iconPath,
          magnitude: object.magnitude,
          designation: aliases.isEmpty ? null : aliases.first.display,
        ),
        normaliseAliasKey('name', object.name),
        aliases,
        order);
  }

  static _Entry _issEntry(int order) => _Entry(
      CatalogueSearchHit(
        routeKey: kIssObjectId,
        name: kIssName,
        family: ObjectFamily.artificialSatellite,
        kind: 'Satellite',
        iconPath: kIssObject.iconPath,
        designation: 'NORAD $kIssNoradNumber',
      ),
      normaliseAliasKey('name', kIssName),
      const <_Alias>[],
      order);

  static ObjectFamily _familyOfType(CelestialObject object) => object.ephemerisId != null
      ? ObjectFamily.solarSystem
      : switch (object.type) {
          CelestialType.planet => ObjectFamily.solarSystem,
          CelestialType.star => ObjectFamily.star,
          CelestialType.galaxy || CelestialType.nebula || CelestialType.cluster => ObjectFamily.deepSky,
          CelestialType.satellite => ObjectFamily.artificialSatellite,
          CelestialType.constellation => ObjectFamily.constellation,
        };

  /// The kind word: a galaxy is a Galaxy, the Sun and Moon are in the solar system.
  static String _kindOf(CelestialObject object, ObjectFamily family) =>
      family == ObjectFamily.solarSystem && object.type != CelestialType.planet
          ? _familyKind(family)
          : object.type.singularName;

  static CatalogueSearchHit? _recentHit(ObjectId id, LegacyIdTable ledger, CatalogueIdentityNotes? notes) {
    final LegacyIdEntry? entry = ledger.entryFor(id);
    final IdentityRecord? note = notes?.read(id);
    final String? name = entry?.displayName ?? note?.name;
    final ObjectFamily? family = entry?.family ?? note?.family;
    if (name == null || family == null) return null;
    return CatalogueSearchHit(routeKey: id.value, name: name, family: family, kind: _familyKind(family));
  }
}

/// Whether the Popular metadata the search reads is ready.
enum CataloguePopularState { loading, ready, failed }

/// The Objects search, rebuilt when Popular loads or the Recents ledger changes.
///
/// It owns no query: the field's text lives in the screen, which asks
/// [CatalogueSearch.search] for each edit and so gets its answer in the same
/// frame. It records nothing; a visit is written by the detail route that is
/// entered, never by typing, clearing or ranking.
final Provider<CatalogueSearch> catalogueSearchProvider = Provider<CatalogueSearch>((Ref ref) {
  final AsyncValue<List<CelestialObject>> popular = ref.watch(cataloguePopularProvider);
  final List<ObjectId> recentIds = ref.watch(catalogueRecentIdsProvider).valueOrNull ?? const <ObjectId>[];
  final CatalogueIdentityNotes? notes = ref.watch(catalogueIdentityNotesProvider);
  return popular.when(
    data: (List<CelestialObject> objects) =>
        CatalogueSearch.ready(popular: objects, recentIds: recentIds, notes: notes),
    loading: CatalogueSearch.loading,
    error: (Object error, StackTrace _) => CatalogueSearch.failed(error.toString()),
  );
});


/// The bundled Popular metadata, through the Objects search that already ranks
/// it. Synchronous, so it answers on every keystroke. Its scope is a subset of
/// the catalogue, so it is never complete and its silence is never absence.
final class PopularLocalSource extends CatalogueLocalSource {
  PopularLocalSource(this._search, {LegacyIdTable? table}) : _table = table ?? LegacyIdTable.genesis {
    int i = 0;
    for (final CatalogueSearchGroup group in _search.popular) {
      for (final CatalogueSearchHit hit in group.hits) {
        _order.putIfAbsent(hit.routeKey, () => i++);
        _names.add((hit: hit, key: normaliseAliasKey('name', hit.name)));
      }
    }
  }

  static const String sourceId = 'popular';
  static const String release = 'bundled-popular';

  final CatalogueSearch _search;
  final LegacyIdTable _table;
  final Map<String, int> _order = <String, int>{};
  final List<({CatalogueSearchHit hit, String key})> _names = <({CatalogueSearchHit hit, String key})>[];

  @override
  String get id => sourceId;

  @override
  bool requiredFor(CatalogueSearchQuery query) => false;

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) {
    switch (_search.state) {
      case CataloguePopularState.loading:
        return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
      case CataloguePopularState.failed:
        return catalogueSourceStatus(id, query, CatalogueSourceState.unavailable, reason: FailureReason.persistenceFailure);
      case CataloguePopularState.ready:
        break;
    }
    final List<CatalogueSearchCandidate> found = _candidates(query);
    final bool anyMatch = found.any((CatalogueSearchCandidate c) => c.kind != CatalogueMatchKind.typo);
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: anyMatch ? CatalogueSourceState.match : CatalogueSourceState.noMatch,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: release,
      candidates: found,
    );
  }

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) async =>
      project(query);

  CatalogueSearchCandidate _candidate(CatalogueSearchHit hit, CatalogueMatchKind kind, CatalogueSearchQuery query,
          {bool digit = false, String? matched}) =>
      CatalogueSearchCandidate(
        identityKey: hit.routeKey,
        id: ObjectId.tryParse(hit.routeKey),
        displayName: hit.name,
        family: hit.family,
        kind: kind,
        sourceId: id,
        matchedText: matched ?? hit.matchedAlias,
        namespace: query.namespace,
        popularity: _order[hit.routeKey],
        digitChange: digit,
      );

  List<CatalogueSearchHit> _hitsFor(String text) => <CatalogueSearchHit>[
        for (final CatalogueSearchGroup group in _search.search(text)) ...group.hits,
      ];

  List<CatalogueSearchCandidate> _candidates(CatalogueSearchQuery query) {
    switch (query.route) {
      case CatalogueSearchRoute.empty:
      case CatalogueSearchRoute.chooseNamespace:
        return const <CatalogueSearchCandidate>[];
      case CatalogueSearchRoute.canonicalId:
        return <CatalogueSearchCandidate>[
          for (final ({CatalogueSearchHit hit, String key}) entry in _names)
            if (entry.hit.routeKey == query.key) _candidate(entry.hit, CatalogueMatchKind.exact, query),
        ];
      case CatalogueSearchRoute.legacyRoute:
        final String? canonical = _table.canonicalFor(AliasNamespace.legacySeed, query.key)?.value;
        return <CatalogueSearchCandidate>[
          for (final ({CatalogueSearchHit hit, String key}) entry in _names)
            if (entry.hit.routeKey == canonical || entry.hit.routeKey == query.key)
              _candidate(entry.hit, CatalogueMatchKind.exact, query),
        ];
      case CatalogueSearchRoute.gaiaDr3:
      case CatalogueSearchRoute.satcat:
      case CatalogueSearchRoute.smallBody:
      case CatalogueSearchRoute.fixedCatalogue:
      case CatalogueSearchRoute.nameCandidates:
        final List<CatalogueSearchCandidate> hits = <CatalogueSearchCandidate>[
          for (final CatalogueSearchHit hit in _hitsFor(query.input))
            _candidate(hit, hit.rank == CatalogueMatchRank.exact ? CatalogueMatchKind.exact : CatalogueMatchKind.prefix, query),
        ];
        if (hits.any((CatalogueSearchCandidate c) => c.kind == CatalogueMatchKind.exact)) return hits;
        return <CatalogueSearchCandidate>[...hits, if (query.route == CatalogueSearchRoute.nameCandidates) ..._spelling(query, hits)];
    }
  }

  /// Possible spellings of a name: close to a whole name or one of its words.
  /// A proposal: four letters or more, one change, or two from eight letters.
  List<CatalogueSearchCandidate> _spelling(CatalogueSearchQuery query, List<CatalogueSearchCandidate> already) {
    final String typed = query.aliasKey;
    if (typed.length < 4) return const <CatalogueSearchCandidate>[];
    final int allowed = typed.length >= 8 ? 2 : 1;
    final Set<String> seen = <String>{for (final CatalogueSearchCandidate c in already) c.identityKey};
    final List<CatalogueSearchCandidate> out = <CatalogueSearchCandidate>[];
    for (final ({CatalogueSearchHit hit, String key}) entry in _names) {
      if (seen.contains(entry.hit.routeKey)) continue;
      final List<String> pieces = <String>[
        entry.key,
        ...entry.key.split(' '),
        if (entry.key.length > typed.length) entry.key.substring(0, typed.length),
      ];
      int best = allowed + 1;
      for (final String piece in pieces) {
        final int d = catalogueEditDistance(typed, piece, max: allowed);
        if (d < best) best = d;
      }
      if (best >= 1 && best <= allowed) {
        seen.add(entry.hit.routeKey);
        out.add(_candidate(entry.hit, CatalogueMatchKind.typo, query));
      }
    }
    return out;
  }

  @override
  Future<List<CatalogueSearchCandidate>> digitSuggestions(
    CatalogueSearchQuery query, {
    required bool Function() isCurrent,
  }) async {
    final AliasNamespace? ns = query.namespace;
    if (!query.isExplicitDesignation || ns == null || ns == AliasNamespace.sbdb || ns == AliasNamespace.gaiaDr3) {
      return const <CatalogueSearchCandidate>[];
    }
    final String prefix = switch (ns) {
      AliasNamespace.hip => 'HIP ',
      AliasNamespace.norad => 'NORAD ',
      AliasNamespace.satcat => 'SATCAT ',
      _ => '',
    };
    final List<CatalogueSearchCandidate> out = <CatalogueSearchCandidate>[];
    for (final String variant in catalogueDigitVariants(query.aliasKey)) {
      if (!isCurrent()) break;
      final String text = '$prefix$variant';
      final bool station = (ns == AliasNamespace.norad || ns == AliasNamespace.satcat) && exactIssMatch(text) != null;
      for (final CatalogueSearchHit hit in _hitsFor(text)) {
        if (hit.rank != CatalogueMatchRank.exact && !station) continue;
        out.add(_candidate(hit, CatalogueMatchKind.typo, query, digit: true, matched: text));
      }
    }
    return out;
  }
}

/// The installed catalogue release, read through bounded indexed ranges. It is
/// its own provider so its cached ranges outlive a rebuild of the Popular search.
final Provider<InstalledLocalSource> catalogueInstalledSourceProvider = Provider<InstalledLocalSource>((Ref ref) {
  final InstalledCatalogue installed = ref.watch(installedCatalogueProvider);
  return InstalledLocalSource(
    access: <T>(Future<T?> Function(CatalogueAliasIndex index) body) => installed.withReader<T>(body),
  );
});

/// The Objects search repository: Popular, the exact lookup (installed first,
/// legacy fallback) and the installed index, merged by stable identity.
///
/// No live provider is registered here, so a route that needs one reports it
/// unsupported and its exact identity stays unresolved; nothing is a miss.
final Provider<CatalogueSearchRepository> catalogueSearchRepositoryProvider = Provider<CatalogueSearchRepository>((Ref ref) {
  final LegacyIdTable table = LegacyIdTable.genesis;
  return CatalogueSearchRepository(
    locals: <CatalogueLocalSource>[
      PopularLocalSource(ref.watch(catalogueSearchProvider), table: table),
      ExactLookupSource(ref.watch(catalogLookupProvider), table: table),
      ref.watch(catalogueInstalledSourceProvider),
    ],
    legacySlugs: <String>{
      for (final LegacyIdEntry entry in table.entries)
        for (final LegacyKey key in entry.keys)
          if (key.namespace == AliasNamespace.legacySeed) key.key,
    },
    canonicalise: catalogueCanonicaliser(table: table),
  );
});

/// The full answer for the text in the field, classified once: the typed
/// repository state. A newer text disposes this one, so its late answer is
/// dropped, and a bare number or a name reaches no provider.
final AutoDisposeFutureProviderFamily<CatalogueSearchSnapshot?, String> catalogueSearchSnapshotProvider =
    FutureProvider.autoDispose.family<CatalogueSearchSnapshot?, String>((Ref ref, String text) async {
  bool current = true;
  ref.onDispose(() => current = false);
  final CatalogueSearchRepository repository = ref.watch(catalogueSearchRepositoryProvider);
  return repository.search(repository.parse(text), isCurrent: () => current);
});
