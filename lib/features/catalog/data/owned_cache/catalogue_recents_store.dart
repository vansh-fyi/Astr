import 'dart:async';
import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:hive_ce/hive.dart';

import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/identity_record.dart';
import '../../domain/identity/identity_redirects.dart';
import '../../domain/identity/object_id.dart';

/// Proof that one opened object still owns its disposable payloads.
///
/// A token names the object and the generation the ledger gave it when it was
/// first opened or opened again after eviction. Every write checks it inside
/// the single writer, so a fetch or calculation that began while the object was
/// a recent cannot land after the object was evicted (docs/runtime-contracts.md,
/// "Cache ownership").
final class OwnershipToken extends Equatable {
  const OwnershipToken(this.id, this.generation);

  final ObjectId id;
  final int generation;

  @override
  List<Object?> get props => <Object?>[id, generation];
}

/// What one explicit detail visit did to the Recents ledger.
sealed class RecentsVisitOutcome {
  const RecentsVisitOutcome();
}

/// The visit is in the ledger, which is already on disk.
final class RecentsVisited extends RecentsVisitOutcome {
  const RecentsVisited(
      {required this.token, required this.promoted, this.evicted});

  /// The object's current ownership token; unchanged when it was already a recent.
  final OwnershipToken token;

  /// The object was already a recent and only moved up.
  final bool promoted;

  /// The oldest recent this visit pushed out, when the ledger was full.
  final ObjectId? evicted;
}

/// The ledger is full and this visit is older than every recent in it, so it
/// would be the one evicted at once. Nothing was written.
final class RecentsNotRetained extends RecentsVisitOutcome {
  const RecentsNotRetained();
}

/// The ledger could not be written. Nothing changed in memory either, so the
/// order the person sees is still the order on disk.
final class RecentsWriteFailed extends RecentsVisitOutcome {
  const RecentsWriteFailed(this.error);

  final Object error;
}

/// What [CatalogueRecentsStore.applyRedirects] changed.
final class RecentsRedirectReport extends Equatable {
  const RecentsRedirectReport(
      {this.merged = const <ObjectId, ObjectId>{},
      this.dropped = const <ObjectId>[]});

  /// Each merged identity and the survivor it now stands for.
  final Map<ObjectId, ObjectId> merged;

  /// Identities removed from Recents because they resolve to no single object.
  final List<ObjectId> dropped;

  @override
  List<Object?> get props => <Object?>[merged, dropped];
}

/// How one identity note write ended.
enum NoteWriteOutcome {
  /// The note is on disk.
  stored,

  /// The container is full of notes a saved reference points at, so nothing was
  /// written and nothing was evicted.
  overflow,

  /// The record was refused or the write failed; nothing changed.
  failed,
}

/// The per-device container of identity notes (docs/catalogue-spec.md,
/// "Identity record").
///
/// A note is the five-key [IdentityRecord]: it outlives eviction of an object's
/// payloads and lets a recent or saved object keep its name offline. The
/// container holds at most [cap] notes (1,000 by default). A write that needs
/// room evicts the least recently written note that no saved reference points
/// at. When every note is protected the write is refused and counted
/// ([overflowCount]); nothing is evicted and nothing is written, so a saved
/// reference never loses its note to make room for a new visit.
///
/// Notes and their write order are kept in one box. A note and the order that
/// lists it are written in one batch, so a restart finds a note either with its
/// order entry or not at all; a note without an entry can only be the leftover
/// of an interrupted eviction and is removed when the container opens. Keys
/// that are not note owners are never touched.
final class CatalogueIdentityNotes {
  CatalogueIdentityNotes._({
    required Box<String> box,
    required Set<ObjectId> Function() protectedIds,
    required this.cap,
    required Map<String, IdentityRecord> records,
    required List<String> order,
  })  : _box = box,
        _protectedIds = protectedIds,
        _records = records,
        _order = order;

