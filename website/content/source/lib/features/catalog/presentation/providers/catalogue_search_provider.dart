import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../../../core/design/astr_search.dart' show AstrSearchGroupStatus;
import '../../data/artifacts/catalogue_manifest.dart' show normaliseAliasKey;
import '../../data/artifacts/catalogue_prefix_store.dart';
import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/legacy/legacy_id_table.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../data/repositories/catalog_repository_impl.dart'
    show exactIssMatch, kIssName, kIssNoradNumber, kIssObject, kIssObjectId;
import '../../data/repositories/catalogue_active_satellites.dart';
import '../../data/repositories/catalogue_search_provider_registry.dart';
import '../../data/repositories/catalogue_search_repository.dart';
import '../../data/repositories/fixed_sky_discovery.dart';
import '../../data/repositories/orbit_provider_transport.dart' show OrbitProviderAccess, createDiscoveryProviderTransport;
import '../../data/repositories/satcat_discovery.dart';
import '../../data/repositories/sbdb_discovery.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/identity/small_body_kind.dart';
import 'catalog_lookup_provider.dart';
import 'catalogue_artifacts_provider.dart';
import 'catalogue_observing_provider.dart' show orbitAppVersionProvider, orbitClockProvider, orbitProviderClientsProvider;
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
    this.suggestion = false,
    this.digitChange = false,
    this.sourceIds = const <String>[],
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

  /// A possible match shown under "Did you mean": picked by the person, never
  /// opened by itself.
  final bool suggestion;

  /// A suggestion that changes the number the person typed.
  final bool digitChange;

  /// The search services that named this row, such as `jpl_sbdb`. A row from a
  /// service has one; a bundled row has none.
  final List<String> sourceIds;

  /// What the detail route is given when this row is opened: a candidate to
  /// validate and bind, never an identity (`CatalogueCandidateSnapshot`).
  CatalogueCandidateSnapshot get snapshot => CatalogueCandidateSnapshot(
        routeKey: routeKey,
        name: name,
        family: family,
        matchedAlias: matchedAlias,
        sourceIds: sourceIds,
      );

  /// The row's second line: the designation that matched (or the first one),
  /// then the kind. A suggestion starts `Suggestion` and, when it changes the
  /// typed number, says so (UI-SPEC section 9).
  String get subtitle {
    final String? lead = matchedAlias ?? designation;
    if (suggestion) return 'Suggestion · ${lead ?? kind}${digitChange ? ' · Changes the number you typed' : ''}';
    return lead == null ? kind : '$lead · $kind';
  }

  /// What a screen reader says for the row.
  String get spoken {
    final String? lead = matchedAlias ?? designation;
    final String mag = magnitude == null ? '' : ', magnitude ${magnitude!.toStringAsFixed(1)}';
    final String note = !suggestion ? '' : digitChange ? ', suggestion, changes the number you typed' : ', suggestion';
    return '$name, $kind${lead == null ? '' : ', $lead'}$mag$note';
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

String _familyKind(ObjectFamily family, {String? name}) => switch (family) {
      ObjectFamily.star => 'Star',
      ObjectFamily.deepSky => 'Deep sky',
      ObjectFamily.solarSystem => 'Solar system',
      ObjectFamily.smallBody => name == null ? 'Small body' : smallBodyKindLabel(name),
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

  /// The Popular object (or the station) a route key names, or null.
  CatalogueSearchHit? hitFor(String routeKey) {
    for (final _Entry entry in _entries) {
      if (entry.hit.routeKey == routeKey) return entry.hit;
    }
    return null;
  }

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
    return CatalogueSearchHit(routeKey: id.value, name: name, family: family, kind: _familyKind(family, name: name));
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

/// The same Popular index with no Recents, for the search repository. A visit
/// writes the Recents ledger, and the repository (and with it the running
/// search) must not be rebuilt by that write, or opening an object would wipe
/// the results the person comes back to.
final Provider<CatalogueSearch> cataloguePopularIndexProvider = Provider<CatalogueSearch>((Ref ref) {
  final AsyncValue<List<CelestialObject>> popular = ref.watch(cataloguePopularProvider);
  return popular.when(
    data: (List<CelestialObject> objects) => CatalogueSearch.ready(popular: objects),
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

/// The active satellites the Sky Map has already saved, searched in place (D-08).
/// It reads the saved copy through the orbit client's read-only accessor, so it
/// never starts a download and leaves the map's cadence and history alone; with no
/// eligible copy it says `unsupported` and only the explicit SATCAT search remains.
final Provider<ActiveSatellitesLocalSource> catalogueActiveSatellitesSourceProvider = Provider<ActiveSatellitesLocalSource>(
    (Ref ref) => ActiveSatellitesLocalSource(
          saved: DeferredSavedActiveGroup(() async => (await ref.read(orbitProviderClientsProvider.future)).celestrak),
          now: ref.watch(orbitClockProvider),
        ));

/// The name portions and the exact identifier route of a published prefix release (plan 18-08, D-11). The store
/// owns a folder of its own and a separate storage ceiling, and no origin is enrolled: it reads only what is already
/// on the device, so with no release there it sends nothing and claims nothing. Enrolling a production origin
/// follows the cost and rights gates (docs/catalogue-search-feasibility.md), never this provider.
final Provider<CataloguePrefixStore> cataloguePrefixStoreProvider = Provider<CataloguePrefixStore>(
  (Ref ref) => CataloguePrefixStore(
    rootResolver: ref.watch(catalogueRootResolverProvider),
    diskSpace: ref.watch(catalogueDiskSpaceProvider),
  ),
);

/// The portions as a search source, its own provider so the answers it remembers outlive a rebuild of Popular.
final Provider<CataloguePrefixLocalSource> cataloguePortionsSourceProvider =
    Provider<CataloguePrefixLocalSource>((Ref ref) => CataloguePrefixLocalSource(store: ref.watch(cataloguePrefixStoreProvider)));

/// The Objects search repository: Popular, the exact lookup (installed first,
/// legacy fallback) and the installed index, merged by stable identity.
///
/// The fixed-sky adapters (Sesame, VizieR and the ESA backup) and the JPL
/// small-body adapter are registered behind the one provider gate, which clears
/// nothing: a route that needs one reads as visibly unavailable (reason denied),
/// opens no connection and leaves its exact identity unresolved; nothing is a
/// miss. The SATCAT adapter is registered the same way: Satellites read as not
/// available until the owner clears `celestrak_satcat_exact` and
/// `celestrak_satcat_name`.
final Provider<CatalogueSearchRepository> catalogueSearchRepositoryProvider = Provider<CatalogueSearchRepository>((Ref ref) {
  final LegacyIdTable table = LegacyIdTable.genesis;
  return CatalogueSearchRepository(
    remotes: <CatalogueRemoteSource>[
      ...fixedSkyDiscoverySources(ref.watch(catalogueSearchProviderRegistryProvider)),
      ...smallBodyDiscoverySources(ref.watch(catalogueSearchProviderRegistryProvider)),
      ...satelliteDiscoverySources(ref.watch(catalogueSearchProviderRegistryProvider)),
    ],
    remoteTimeout: kFixedSkyRemoteTimeout,
    locals: <CatalogueLocalSource>[
      PopularLocalSource(ref.watch(cataloguePopularIndexProvider), table: table),
      ExactLookupSource(ref.watch(catalogLookupProvider), table: table),
      ref.watch(catalogueInstalledSourceProvider),
      ref.watch(cataloguePortionsSourceProvider),
      ref.watch(catalogueActiveSatellitesSourceProvider),
    ],
    legacySlugs: <String>{
      for (final LegacyIdEntry entry in table.entries)
        for (final LegacyKey key in entry.keys)
          if (key.namespace == AliasNamespace.legacySeed) key.key,
    },
    canonicalise: catalogueCanonicaliser(table: table),
  );
});

// ---------------------------------------------------------------------------
// The search controller: what runs when the text changes
// ---------------------------------------------------------------------------

/// How long the text must rest before the services are asked (docs/catalogue-spec.md
/// section 5, owner decision D-04; a proposal, about 600 ms). Local results do
/// not wait for it.
const Duration kCatalogueSearchDebounce = Duration(milliseconds: 600);

/// A timer the controller can cancel. A test supplies a clock it advances by hand.
final class CatalogueSearchTimer {
  const CatalogueSearchTimer(this.cancel);

  /// Stops the timer. Cancelling a timer that has run or was cancelled does nothing.
  final void Function() cancel;
}

/// The controller's only source of time, so debounce, coalescing and the
/// absence cache can be proved with a fake clock.
abstract interface class CatalogueSearchClock {
  DateTime now();

  CatalogueSearchTimer schedule(Duration after, void Function() run);
}

/// The device clock.
final class SystemCatalogueSearchClock implements CatalogueSearchClock {
  const SystemCatalogueSearchClock();

  @override
  DateTime now() => DateTime.now();

  @override
  CatalogueSearchTimer schedule(Duration after, void Function() run) => CatalogueSearchTimer(Timer(after, run).cancel);
}

/// Where the work for the current text stands.
enum CatalogueSearchPhase {
  /// No text.
  idle,

  /// The local answer is shown and only the pause before the services are
  /// asked remains. A submit skips it.
  waiting,

  /// Something is still being read or asked.
  searching,

  /// Every source of this search has answered or failed.
  settled,
}

/// What the Objects search shows for the text in the field.
final class CatalogueSearchState extends Equatable {
  const CatalogueSearchState({
    this.text = '',
    this.query,
    this.snapshot,
    this.phase = CatalogueSearchPhase.idle,
    this.fromAbsenceCache = false,
    this.retryable = const <String>{},
    this.canLoadMore = false,
  });

  /// The text as typed. It is never rewritten.
  final String text;
  final CatalogueSearchQuery? query;

  /// The merged answer so far, or null while there is no text.
  final CatalogueSearchSnapshot? snapshot;
  final CatalogueSearchPhase phase;

  /// The answer is a validated complete miss remembered from an earlier search
  /// of the same scope, and no source was asked.
  final bool fromAbsenceCache;

  /// The sources whose failure the person may ask again: a timeout or an outage,
  /// never a rate limit, a pause, a source that is not cleared or an unsupported search.
  final Set<String> retryable;

  /// Another page exists and the search is inside its 50 rows and 100 KB.
  final bool canLoadMore;

  @override
  List<Object?> get props => <Object?>[text, query, snapshot, phase, fromAbsenceCache, retryable, canLoadMore];
}

/// Runs the Objects search for the text in the field.
///
/// Every edit is answered at once from what is already local. The services, and
/// any other eligible portion work, wait for the text to rest (the debounce, 600 ms) or for
/// an explicit submit, and a timer and a submit that arrive together start one
/// run. A newer text, a clear and a disposal cancel everything of the older
/// text: queued work never starts, active work is aborted, and nothing it
/// finishes later is shown or remembered. Only the current search can be retried
/// or continued.
final class CatalogueSearchController extends StateNotifier<CatalogueSearchState> {
  CatalogueSearchController({
    required CatalogueSearchRepository repository,
    CatalogueSearchClock clock = const SystemCatalogueSearchClock(),
    CatalogueAbsenceCache? absence,
    Duration debounce = kCatalogueSearchDebounce,
    bool Function(CatalogueSearchQuery query)? eligibleForDelayedWork,
  })  : _repository = repository,
        _clock = clock,
        _absence = absence ?? CatalogueAbsenceCache(now: clock.now),
        _debounce = debounce,
        _eligible = eligibleForDelayedWork ?? _providerEligible,
        super(const CatalogueSearchState());

  /// A bare number or a name needs the person's namespace or family first, so
  /// only a query that may reach a provider is eligible for delayed work.
  static bool _providerEligible(CatalogueSearchQuery query) => query.allowsProviderRequest;

  final CatalogueSearchRepository _repository;
  final CatalogueSearchClock _clock;
  final CatalogueAbsenceCache _absence;
  final Duration _debounce;
  final bool Function(CatalogueSearchQuery query) _eligible;

  int _generation = 0;
  CatalogueCancelToken _token = CatalogueCancelToken();
  CatalogueSearchTimer? _timer;
  int? _delayedFor;
  Future<CatalogueSearchSnapshot?>? _local;
  CatalogueSearchQuery? _query;
  final Set<String> _retrying = <String>{};
  bool _loadingMore = false;

  /// Runs the search for [text]. Call it on every edit.
  void setText(String text) {
    if (!mounted) return;
    _supersede();
    if (text.trim().isEmpty) {
      state = CatalogueSearchState(text: text);
      return;
    }
    final CatalogueSearchQuery query = _repository.parse(text);
    // A name is not put to the person as a choice of service: once the text rests, every family's service is
    // asked in the background and what each finds arrives in its own group.
    final bool name = query.route == CatalogueSearchRoute.nameCandidates && query.aliasKey.isNotEmpty;
    _begin(text, name ? query.withAllFamilies() : query, asked: false);
  }

  /// The person chose the namespace of a bare number (`25544` as NORAD). The
  /// choice is an explicit action, so the services are asked at once. A
  /// namespace the number cannot belong to changes nothing.
  void chooseNamespace(AliasNamespace namespace) {
    final CatalogueSearchQuery? chosen = _query?.choose(namespace);
    if (!mounted || chosen == null) return;
    final String text = state.text;
    _supersede();
    _begin(text, chosen, asked: true);
  }

  /// The person chose a family for a name ("Search online" under Small bodies).
  /// The name goes to that family's service only, at once.
  void chooseFamily(ObjectFamily family) {
    final CatalogueSearchQuery? current = _query;
    if (!mounted || current == null || current.route != CatalogueSearchRoute.nameCandidates) return;
    final String text = state.text;
    _supersede();
    _begin(text, current.withFamily(family), asked: true);
  }

  void _begin(String text, CatalogueSearchQuery query, {required bool asked}) {
    final int generation = _generation;
    _query = query;
    final CatalogueSearchSnapshot? remembered = _absence.lookup(query, localRelease: _repository.localReleaseKey());
    if (remembered != null) {
      state = CatalogueSearchState(
        text: text,
        query: query,
        snapshot: remembered,
        phase: CatalogueSearchPhase.settled,
        fromAbsenceCache: true,
      );
      return;
    }
    final bool delayed = _eligible(query);
    final CatalogueCancelToken token = _token;
    state = CatalogueSearchState(
      text: text,
      query: query,
      snapshot: _repository.project(query),
      phase: CatalogueSearchPhase.searching,
    );
    _local = _guard(
      generation,
      _repository.search(
        query,
        isCurrent: () => generation == _generation,
        cancel: token,
        remote: false,
        onUpdate: (CatalogueSearchSnapshot partial) => _show(generation, text, query, partial, CatalogueSearchPhase.searching),
      ),
    ).then((CatalogueSearchSnapshot? local) {
      if (local != null && generation == _generation) {
        _show(generation, text, query, local, delayed ? CatalogueSearchPhase.waiting : CatalogueSearchPhase.settled);
        if (!delayed) _remember(generation, local);
      }
      return local;
    });
    if (!delayed) return;
    if (asked) {
      unawaited(_runDelayed(generation, text, query, token));
    } else {
      _timer = _clock.schedule(_debounce, () => unawaited(_runDelayed(generation, text, query, token)));
    }
  }

  /// The person submitted the text: ask the services now instead of after the
  /// pause. A submit that arrives with the timer starts one run, not two.
  void submit() {
    if (!mounted) return;
    final CatalogueSearchQuery? query = _query;
    if (query == null || !_eligible(query)) return;
    _timer?.cancel();
    _timer = null;
    unawaited(_runDelayed(_generation, state.text, query, _token));
  }

  /// Clears the field's search: cancels everything and shows nothing.
  void clear() {
    if (!mounted) return;
    _supersede();
    state = const CatalogueSearchState();
  }

  /// Asks again for one group that failed in a way that may pass: a timeout or an
  /// outage. A rate-limited, paused, uncleared or unsupported source is never
  /// asked again, and nothing is asked for a text that has been replaced.
  Future<void> retry(String sourceId) async {
    final CatalogueSearchSnapshot? snapshot = state.snapshot;
    final CatalogueSearchQuery? query = _query;
    if (!mounted || snapshot == null || query == null) return;
    if (!state.retryable.contains(sourceId) || !_retrying.add(sourceId)) return;
    final int generation = _generation;
    final String text = state.text;
    _show(generation, text, query, snapshot, CatalogueSearchPhase.searching);
    try {
      final CatalogueSearchSnapshot? next = await _guard(
        generation,
        _repository.search(
          query,
          isCurrent: () => generation == _generation,
          cancel: _token,
          resumeFrom: snapshot,
          only: <String>{sourceId},
          onUpdate: (CatalogueSearchSnapshot partial) => _show(generation, text, query, partial, CatalogueSearchPhase.searching),
        ),
      );
      if (next != null && generation == _generation) {
        _show(generation, text, query, next, CatalogueSearchPhase.settled);
        _remember(generation, next);
      }
    } finally {
      // The guard belongs to the search that took it: a replaced search's late finish frees nothing of the new one (WR-03).
      if (generation == _generation) _retrying.remove(sourceId);
    }
  }

  /// Loads the next page of the source that left a cursor, while the whole
  /// search stays inside 50 rows and 100 KB.
  Future<void> loadMore() async {
    final CatalogueSearchSnapshot? snapshot = state.snapshot;
    final CatalogueSearchQuery? query = _query;
    final CatalogueSearchCursor? cursor = snapshot?.nextCursor;
    if (!mounted || snapshot == null || query == null || cursor == null || !state.canLoadMore || _loadingMore) return;
    _loadingMore = true;
    final int generation = _generation;
    final String text = state.text;
    try {
      final CatalogueSearchSnapshot? next = await _guard(
        generation,
        _repository.search(
          query,
          cursorToken: cursor.toToken(),
          isCurrent: () => generation == _generation,
          cancel: _token,
          resumeFrom: snapshot,
        ),
      );
      if (next != null && generation == _generation) _show(generation, text, query, next, CatalogueSearchPhase.settled);
    } finally {
      if (generation == _generation) _loadingMore = false;
    }
  }

  Future<void> _runDelayed(int generation, String text, CatalogueSearchQuery query, CatalogueCancelToken token) async {
    if (!mounted || generation != _generation || _delayedFor == generation) return;
    _delayedFor = generation;
    _timer?.cancel();
    _timer = null;
    final CatalogueSearchSnapshot? local = await _local;
    if (!mounted || generation != _generation || local == null) return;
    _show(generation, text, query, local, CatalogueSearchPhase.searching);
    final CatalogueSearchSnapshot? answer = await _guard(
      generation,
      _repository.search(
        query,
        isCurrent: () => generation == _generation,
        cancel: token,
        resumeFrom: local,
        onUpdate: (CatalogueSearchSnapshot partial) => _show(generation, text, query, partial, CatalogueSearchPhase.searching),
      ),
    );
    if (answer == null || generation != _generation) return;
    _show(generation, text, query, answer, CatalogueSearchPhase.settled);
    _remember(generation, answer);
  }

  /// A failure while searching leaves the last snapshot standing and never
  /// becomes a miss: an exception is treated as no answer.
  Future<CatalogueSearchSnapshot?> _guard(int generation, Future<CatalogueSearchSnapshot?> work) async {
    try {
      return await work;
    } on Object catch (error) {
      if (kDebugMode) debugPrint('[CatalogueSearchController] search failed: ${error.runtimeType}');
      if (mounted && generation == _generation && state.snapshot != null) {
        _show(generation, state.text, _query!, state.snapshot!, CatalogueSearchPhase.settled);
      }
      return null;
    }
  }

  void _show(int generation, String text, CatalogueSearchQuery query, CatalogueSearchSnapshot snapshot, CatalogueSearchPhase phase) {
    // A late answer for an older text is dropped here, whatever finished it.
    if (!mounted || generation != _generation) return;
    state = CatalogueSearchState(
      text: text,
      query: query,
      snapshot: snapshot,
      phase: phase,
      retryable: <String>{
        for (final CatalogueSearchSourceResult r in snapshot.sources)
          if (catalogueSourceRetryable(r)) r.sourceId,
      },
      canLoadMore: snapshot.nextCursor != null &&
          snapshot.rows.length < CatalogueSearchLimits.maxResults &&
          snapshot.transferredBytes < CatalogueSearchLimits.maxTransferBytes,
    );
  }

  /// Remembers a validated complete miss, for the current search only.
  void _remember(int generation, CatalogueSearchSnapshot snapshot) {
    if (!mounted || generation != _generation) return;
    _absence.remember(snapshot, localRelease: _repository.localReleaseKey());
  }

  void _supersede() {
    _generation++;
    _token.cancel();
    _token = CatalogueCancelToken();
    _timer?.cancel();
    _timer = null;
    _delayedFor = null;
    _local = null;
    _query = null;
    _retrying.clear();
    _loadingMore = false;
  }

  @override
  void dispose() {
    _supersede();
    super.dispose();
  }
}

/// The time source of the Objects search. A test replaces it with a fake clock.
final Provider<CatalogueSearchClock> catalogueSearchClockProvider =
    Provider<CatalogueSearchClock>((Ref ref) => const SystemCatalogueSearchClock());

/// Validated complete misses, kept for 15 minutes across screens of one run.
final Provider<CatalogueAbsenceCache> catalogueAbsenceCacheProvider = Provider<CatalogueAbsenceCache>(
    (Ref ref) => CatalogueAbsenceCache(now: ref.watch(catalogueSearchClockProvider).now));

/// The discovery operations and their one gate. The app clears none and sets no
/// contact string, so every operation is visibly unavailable and opens no
/// connection until the owner clears it by name and an adapter plan registers
/// its source (docs/orbit-provider-contracts.md, "Catalogue discovery operations").
///
/// CelesTrak's record is the orbit client's own (the stop, and when each number
/// was last asked for), which the gate asks before every SATCAT request, so the
/// search, an element refresh and the Sky Map are one client of one policy.
final Provider<CatalogueSearchProviderRegistry> catalogueSearchProviderRegistryProvider =
    Provider<CatalogueSearchProviderRegistry>((Ref ref) {
  // Starts reading the app version now, so the contact string is there by the first request.
  ref.read(catalogueSearchUserAgentProvider);
  return CatalogueSearchProviderRegistry(
    transport: createDiscoveryProviderTransport(),
    clearance: ref.watch(catalogueSearchClearanceProvider),
    // The same approved contact string the orbit providers send, read when a request is about to leave. Until
    // the version is known there is none, so nothing is asked. It is read, not watched: the registry is built once.
    userAgentSource: () => ref.read(catalogueSearchUserAgentProvider),
    policies: <String, ICatalogueServicePolicy>{
      // Read when a request is about to leave, not when this provider is built: the
      // orbit clients are built from this registry.
      kSatcatSourceId: DeferredCatalogueServicePolicy(
          () async => (await ref.read(orbitProviderClientsProvider.future)).celestrak),
    },
  );
});

/// The owner's clearance of the live operations: all of them, as decided 2026-12-27 when name search moved into the
/// background. A test overrides it to clear fewer.
final Provider<CatalogueSearchClearance> catalogueSearchClearanceProvider = Provider<CatalogueSearchClearance>(
    (Ref ref) => CatalogueSearchClearance.of(<String>[
          for (final CatalogueSearchOperation operation in CatalogueSearchProviderRegistry.operations) operation.id,
        ]));

/// The app's version, read once, for the contact string.
final FutureProvider<String> catalogueSearchAppVersionProvider = FutureProvider<String>((Ref ref) async {
  try {
    return await ref.watch(orbitAppVersionProvider)();
  } on Object {
    return '';
  }
});

/// The contact string every live request carries, or null before the version is known.
final Provider<String?> catalogueSearchUserAgentProvider = Provider<String?>((Ref ref) {
  final String version = ref.watch(catalogueSearchAppVersionProvider).valueOrNull ?? '';
  return version.isEmpty ? null : OrbitProviderAccess.userAgentFor(version);
});

/// The controller for the Objects search field. A newer text cancels the older
/// one, and leaving the screen cancels everything.
final AutoDisposeStateNotifierProvider<CatalogueSearchController, CatalogueSearchState> catalogueSearchControllerProvider =
    StateNotifierProvider.autoDispose<CatalogueSearchController, CatalogueSearchState>((Ref ref) {
  return CatalogueSearchController(
    repository: ref.watch(catalogueSearchRepositoryProvider),
    clock: ref.watch(catalogueSearchClockProvider),
    absence: ref.watch(catalogueAbsenceCacheProvider),
  );
});

// ---------------------------------------------------------------------------
// What the Objects screen draws for the text in the field
// ---------------------------------------------------------------------------

/// A service the search can ask, in the words the screen uses for it.
final class _Service {
  const _Service(this.label, this.family);

  final String label;

  /// The family the service answers, or null when the typed query decides.
  final ObjectFamily? family;
}

/// The order the services are read in when one family has several.
const Map<String, _Service> _kServices = <String, _Service>{
  kSesameSourceId: _Service('Sesame', null),
  GaiaDr3Discovery.primaryId: _Service('VizieR', ObjectFamily.star),
  GaiaDr3Discovery.backupId: _Service('the ESA Gaia archive', ObjectFamily.star),
  kSbdbSourceId: _Service('JPL', ObjectFamily.smallBody),
  kSatcatSourceId: _Service('CelesTrak SATCAT', ObjectFamily.artificialSatellite),
};

/// One family's group on screen: its rows, and the one status line that says
/// how its service answered (docs/catalogue-spec.md section 5, UI-SPEC section 6).
final class CatalogueGroupView {
  const CatalogueGroupView({
    required this.family,
    required this.hits,
    this.status = AstrSearchGroupStatus.none,
    this.statusText,
    this.spokenStatus,
    this.retrySourceId,
    this.retryLabel = 'Retry',
    this.retryBusy = false,
  });

  final ObjectFamily family;
  final List<CatalogueSearchHit> hits;
  final AstrSearchGroupStatus status;

  /// The words of the status pill; null for a status that has its own words or none.
  final String? statusText;
  final String? spokenStatus;

  /// The source a Retry asks again, set only when asking again can recover.
  final String? retrySourceId;
  final String retryLabel;
  final bool retryBusy;

  String get label => catalogueFamilyLabel(family);
}

/// One namespace a bare number may belong to ("Choose what 25544 is").
final class CatalogueNamespaceChoice {
  const CatalogueNamespaceChoice({required this.namespace, required this.title, required this.subtitle});

  final AliasNamespace namespace;
  final String title;
  final String subtitle;
}

/// One "Search online" row: one explicit service for one family.
final class CatalogueOnlineChoice {
  const CatalogueOnlineChoice({required this.family, required this.title, required this.subtitle, required this.enabled});

  final ObjectFamily family;
  final String title;
  final String subtitle;

  /// False when the adapter is not cleared in this version (the row stays, says so, and does nothing).
  final bool enabled;
}

/// The one whole-screen answer, used at most once and only when no row is shown.
enum CatalogueBodyKind { noMatch, offline, unavailable }

final class CatalogueBody {
  const CatalogueBody({required this.kind, required this.title, required this.detail});

  final CatalogueBodyKind kind;
  final String title;
  final String detail;
}

/// Everything the Objects screen draws for one search: the scope line, the
/// groups in their fixed order, the explicit choices, the suggestions and the
/// one whole-screen answer. It is derived from the typed search state and
/// invents nothing: a row, a status and a scope all come from what a source
/// said.
final class CatalogueSearchView {
  const CatalogueSearchView({
    this.scopeText = '',
    this.scopeNote,
    this.scopeSpokenNote,
    this.groups = const <CatalogueGroupView>[],
    this.choiceNumber,
    this.namespaceChoices = const <CatalogueNamespaceChoice>[],
    this.onlineChoices = const <CatalogueOnlineChoice>[],
    this.suggestions = const <CatalogueSearchHit>[],
    this.body,
    this.announcement,
  });

  static const CatalogueSearchView none = CatalogueSearchView();

  /// What was searched, such as `Searched Popular objects and live JPL`. Empty with no text.
  final String scopeText;

  /// The one quiet pill under the scope line when the whole search is partial, offline or truncated.
  final String? scopeNote;
  final String? scopeSpokenNote;
  final List<CatalogueGroupView> groups;

  /// The bare number the person must place (`25544`), or null.
  final String? choiceNumber;
  final List<CatalogueNamespaceChoice> namespaceChoices;
  final List<CatalogueOnlineChoice> onlineChoices;

  /// "Did you mean" rows, after every group. A digit change appears only after a validated complete scoped exact miss.
  final List<CatalogueSearchHit> suggestions;
  final CatalogueBody? body;

  /// Said once, politely, when the online step settled with rows; null otherwise. Equal text for equal
  /// answers, so a screen says each settlement once.
  final String? announcement;

  /// Whether any row is on screen.
  bool get hasRows => groups.any((CatalogueGroupView g) => g.hits.isNotEmpty) || suggestions.isNotEmpty;
}

const List<ObjectFamily> _kViewOrder = <ObjectFamily>[
  ObjectFamily.star,
  ObjectFamily.deepSky,
  ObjectFamily.solarSystem,
  ObjectFamily.smallBody,
  ObjectFamily.artificialSatellite,
  ObjectFamily.constellation,
];

String _lower(String text) => text.toLowerCase();

String _joinWords(List<String> parts) {
  if (parts.length <= 1) return parts.join();
  return '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
}

String _searchNoun(ObjectFamily family) => switch (family) {
      ObjectFamily.star => 'Star',
      ObjectFamily.deepSky => 'Deep-sky',
      ObjectFamily.smallBody => 'Small-body',
      ObjectFamily.artificialSatellite => 'Satellite',
      _ => catalogueFamilyLabel(family),
    };

/// A number is a Messier, NGC, IC, PGC, HIP, Gaia, NORAD or SATCAT number
/// only as the person chooses, so each row names its namespace and its kind.
CatalogueNamespaceChoice _choice(AliasNamespace ns, String digits) {
  final (String, String) words = switch (ns) {
    AliasNamespace.messier => ('M$digits', 'Deep sky'),
    AliasNamespace.ngc => ('NGC $digits', 'Deep sky'),
    AliasNamespace.ic => ('IC $digits', 'Deep sky'),
    AliasNamespace.pgc => ('PGC $digits', 'Galaxy'),
    AliasNamespace.hip => ('HIP $digits', 'Star'),
    AliasNamespace.gaiaDr3 => ('Gaia DR3 $digits', 'Star'),
    AliasNamespace.norad => ('NORAD $digits', 'Satellite'),
    AliasNamespace.satcat => ('SATCAT $digits', 'Satellite'),
    _ => ('${ns.wire} $digits', 'Object'),
  };
  return CatalogueNamespaceChoice(namespace: ns, title: words.$1, subtitle: words.$2);
}

CatalogueSearchHit _hitOf(CatalogueSearchRow row, CatalogueSearch popular, {bool suggestion = false, bool digit = false}) {
  final CatalogueSearchHit? known = popular.hitFor(row.id?.value ?? row.identityKey);
  final String? matched = row.matchedText != null && (suggestion || _lower(row.matchedText!) != _lower(row.displayName)) ? row.matchedText : null;
  if (known != null) {
    return CatalogueSearchHit(
      routeKey: known.routeKey,
      name: known.name,
      family: known.family,
      kind: known.kind,
      iconPath: known.iconPath,
      magnitude: known.magnitude,
      designation: known.designation,
      matchedAlias: matched,
      rank: known.rank,
      suggestion: suggestion,
      digitChange: digit,
      sourceIds: row.sourceIds,
    );
  }
  return CatalogueSearchHit(
    routeKey: row.id?.value ?? row.identityKey,
    name: row.displayName,
    family: row.family,
    kind: _familyKind(row.family, name: row.displayName),
    matchedAlias: matched,
    suggestion: suggestion,
    digitChange: digit,
    sourceIds: row.sourceIds,
  );
}

/// Derives what the Objects screen draws from the typed search [state].
///
/// Rules held here and tested at the screen: a group's status line is worded
/// from its service's own answer and never reads as a miss unless that answer
/// was a validated complete one; a digit-changed suggestion needs the exact
/// identity to be a confirmed miss; the scope line names only what answered;
/// `onlineAvailable` says which families' adapters may be asked at all.
CatalogueSearchView buildCatalogueSearchView({
  required CatalogueSearchState state,
  required CatalogueSearch popular,
  required Map<ObjectFamily, bool> onlineAvailable,
}) {
  final CatalogueSearchSnapshot? snapshot = state.snapshot;
  final CatalogueSearchQuery? query = state.query;
  if (snapshot == null || query == null) return CatalogueSearchView.none;
  final bool settled = state.phase == CatalogueSearchPhase.settled;
  final Map<String, CatalogueSearchSourceResult> byId = <String, CatalogueSearchSourceResult>{
    for (final CatalogueSearchSourceResult r in snapshot.sources) r.sourceId: r,
  };
  bool usable(String id) => byId[id]?.isUsable ?? false;

  // The services, by the family each answered for this text.
  final List<String> serviceOrder = _kServices.keys.toList();
  final Map<ObjectFamily, List<CatalogueSearchSourceResult>> remotes = <ObjectFamily, List<CatalogueSearchSourceResult>>{};
  for (final CatalogueSearchSourceResult r in snapshot.sources) {
    final _Service? service = _kServices[r.sourceId];
    if (service == null) continue;
    remotes.putIfAbsent(service.family ?? query.providerFamily ?? ObjectFamily.deepSky, () => <CatalogueSearchSourceResult>[]).add(r);
  }
  for (final List<CatalogueSearchSourceResult> list in remotes.values) {
    list.sort((CatalogueSearchSourceResult a, CatalogueSearchSourceResult b) =>
        serviceOrder.indexOf(a.sourceId).compareTo(serviceOrder.indexOf(b.sourceId)));
  }
  // One answer stands for a family: a usable one, else one still pending, else the first listed.
  CatalogueSearchSourceResult standing(List<CatalogueSearchSourceResult> list) => list.firstWhere(
      (CatalogueSearchSourceResult r) => r.isUsable,
      orElse: () => list.firstWhere((CatalogueSearchSourceResult r) => r.state == CatalogueSourceState.pending, orElse: () => list.first));
  final List<CatalogueSearchSourceResult> standings = <CatalogueSearchSourceResult>[
    for (final List<CatalogueSearchSourceResult> list in remotes.values) standing(list),
  ];
  bool askedAndFailed(CatalogueSearchSourceResult r) =>
      !r.isUsable &&
      r.state != CatalogueSourceState.pending &&
      !(r.state == CatalogueSourceState.unavailable && r.reason == FailureReason.denied) &&
      r.state != CatalogueSourceState.unsupported;
  final bool anyOffline = standings.any((CatalogueSearchSourceResult r) => !r.isUsable && r.reason == FailureReason.offline);
  // A name the person chose a family for has no declared source group, so while its service is being
  // asked the repository holds no placeholder for it: the screen says it is searching.
  final ObjectFamily? chosen = query.route == CatalogueSearchRoute.nameCandidates ? query.onlineFamily : null;
  final bool chosenPending = !settled &&
      query.route == CatalogueSearchRoute.nameCandidates &&
      <ObjectFamily>[ObjectFamily.star, ObjectFamily.smallBody, ObjectFamily.artificialSatellite]
          .any((ObjectFamily f) => query.asksFamily(f) && remotes[f] == null);
  final bool remotePending =
      chosenPending || standings.any((CatalogueSearchSourceResult r) => r.state == CatalogueSourceState.pending);
  final List<CatalogueSearchHit> hits = <CatalogueSearchHit>[for (final CatalogueSearchRow r in snapshot.rows) _hitOf(r, popular)];

  // Groups, in the fixed order.
  final List<CatalogueGroupView> groups = <CatalogueGroupView>[];
  for (final ObjectFamily family in _kViewOrder) {
    final List<CatalogueSearchHit> rows = <CatalogueSearchHit>[
      for (final CatalogueSearchHit hit in hits)
        if (hit.family == family) hit,
    ];
    final List<CatalogueSearchSourceResult>? list = remotes[family];
    CatalogueGroupView group = CatalogueGroupView(family: family, hits: rows);
    if (list == null && chosenPending && query.asksFamily(family)) {
      final String service = _familyService(family);
      group = CatalogueGroupView(
          family: family,
          hits: rows,
          status: AstrSearchGroupStatus.searching,
          statusText: 'Searching $service',
          spokenStatus: 'Searching $service for ${_lower(catalogueFamilyLabel(family))}');
    }
    if (list != null) {
      final CatalogueSearchSourceResult r = standing(list);
      final String service = _kServices[r.sourceId]!.label;
      final String noun = _lower(catalogueFamilyLabel(family));
      final bool retryable = state.retryable.contains(r.sourceId);
      final bool busy = retryable && state.phase == CatalogueSearchPhase.searching;
      CatalogueGroupView with_(AstrSearchGroupStatus status, String? text, String? spoken, {bool retry = false}) => CatalogueGroupView(
            family: family,
            hits: rows,
            status: status,
            statusText: text,
            spokenStatus: spoken,
            retrySourceId: retry && retryable ? r.sourceId : null,
            retryLabel: 'Retry $service',
            retryBusy: busy,
          );
      switch (r.state) {
        case CatalogueSourceState.pending:
          group = with_(AstrSearchGroupStatus.searching, 'Searching $service', 'Searching $service for $noun');
        case CatalogueSourceState.timeout:
          group = with_(AstrSearchGroupStatus.timedOut, '$service took too long',
              '$service took too long to answer${retryable ? '. Retry' : ''}',
              retry: true);
        case CatalogueSourceState.unavailable:
          if (r.reason == FailureReason.denied) {
            group = with_(AstrSearchGroupStatus.unavailable, '${_searchNoun(family)} search not available',
                '${_searchNoun(family)} search is not available in this version');
          } else if (r.reason == FailureReason.offline) {
            group = with_(AstrSearchGroupStatus.offline, rows.isEmpty ? null : 'Offline · Showing saved results', null);
          } else {
            group = with_(AstrSearchGroupStatus.unavailable, "Couldn't reach $service",
                "Couldn't reach $service. This is not a missing result.${retryable ? ' Retry' : ''}",
                retry: true);
          }
        case CatalogueSourceState.rateLimited:
          group = r.sourceId == kSatcatSourceId
              ? with_(AstrSearchGroupStatus.paused, 'Satellite search paused', 'Satellite search is paused. No retry time is promised')
              : with_(AstrSearchGroupStatus.rateLimited, '$service is busy · Try again shortly',
                  '$service is limiting requests. Try again shortly');
        case CatalogueSourceState.unsupported:
          group = with_(AstrSearchGroupStatus.unsupported, "$service can't search this way · Try a designation",
              'This provider cannot answer a search like this. Try a designation');
        case CatalogueSourceState.invalidResponse:
          group = with_(AstrSearchGroupStatus.unavailable, "Couldn't reach $service",
              "Couldn't reach $service. This is not a missing result.");
        case CatalogueSourceState.match:
        case CatalogueSourceState.noMatch:
          if (r.truncated) {
            group = with_(AstrSearchGroupStatus.truncated, null, null);
          } else if (rows.isEmpty && r.isConfirmedMissFor(query)) {
            group = with_(AstrSearchGroupStatus.confirmedMiss, 'No match in $service', 'No match in $service');
          }
      }
    }
    if (group.hits.isNotEmpty || group.status != AstrSearchGroupStatus.none) groups.add(group);
  }

  // The scope: only what answered.
  // A source with no release on the device searched nothing, so it is not part of the scope.
  bool searched(String id) => usable(id) && (byId[id]!.release ?? '').isNotEmpty;
  final List<String> local = <String>[
    'Popular objects',
    if (searched(kActiveSatellitesSourceId)) 'active satellites',
    if (searched(InstalledLocalSource.sourceId)) 'the installed catalogue',
    if (searched(kCataloguePortionsSourceId)) 'name index',
  ];
  final List<String> live = <String>[
    for (final CatalogueSearchSourceResult r in standings)
      if (r.isUsable) 'live ${_kServices[r.sourceId]!.label}',
  ];
  final String scopeNames = _joinWords(<String>[...local, ...live]);
  final bool onlyLocal = live.isEmpty && anyOffline;
  final String scopeText = onlyLocal
      ? '${_joinWords(local)} only'
      : '${settled ? 'Searched' : 'Searching'} ${remotePending ? _joinWords(<String>[...local, ...live, 'live ${_pendingService(standings, chosen)}']) : scopeNames}';
  String? note;
  String? spokenNote;
  if (anyOffline && live.isEmpty) {
    note = 'Offline';
    spokenNote = 'Offline. Online results are not available';
  } else if (snapshot.truncated && snapshot.rows.length >= CatalogueSearchLimits.maxResults) {
    note = AstrSearchGroupStatus.truncated.words;
    spokenNote = AstrSearchGroupStatus.truncated.spokenWords;
  } else if (settled && standings.any(askedAndFailed)) {
    note = 'Partial results · Some sources did not answer';
    spokenNote = 'Partial results. Some sources did not answer';
  }

  // Explicit choices: a family for a name, a namespace for a number.
  final List<CatalogueOnlineChoice> online = <CatalogueOnlineChoice>[];
  if (query.route == CatalogueSearchRoute.nameCandidates && !query.askAllFamilies) {
    final bool activeCopy = searched(kActiveSatellitesSourceId);
    for (final (ObjectFamily family, String title, String subtitle) row in <(ObjectFamily, String, String)>[
      (ObjectFamily.star, 'Search stars online', 'Sesame and VizieR'),
      (ObjectFamily.smallBody, 'Search small bodies online', 'JPL name search'),
      (
        ObjectFamily.artificialSatellite,
        activeCopy ? 'Search SATCAT for more satellites' : 'Search satellites online',
        'CelesTrak SATCAT',
      ),
    ]) {
      if (query.onlineFamily == row.$1) continue;
      final bool on = onlineAvailable[row.$1] ?? false;
      online.add(CatalogueOnlineChoice(family: row.$1, title: row.$2, subtitle: on ? row.$3 : 'Not available', enabled: on));
    }
  }
  final List<CatalogueNamespaceChoice> choices = query.route == CatalogueSearchRoute.chooseNamespace
      ? <CatalogueNamespaceChoice>[for (final AliasNamespace ns in query.choices) _choice(ns, query.aliasKey)]
      : const <CatalogueNamespaceChoice>[];

  // Suggestions: never merged into the rows, and a digit change only after a confirmed scoped exact miss.
  final List<CatalogueSearchHit> suggestions = <CatalogueSearchHit>[
    for (final CatalogueSearchSuggestion s in snapshot.suggestions)
      if (!s.digitChange || snapshot.exactState == CatalogueExactState.confirmedMiss)
        _hitOf(s.row, popular, suggestion: true, digit: s.digitChange),
  ];

  // The one whole-screen answer, only with nothing to show and nothing still being asked. It names the
  // scope that ran. A failed service is never a miss: with every asked service failed the answer is
  // "Search unavailable", offline is its own answer, and a "No match" only ever says what was searched.
  CatalogueBody? body;
  final bool nothing = snapshot.rows.isEmpty && suggestions.isEmpty;
  final bool localPending = snapshot.sources.any((CatalogueSearchSourceResult r) =>
      r.state == CatalogueSourceState.pending && !_kServices.containsKey(r.sourceId));
  if (nothing && !remotePending && !localPending) {
    final String names = _joinWords(<String>[...local, ...live]);
    if (anyOffline && live.isEmpty) {
      body = const CatalogueBody(
          kind: CatalogueBodyKind.offline,
          title: 'Offline',
          detail: 'Only Popular objects are searched without a connection. A missing result here is not a confirmed miss.');
    } else if (standings.isNotEmpty && standings.every(askedAndFailed)) {
      body = const CatalogueBody(
          kind: CatalogueBodyKind.unavailable,
          title: 'Search unavailable',
          detail: "Couldn't reach the online catalogues. Popular objects were searched.");
    } else {
      final bool confirmed = snapshot.isConfirmedMiss && standings.every((CatalogueSearchSourceResult r) => r.isUsable);
      final bool asks = online.any((CatalogueOnlineChoice c) => c.enabled);
      body = CatalogueBody(
          kind: CatalogueBodyKind.noMatch,
          title: 'No match',
          detail: confirmed
              ? 'Nothing matched in $names. Try another spelling or a designation such as M31, NGC 224 or C/2025 R3.'
              : asks
                  ? 'Nothing matched in ${_joinWords(local)}. Try a designation, or search online below.'
                  : 'Nothing matched in $names. Try a designation such as M31, NGC 224 or C/2025 R3.');
    }
  }

  // Said once per settlement, only when an online service answered with rows.
  String? announcement;
  if (settled) {
    final List<String> said = <String>[
      for (final CatalogueGroupView g in groups)
        if (remotes[g.family]?.any((CatalogueSearchSourceResult r) => r.isUsable) ?? false)
          if (g.hits.isNotEmpty) '${g.label}: ${g.hits.length} ${g.hits.length == 1 ? 'result' : 'results'}',
    ];
    if (said.isNotEmpty) announcement = said.join('. ');
  }

  return CatalogueSearchView(
    scopeText: scopeText,
    scopeNote: note,
    scopeSpokenNote: spokenNote,
    groups: groups,
    choiceNumber: choices.isEmpty ? null : query.aliasKey,
    namespaceChoices: choices,
    onlineChoices: online,
    suggestions: suggestions,
    body: body,
    announcement: announcement,
  );
}

String _pendingService(List<CatalogueSearchSourceResult> standings, ObjectFamily? chosen) {
  for (final CatalogueSearchSourceResult r in standings) {
    if (r.state == CatalogueSourceState.pending) return _kServices[r.sourceId]!.label;
  }
  return chosen == null ? 'catalogues' : _familyService(chosen);
}

/// The one service that answers a name for [family] (D-06).
String _familyService(ObjectFamily family) => switch (family) {
      ObjectFamily.smallBody => 'JPL',
      ObjectFamily.artificialSatellite => 'CelesTrak SATCAT',
      _ => 'Sesame',
    };

/// Which families an explicit online search can be asked for in this version: false while the
/// owner has cleared nothing (D-07), or on a platform with no live access.
final Provider<Map<ObjectFamily, bool>> catalogueOnlineAvailabilityProvider = Provider<Map<ObjectFamily, bool>>((Ref ref) {
  final CatalogueSearchProviderRegistry registry = ref.watch(catalogueSearchProviderRegistryProvider);
  bool on(CatalogueSearchOperation operation) {
    final CatalogueSearchAvailability a = registry.availabilityOf(operation);
    return a != CatalogueSearchAvailability.notCleared && a != CatalogueSearchAvailability.unsupportedPlatform;
  }

  return <ObjectFamily, bool>{
    ObjectFamily.star: on(CatalogueSearchProviderRegistry.sesameName),
    ObjectFamily.smallBody: on(CatalogueSearchProviderRegistry.jplSbdbName),
    ObjectFamily.artificialSatellite: on(CatalogueSearchProviderRegistry.celestrakSatcatName),
  };
});

/// What the Objects screen draws now: the typed search state with the Popular index.
final AutoDisposeProvider<CatalogueSearchView> catalogueSearchViewProvider = Provider.autoDispose<CatalogueSearchView>(
  (Ref ref) => buildCatalogueSearchView(
    state: ref.watch(catalogueSearchControllerProvider),
    popular: ref.watch(cataloguePopularIndexProvider),
    onlineAvailable: ref.watch(catalogueOnlineAvailabilityProvider),
  ),
);
