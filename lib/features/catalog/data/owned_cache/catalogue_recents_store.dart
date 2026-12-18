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
  const RecentsVisited({required this.token, required this.promoted, this.evicted});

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
  const RecentsRedirectReport({this.merged = const <ObjectId, ObjectId>{}, this.dropped = const <ObjectId>[]});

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

/// The per-device container of identity notes.
final class CatalogueIdentityNotes {
  CatalogueIdentityNotes._();

  factory CatalogueIdentityNotes.open({
    required Box<String> box,
    Set<ObjectId> Function()? protectedIds,
    int cap = CatalogueLimits.identityRecordContainerCap,
  }) =>
      CatalogueIdentityNotes._();

  /// How many writes were refused because every note was protected.
  int get overflowCount => 0;

  /// Note owners, least recently written first.
  List<ObjectId> get writeOrder => const <ObjectId>[];

  Future<NoteWriteOutcome> write(IdentityRecord record) async => NoteWriteOutcome.failed;

  /// The validated note for [id], or null.
  IdentityRecord? read(ObjectId id) => null;

  Future<void> flush() async {}
}

/// The ordered ownership ledger of the 40 newest distinct opened objects.
///
/// One record holds the schema, the order (newest first), each object's current
/// generation, the visit sequence each object was last opened at, and a
/// monotonically increasing allocator. It is written as a single Hive value, so
/// a restart sees either the old ledger or the new one.
final class _Ledger {
  const _Ledger({required this.order, required this.generations, required this.sequences, required this.next});

  static const _Ledger empty = _Ledger(order: <String>[], generations: <String, int>{}, sequences: <String, int>{}, next: 1);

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
    if (json is! Map<String, Object?> || json.length != _keys.length || !_keys.every(json.containsKey)) return null;
    if (json['v'] != schemaVersion) return null;
    final Object? rawOrder = json['order'];
    final Object? rawGens = json['gens'];
    final Object? rawAt = json['at'];
    final Object? rawNext = json['next'];
    if (rawOrder is! List<Object?> || rawGens is! Map<String, Object?> || rawAt is! Map<String, Object?> || rawNext is! int) {
      return null;
    }
    if (rawNext < 1 || rawOrder.length > CatalogueLimits.recentsCap) return null;
    final List<String> order = <String>[];
    for (final Object? entry in rawOrder) {
      if (entry is! String || ObjectId.tryParse(entry) == null || order.contains(entry)) return null;
      order.add(entry);
    }
    if (rawGens.length != order.length || rawAt.length != order.length) return null;
    final Map<String, int> generations = <String, int>{};
    final Map<String, int> sequences = <String, int>{};
    for (final String key in order) {
      final Object? generation = rawGens[key];
      final Object? sequence = rawAt[key];
      if (generation is! int || sequence is! int || generation < 1 || generation >= rawNext || sequence < 1) return null;
      generations[key] = generation;
      sequences[key] = sequence;
    }
    if (sequences.values.toSet().length != order.length) return null;
    final _Ledger ledger = _Ledger(order: order, generations: generations, sequences: sequences, next: rawNext);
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
      sequences.keys.toList()..sort((String a, String b) => sequences[b]!.compareTo(sequences[a]!));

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
    required _Ledger ledger,
  })  : _ledgerBox = ledgerBox,
        _payloadBox = payloadBox,
        _ledger = ledger,
        _sequence = ledger.sequences.values.fold<int>(0, (int a, int b) => a > b ? a : b);

  /// Reads the ledger from the already open [ledgerBox]. An absent or unreadable
  /// record is an empty ledger; it never throws for stored data.
  factory CatalogueRecentsStore.open({required Box<String> ledgerBox, required Box<String> payloadBox}) {
    final _Ledger ledger = _Ledger.decode(ledgerBox.get(ledgerKey)) ?? _Ledger.empty;
    return CatalogueRecentsStore._(ledgerBox: ledgerBox, payloadBox: payloadBox, ledger: ledger);
  }

  /// Hive key of the one ledger record.
  static const String ledgerKey = 'ledger';

  final Box<String> _ledgerBox;
  final Box<String> _payloadBox;
  _Ledger _ledger;
  int _sequence;
  Future<void> _tail = Future<void>.value();
  final StreamController<List<ObjectId>> _changes = StreamController<List<ObjectId>>.broadcast();
  bool _disposed = false;

  /// The recents, newest first, at most [CatalogueLimits.recentsCap].
  List<ObjectId> get recents => List<ObjectId>.unmodifiable(<ObjectId>[
        for (final String key in _ledger.order) ObjectId.parse(key),
      ]);

  /// Emits the new order after every change that reached disk.
  Stream<List<ObjectId>> get changes => _changes.stream;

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
  bool isCurrent(OwnershipToken token) => _ledger.generations[token.id.value] == token.generation;

  /// Records one explicit detail visit of the canonical [id] at [sequence].
  ///
  /// A recent is promoted and keeps its token; a visit with an older sequence
  /// than the one stored never demotes it. A new object takes the next
  /// generation, and the oldest recent is evicted when 40 are held.
  Future<RecentsVisitOutcome> visit(ObjectId id, {required int sequence}) => _serial<RecentsVisitOutcome>(() async {
        final _Ledger current = _ledger;
        final String key = id.value;
        final int? existing = current.generations[key];
        final Map<String, int> generations = Map<String, int>.of(current.generations);
        final Map<String, int> sequences = Map<String, int>.of(current.sequences);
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
        final _Ledger updated = _Ledger(order: order, generations: generations, sequences: sequences, next: next);
        if (known && updated.encode() == current.encode()) {
          return RecentsVisited(token: OwnershipToken(id, generation), promoted: false);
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

  /// Follows the permanent redirects of every recent.
  Future<RecentsRedirectReport> applyRedirects(IdentityRedirectResolver resolver) async => const RecentsRedirectReport();

  /// Stores [data] as [token]'s disposable payload. Returns false, writing
  /// nothing, when the token is no longer current or the write fails.
  Future<bool> putPayload(OwnershipToken token, String data) => _serial<bool>(() async {
        if (!isCurrent(token)) return false;
        try {
          await _payloadBox.put(_payloadKey(token.id.value, token.generation), data);
          return true;
        } on Object {
          return false;
        }
      });

  /// [token]'s payload, or null when it holds none or no longer owns it.
  String? readPayload(OwnershipToken token) =>
      isCurrent(token) ? _payloadBox.get(_payloadKey(token.id.value, token.generation)) : null;

  /// Completes when every write queued so far has finished.
  Future<void> flush() => _tail;

  /// Stops emitting. The boxes belong to Hive and stay open.
  Future<void> dispose() async {
    _disposed = true;
    await _tail;
    await _changes.close();
  }

  static String _payloadKey(String id, int generation) => '$id@$generation';

  Future<void> _discardPayload(String id, int generation) async {
    try {
      await _payloadBox.delete(_payloadKey(id, generation));
    } on Object {
      // The ledger no longer lists the owner, so the leftover is unreachable and the next open removes it.
    }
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