  /// Reads the notes already in the open [box]. A damaged note, a note outside
  /// the recorded order and an order entry with no note are repaired in memory
  /// at once and on disk through the writer; nothing else in the box changes.
  factory CatalogueIdentityNotes.open({
    required Box<String> box,
    Set<ObjectId> Function()? protectedIds,
    int cap = CatalogueLimits.identityRecordContainerCap,
  }) {
    final Map<String, IdentityRecord> records = <String, IdentityRecord>{};
    final List<String> damaged = <String>[];
    for (final dynamic key in box.keys) {
      if (key is! String || ObjectId.tryParse(key) == null) continue;
      final IdentityRecord? record = _decode(box.get(key), key);
      if (record == null) {
        damaged.add(key);
      } else {
        records[key] = record;
      }
    }
    final List<String> stored = _decodeOrder(box.get(orderKey));
    final List<String> order = <String>[
      for (final String key in stored)
        if (records.containsKey(key)) key
    ];
    final List<String> leftovers = <String>[
      for (final String key in records.keys)
        if (!order.contains(key)) key
    ];
    for (final String key in leftovers) {
      records.remove(key);
    }
    final CatalogueIdentityNotes notes = CatalogueIdentityNotes._(
      box: box,
      protectedIds: protectedIds ?? () => const <ObjectId>{},
      cap: cap,
      records: records,
      order: order,
    );
    final List<String> removals = <String>[...damaged, ...leftovers];
    if (removals.isNotEmpty || order.length != stored.length) {
      notes._enqueue(() async {
        try {
          await box.put(orderKey, jsonEncode(order));
          await box.deleteAll(removals);
        } on Object {
          // The next open finds the same repairs to make.
        }
      });
    }
    return notes;
  }

  /// Hive key of the write-order record inside the notes box.
  static const String orderKey = '_order';

  /// Most notes the container holds.
  final int cap;

  final Box<String> _box;
  final Set<ObjectId> Function() _protectedIds;
  final Map<String, IdentityRecord> _records;
  List<String> _order;
  int _overflows = 0;
  Future<void> _tail = Future<void>.value();

  /// How many writes were refused because every note was protected.
  int get overflowCount => _overflows;

  /// Note owners, least recently written first.
  List<ObjectId> get writeOrder => List<ObjectId>.unmodifiable(
      <ObjectId>[for (final String key in _order) ObjectId.parse(key)]);

  /// Stores [record] as the newest write for its object.
  Future<NoteWriteOutcome> write(IdentityRecord record) =>
      _enqueue<NoteWriteOutcome>(() => _write(record));

  /// The note that already lists [alias], or else the one [create] builds,
  /// stored. Looking and writing share one turn of the writer, so two callers
  /// can never bind one alias to two identities. The record is null when
  /// nothing durable holds the alias.
  Future<({IdentityRecord? record, NoteWriteOutcome outcome})> readOrBind({
    required IdentityAlias alias,
    required IdentityRecord? Function() create,
  }) =>
      _enqueue<({IdentityRecord? record, NoteWriteOutcome outcome})>(() async {
        final IdentityRecord? held = readByAlias(alias);
        if (held != null) {
          return (record: held, outcome: NoteWriteOutcome.stored);
        }
        final IdentityRecord? record = create();
        if (record == null) {
          return (record: null, outcome: NoteWriteOutcome.failed);
        }
        final NoteWriteOutcome outcome = await _write(record);
        return (
          record: outcome == NoteWriteOutcome.stored ? record : null,
          outcome: outcome
        );
      });

  /// The most recently written note that lists exactly [alias], or null.
  IdentityRecord? readByAlias(IdentityAlias alias) {
    for (final String key in _order.reversed) {
      final IdentityRecord? record = _records[key];
      if (record != null && record.aliases.contains(alias)) return record;
    }
    return null;
  }

