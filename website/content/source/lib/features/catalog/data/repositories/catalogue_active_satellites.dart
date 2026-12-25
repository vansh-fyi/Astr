import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/namespaced_alias.dart' show AliasNamespace;
import '../../domain/identity/object_id.dart';
import 'catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'catalogue_search_repository.dart';
import 'celestrak_orbit_client.dart' show CelestrakActiveCopy, CelestrakCatalogueRecord, CelestrakParser, ISavedActiveGroup, NoradCatalogNumber;
import 'satcat_discovery.dart' show satcatIdentityKey;

// Active satellites, searched from the Sky Map's saved group (docs/catalogue-spec.md
// section 5, docs/orbit-provider-contracts.md, plan 18-07, D-08).
//
// The Sky Map keeps one copy of CelesTrak's active group on the device
// (`skyMapActiveGpV1`, up to 8 MiB, eligible for two hours after the request that
// fetched it). This source reads that copy and nothing else:
//
// * It never starts a download, never calls the map's refreshing accessor, never
//   takes a turn in the CelesTrak queue and never writes the policy record, so the
//   map's cadence, history and in-memory copy are as they were. It reads through
//   [ISavedActiveGroup], which has no way to ask the provider.
// * A copy that is absent, past two hours, empty, over 8 MiB, or unreadable is no
//   scope: the source says `unsupported`, no row is invented, and only an
//   explicitly selected live search (SATCAT) remains.
// * The index is built off the UI isolate and held in memory for one request time.
//   A keystroke only filters it.
// * It claims no global scope. A hit is a candidate (or, for a number, an exact row)
//   from the saved copy; a miss is no match with no release and no completeness, so
//   it can never confirm that an object does not exist. A satellite the copy does not
//   hold is searched through the explicit SATCAT path.
// * An established identity merges: the station keeps its own Astr ID, and every other
//   number is `norad:<number>`, the key a SATCAT answer uses.
//
// Nothing here logs, stores or returns a query or a payload beyond the one result
// handed back to the repository.

/// The source id of the saved active group in a search snapshot.
const String kActiveSatellitesSourceId = 'active_satellites';

/// How long a copy is eligible after the request that fetched it (the map's GP interval).
const Duration kActiveGroupEligibility = Duration(hours: 2);

/// The largest copy that is indexed, the map's own bound.
const int kActiveGroupMaxBytes = 8 * 1024 * 1024;

/// The shortest name text searched: a shorter one would list thousands of objects.
const int kActiveSatellitesMinChars = 2;

/// One satellite of the saved group.
final class ActiveSatelliteEntry {
  const ActiveSatelliteEntry({required this.number, required this.name, required this.designator, required this.key});

  /// The catalogue number, as text.
  final String number;
  final String name;
  final String? designator;

  /// The name as it is compared: ASCII lower case, separators and runs of spaces
  /// folded to one space.
  final String key;
}

/// The names and numbers of one saved copy, ready to filter.
final class ActiveSatelliteIndex {
  ActiveSatelliteIndex._(this.requestedAt, this.entries, this._byNumber);

  /// Builds the index of [records]; null when there is nothing to search.
  static ActiveSatelliteIndex? build(List<CelestrakCatalogueRecord> records, DateTime requestedAt) {
    if (records.isEmpty) return null;
    final List<ActiveSatelliteEntry> entries = <ActiveSatelliteEntry>[
      for (final CelestrakCatalogueRecord record in records)
        ActiveSatelliteEntry(
          number: record.number.value,
          name: record.name,
          designator: record.designator,
          key: foldActiveSatelliteName(record.name),
        ),
    ]..sort((ActiveSatelliteEntry a, ActiveSatelliteEntry b) {
        final int byName = a.key.compareTo(b.key);
        return byName != 0 ? byName : a.number.compareTo(b.number);
      });
    return ActiveSatelliteIndex._(
      requestedAt,
      List<ActiveSatelliteEntry>.unmodifiable(entries),
      <String, ActiveSatelliteEntry>{for (final ActiveSatelliteEntry e in entries) e.number: e},
    );
  }

  /// When the request that fetched the copy was made.
  final DateTime requestedAt;
  final List<ActiveSatelliteEntry> entries;
  final Map<String, ActiveSatelliteEntry> _byNumber;

  ActiveSatelliteEntry? byNumber(String number) => _byNumber[number];

