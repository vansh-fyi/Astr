import 'dart:collection';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/object_id.dart';
import 'catalogue_recents_store.dart';

/// What one attempt to retain a fetched or calculated payload did.
///
/// Whatever the outcome, the caller still holds the result it just produced and
/// shows it: retention is only about whether a later screen may reuse it.
enum RetainOutcome {
  /// The payload is on disk under its owner.
  retained,

  /// The ownership token was revoked (the object was evicted, merged or
  /// reopened under a new token) before the commit's turn. Nothing was written.
  notOwner,

  /// The inputs the work read are no longer the current inputs. Nothing was
  /// written.
  inputsChanged,

  /// The key or the payload is not something the cache stores.
  invalid,

  /// The entry alone is larger than the owner's byte budget, so it is
  /// quarantined from retention: the caller's result is unaffected and what was
  /// already retained is untouched.
  tooLarge,

  /// The calculation covers a longer interval than the interval budget allows,
  /// so it is quarantined from retention in the same way.
  intervalTooLong,

  /// The write failed. The previous state is unchanged.
  storageFailed,
}

/// What a fetched or orbit payload was fetched from, and which version of it.
///
/// A payload is reused only when every part matches exactly. A newer release,
/// solution or schema for the same [kind] and [source] replaces the older one;
/// the two are never combined.
final class FetchedPayloadKey extends Equatable {
  const FetchedPayloadKey._(
      this.kind, this.source, this.release, this.solution, this.schema);

  /// The key, or null when a part is empty or contains `|` or a control
  /// character (the separator of [wire]).
  static FetchedPayloadKey? tryCreate({
    required String kind,
    required String source,
    required String release,
    required String solution,
    required String schema,
  }) {
    for (final String part in <String>[
      kind,
      source,
      release,
      solution,
      schema
    ]) {
      if (!_isPart(part)) return null;
    }
    return FetchedPayloadKey._(kind, source, release, solution, schema);
  }

  /// The key a [wire] string names, or null.
  static FetchedPayloadKey? tryParse(String wire) {
    final List<String> parts = wire.split('|');
    if (parts.length != 5) return null;
    return tryCreate(
      kind: parts[0],
      source: parts[1],
      release: parts[2],
      solution: parts[3],
      schema: parts[4],
    );
  }

  /// `detail` or `orbit`.
  final String kind;

  /// The provider the payload came from.
  final String source;

  /// The provider release or catalogue release it belongs to.
  final String release;

  /// The source solution or object revision the payload describes.
  final String solution;

  /// The encoding version of the stored payload.
  final String schema;

  /// What a newer payload replaces.
  String get slot => '$kind|$source';

  /// The exact identity compared on a read.
  String get wire => '$slot|$release|$solution|$schema';

  @override
  List<Object?> get props => <Object?>[kind, source, release, solution, schema];
}

/// The exact inputs a retained calculation was made from.
///
/// Reuse needs every part to match: the model, the source solution, the
/// observer's coordinates and elevation, the observing context, and the UTC
/// interval. A changed observer, solution or release is a different key, so
/// scientific validity is decided by the caller and never by retention.
final class CalculationKey extends Equatable {
  const CalculationKey._(
      this.model,
      this.solution,
      this.latitude,
      this.longitude,
      this.elevationMeters,
      this.context,
      this.startUtc,
      this.endUtc);