  /// One write; only ever runs inside the writer.
  Future<NoteWriteOutcome> _write(IdentityRecord record) async {
    final String key = record.id.value;
    final List<String> order = <String>[..._order]..remove(key);
    final List<String> evicted = <String>[];
    if (!_records.containsKey(key)) {
      final Set<ObjectId> protect;
      try {
        protect = _protectedIds();
      } on Object {
        // Without knowing what is protected nothing may be evicted.
        return NoteWriteOutcome.failed;
      }
      int count = _records.length;
      while (count >= cap) {
        final String? victim = _oldestUnprotected(order, protect);
        if (victim == null) {
          _overflows++;
          return NoteWriteOutcome.overflow;
        }
        order.remove(victim);
        evicted.add(victim);
        count--;
      }
    }
    order.add(key);
    try {
      await _box.putAll(<String, String>{
        key: jsonEncode(record.toJson()),
        orderKey: jsonEncode(order)
      });
    } on Object {
      return NoteWriteOutcome.failed;
    }
    _records[key] = record;
    for (final String victim in evicted) {
      _records.remove(victim);
    }
    _order = order;
    try {
      await _box.deleteAll(evicted);
    } on Object {
      // An unlisted note is removed the next time the container opens.
    }
    return NoteWriteOutcome.stored;
  }

  /// The validated note for [id] exactly as stored, or null.
  IdentityRecord? read(ObjectId id) => _records[id.value];

  /// What the note for [id] means now: rewritten to a merge survivor, kept for a
  /// split, kept and marked for a retirement, or unreadable. Null when there is
  /// no note. The stored note itself is not changed.
  IdentityRecordReadResult? readResolved(
      ObjectId id, IdentityRecordResolver resolver) {
    final IdentityRecord? record = _records[id.value];
    return record == null ? null : resolver.read(record);
  }

  /// Completes when every write queued so far has finished.
  Future<void> flush() => _tail;

  static String? _oldestUnprotected(List<String> order, Set<ObjectId> protect) {
    for (final String key in order) {
      if (!protect.contains(ObjectId.parse(key))) return key;
    }
    return null;
  }

  static IdentityRecord? _decode(String? text, String key) {
    if (text == null) return null;
    try {
      final IdentityRecord? record = IdentityRecord.fromJson(jsonDecode(text));
      return record != null && record.id.value == key ? record : null;
    } on FormatException {
      return null;
    }
  }

  static List<String> _decodeOrder(String? text) {
    if (text == null) return <String>[];
    try {
      final Object? json = jsonDecode(text);
      if (json is! List<Object?>) return <String>[];
      final List<String> order = <String>[];
      for (final Object? entry in json) {
        if (entry is String &&
            ObjectId.tryParse(entry) != null &&
            !order.contains(entry)) order.add(entry);
      }
      return order;
    } on FormatException {
      return <String>[];
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final Completer<T> done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        done.complete(await action());
      } on Object catch (error, stack) {
        done.completeError(error, stack);
      }
    });
    return done.future;
  }
}

/// The ordered ownership ledger of the 40 newest distinct opened objects.
///
/// One record holds the schema, the order (newest first), each object's current
/// generation, the visit sequence each object was last opened at, and a
/// monotonically increasing allocator. It is written as a single Hive value, so
/// a restart sees either the old ledger or the new one.
final class _Ledger {
  const _Ledger(
      {required this.order,
      required this.generations,
      required this.sequences,
      required this.next});

  static const _Ledger empty = _Ledger(
      order: <String>[],
      generations: <String, int>{},
      sequences: <String, int>{},
      next: 1);

  static const int schemaVersion = 1;
  static const Set<String> _keys = <String>{'v', 'order', 'gens', 'at', 'next'};

  /// Canonical ID text, newest visit first.
  final List<String> order;

  /// ID text to the generation that owns its payloads.
  final Map<String, int> generations;

  /// ID text to the visit sequence it was last opened at.
  final Map<String, int> sequences;

  /// The next generation to hand out. Never reused, so a late writer holding an
  /// old generation can never match a new owner.
  final int next;