  /// The entries whose name is [key] (exact), starts with it or has a word that
  /// does (prefix), best first and then by name, at most [limit]. `truncated` says
  /// more matched than were returned.
  ({List<(ActiveSatelliteEntry, CatalogueMatchKind)> rows, bool truncated}) search(String key, {required int limit}) {
    final List<(ActiveSatelliteEntry, CatalogueMatchKind)> exact = <(ActiveSatelliteEntry, CatalogueMatchKind)>[];
    final List<(ActiveSatelliteEntry, CatalogueMatchKind)> starts = <(ActiveSatelliteEntry, CatalogueMatchKind)>[];
    final List<(ActiveSatelliteEntry, CatalogueMatchKind)> word = <(ActiveSatelliteEntry, CatalogueMatchKind)>[];
    final String spaced = ' $key';
    for (final ActiveSatelliteEntry entry in entries) {
      if (entry.key == key) {
        exact.add((entry, CatalogueMatchKind.exact));
      } else if (entry.key.startsWith(key)) {
        starts.add((entry, CatalogueMatchKind.prefix));
      } else if (' ${entry.key}'.contains(spaced)) {
        word.add((entry, CatalogueMatchKind.prefix));
      }
    }
    final List<(ActiveSatelliteEntry, CatalogueMatchKind)> all = <(ActiveSatelliteEntry, CatalogueMatchKind)>[...exact, ...starts, ...word];
    return (rows: all.take(limit).toList(growable: false), truncated: all.length > limit);
  }
}

/// A name as the index compares it: ASCII lower case, with `-`, `_`, `/` and
/// brackets read as spaces and spaces collapsed. No Unicode folding is claimed.
String foldActiveSatelliteName(String text) {
  final StringBuffer out = StringBuffer();
  for (final int unit in text.codeUnits) {
    if (unit >= 0x41 && unit <= 0x5a) {
      out.writeCharCode(unit + 0x20);
    } else if (unit == 0x2d || unit == 0x5f || unit == 0x2f || unit == 0x28 || unit == 0x29 || unit == 0x5b || unit == 0x5d) {
      out.write(' ');
    } else {
      out.writeCharCode(unit);
    }
  }
  return out.toString().trim().split(RegExp(r'\s+')).join(' ');
}

/// The index of one saved copy, or null when the copy is empty, over the bound or
/// unreadable. Runs in an isolate: it is a pure function of its argument.
ActiveSatelliteIndex? buildActiveSatelliteIndex(({Uint8List body, DateTime requestedAt}) copy) {
  if (copy.body.isEmpty || copy.body.length > kActiveGroupMaxBytes) return null;
  try {
    return ActiveSatelliteIndex.build(CelestrakParser.activeIdentities(copy.body), copy.requestedAt);
  } on FormatException {
    return null;
  }
}

/// How the index is built. The app builds it off the UI isolate.
typedef ActiveSatelliteIndexer = Future<ActiveSatelliteIndex?> Function(({Uint8List body, DateTime requestedAt}) copy);

Future<ActiveSatelliteIndex?> _indexInIsolate(({Uint8List body, DateTime requestedAt}) copy) =>
    compute<({Uint8List body, DateTime requestedAt}), ActiveSatelliteIndex?>(buildActiveSatelliteIndex, copy);

/// A saved group whose owner is built later: the app's CelesTrak client needs an
/// asynchronous version lookup, but the search is built first. A load that fails
/// leaves no saved copy.
final class DeferredSavedActiveGroup implements ISavedActiveGroup {
  const DeferredSavedActiveGroup(this._load);

  final Future<ISavedActiveGroup> Function() _load;

  @override
  Future<DateTime?> savedActiveGroupRequestedAt() async {
    try {
      return await (await _load()).savedActiveGroupRequestedAt();
    } on Object {
      return null;
    }
  }

  @override
  Future<CelestrakActiveCopy?> savedActiveGroup() async {
    try {
      return await (await _load()).savedActiveGroup();
    } on Object {
      return null;
    }
  }
}

/// Searches the active satellites the Sky Map has already saved on the device.
final class ActiveSatellitesLocalSource extends CatalogueLocalSource {
  ActiveSatellitesLocalSource({
    required ISavedActiveGroup saved,
    DateTime Function()? now,
    ActiveSatelliteIndexer? indexer,
    int rowCap = CatalogueSearchLimits.maxResults,
  })  : _saved = saved,
        _now = now ?? DateTime.now,
        _indexer = indexer ?? _indexInIsolate,
        _rowCap = rowCap;

  final ISavedActiveGroup _saved;
  final DateTime Function() _now;
  final ActiveSatelliteIndexer _indexer;
  final int _rowCap;

  ActiveSatelliteIndex? _index;

  /// Whether the saved copy has been looked at yet; before that a query is `pending`.
  bool _looked = false;
  Future<void>? _loading;

  @override
  String get id => kActiveSatellitesSourceId;

  /// Optional scope: it never decides an exact identity and no search waits for it.
  @override
  bool requiredFor(CatalogueSearchQuery query) => false;

  /// The request time of the copy the index was built from, or null when there is none.
  DateTime? get indexedRequestTime => _index?.requestedAt;