  /// The key, or null when a text part is empty or contains `|` or a control
  /// character, a number is not finite or the observer is off the globe, or the
  /// interval is not a non-empty UTC range.
  static CalculationKey? tryCreate({
    required String model,
    required String solution,
    required double latitude,
    required double longitude,
    required double elevationMeters,
    required String context,
    required DateTime startUtc,
    required DateTime endUtc,
  }) {
    if (!_isPart(model) || !_isPart(solution) || !_isPart(context)) {
      return null;
    }
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        !elevationMeters.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }
    if (!startUtc.isUtc || !endUtc.isUtc || !startUtc.isBefore(endUtc)) {
      return null;
    }
    return CalculationKey._(model, solution, latitude, longitude,
        elevationMeters, context, startUtc, endUtc);
  }

  /// The algorithm or model version.
  final String model;

  /// The input solution hashes the calculation read.
  final String solution;
  final double latitude;
  final double longitude;
  final double elevationMeters;

  /// The observing context (zone, height source and the like) outside the
  /// numbers above.
  final String context;
  final DateTime startUtc;
  final DateTime endUtc;

  /// How long the calculated interval is.
  Duration get interval => endUtc.difference(startUtc);

  /// The exact identity compared on a read.
  String get wire => 'calc|$model|$solution|$latitude|$longitude|'
      '$elevationMeters|$context|${startUtc.microsecondsSinceEpoch}|'
      '${endUtc.microsecondsSinceEpoch}';

  @override
  List<Object?> get props => <Object?>[
        model,
        solution,
        latitude,
        longitude,
        elevationMeters,
        context,
        startUtc,
        endUtc
      ];
}

bool _isPart(String text) =>
    text.isNotEmpty && !text.runes.any((int c) => c == 0x7C || c < 0x20);

/// One stored payload and when it was last written.
final class _Entry {
  const _Entry(
      {required this.key,
      required this.slot,
      required this.stamp,
      required this.data});

  final String key;

  /// What a newer entry replaces; equal to [key] when nothing is replaced.
  final String slot;
  final int stamp;
  final String data;

  /// The encoded bytes this entry counts against its owner's budget: its key
  /// and its payload.
  int get bytes => utf8.encode(key).length + utf8.encode(data).length;

  _Entry touched(int value) =>
      _Entry(key: key, slot: slot, stamp: value, data: data);
}

/// Everything one owner keeps in one payload box, as one Hive value.
///
/// One value per owner and generation means a restart sees an owner's payloads
/// all or none, and deleting an owner is one key.
final class _OwnerRecord {
  const _OwnerRecord(this.entries, this.next);

  static const _OwnerRecord empty = _OwnerRecord(<_Entry>[], 1);
  static const int schemaVersion = 1;

  final List<_Entry> entries;

  /// The next write stamp. Only grows, so the least recently used entry is
  /// always the one with the lowest stamp.
  final int next;

  /// A stored record, or [empty] for anything that is not exactly a valid one.
  /// A damaged record is replaced by the next write; it is never offered.
  static _OwnerRecord decode(String? text) {
    if (text == null) return empty;
    try {
      final Object? json = jsonDecode(text);
      if (json is! Map<String, Object?> ||
          json.length != 3 ||
          json['v'] != schemaVersion) return empty;
      final Object? next = json['n'];
      final Object? raw = json['e'];
      if (next is! int || next < 1 || raw is! List<Object?>) return empty;
      final List<_Entry> entries = <_Entry>[];
      final Set<String> keys = <String>{};
      for (final Object? item in raw) {
        if (item is! Map<String, Object?> || item.length != 4) return empty;
        final Object? key = item['k'];
        final Object? slot = item['l'];
        final Object? stamp = item['s'];
        final Object? data = item['d'];
        if (key is! String ||
            slot is! String ||
            stamp is! int ||
            stamp < 1 ||
            stamp >= next ||
            data is! String ||
            !keys.add(key)) {
          return empty;
        }
        entries.add(_Entry(key: key, slot: slot, stamp: stamp, data: data));
      }
      return _OwnerRecord(entries, next);
    } on FormatException {
      return empty;
    }
  }

  String encode() => jsonEncode(<String, Object?>{
        'v': schemaVersion,
        'n': next,
        'e': <Object?>[
          for (final _Entry entry in entries)
            <String, Object?>{
              'k': entry.key,
              'l': entry.slot,
              's': entry.stamp,
              'd': entry.data
            }
        ],
      });

  _Entry? find(String key) {
    for (final _Entry entry in entries) {
      if (entry.key == key) return entry;
    }
    return null;
  }
}