  /// Reads a stored ledger, or null for anything that is not exactly a valid one.
  static _Ledger? decode(String? text) {
    if (text == null) return null;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, Object?> ||
        json.length != _keys.length ||
        !_keys.every(json.containsKey)) return null;
    if (json['v'] != schemaVersion) return null;
    final Object? rawOrder = json['order'];
    final Object? rawGens = json['gens'];
    final Object? rawAt = json['at'];
    final Object? rawNext = json['next'];
    if (rawOrder is! List<Object?> ||
        rawGens is! Map<String, Object?> ||
        rawAt is! Map<String, Object?> ||
        rawNext is! int) {
      return null;
    }
    if (rawNext < 1 || rawOrder.length > CatalogueLimits.recentsCap)
      return null;
    final List<String> order = <String>[];
    for (final Object? entry in rawOrder) {
      if (entry is! String ||
          ObjectId.tryParse(entry) == null ||
          order.contains(entry)) return null;
      order.add(entry);
    }
    if (rawGens.length != order.length || rawAt.length != order.length)
      return null;
    final Map<String, int> generations = <String, int>{};
    final Map<String, int> sequences = <String, int>{};
    for (final String key in order) {
      final Object? generation = rawGens[key];
      final Object? sequence = rawAt[key];
      if (generation is! int ||
          sequence is! int ||
          generation < 1 ||
          generation >= rawNext ||
          sequence < 1) return null;
      generations[key] = generation;
      sequences[key] = sequence;
    }
    if (sequences.values.toSet().length != order.length) return null;
    final _Ledger ledger = _Ledger(
        order: order,
        generations: generations,
        sequences: sequences,
        next: rawNext);
    // The stored order must be the order the sequences give, or the record was edited by hand.
    if (!_sameOrder(ledger.sortedKeys(), order)) return null;
    return ledger;
  }

  static bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Keys by newest sequence first.
  List<String> sortedKeys() => sortByNewest(sequences);

  static List<String> sortByNewest(Map<String, int> sequences) =>
      sequences.keys.toList()
        ..sort((String a, String b) => sequences[b]!.compareTo(sequences[a]!));

  _Ledger withNext(int value) => _Ledger(
      order: order,
      generations: generations,
      sequences: sequences,
      next: value);

  String encode() => jsonEncode(<String, Object?>{
        'v': schemaVersion,
        'order': order,
        'gens': generations,
        'at': sequences,
        'next': next,
      });
}

/// The persistent owner of Recents order and per-object payload ownership.
///
/// Opening an identified object's detail is the only thing that counts as a
/// visit. Popular is not stored here: it is derived from the bundled catalogue,
/// so it survives a restart and works offline whatever the ledger holds.
///
/// All writes go through one serial writer. The ledger is written to disk
/// first; only then are memory and listeners updated and evicted payloads
/// removed, so an interrupted run leaves a ledger the next open can trust.
final class CatalogueRecentsStore {
  CatalogueRecentsStore._({
    required Box<String> ledgerBox,
    required Box<String> payloadBox,
    required Box<String>? calculationBox,
    required _Ledger ledger,
  })  : _ledgerBox = ledgerBox,
        _payloadBox = payloadBox,
        _calculationBox = calculationBox,
        _ledger = ledger,
        _sequence = ledger.sequences.values
            .fold<int>(0, (int a, int b) => a > b ? a : b);