  /// Looks at the saved copy now (the Objects screen does when it opens), so the
  /// first keystroke is answered from the index. Never starts a download.
  Future<void> warm() => _ensure();

  bool _eligible(ActiveSatelliteIndex index) {
    final Duration age = _now().toUtc().difference(index.requestedAt);
    // A time far ahead of the clock, left by a wrong clock, does not count.
    return age.abs() < kActiveGroupEligibility;
  }

  Future<void> _ensure() => _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    try {
      await _read();
    } on Object {
      // A reader that fails is no copy: a search never fails because of this optional scope.
      _index = null;
      _looked = true;
    }
  }

  Future<void> _read() async {
    final DateTime? requestedAt = await _saved.savedActiveGroupRequestedAt();
    if (requestedAt == null) {
      _index = null;
      _looked = true;
      return;
    }
    final ActiveSatelliteIndex? held = _index;
    if (held != null && held.requestedAt == requestedAt) {
      _looked = true;
      return;
    }
    // Only the bytes recorded under this request time are used, never another's.
    final CelestrakActiveCopy? copy = await _saved.savedActiveGroup();
    ActiveSatelliteIndex? built;
    if (copy != null && copy.requestedAt == requestedAt) {
      try {
        built = await _indexer((body: copy.body, requestedAt: copy.requestedAt));
      } on Object {
        built = null;
      }
    }
    _index = built;
    _looked = true;
  }

  /// A name this source answers, or the number of an explicit NORAD or SATCAT query.
  ({String? name, String? number}) _target(CatalogueSearchQuery query) {
    if (query.route == CatalogueSearchRoute.nameCandidates) {
      final String key = foldActiveSatelliteName(query.input);
      return (name: key.length >= kActiveSatellitesMinChars ? key : null, number: null);
    }
    if (query.route == CatalogueSearchRoute.satcat && query.isExplicitDesignation) {
      return (name: null, number: query.designation);
    }
    return (name: null, number: null);
  }

  CatalogueSearchSourceResult _status(CatalogueSearchQuery query, CatalogueSourceState state, {FailureReason? reason}) =>
      catalogueSourceStatus(id, query, state, reason: reason);

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) {
    final ({String? name, String? number}) target = _target(query);
    if (target.name == null && target.number == null) return _status(query, CatalogueSourceState.noMatch);
    if (!_looked) return _status(query, CatalogueSourceState.pending);
    final ActiveSatelliteIndex? index = _index;
    // No copy, or an expired one: no scope, which is not a miss.
    if (index == null || !_eligible(index)) {
      return _status(query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest);
    }
    return _answer(query, index, target);
  }

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) async {
    // A SATCAT-style page never exists here, so no cursor was ever issued by this source.
    if (cursorToken != null) return _status(query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest);
    final ({String? name, String? number}) target = _target(query);
    if (target.name == null && target.number == null) return _status(query, CatalogueSourceState.noMatch);
    await _ensure();
    if (!isCurrent()) return _status(query, CatalogueSourceState.pending);
    return project(query);
  }

  CatalogueSearchSourceResult _answer(
    CatalogueSearchQuery query,
    ActiveSatelliteIndex index,
    ({String? name, String? number}) target,
  ) {
    final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[];
    bool truncated = false;
    if (target.number != null) {
      final ActiveSatelliteEntry? entry = index.byNumber(target.number!);
      if (entry != null) rows.add(_candidate(entry, CatalogueMatchKind.exact));
    } else {
      final ({List<(ActiveSatelliteEntry, CatalogueMatchKind)> rows, bool truncated}) found =
          index.search(target.name!, limit: _rowCap);
      truncated = found.truncated;
      for (final (ActiveSatelliteEntry entry, CatalogueMatchKind kind) in found.rows) {
        rows.add(_candidate(entry, kind));
      }
    }
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: rows.isEmpty ? CatalogueSourceState.noMatch : CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      // No release and no completeness: a copy of the active group is not the catalogue.
      truncated: truncated,
      candidates: rows,
    );
  }

  CatalogueSearchCandidate _candidate(ActiveSatelliteEntry entry, CatalogueMatchKind kind) {
    final NoradCatalogNumber number = NoradCatalogNumber.tryParse(entry.number)!;
    final bool station = entry.number == kIssNoradNumber;
    return CatalogueSearchCandidate(
      identityKey: satcatIdentityKey(number),
      id: station ? ObjectId.parse(kIssObjectId) : null,
      displayName: entry.name,
      family: ObjectFamily.artificialSatellite,
      kind: kind,
      sourceId: id,
      matchedText: 'NORAD ${entry.number}',
      namespace: AliasNamespace.norad,
      provenance: 'Active satellites on this device',
    );
  }
}