/// Retained fetched, orbit and calculated payloads, owned by Recents.
///
/// What it keeps is bounded per owner (see [CatalogueLimits], provisional and
/// unmeasured): a total of encoded bytes, a number of calculation entries and a
/// calculation interval. A payload that is over a bound is quarantined from
/// retention and the caller's own result is unaffected.
///
/// Nothing here is stored for an object that is not one of the newest 40
/// distinct opened objects. A payload lives under the object's canonical ID and
/// the ownership generation the Recents ledger gave it, in one of two disposable
/// boxes (fetched and orbit payloads, calculations). The generation is a ticket
/// the caller captures when its work starts. At commit, inside the same
/// serialized writer that revokes ownership, the cache checks that the ticket is
/// still the object's current token and, for a calculation, that the inputs the
/// work read are still the current inputs. A late fetch or calculation for an
/// object that was evicted, or evicted and reopened under a new token, therefore
/// writes nothing and is invisible to both tokens.
///
/// Eviction (and a merge, split or retirement) is the ledger's: it revokes the
/// token first and then deletes the old generation's records from both boxes. A
/// leftover that could not be deleted is hidden by the token check and removed
/// when the store next opens. Bundled data, installed catalogue releases, the
/// identity notes that keep discoverability, weather, air quality, saved
/// locations and Sky Map state are not touched here.
final class CatalogueOwnedCache {
  /// [fetchedBox] and [calculationBox] must be the boxes [store] was opened
  /// with, so that eviction removes what this cache wrote.
  CatalogueOwnedCache(
      {required CatalogueRecentsStore store,
      required Box<String> fetchedBox,
      required Box<String> calculationBox})
      : _store = store,
        _fetched = fetchedBox,
        _calculations = calculationBox;

  final CatalogueRecentsStore _store;
  final Box<String> _fetched;
  final Box<String> _calculations;
  int _quarantined = 0;

  /// How many payloads were kept out of retention for being over budget.
  int get quarantinedCount => _quarantined;

  /// The ticket to capture when work for [token]'s object starts, or null when
  /// the object is not a recent and nothing it produces may be retained.
  OwnershipToken? ticketFor(OwnershipToken? token) =>
      token != null && _store.isCurrent(token) ? token : null;

  /// Retains a fetched or orbit payload under [ticket].
  ///
  /// An owner keeps at most [CatalogueLimits.ownedFetchedMaxBytes] of keys and
  /// payloads together. A payload that would go over it makes room by dropping
  /// the least recently written fragments of the same owner; one that is over
  /// the budget on its own is quarantined ([RetainOutcome.tooLarge]) and nothing
  /// already retained changes.
  ///
  /// A slot is replaced in arrival order, so a request for an older release or
  /// solution that finishes after a newer one was retained would overwrite it.
  /// [inputsCurrent] is asked inside the serialized commit and must say whether
  /// the release and solution [key] names are still the current ones; false, or
  /// throwing, refuses the write with [RetainOutcome.inputsChanged].
  Future<RetainOutcome> putFetched(
          OwnershipToken ticket, FetchedPayloadKey key, String data,
          {bool Function()? inputsCurrent}) =>
      _put(_fetched, ticket, key.wire, key.slot, data,
          maxBytes: CatalogueLimits.ownedFetchedMaxBytes,
          inputsCurrent: inputsCurrent);

  /// The fetched payload stored for exactly [key], or null when the ticket was
  /// revoked or nothing matching is stored.
  String? readFetched(OwnershipToken ticket, FetchedPayloadKey key) =>
      _read(_fetched, ticket, key.wire)?.data;

  /// The one fetched payload of [kind] from [source], with the key it was
  /// stored under, or null when the ticket was revoked or none is stored. Both
  /// come from the same record, for a reader that cannot know the release and
  /// solution in advance and checks them itself.
  ({FetchedPayloadKey key, String data})? readFetchedSlot(OwnershipToken ticket,
      {required String kind, required String source}) {
    if (!_store.isCurrent(ticket)) return null;
    final _OwnerRecord record = _OwnerRecord.decode(
        _fetched.get(CatalogueRecentsStore.payloadKeyFor(ticket)));
    for (final _Entry entry in record.entries) {
      if (entry.slot != '$kind|$source') continue;
      final FetchedPayloadKey? key = FetchedPayloadKey.tryParse(entry.key);
      if (key == null || key.slot != entry.slot) return null;
      return (key: key, data: entry.data);
    }
    return null;
  }