  /// Reads the ledger from the already open [ledgerBox] and reconciles the
  /// payloads against it.
  ///
  /// [payloadBox] holds fetched and orbit payloads; the optional
  /// [calculationBox] holds retained calculations. Both are disposable, keyed by
  /// owner and generation, and owned by this ledger.
  ///
  /// An absent, legacy or damaged ledger opens empty; stored data never makes
  /// this throw. A payload whose owner and generation the ledger does not list
  /// is the leftover of an eviction that was interrupted, or of a ledger that
  /// could not be read, so it is removed (through the writer) and the allocator
  /// starts above its generation: a late writer holding that generation can
  /// never match a new owner. Keys that are not payload keys are left alone.
  /// Reads check the ledger, so a leftover whose deletion failed is never
  /// offered, and the next open retries the deletion.
  factory CatalogueRecentsStore.open(
      {required Box<String> ledgerBox,
      required Box<String> payloadBox,
      Box<String>? calculationBox}) {
    final _Ledger? stored = _Ledger.decode(ledgerBox.get(ledgerKey));
    int highest = 0;
    final Map<Box<String>, List<String>> orphans = <Box<String>, List<String>>{};
    for (final Box<String> box in <Box<String>>[
      payloadBox,
      if (calculationBox != null) calculationBox
    ]) {
      for (final dynamic key in box.keys) {
        final (ObjectId, int)? owner = _parsePayloadKey(key);
        if (owner == null) continue;
        if (owner.$2 > highest) highest = owner.$2;
        if (stored?.generations[owner.$1.value] != owner.$2) {
          orphans.putIfAbsent(box, () => <String>[]).add(key as String);
        }
      }
    }
    final _Ledger base = stored ?? _Ledger.empty;
    final _Ledger ledger =
        base.next > highest ? base : base.withNext(highest + 1);
    final CatalogueRecentsStore store = CatalogueRecentsStore._(
        ledgerBox: ledgerBox,
        payloadBox: payloadBox,
        calculationBox: calculationBox,
        ledger: ledger);
    if (orphans.isNotEmpty) {
      unawaited(store._serial<void>(() async {
        for (final MapEntry<Box<String>, List<String>> leftover
            in orphans.entries) {
          try {
            await leftover.key.deleteAll(leftover.value);
          } on Object {
            // The next open finds the same orphans.
          }
        }
      }));
    }
    return store;
  }

  /// Hive key of the one ledger record.
  static const String ledgerKey = 'ledger';

  final Box<String> _ledgerBox;
  final Box<String> _payloadBox;
  final Box<String>? _calculationBox;
  _Ledger _ledger;
  int _sequence;
  Future<void> _tail = Future<void>.value();
  final StreamController<List<ObjectId>> _changes =
      StreamController<List<ObjectId>>.broadcast();
  final StreamController<ObjectId> _evictions =
      StreamController<ObjectId>.broadcast();
  bool _disposed = false;

  /// The recents, newest first, at most [CatalogueLimits.recentsCap].
  List<ObjectId> get recents => List<ObjectId>.unmodifiable(<ObjectId>[
        for (final String key in _ledger.order) ObjectId.parse(key),
      ]);

  /// Emits the new order after every change that reached disk.
  Stream<List<ObjectId>> get changes => _changes.stream;

  /// Emits each object that lost its ownership: evicted by the 41st open, merged
  /// into a survivor, split or retired. It fires after the ledger no longer
  /// lists the old token and after its payloads were removed (or their removal
  /// failed and was left to the next open), so a listener that drops its own
  /// copies, such as a memory cache or a transient query response, never sees
  /// an owner that still holds the old token.
  Stream<ObjectId> get evictions => _evictions.stream;

  /// The next visit sequence. Allocated when a route is entered, not when its
  /// object resolves, so two visits that resolve out of order still rank in the
  /// order the person opened them. It continues above every stored sequence, so
  /// it stays monotonic across restarts.
  int nextVisitSequence() => ++_sequence;

  /// The current token for [id], or null when it is not a recent.
  OwnershipToken? tokenFor(ObjectId id) {
    final int? generation = _ledger.generations[id.value];
    return generation == null ? null : OwnershipToken(id, generation);
  }

  /// Whether [token] still owns its object's payloads.
  bool isCurrent(OwnershipToken token) =>
      _ledger.generations[token.id.value] == token.generation;