  /// Drops the fetched payload of [kind] from [source], for one the provider
  /// has withdrawn. False when nothing was dropped: the ticket was revoked,
  /// [inputsCurrent] said no inside the commit, none was stored or the write
  /// failed.
  Future<bool> removeFetched(OwnershipToken ticket,
      {required String kind,
      required String source,
      bool Function()? inputsCurrent}) async {
    try {
      return await _store.runOwned<bool>(ticket, () async {
            if (inputsCurrent != null && !inputsCurrent()) return false;
            final String owner = CatalogueRecentsStore.payloadKeyFor(ticket);
            final _OwnerRecord before =
                _OwnerRecord.decode(_fetched.get(owner));
            final List<_Entry> entries = <_Entry>[
              for (final _Entry entry in before.entries)
                if (entry.slot != '$kind|$source') entry,
            ];
            if (entries.length == before.entries.length) return false;
            await _fetched.put(
                owner, _OwnerRecord(entries, before.next).encode());
            return true;
          }) ??
          false;
    } on Object {
      return false;
    }
  }

  /// Retains a calculated payload under [ticket].
  ///
  /// An owner keeps at most [CatalogueLimits.calculationMaxEntries] calculations
  /// and [CatalogueLimits.ownedCalculationMaxBytes] of keys and payloads
  /// together, dropping the least recently used first. A calculation over
  /// [CatalogueLimits.calculationMaxIntervalHours] of elapsed time, or one that
  /// is over the byte budget on its own, is quarantined and nothing already
  /// retained changes.
  ///
  /// [inputsCurrent] is asked inside the serialized commit and must say whether
  /// the observer, solution and release the work read are still the current
  /// ones. It throwing counts as no.
  Future<RetainOutcome> putCalculation(
          OwnershipToken ticket, CalculationKey key, String data,
          {bool Function()? inputsCurrent}) =>
      _put(_calculations, ticket, key.wire, key.wire, data,
          maxBytes: CatalogueLimits.ownedCalculationMaxBytes,
          maxEntries: CatalogueLimits.calculationMaxEntries,
          interval: key.interval,
          inputsCurrent: inputsCurrent);

  /// The calculation stored for exactly [key], or null. A hit makes it the
  /// most recently used of its owner's calculations.
  Future<String?> readCalculation(
      OwnershipToken ticket, CalculationKey key) async {
    if (!_store.isCurrent(ticket)) return null;
    try {
      return await _store.runOwned<String?>(ticket, () async {
        final String owner = CatalogueRecentsStore.payloadKeyFor(ticket);
        final _OwnerRecord record =
            _OwnerRecord.decode(_calculations.get(owner));
        final _Entry? entry = record.find(key.wire);
        if (entry == null) return null;
        if (record.entries.any((_Entry other) => other.stamp > entry.stamp)) {
          final List<_Entry> entries = <_Entry>[
            for (final _Entry other in record.entries)
              if (other.key == entry.key) entry.touched(record.next) else other,
          ];
          try {
            await _calculations.put(
                owner, _OwnerRecord(entries, record.next + 1).encode());
          } on Object {
            // The value is still good; only its place in the order is not kept.
          }
        }
        return entry.data;
      });
    } on Object {
      return null;
    }
  }

  _Entry? _read(Box<String> box, OwnershipToken ticket, String key) {
    if (!_store.isCurrent(ticket)) return null;
    return _OwnerRecord.decode(
            box.get(CatalogueRecentsStore.payloadKeyFor(ticket)))
        .find(key);
  }

  Future<RetainOutcome> _put(Box<String> box, OwnershipToken ticket, String key,
      String slot, String data,
      {required int maxBytes,
      int? maxEntries,
      Duration? interval,
      bool Function()? inputsCurrent}) async {
    try {
      final RetainOutcome? outcome =
          await _store.runOwned<RetainOutcome>(ticket, () async {
        if (inputsCurrent != null) {
          bool current;
          try {
            current = inputsCurrent();
          } on Object {
            current = false;
          }
          if (!current) return RetainOutcome.inputsChanged;
        }
        if (interval != null &&
            interval >
                const Duration(
                    hours: CatalogueLimits.calculationMaxIntervalHours)) {
          _quarantined++;
          return RetainOutcome.intervalTooLong;
        }
        final String owner = CatalogueRecentsStore.payloadKeyFor(ticket);
        final _OwnerRecord before = _OwnerRecord.decode(box.get(owner));
        final _Entry added =
            _Entry(key: key, slot: slot, stamp: before.next, data: data);
        if (added.bytes > maxBytes) {
          _quarantined++;
          return RetainOutcome.tooLarge;
        }
        // An overwritten value is replaced, so it is counted once.
        final List<_Entry> entries = <_Entry>[
          for (final _Entry entry in before.entries)
            if (entry.slot != slot) entry,
        ]..sort((_Entry a, _Entry b) => a.stamp.compareTo(b.stamp));
        int total = added.bytes +
            entries.fold<int>(0, (int a, _Entry e) => a + e.bytes);
        while (entries.isNotEmpty &&
            (total > maxBytes ||
                (maxEntries != null && entries.length + 1 > maxEntries))) {
          total -= entries.removeAt(0).bytes;
        }
        entries.add(added);
        try {
          await box.put(owner, _OwnerRecord(entries, before.next + 1).encode());
        } on Object {
          return RetainOutcome.storageFailed;
        }
        return RetainOutcome.retained;
      });
      return outcome ?? RetainOutcome.notOwner;
    } on Object {
      return RetainOutcome.storageFailed;
    }
  }
}

/// What the transient query cache did with one response.
enum QueryCacheOutcome {
  /// The response is cached.
  stored,

  /// The index or source version changed since the request began, so the answer
  /// belongs to a past generation and was not cached.
  staleGeneration,

  /// The answer was incomplete, truncated or a failure. These are never cached:
  /// they could later read as a successful empty result.
  notCacheable,

  /// The encoded response is over the byte budget.
  tooLarge,

  /// The response lists more metadata candidates than the budget allows.
  tooManyCandidates,
}

/// What one cached query answered: the source and release, the query mode, the
/// object family and alias namespace it was limited to, the normalised term and
/// the page cursor. Two queries share an entry only when every part is equal.
final class QueryCacheKey extends Equatable {
  const QueryCacheKey._(this.source, this.release, this.mode, this.family,
      this.namespace, this.term, this.cursor);

  /// The key, or null when a required part is empty or any part contains `|` or
  /// a control character.
  static QueryCacheKey? tryCreate({
    required String source,
    required String release,
    required String mode,
    required String term,
    String? family,
    String? namespace,
    String? cursor,
  }) {
    for (final String part in <String>[source, release, mode, term]) {
      if (!_isPart(part)) return null;
    }
    for (final String? part in <String?>[family, namespace, cursor]) {
      if (part != null && part.isNotEmpty && !_isPart(part)) return null;
    }
    return QueryCacheKey._(source, release, mode, family ?? '', namespace ?? '',
        term, cursor ?? '');
  }

  final String source;
  final String release;
  final String mode;
  final String family;
  final String namespace;
  final String term;
  final String cursor;

  @override
  List<Object?> get props =>
      <Object?>[source, release, mode, family, namespace, term, cursor];
}

/// One candidate's metadata in a cached query response.
final class QueryCandidate extends Equatable {
  const QueryCandidate(this.id, this.name);

  final ObjectId id;
  final String name;

  @override
  List<Object?> get props => <Object?>[id, name];
}

/// A search response as the cache sees it: candidate metadata and whether the
/// answer was whole. A response that is not [complete], is [truncated] or
/// [failed] is never cached.
final class QueryResponse extends Equatable {
  const QueryResponse(this.candidates,
      {this.complete = true, this.truncated = false, this.failed = false});

  final List<QueryCandidate> candidates;
  final bool complete;
  final bool truncated;
  final bool failed;