  /// Records one explicit detail visit of the canonical [id] at [sequence].
  ///
  /// A recent is promoted and keeps its token; a visit with an older sequence
  /// than the one stored never demotes it. A new object takes the next
  /// generation, and the oldest recent is evicted when 40 are held.
  Future<RecentsVisitOutcome> visit(ObjectId id, {required int sequence}) =>
      _serial<RecentsVisitOutcome>(() async {
        final _Ledger current = _ledger;
        final String key = id.value;
        final int? existing = current.generations[key];
        final Map<String, int> generations =
            Map<String, int>.of(current.generations);
        final Map<String, int> sequences =
            Map<String, int>.of(current.sequences);
        int next = current.next;
        final bool known = existing != null;
        final int generation;
        if (existing != null) {
          generation = existing;
          if (sequence > sequences[key]!) sequences[key] = sequence;
        } else {
          if (current.order.length >= CatalogueLimits.recentsCap &&
              sequence < current.sequences[current.order.last]!) {
            return const RecentsNotRetained();
          }
          generation = next++;
          generations[key] = generation;
          sequences[key] = sequence;
        }
        final List<String> order = _Ledger.sortByNewest(sequences);
        String? evictedKey;
        int? evictedGeneration;
        if (order.length > CatalogueLimits.recentsCap) {
          evictedKey = order.removeLast();
          evictedGeneration = generations.remove(evictedKey);
          sequences.remove(evictedKey);
          // The allocator moves on at eviction as well, so no later owner can ever share the old number.
          next++;
        }
        final _Ledger updated = _Ledger(
            order: order,
            generations: generations,
            sequences: sequences,
            next: next);
        if (known && updated.encode() == current.encode()) {
          return RecentsVisited(
              token: OwnershipToken(id, generation), promoted: false);
        }
        try {
          await _ledgerBox.put(ledgerKey, updated.encode());
          // A failed write must leave memory exactly as it was, whatever was thrown.
        } on Object catch (error) {
          return RecentsWriteFailed(error);
        }
        _ledger = updated;
        _publish();
        if (evictedKey != null && evictedGeneration != null) {
          await _discardPayload(evictedKey, evictedGeneration);
        }
        return RecentsVisited(
          token: OwnershipToken(id, generation),
          promoted: known,
          evicted: evictedKey == null ? null : ObjectId.parse(evictedKey),
        );
      });

  /// Follows the permanent redirects of every recent, in one ledger write.
  ///
  /// A merged identity becomes its survivor at the latest visit of the two: the
  /// survivor keeps its own token when it already was a recent, otherwise it
  /// takes a new generation, and the superseded token is revoked with its
  /// payload. A split or retired identity resolves to no single object, so it
  /// leaves Recents and consumes no slot; its identity note and any saved
  /// reference are not touched. A malformed chain (a cycle or one that is too
  /// long) is not a decision the table can make, so that recent stays as it was.
  /// If the write fails nothing changes and the next call tries again.
  Future<RecentsRedirectReport> applyRedirects(
          IdentityRedirectResolver resolver) =>
      _serial<RecentsRedirectReport>(() async {
        final _Ledger current = _ledger;
        final Map<String, int> generations =
            Map<String, int>.of(current.generations);
        final Map<String, int> sequences =
            Map<String, int>.of(current.sequences);
        int next = current.next;
        final Map<ObjectId, ObjectId> merged = <ObjectId, ObjectId>{};
        final List<ObjectId> dropped = <ObjectId>[];
        final List<(String, int)> revoked = <(String, int)>[];
        for (final String key in current.order) {
          final ObjectId id = ObjectId.parse(key);
          final RedirectResolution resolution = resolver.resolve(id);
          switch (resolution) {
            case RedirectFinal(id: final ObjectId survivor):
              if (survivor == id) continue;
              merged[id] = survivor;
              final int sequence = sequences.remove(key)!;
              revoked.add((key, generations.remove(key)!));
              final int? held = sequences[survivor.value];
              if (held == null) {
                sequences[survivor.value] = sequence;
                generations[survivor.value] = next++;
              } else if (sequence > held) {
                sequences[survivor.value] = sequence;
              }
              next++;
            case RedirectSplit() || RedirectRetired():
              dropped.add(id);
              sequences.remove(key);
              revoked.add((key, generations.remove(key)!));
              next++;
            case RedirectInvalid():
              break;
          }
        }
        if (merged.isEmpty && dropped.isEmpty)
          return const RecentsRedirectReport();
        final _Ledger updated = _Ledger(
            order: _Ledger.sortByNewest(sequences),
            generations: generations,
            sequences: sequences,
            next: next);
        try {
          await _ledgerBox.put(ledgerKey, updated.encode());
        } on Object {
          return const RecentsRedirectReport();
        }
        _ledger = updated;
        _publish();
        for (final (String, int) owner in revoked) {
          await _discardPayload(owner.$1, owner.$2);
        }
        return RecentsRedirectReport(merged: merged, dropped: dropped);
      });