  /// Whether the answer may be cached at all, whatever its size.
  bool get cacheable => complete && !truncated && !failed;

  /// The encoded size the byte budget counts: the UTF-8 bytes of the candidates
  /// as stored.
  int get encodedBytes => utf8
      .encode(jsonEncode(<Object?>[
        for (final QueryCandidate c in candidates)
          <String, String>{'i': c.id.value, 'n': c.name}
      ]))
      .length;

  @override
  List<Object?> get props => <Object?>[candidates, complete, truncated, failed];
}

/// A small, bounded, in-memory cache of recent search responses.
///
/// It is transient and disposable: nothing is persisted, and it never holds
/// the index itself, only the metadata of the candidates one query returned.
/// It keeps at most [CatalogueLimits.queryCacheMaxEntries] responses of at most
/// [CatalogueLimits.queryResponseMaxBytes] bytes and
/// [CatalogueLimits.queryResponseMaxCandidates] candidates each, serves one for
/// [CatalogueLimits.queryResponseTtlSeconds] seconds, and drops the least
/// recently used first. A response that was incomplete, truncated or a failure
/// is never kept, so it cannot later read as a successful miss.
///
/// A request captures [begin]'s generation before it starts. A change of source
/// or release, or [clear], starts a new generation, so an answer that was still
/// on its way for the old one is refused instead of overwriting the current one.
final class CatalogueQueryCache {
  CatalogueQueryCache({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final LinkedHashMap<QueryCacheKey, (QueryResponse, DateTime)> _entries =
      LinkedHashMap<QueryCacheKey, (QueryResponse, DateTime)>();
  int _generation = 1;
  String? _source;
  String? _release;

  /// The current request generation.
  int get generation => _generation;

  /// How many responses are held.
  int get length => _entries.length;

  /// The generation to capture when a request starts.
  int begin() => _generation;

  /// Caches [response] for [key] if [requestGeneration] is still current.
  QueryCacheOutcome put(
      int requestGeneration, QueryCacheKey key, QueryResponse response) {
    if (requestGeneration != _generation)
      return QueryCacheOutcome.staleGeneration;
    if (!response.cacheable) return QueryCacheOutcome.notCacheable;
    if (response.candidates.length >
        CatalogueLimits.queryResponseMaxCandidates) {
      return QueryCacheOutcome.tooManyCandidates;
    }
    if (response.encodedBytes > CatalogueLimits.queryResponseMaxBytes) {
      return QueryCacheOutcome.tooLarge;
    }
    _entries.remove(key);
    _entries[key] = (response, _now());
    while (_entries.length > CatalogueLimits.queryCacheMaxEntries) {
      _entries.remove(_entries.keys.first);
    }
    return QueryCacheOutcome.stored;
  }

  /// The cached response for [key], or null. A hit is a use; an expired
  /// response is dropped and not served.
  QueryResponse? get(QueryCacheKey key) {
    final (QueryResponse, DateTime)? held = _entries.remove(key);
    if (held == null) return null;
    final Duration age = _now().difference(held.$2);
    if (age >=
        const Duration(seconds: CatalogueLimits.queryResponseTtlSeconds)) {
      return null;
    }
    _entries[key] = held;
    return held.$1;
  }

  /// Drops everything when the source or release differs from the last one
  /// seen, and starts a new generation. The same version changes nothing.
  void setVersion(String source, String release) {
    if (source == _source && release == _release) return;
    _source = source;
    _release = release;
    clear();
  }

  /// Drops everything and starts a new generation.
  void clear() {
    _entries.clear();
    _generation++;
  }

  /// Removes every cached response that lists [id]; returns how many. The
  /// installed index and the identity notes are not touched.
  int stripObject(ObjectId id) {
    final List<QueryCacheKey> stale = <QueryCacheKey>[
      for (final MapEntry<QueryCacheKey, (QueryResponse, DateTime)> entry
          in _entries.entries)
        if (entry.value.$1.candidates.any((QueryCandidate c) => c.id == id))
          entry.key,
    ];
    stale.forEach(_entries.remove);
    return stale.length;
  }
}