  /// Stores [data] as [token]'s disposable payload. Returns false, writing
  /// nothing, when the token is no longer current or the write fails.
  Future<bool> putPayload(OwnershipToken token, String data) =>
      _serial<bool>(() async {
        if (!isCurrent(token)) return false;
        try {
          await _payloadBox.put(
              _payloadKey(token.id.value, token.generation), data);
          return true;
        } on Object {
          return false;
        }
      });

  /// Runs [action] in the writer, but only while [token] still owns its object.
  ///
  /// Returns null without running [action] when the token was revoked before its
  /// turn came. The check and the action share one turn of the single writer
  /// that also revokes ownership, so a commit queued before an eviction lands
  /// and is then removed with the owner, and a commit queued after it never
  /// runs. This is the serialized commit boundary every retained payload write
  /// goes through (docs/runtime-contracts.md, "Cache ownership").
  Future<T?> runOwned<T>(
          OwnershipToken token, Future<T> Function() action) =>
      _serial<T?>(() async => isCurrent(token) ? await action() : null);

  /// The Hive key under which [token]'s payload lives in a payload box.
  static String payloadKeyFor(OwnershipToken token) =>
      _payloadKey(token.id.value, token.generation);

  /// [token]'s payload, or null when it holds none or no longer owns it.
  String? readPayload(OwnershipToken token) => isCurrent(token)
      ? _payloadBox.get(_payloadKey(token.id.value, token.generation))
      : null;

  /// Completes when every write queued so far has finished.
  Future<void> flush() => _tail;

  /// Stops emitting. The boxes belong to Hive and stay open.
  Future<void> dispose() async {
    _disposed = true;
    await _tail;
    await _changes.close();
    await _evictions.close();
  }

  static String _payloadKey(String id, int generation) => '$id@$generation';

  /// The owner and generation a payload key names, or null for any other key.
  static (ObjectId, int)? _parsePayloadKey(dynamic key) {
    if (key is! String) return null;
    final int at = key.indexOf('@');
    if (at != ObjectId.length) return null;
    final ObjectId? id = ObjectId.tryParse(key.substring(0, at));
    final int? generation = int.tryParse(key.substring(at + 1));
    if (id == null || generation == null || generation < 1) return null;
    return (id, generation);
  }

  Future<void> _discardPayload(String id, int generation) async {
    final String key = _payloadKey(id, generation);
    final Box<String>? calculations = _calculationBox;
    for (final Box<String> box in <Box<String>>[
      _payloadBox,
      if (calculations != null) calculations
    ]) {
      try {
        await box.delete(key);
      } on Object {
        // The ledger no longer lists the owner, so the leftover is unreachable and the next open removes it.
      }
    }
    if (!_disposed) _evictions.add(ObjectId.parse(id));
  }

  void _publish() {
    if (!_disposed) _changes.add(recents);
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final Completer<T> done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        done.complete(await action());
      } on Object catch (error, stack) {
        done.completeError(error, stack);
      }
    });
    return done.future;
  }
}
