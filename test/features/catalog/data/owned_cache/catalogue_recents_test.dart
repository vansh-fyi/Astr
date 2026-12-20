// CatalogueRecentsStore (CAT-06, D-09, D-10): the newest 40 distinct opened
// objects and their ownership generations live in one Hive ledger record that
// a restart restores. Real Hive boxes in a temporary directory, closed and
// reopened; nothing here touches a network. Also covers what the ledger owns:
// retained fetched and calculated payloads (CatalogueOwnedCache), the memory
// copies that follow eviction, and the budgets that bound them (D-11).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/widgets/celestial_trivia_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// A distinct, valid hosted ID for index [n] (below 1,024).
ObjectId idOf(int n) => ObjectId.parse(
    '1${'0' * 10}${_alphabet[(n ~/ 32) % 32]}${_alphabet[n % 32]}');

/// A redirect table a test fills in.
class TestRedirects implements IRedirectTable {
  final Map<ObjectId, IdentityRedirect> links = <ObjectId, IdentityRedirect>{};
  @override
  IdentityRedirect? redirectFor(ObjectId id) => links[id];
}

/// A catalogue repository whose every lookup stays open until a test answers it.
class SlowRepository implements ICatalogRepository {
  final List<Completer<DataEnvelope<CelestialObject>>> calls =
      <Completer<DataEnvelope<CelestialObject>>>[];

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) {
    final Completer<DataEnvelope<CelestialObject>> call =
        Completer<DataEnvelope<CelestialObject>>();
    calls.add(call);
    return call.future;
  }

  void answer(int call, String name) => calls[call].complete(
      DataEnvelope<CelestialObject>(
          availability: Availability.available,
          payload: CelestialObject(
              id: 'x', name: name, type: CelestialType.star, iconPath: '')));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

IdentityRecord note(int n, {String? name}) => IdentityRecord.tryCreate(
    id: idOf(n), family: ObjectFamily.star, name: name ?? 'Star $n')!;

void main() {
  late Directory directory;
  late Box<String> ledger;
  late Box<String> payloads;
  late Box<String> notes;
  late Box<String> calculations;

  Future<CatalogueRecentsStore> open() async {
    if (!ledger.isOpen) ledger = await Hive.openBox<String>('ledger');
    if (!payloads.isOpen) payloads = await Hive.openBox<String>('payloads');
    if (!notes.isOpen) notes = await Hive.openBox<String>('notes');
    if (!calculations.isOpen) {
      calculations = await Hive.openBox<String>('calculations');
    }
    return CatalogueRecentsStore.open(
        ledgerBox: ledger, payloadBox: payloads, calculationBox: calculations);
  }

  /// A restart: both boxes close and open again from disk.
  Future<CatalogueRecentsStore> restart(CatalogueRecentsStore store) async {
    await store.dispose();
    await ledger.close();
    await payloads.close();
    await notes.close();
    await calculations.close();
    return open();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-recents-test-');
    Hive.init(directory.path);
    ledger = await Hive.openBox<String>('ledger');
    payloads = await Hive.openBox<String>('payloads');
    notes = await Hive.openBox<String>('notes');
    calculations = await Hive.openBox<String>('calculations');
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  group('one visit', () {
    test('is recorded once and restored after a restart with the same token',
        () async {
      CatalogueRecentsStore store = await open();
      final RecentsVisitOutcome outcome =
          await store.visit(idOf(1), sequence: store.nextVisitSequence());
      expect(outcome, isA<RecentsVisited>());
      final OwnershipToken token = (outcome as RecentsVisited).token;
      expect(store.recents, <ObjectId>[idOf(1)]);

      store = await restart(store);
      expect(store.recents, <ObjectId>[idOf(1)]);
      expect(store.tokenFor(idOf(1)), token);
      expect(store.isCurrent(token), isTrue);
      expect(ledger.keys, <String>['ledger'],
          reason: 'one ledger record, not a record per object');
      await store.dispose();
    });

    test(
        'opening it again promotes the entry, keeps its token and adds no duplicate',
        () async {
      final CatalogueRecentsStore store = await open();
      final OwnershipToken first = ((await store.visit(idOf(1),
              sequence: store.nextVisitSequence())) as RecentsVisited)
          .token;
      await store.visit(idOf(2), sequence: store.nextVisitSequence());
      final RecentsVisited again = (await store.visit(idOf(1),
          sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(again.promoted, isTrue);
      expect(again.token, first);
      expect(store.recents, <ObjectId>[idOf(1), idOf(2)]);
      await store.dispose();
    });
  });

  group('the cap', () {
    test('the 41st distinct open evicts the oldest and leaves exactly 40',
        () async {
      final CatalogueRecentsStore store = await open();
      RecentsVisitOutcome? last;
      for (int i = 1; i <= CatalogueLimits.recentsCap + 1; i++) {
        last = await store.visit(idOf(i), sequence: store.nextVisitSequence());
      }
      expect((last! as RecentsVisited).evicted, idOf(1));
      expect(store.recents.length, CatalogueLimits.recentsCap);
      expect(store.recents.first, idOf(41));
      expect(store.recents.last, idOf(2));
      expect(store.recents, isNot(contains(idOf(1))));
      await store.dispose();
    });
  });

  /// Opens [n] distinct objects, oldest first, and returns their tokens.
  Future<List<OwnershipToken>> fill(CatalogueRecentsStore store, int n) async =>
      <OwnershipToken>[
        for (int i = 1; i <= n; i++)
          ((await store.visit(idOf(i), sequence: store.nextVisitSequence()))
                  as RecentsVisited)
              .token,
      ];

  group('ordering', () {
    test(
        'reopening the oldest of 40 reorders it without a duplicate or an eviction',
        () async {
      final CatalogueRecentsStore store = await open();
      await fill(store, 40);
      final RecentsVisited again = (await store.visit(idOf(1),
          sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(again.evicted, isNull);
      expect(again.promoted, isTrue);
      expect(store.recents.length, 40);
      expect(store.recents.first, idOf(1));
      expect(store.recents.toSet().length, 40);
      expect(store.recents, contains(idOf(2)));
      await store.dispose();
    });

    test('a visit applied late with an older sequence never demotes a recent',
        () async {
      final CatalogueRecentsStore store = await open();
      await store.visit(idOf(1), sequence: 5);
      await store.visit(idOf(2), sequence: 9);
      await store.visit(idOf(1), sequence: 3);
      expect(store.recents, <ObjectId>[idOf(2), idOf(1)]);
      await store.visit(idOf(1), sequence: 12);
      expect(store.recents, <ObjectId>[idOf(1), idOf(2)]);
      await store.dispose();
    });

    test(
        'visits that resolve out of order rank by the order their routes were opened',
        () async {
      final CatalogueRecentsStore store = await open();
      final int first = store.nextVisitSequence();
      final int second = store.nextVisitSequence();
      await store.visit(idOf(2), sequence: second);
      await store.visit(idOf(1), sequence: first);
      expect(store.recents, <ObjectId>[idOf(2), idOf(1)]);
      final CatalogueRecentsStore reopened = await restart(store);
      expect(reopened.recents, <ObjectId>[idOf(2), idOf(1)]);
      expect(reopened.nextVisitSequence(), greaterThan(second),
          reason: 'the sequence stays monotonic across a restart');
      await reopened.dispose();
    });

    test(
        'at 40 a visit older than every recent is not retained and writes nothing',
        () async {
      final CatalogueRecentsStore store = await open();
      for (int i = 1; i <= 40; i++) {
        await store.visit(idOf(i), sequence: 100 + i);
      }
      final String before = ledger.get(CatalogueRecentsStore.ledgerKey)!;
      expect(
          await store.visit(idOf(99), sequence: 1), isA<RecentsNotRetained>());
      expect(ledger.get(CatalogueRecentsStore.ledgerKey), before);
      expect(store.recents.length, 40);
      expect(store.tokenFor(idOf(99)), isNull);
      await store.dispose();
    });
  });

  group('failed ledger writes', () {
    test(
        'a visit whose ledger write fails changes nothing in memory, and a restart sees the old ledger',
        () async {
      CatalogueRecentsStore store = await open();
      await fill(store, 3);
      final List<ObjectId> before = store.recents;
      await ledger.close();
      final RecentsVisitOutcome outcome =
          await store.visit(idOf(9), sequence: store.nextVisitSequence());
      expect(outcome, isA<RecentsWriteFailed>());
      expect(store.recents, before);
      expect(store.tokenFor(idOf(9)), isNull);
      store = await restart(store);
      expect(store.recents, before);
      await store.dispose();
    });

    test(
        'a failed write at 40 keeps the oldest recent, its token and its payload',
        () async {
      CatalogueRecentsStore store = await open();
      final List<OwnershipToken> tokens = await fill(store, 40);
      expect(await store.putPayload(tokens.first, 'details'), isTrue);
      await ledger.close();
      expect(await store.visit(idOf(41), sequence: store.nextVisitSequence()),
          isA<RecentsWriteFailed>());
      expect(store.isCurrent(tokens.first), isTrue);
      expect(store.readPayload(tokens.first), 'details');
      store = await restart(store);
      expect(store.recents.length, 40);
      expect(store.recents.last, idOf(1));
      await store.dispose();
    });
  });

  group('ownership', () {
    test(
        'eviction revokes the token, removes the payload and blocks a late write',
        () async {
      final CatalogueRecentsStore store = await open();
      final List<OwnershipToken> tokens = await fill(store, 40);
      expect(await store.putPayload(tokens.first, 'details'), isTrue);
      await store.visit(idOf(41), sequence: store.nextVisitSequence());
      expect(store.isCurrent(tokens.first), isFalse);
      expect(store.readPayload(tokens.first), isNull);
      expect(await store.putPayload(tokens.first, 'late'), isFalse,
          reason: 'a fetch that began before eviction');
      expect(
          payloads.keys
              .where((dynamic k) => (k as String).startsWith(idOf(1).value)),
          isEmpty);
      await store.dispose();
    });

    test(
        'opening an evicted object again takes a new generation that the old token does not match',
        () async {
      final CatalogueRecentsStore store = await open();
      final List<OwnershipToken> tokens = await fill(store, 40);
      await store.visit(idOf(41), sequence: store.nextVisitSequence());
      final RecentsVisited reopened = (await store.visit(idOf(1),
          sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(reopened.token.generation, greaterThan(tokens.first.generation));
      expect(store.isCurrent(tokens.first), isFalse);
      expect(await store.putPayload(tokens.first, 'late'), isFalse);
      expect(await store.putPayload(reopened.token, 'fresh'), isTrue);
      await store.dispose();
    });

    test(
        'the same owner reopened keeps its token and its payload through a restart',
        () async {
      CatalogueRecentsStore store = await open();
      final OwnershipToken token = (await fill(store, 2)).first;
      expect(await store.putPayload(token, 'details'), isTrue);
      expect(
          (await store.visit(idOf(1), sequence: store.nextVisitSequence())
                  as RecentsVisited)
              .token,
          token);
      store = await restart(store);
      expect(store.readPayload(token), 'details');
      await store.dispose();
    });

    test(
        'the allocator never hands out a generation twice across evictions and restarts',
        () async {
      CatalogueRecentsStore store = await open();
      final Set<int> seen = <int>{};
      for (int round = 0; round < 3; round++) {
        for (int i = 1; i <= 45; i++) {
          final RecentsVisited v = (await store.visit(idOf(i + round),
              sequence: store.nextVisitSequence())) as RecentsVisited;
          if (!v.promoted)
            expect(seen.add(v.token.generation), isTrue,
                reason: 'generation ${v.token.generation} reused');
        }
        store = await restart(store);
      }
      await store.dispose();
    });
  });

  group('open and restore', () {
    test(
        'a damaged ledger starts empty, removes orphan payloads and never reuses their generation',
        () async {
      await ledger.put(CatalogueRecentsStore.ledgerKey, '{not json');
      await payloads.put('${idOf(1).value}@7', 'orphan');
      await payloads.put('${idOf(2).value}@3', 'orphan');
      final CatalogueRecentsStore store = await open();
      expect(store.recents, isEmpty);
      await store.flush();
      expect(payloads.keys.where((dynamic k) => (k as String).contains('@')),
          isEmpty);
      final RecentsVisited fresh = (await store.visit(idOf(1),
          sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(fresh.token.generation, greaterThan(7),
          reason: 'an old writer holding generation 7 must not match');
      await store.dispose();
    });

    test(
        'a legacy ledger version and an absent ledger both open empty without touching other boxes',
        () async {
      await ledger.put(CatalogueRecentsStore.ledgerKey, '{"v":0,"order":[]}');
      await notes.put('unrelated', 'keep');
      CatalogueRecentsStore store = await open();
      expect(store.recents, isEmpty);
      await store.dispose();
      await ledger.delete(CatalogueRecentsStore.ledgerKey);
      store = await restart(store);
      expect(store.recents, isEmpty);
      expect(notes.get('unrelated'), 'keep');
      await store.dispose();
    });

    test(
        'payloads of evicted or unknown owners are removed on open; current ones and unrelated keys stay',
        () async {
      CatalogueRecentsStore store = await open();
      final OwnershipToken token = (await fill(store, 2)).first;
      expect(await store.putPayload(token, 'details'), isTrue);
      await payloads.put(
          '${idOf(1).value}@${token.generation + 50}', 'stale generation');
      await payloads.put('${idOf(30).value}@4', 'unknown owner');
      await payloads.put('not-an-owner-key', 'unrelated');
      store = await restart(store);
      await store.flush();
      expect(store.readPayload(token), 'details');
      expect(payloads.get('${idOf(1).value}@${token.generation + 50}'), isNull);
      expect(payloads.get('${idOf(30).value}@4'), isNull);
      expect(payloads.get('not-an-owner-key'), 'unrelated');
      await store.dispose();
    });
  });

  group('redirects', () {
    test(
        'a merged recent becomes its survivor with a new token, and the superseded token is revoked',
        () async {
      final CatalogueRecentsStore store = await open();
      final OwnershipToken old = (await fill(store, 3)).first;
      expect(await store.putPayload(old, 'details'), isTrue);
      final TestRedirects table = TestRedirects()
        ..links[idOf(1)] = MergedInto(idOf(9));
      final RecentsRedirectReport report =
          await store.applyRedirects(IdentityRedirectResolver(table));
      expect(report.merged, <ObjectId, ObjectId>{idOf(1): idOf(9)});
      expect(store.recents, <ObjectId>[idOf(3), idOf(2), idOf(9)],
          reason: 'the survivor keeps the merged object visit position');
      expect(store.isCurrent(old), isFalse);
      expect(store.readPayload(old), isNull);
      expect(store.tokenFor(idOf(9))!.generation, greaterThan(old.generation));
      await store.dispose();
    });

    test(
        'a merge into a survivor that is already a recent leaves one entry at the latest visit',
        () async {
      CatalogueRecentsStore store = await open();
      final List<OwnershipToken> tokens = await fill(store, 3);
      final TestRedirects table = TestRedirects()
        ..links[idOf(3)] = MergedInto(idOf(1));
      await store.applyRedirects(IdentityRedirectResolver(table));
      expect(store.recents, <ObjectId>[idOf(1), idOf(2)],
          reason:
              'the merged object was the latest visit, so the survivor takes it');
      expect(store.tokenFor(idOf(1)), tokens.first,
          reason: 'the survivor keeps its own token');
      expect(store.isCurrent(tokens.last), isFalse);
      store = await restart(store);
      expect(store.recents, <ObjectId>[idOf(1), idOf(2)]);
      await store.dispose();
    });

    test(
        'a split or retired recent consumes no slot and its note and payload owner are not recreated',
        () async {
      final CatalogueRecentsStore store = await open();
      await fill(store, 4);
      final TestRedirects table = TestRedirects()
        ..links[idOf(2)] = SplitInto(<ObjectId>[idOf(20), idOf(21)])
        ..links[idOf(3)] = const Retired('source states: does not exist');
      final RecentsRedirectReport report =
          await store.applyRedirects(IdentityRedirectResolver(table));
      expect(report.dropped.toSet(), <ObjectId>{idOf(2), idOf(3)});
      expect(store.recents, <ObjectId>[idOf(4), idOf(1)]);
      await store.dispose();
    });

    test('a malformed chain leaves the recent as it was', () async {
      final CatalogueRecentsStore store = await open();
      await fill(store, 2);
      final TestRedirects table = TestRedirects()
        ..links[idOf(1)] = MergedInto(idOf(2))
        ..links[idOf(2)] = MergedInto(idOf(1));
      await store.applyRedirects(IdentityRedirectResolver(table));
      expect(store.recents, <ObjectId>[idOf(2), idOf(1)]);
      await store.dispose();
    });

    test('with no redirects nothing is written', () async {
      final CatalogueRecentsStore store = await open();
      await fill(store, 2);
      final String before = ledger.get(CatalogueRecentsStore.ledgerKey)!;
      expect(
          await store.applyRedirects(IdentityRedirectResolver(TestRedirects())),
          const RecentsRedirectReport());
      expect(ledger.get(CatalogueRecentsStore.ledgerKey), before);
      await store.dispose();
    });
  });

  group('identity notes', () {
    CatalogueIdentityNotes openNotes(
            {Set<ObjectId> protect = const <ObjectId>{}, int cap = 3}) =>
        CatalogueIdentityNotes.open(
            box: notes, protectedIds: () => protect, cap: cap);

    test('the default container holds 1,000 notes', () {
      expect(CatalogueLimits.identityRecordContainerCap, 1000);
    });

    test('a note round-trips with exactly its five keys and survives a restart',
        () async {
      CatalogueIdentityNotes container = openNotes();
      expect(await container.write(note(1)), NoteWriteOutcome.stored);
      expect(container.read(idOf(1)), note(1));
      final Map<String, Object?> stored =
          jsonDecode(notes.get(idOf(1).value)!) as Map<String, Object?>;
      expect(
          stored.keys.toSet(), <String>{'v', 'id', 'family', 'name', 'aliases'},
          reason: 'exactly the five keys');
      await Hive.close();
      Hive.init(directory.path);
      notes = await Hive.openBox<String>('notes');
      container = openNotes();
      expect(container.read(idOf(1)), note(1));
    });

    test('the least recently written unprotected note is evicted first',
        () async {
      final CatalogueIdentityNotes container = openNotes();
      for (int i = 1; i <= 3; i++) {
        await container.write(note(i));
      }
      await container.write(note(1, name: 'Renamed'));
      expect(container.writeOrder, <ObjectId>[idOf(2), idOf(3), idOf(1)],
          reason: 'a rewrite is the newest write');
      expect(await container.write(note(4)), NoteWriteOutcome.stored);
      expect(container.read(idOf(2)), isNull);
      expect(container.read(idOf(1))!.name, 'Renamed');
      expect(container.read(idOf(4)), note(4));
      await container.flush();
      expect(notes.keys.where((dynamic k) => k != '_order').length, 3);
    });

    test('a note a saved reference points at is never evicted', () async {
      final CatalogueIdentityNotes container =
          openNotes(protect: <ObjectId>{idOf(1)});
      for (int i = 1; i <= 3; i++) {
        await container.write(note(i));
      }
      expect(await container.write(note(4)), NoteWriteOutcome.stored);
      expect(container.read(idOf(1)), note(1),
          reason: 'the oldest note is protected');
      expect(container.read(idOf(2)), isNull,
          reason: 'the next oldest unprotected note went instead');
    });

    test(
        'a container full of protected notes refuses the write and reports the overflow',
        () async {
      final CatalogueIdentityNotes container =
          openNotes(protect: <ObjectId>{idOf(1), idOf(2), idOf(3)});
      for (int i = 1; i <= 3; i++) {
        await container.write(note(i));
      }
      expect(await container.write(note(4)), NoteWriteOutcome.overflow);
      expect(container.overflowCount, 1);
      expect(container.read(idOf(4)), isNull);
      for (int i = 1; i <= 3; i++) {
        expect(container.read(idOf(i)), note(i));
      }
    });

    test('a damaged note is dropped alone; other notes and unrelated keys stay',
        () async {
      final CatalogueIdentityNotes first = openNotes();
      await first.write(note(1));
      await first.write(note(2));
      await first.flush();
      await notes.put(idOf(2).value, '{"v":1,"id":"${idOf(2).value}"}');
      await notes.put('unrelated', 'keep');
      final CatalogueIdentityNotes container = openNotes();
      expect(container.read(idOf(2)), isNull);
      expect(container.read(idOf(1)), note(1));
      await container.flush();
      expect(notes.get(idOf(2).value), isNull);
      expect(notes.get('unrelated'), 'keep');
    });

    test('a failed note write changes nothing', () async {
      final CatalogueIdentityNotes container = openNotes();
      await container.write(note(1));
      await notes.close();
      expect(await container.write(note(2)), NoteWriteOutcome.failed);
      expect(container.read(idOf(2)), isNull);
      expect(container.writeOrder, <ObjectId>[idOf(1)]);
    });
  });

  // ---- Owned payloads across eviction (CAT-06, D-09, D-10) -----------------

  CatalogueOwnedCache cacheOn(CatalogueRecentsStore store) =>
      CatalogueOwnedCache(
          store: store, fetchedBox: payloads, calculationBox: calculations);

  final FetchedPayloadKey detailKey = FetchedPayloadKey.tryCreate(
      kind: 'detail',
      source: 'sbdb',
      release: 'r1',
      solution: 's1',
      schema: '1')!;
  final CalculationKey calcKey = CalculationKey.tryCreate(
      model: 'events-v2',
      solution: 's1',
      latitude: 51.5,
      longitude: -0.12,
      elevationMeters: 11,
      context: 'Europe/London',
      startUtc: DateTime.utc(2026, 12, 18),
      endUtc: DateTime.utc(2026, 12, 19))!;

  /// Payload keys in [box] that name an owner.
  List<String> ownerKeys(Box<String> box) => <String>[
        for (final dynamic key in box.keys)
          if ((key as String).contains('@')) key
      ];

  // ---- The International Space Station (Phase 17, ISS-01) ------------------

  group('the space station, whichever name opened it', () {
    const List<String> aliases = <String>['ISS', 'International Space Station', 'NORAD 25544'];
    final ObjectId issId = ObjectId.parse(kIssObjectId);

    /// One detail route opened by [alias]: the exact lookup, the bundled
    /// answer for its route key, and the visit that answer settles.
    Future<void> openBy(CatalogueVisitRecorder recorder, String alias) async {
      final String routeKey = exactIssMatch(alias)!.id;
      final CatalogueVisitIntent intent = recorder.begin(routeKey);
      final CelestialObject object = (await CatalogRepositoryImpl().getObjectData(routeKey)).payload!;
      expect(await recorder.settle(intent, object), isA<RecentsVisited>(), reason: alias);
    }

    test('every name is the same identity before any visit settles', () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueVisitRecorder recorder = CatalogueVisitRecorder(store: store);
      for (final String alias in aliases) {
        final CatalogueVisitIntent intent = recorder.begin(exactIssMatch(alias)!.id);
        expect(recorder.canonicalIdFor(intent.routeKey), issId, reason: alias);
        recorder.cancel(intent);
      }
      expect(store.recents, isEmpty, reason: 'a lookup is not a visit');
      await store.dispose();
    });

    test('the three names take one slot, and a restart restores it', () async {
      CatalogueRecentsStore store = await open();
      CatalogueIdentityNotes container = CatalogueIdentityNotes.open(box: notes);
      CatalogueVisitRecorder recorder = CatalogueVisitRecorder(store: store, notes: container);
      await openBy(recorder, aliases.first);
      final OwnershipToken token = store.tokenFor(issId)!;
      for (final String alias in aliases.skip(1)) {
        await openBy(recorder, alias);
        expect(store.recents, <ObjectId>[issId], reason: alias);
        expect(store.tokenFor(issId), token, reason: alias);
      }
      await container.flush();
      expect(container.writeOrder, <ObjectId>[issId]);
      expect(container.read(issId)!.name, 'International Space Station');

      store = await restart(store);
      expect(store.recents, <ObjectId>[issId]);
      expect(store.tokenFor(issId), token);
      container = CatalogueIdentityNotes.open(box: notes);
      recorder = CatalogueVisitRecorder(store: store, notes: container);
      await openBy(recorder, 'norad 25544');
      expect(store.recents, <ObjectId>[issId]);
      expect(store.tokenFor(issId), token);
      await store.dispose();
    });

    test('40 other objects evict it, a late write is refused, and the bundled and noted facts stay', () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueIdentityNotes container = CatalogueIdentityNotes.open(box: notes);
      final CatalogueVisitRecorder recorder = CatalogueVisitRecorder(store: store, notes: container);
      final CatalogueOwnedCache owned = cacheOn(store);
      await openBy(recorder, 'NORAD 25544');
      final OwnershipToken ticket = owned.ticketFor(store.tokenFor(issId))!;
      expect(await owned.putFetched(ticket, detailKey, 'orbit'), RetainOutcome.retained);
      await container.flush();
      final Map<dynamic, String> noted = notes.toMap();

      // 39 others leave it in the list; the 40th distinct one evicts it.
      await fill(store, 39);
      expect(store.recents, contains(issId));
      expect(owned.readFetched(ticket, detailKey), 'orbit');
      final RecentsVisited fortieth =
          (await store.visit(idOf(40), sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(fortieth.evicted, issId);
      expect(store.recents, hasLength(CatalogueLimits.recentsCap));

      expect(await owned.putFetched(ticket, detailKey, 'late'), RetainOutcome.notOwner);
      expect(await owned.putCalculation(ticket, calcKey, 'late'), RetainOutcome.notOwner);
      await store.flush();
      expect(ownerKeys(payloads), isEmpty);
      expect(ownerKeys(calculations), isEmpty);
      expect(notes.toMap(), noted, reason: 'eviction changes no saved fact');
      expect((await CatalogRepositoryImpl().getObjectData(kIssObjectId)).payload!.name,
          'International Space Station', reason: 'the bundled identity is not a cache entry');

      // Opening it again by another name starts a new, empty ownership.
      await openBy(recorder, 'International Space Station');
      final OwnershipToken reopened = store.tokenFor(issId)!;
      expect(reopened.generation, greaterThan(ticket.generation));
      expect(owned.readFetched(reopened, detailKey), isNull);
      expect(await owned.putFetched(ticket, detailKey, 'later still'), RetainOutcome.notOwner);
      await store.dispose();
    });
  });

  group('a late write after eviction', () {
    for (final bool calculation in <bool>[false, true]) {
      final String kind = calculation ? 'calculation' : 'fetched';
      test(
          'a $kind payload paused across eviction and a same-ID reopen writes nothing for either token, and nothing returns after a restart',
          () async {
        CatalogueRecentsStore store = await open();
        CatalogueOwnedCache owned = cacheOn(store);
        final List<OwnershipToken> tokens = await fill(store, 40);
        // The work starts while the object is a recent, and then waits.
        final OwnershipToken ticket = owned.ticketFor(tokens.first)!;
        final Completer<String> network = Completer<String>();
        final Future<RetainOutcome> work = network.future.then(
            (String body) => calculation
                ? owned.putCalculation(ticket, calcKey, body)
                : owned.putFetched(ticket, detailKey, body));

        // The 41st distinct object evicts the first; opening it again gives it
        // a new, never-reused token.
        await store.visit(idOf(41), sequence: store.nextVisitSequence());
        expect(store.tokenFor(idOf(1)), isNull);
        final OwnershipToken reopened = ((await store.visit(idOf(1),
                sequence: store.nextVisitSequence())) as RecentsVisited)
            .token;
        expect(reopened.generation, greaterThan(ticket.generation));

        network.complete('{"late":true}');
        expect(await work, RetainOutcome.notOwner);
        Future<String?> seen(OwnershipToken token) async => calculation
            ? await owned.readCalculation(token, calcKey)
            : owned.readFetched(token, detailKey);
        expect(await seen(reopened), isNull,
            reason: 'the new owner starts empty and refetches');
        expect(await seen(ticket), isNull, reason: 'the old token is revoked');
        expect(ownerKeys(payloads), isEmpty);
        expect(ownerKeys(calculations), isEmpty);

        store = await restart(store);
        owned = cacheOn(store);
        await store.flush();
        expect(await seen(store.tokenFor(idOf(1))!), isNull);
        expect(ownerKeys(payloads), isEmpty);
        expect(ownerKeys(calculations), isEmpty);

        // The refetch under the new token is kept and restored.
        final OwnershipToken current = store.tokenFor(idOf(1))!;
        expect(
            calculation
                ? await owned.putCalculation(current, calcKey, 'fresh')
                : await owned.putFetched(current, detailKey, 'fresh'),
            RetainOutcome.retained);
        store = await restart(store);
        owned = cacheOn(store);
        expect(await seen(store.tokenFor(idOf(1))!), 'fresh');
        await store.dispose();
      });
    }

    test('a commit queued before the eviction lands and goes with its owner',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final List<OwnershipToken> tokens = await fill(store, 40);
      final Future<RetainOutcome> early =
          owned.putFetched(tokens.first, detailKey, 'early');
      final Future<RetainOutcome> early2 =
          owned.putCalculation(tokens.first, calcKey, 'early');
      final Future<RecentsVisitOutcome> evict =
          store.visit(idOf(41), sequence: store.nextVisitSequence());
      final Future<RetainOutcome> late =
          owned.putFetched(tokens.first, detailKey, 'late');
      final Future<RetainOutcome> late2 =
          owned.putCalculation(tokens.first, calcKey, 'late');
      expect(await early, RetainOutcome.retained);
      expect(await early2, RetainOutcome.retained);
      expect((await evict as RecentsVisited).evicted, idOf(1));
      expect(await late, RetainOutcome.notOwner);
      expect(await late2, RetainOutcome.notOwner);
      expect(ownerKeys(payloads), isEmpty);
      expect(ownerKeys(calculations), isEmpty);
      await store.dispose();
    });

    test('inputs that changed before the commit turn refuse the calculation',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      bool current = true;
      final Completer<void> gate = Completer<void>();
      // The single writer is busy, as it is while another commit or ledger
      // write runs.
      final Future<void> busy = store.runOwned<void>(ticket, () => gate.future);
      final Future<RetainOutcome> put = owned.putCalculation(
          ticket, calcKey, 'x',
          inputsCurrent: () => current);
      current = false;
      gate.complete();
      await busy;
      expect(await put, RetainOutcome.inputsChanged);
      expect(await owned.readCalculation(ticket, calcKey), isNull);
      expect(
          await owned.putCalculation(ticket, calcKey, 'x',
              inputsCurrent: () => throw StateError('lost')),
          RetainOutcome.inputsChanged,
          reason: 'not knowing the inputs is not permission to keep');
      expect(
          await owned.putCalculation(ticket, calcKey, 'x',
              inputsCurrent: () => true),
          RetainOutcome.retained);
      expect(await owned.readCalculation(ticket, calcKey), 'x');
      await store.dispose();
    });

    test(
        'a fetched payload for inputs that are no longer current is refused, never replacing a newer one (WR-06)',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final FetchedPayloadKey newer = FetchedPayloadKey.tryCreate(
          kind: 'detail',
          source: 'sbdb',
          release: 'r2',
          solution: 's1',
          schema: '1')!;
      expect(
          await owned.putFetched(ticket, newer, 'new', inputsCurrent: () => true),
          RetainOutcome.retained);
      // The older release's request finishes late; r2 is now the current release.
      expect(
          await owned.putFetched(ticket, detailKey, 'old',
              inputsCurrent: () => false),
          RetainOutcome.inputsChanged);
      expect(
          await owned.putFetched(ticket, detailKey, 'old',
              inputsCurrent: () => throw StateError('lost')),
          RetainOutcome.inputsChanged,
          reason: 'not knowing the inputs is not permission to keep');
      expect(owned.readFetched(ticket, newer), 'new');
      expect(owned.readFetched(ticket, detailKey), isNull);
      await store.dispose();
    });

    test(
        'a same-owner reopen reorders without revoking, and exact keys decide a hit',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 2)).first;
      await owned.putFetched(ticket, detailKey, 'detail');
      await owned.putCalculation(ticket, calcKey, 'calc');
      await store.visit(idOf(1), sequence: store.nextVisitSequence());
      expect(store.tokenFor(idOf(1)), ticket);
      expect(owned.readFetched(ticket, detailKey), 'detail');
      expect(await owned.readCalculation(ticket, calcKey), 'calc');
      final FetchedPayloadKey newRelease = FetchedPayloadKey.tryCreate(
          kind: 'detail',
          source: 'sbdb',
          release: 'r2',
          solution: 's1',
          schema: '1')!;
      expect(owned.readFetched(ticket, newRelease), isNull);
      await store.dispose();
    });

    test('a payload whose deletion never happened is hidden, then removed',
        () async {
      CatalogueRecentsStore store = await open();
      CatalogueOwnedCache owned = cacheOn(store);
      final List<OwnershipToken> tokens = await fill(store, 40);
      final OwnershipToken ticket = tokens.first;
      await owned.putFetched(ticket, detailKey, 'detail');
      await owned.putCalculation(ticket, calcKey, 'calc');
      final String key = CatalogueRecentsStore.payloadKeyFor(ticket);
      final String fetchedRecord = payloads.get(key)!;
      final String calculationRecord = calculations.get(key)!;

      await store.visit(idOf(41), sequence: store.nextVisitSequence());
      await store.flush();
      expect(payloads.get(key), isNull);
      expect(calculations.get(key), isNull);

      // The process was killed after the ledger moved on and before the
      // payloads were deleted: the records are back, owned by nobody.
      await payloads.put(key, fetchedRecord);
      await calculations.put(key, calculationRecord);
      expect(owned.readFetched(ticket, detailKey), isNull);
      expect(await owned.readCalculation(ticket, calcKey), isNull);
      final OwnershipToken reopened = ((await store.visit(idOf(1),
              sequence: store.nextVisitSequence())) as RecentsVisited)
          .token;
      expect(owned.readFetched(reopened, detailKey), isNull);
      expect(await owned.readCalculation(reopened, calcKey), isNull);

      store = await restart(store);
      owned = cacheOn(store);
      await store.flush();
      expect(payloads.get(key), isNull, reason: 'the next open removes it');
      expect(calculations.get(key), isNull);
      expect(owned.readFetched(store.tokenFor(idOf(1))!, detailKey), isNull);
      await store.dispose();
    });

    test(
        'eviction, reacquisition and restart leave every neighbouring store byte for byte',
        () async {
      // Stand-ins for the stores the catalogue does not own: an installed
      // release on disk, and plain boxes named for saved references, pinned
      // objects, weather, air quality and Sky Map state. They stay open and
      // untouched through the whole cycle. The identity notes box is the real
      // discoverability and saved-reference container.
      final Directory installed =
          Directory('${directory.path}/installed/releases/r1')
            ..createSync(recursive: true);
      File('${installed.path}/core.bin')
          .writeAsBytesSync(Uint8List.fromList(List<int>.generate(97, (int i) => i)));
      File('${installed.path}/manifest.json')
          .writeAsStringSync('{"release":"r1"}');
      final Map<String, Box<String>> neighbours = <String, Box<String>>{
        for (final String name in <String>[
          'savedrefs',
          'pinnedobjects',
          'weathercache',
          'airqualitycache',
          'skymapstate'
        ])
          name: await Hive.openBox<String>(name),
      };
      for (final MapEntry<String, Box<String>> entry in neighbours.entries) {
        await entry.value.put('a', '${entry.key}-a');
        await entry.value.put('b', '${entry.key}-b');
      }
      CatalogueRecentsStore store = await open();
      CatalogueIdentityNotes notesStore = CatalogueIdentityNotes.open(
          box: notes, protectedIds: () => <ObjectId>{idOf(1)});
      await notesStore.write(note(1));
      await notesStore.write(note(2));
      await notesStore.flush();

      Map<String, Object?> snapshot() => <String, Object?>{
            'installed': <String, List<int>>{
              for (final FileSystemEntity f in installed.listSync())
                f.path: File(f.path).readAsBytesSync()
            },
            for (final MapEntry<String, Box<String>> entry in neighbours.entries)
              entry.key: <String, Object?>{
                'map': entry.value.toMap(),
                'file': File('${directory.path}/${entry.key}.hive')
                    .readAsBytesSync()
              },
            'notes': notes.toMap(),
          };

      final CatalogueOwnedCache owned = cacheOn(store);
      final List<OwnershipToken> tokens = await fill(store, 40);
      await owned.putFetched(tokens.first, detailKey, 'detail');
      await owned.putCalculation(tokens.first, calcKey, 'calc');
      final Map<String, Object?> before = snapshot();

      await store.visit(idOf(41), sequence: store.nextVisitSequence());
      await store.visit(idOf(1), sequence: store.nextVisitSequence());
      store = await restart(store);
      await store.flush();
      expect(ownerKeys(payloads), isEmpty);
      expect(ownerKeys(calculations), isEmpty);
      notesStore = CatalogueIdentityNotes.open(box: notes);
      expect(notesStore.read(idOf(1)), note(1),
          reason: 'discoverability outlives detail eviction');
      expect(snapshot(), before);
      for (final Box<String> box in neighbours.values) {
        await box.close();
      }
      await store.dispose();
    });
  });

  group('memory copies follow ownership', () {
    Future<void> settle() async {
      for (int i = 0; i < 4; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test(
        'a detail kept in memory is dropped when its object is evicted, a late answer is not applied, and the reopen fetches again',
        () async {
      final CatalogueRecentsStore store = await open();
      final SlowRepository repository = SlowRepository();
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            catalogRepositoryProvider.overrideWithValue(repository),
            catalogueRecentsStoreProvider.overrideWithValue(store),
          ]);
      addTearDown(container.dispose);
      final String routeKey = idOf(1).value;
      await store.visit(idOf(1), sequence: store.nextVisitSequence());
      container.listen<ObjectDetailState>(
          objectDetailNotifierProvider(routeKey), (_, __) {});
      expect(repository.calls, hasLength(1));

      for (int i = 2; i <= 41; i++) {
        await store.visit(idOf(i), sequence: store.nextVisitSequence());
      }
      await settle();
      expect(repository.calls, hasLength(2),
          reason: 'the evicted object is fetched again, not served from memory');

      repository.answer(0, 'Late');
      await settle();
      expect(container.read(objectDetailNotifierProvider(routeKey)).object,
          isNull,
          reason: 'the answer that began under the old token is not applied');

      repository.answer(1, 'Fresh');
      await settle();
      expect(container.read(objectDetailNotifierProvider(routeKey)).object?.name,
          'Fresh');
      await store.dispose();
    });

    test('an object that is not a recent does current-screen work only',
        () async {
      final CatalogueRecentsStore store = await open();
      final Provider<OwnershipGuard> probe = Provider<OwnershipGuard>(
          (Ref ref) => captureOwnership(ref, idOf(7).value));
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            catalogueRecentsStoreProvider.overrideWithValue(store),
          ]);
      addTearDown(container.dispose);
      final OwnershipGuard guard = container.read(probe);
      expect(guard.ticket, isNull);
      expect(guard.stillCurrent, isTrue);
      await store.dispose();
    });
  });

  group('catalogue trivia keeps nothing outside its card', () {
    testWidgets('a second card asks again instead of reading a shared cache',
        (WidgetTester tester) async {
      int requests = 0;
      final MockClient client = MockClient((http.Request request) async {
        requests++;
        return http.Response(
            jsonEncode(<String, Object>{
              'query': <String, Object>{
                'pages': <Object>[
                  <String, String>{
                    'extract': 'Mercury is the closest planet to the Sun.',
                    'fullurl': 'https://en.wikipedia.org/wiki/Mercury_(planet)',
                  },
                ],
              },
            }),
            200);
      });
      Future<void> openCard() async {
        await tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: CelestialTriviaCard(
                    key: UniqueKey(),
                    articleTitles: const <String>['Mercury (planet)'],
                    initiallyExpanded: true,
                    client: client))));
        await tester.pumpAndSettle();
      }

      await openCard();
      expect(requests, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await openCard();
      expect(requests, 2,
          reason: 'the preview died with the first card, so no evicted '
              "object's text stays in memory");
      expect(find.byIcon(TablerIcons.infoCircle), findsOneWidget);
    });
  });

  // ---- Provisional, unmeasured budgets (CAT-06, D-11) ----------------------

  int bytesOf(String text) => utf8.encode(text).length;

  /// A payload that makes the entry (its key plus its data) exactly [total]
  /// encoded bytes.
  String payloadFor(String key, int total) => 'x' * (total - bytesOf(key));

  CalculationKey calcAt(
          {String model = 'events-v2',
          String solution = 's1',
          double latitude = 51.5,
          double longitude = -0.12,
          double elevation = 11,
          String context = 'Europe/London',
          DateTime? start,
          Duration length = const Duration(hours: 24)}) =>
      CalculationKey.tryCreate(
          model: model,
          solution: solution,
          latitude: latitude,
          longitude: longitude,
          elevationMeters: elevation,
          context: context,
          startUtc: start ?? DateTime.utc(2026, 12, 18),
          endUtc: (start ?? DateTime.utc(2026, 12, 18)).add(length))!;

  FetchedPayloadKey fetchedKey(String kind, {String release = 'r1'}) =>
      FetchedPayloadKey.tryCreate(
          kind: kind,
          source: 'sbdb',
          release: release,
          solution: 's1',
          schema: '1')!;

  group('per-owner byte budgets', () {
    test('the provisional numbers are the documented proposals', () {
      expect(CatalogueLimits.ownedFetchedMaxBytes, 64 * 1024);
      expect(CatalogueLimits.ownedCalculationMaxBytes, 128 * 1024);
      expect(CatalogueLimits.calculationMaxIntervalHours, 48);
      expect(CatalogueLimits.calculationMaxEntries, 4);
      expect(CatalogueLimits.queryCacheMaxEntries, 32);
      expect(CatalogueLimits.queryResponseMaxBytes, 24 * 1024);
      expect(CatalogueLimits.queryResponseTtlSeconds, 300);
      expect(CatalogueLimits.queryResponseMaxCandidates, 50);
      // 40 owners at the two caps plus the query cache: 7.5 MiB and 768 KiB.
      expect(
          CatalogueLimits.recentsCap *
              (CatalogueLimits.ownedFetchedMaxBytes +
                  CatalogueLimits.ownedCalculationMaxBytes),
          7.5 * 1024 * 1024);
      expect(
          CatalogueLimits.queryCacheMaxEntries *
              CatalogueLimits.queryResponseMaxBytes,
          768 * 1024);
    });

    test('a fetched payload is kept at the cap and quarantined one byte above',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final FetchedPayloadKey detail = fetchedKey('detail');
      const int cap = CatalogueLimits.ownedFetchedMaxBytes;
      expect(
          await owned.putFetched(
              ticket, detail, payloadFor(detail.wire, cap - 1)),
          RetainOutcome.retained);
      expect(
          await owned.putFetched(ticket, detail, payloadFor(detail.wire, cap)),
          RetainOutcome.retained);
      expect(owned.readFetched(ticket, detail)!.length,
          cap - bytesOf(detail.wire));
      final String kept = payloads.get(CatalogueRecentsStore.payloadKeyFor(ticket))!;

      expect(
          await owned.putFetched(
              ticket, detail, payloadFor(detail.wire, cap + 1)),
          RetainOutcome.tooLarge);
      expect(owned.quarantinedCount, 1);
      expect(payloads.get(CatalogueRecentsStore.payloadKeyFor(ticket)), kept,
          reason: 'what was already retained is untouched');
      await store.dispose();
    });

    test(
        'the cap counts the fragments together, an overwrite once, and prunes the least recently written to make room',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final FetchedPayloadKey detail = fetchedKey('detail');
      final FetchedPayloadKey orbit = fetchedKey('orbit');
      final FetchedPayloadKey elements = fetchedKey('elements');
      const int kib = 1024;
      expect(
          await owned.putFetched(
              ticket, detail, payloadFor(detail.wire, 40 * kib)),
          RetainOutcome.retained);
      expect(
          await owned.putFetched(
              ticket, orbit, payloadFor(orbit.wire, 24 * kib)),
          RetainOutcome.retained,
          reason: '40 KiB and 24 KiB together are exactly 64 KiB');
      expect(owned.readFetched(ticket, detail), isNotNull);

      // Overwriting a slot replaces its bytes: 40 KiB again still fits.
      expect(
          await owned.putFetched(
              ticket, detail, payloadFor(detail.wire, 40 * kib)),
          RetainOutcome.retained);
      expect(owned.readFetched(ticket, orbit), isNotNull);

      // Another fragment than fits (40 + 24 + 8 KiB): the least recently
      // written one (orbit, since detail was just rewritten) is pruned, no more.
      expect(
          await owned.putFetched(
              ticket, elements, payloadFor(elements.wire, 8 * kib)),
          RetainOutcome.retained);
      expect(owned.readFetched(ticket, orbit), isNull);
      expect(owned.readFetched(ticket, detail), isNotNull);
      expect(owned.readFetched(ticket, elements), isNotNull);
      expect(owned.quarantinedCount, 0);
      await store.dispose();
    });

    test(
        'a calculation is kept at 128 KiB and quarantined above it; the result is still the caller\'s',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final CalculationKey key = calcAt();
      const int cap = CatalogueLimits.ownedCalculationMaxBytes;
      expect(
          await owned.putCalculation(
              ticket, key, payloadFor(key.wire, cap - 1)),
          RetainOutcome.retained);
      expect(
          await owned.putCalculation(ticket, key, payloadFor(key.wire, cap)),
          RetainOutcome.retained);
      expect(
          await owned.putCalculation(
              ticket, key, payloadFor(key.wire, cap + 1)),
          RetainOutcome.tooLarge);
      expect(await owned.readCalculation(ticket, key), hasLength(cap - bytesOf(key.wire)),
          reason: 'the previous value stays; nothing partial was written');
      expect(owned.quarantinedCount, 1);
      await store.dispose();
    });

    test('an interval of 48 hours is kept and one minute more is quarantined',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final CalculationKey at48 =
          calcAt(length: const Duration(hours: 48));
      final CalculationKey over =
          calcAt(length: const Duration(hours: 48, minutes: 1));
      expect(await owned.putCalculation(ticket, at48, 'ok'),
          RetainOutcome.retained);
      expect(await owned.putCalculation(ticket, over, 'no'),
          RetainOutcome.intervalTooLong);
      expect(await owned.readCalculation(ticket, over), isNull);
      expect(await owned.readCalculation(ticket, at48), 'ok');
      expect(owned.quarantinedCount, 1);
      await store.dispose();
    });

    test('an owner keeps four calculations and drops the least recently used',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final List<CalculationKey> keys = <CalculationKey>[
        for (int i = 0; i < 5; i++) calcAt(start: DateTime.utc(2026, 12, 18 + i * 2)),
      ];
      for (int i = 0; i < 4; i++) {
        expect(await owned.putCalculation(ticket, keys[i], 'v$i'),
            RetainOutcome.retained);
      }
      // Reading the first makes it the most recently used.
      expect(await owned.readCalculation(ticket, keys[0]), 'v0');
      expect(await owned.putCalculation(ticket, keys[4], 'v4'),
          RetainOutcome.retained);
      expect(await owned.readCalculation(ticket, keys[1]), isNull,
          reason: 'the least recently used went');
      for (final int i in <int>[0, 2, 3, 4]) {
        expect(await owned.readCalculation(ticket, keys[i]), 'v$i');
      }
      await store.dispose();
    });

    test(
        'a changed observer, solution, model, context or interval is a different key and never reuses a calculation',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      await owned.putCalculation(ticket, calcAt(), 'london');
      expect(await owned.readCalculation(ticket, calcAt()), 'london');
      for (final CalculationKey other in <CalculationKey>[
        calcAt(latitude: 51.5000001),
        calcAt(longitude: -0.1201),
        calcAt(elevation: 12),
        calcAt(solution: 's2'),
        calcAt(model: 'events-v3'),
        calcAt(context: 'Europe/Paris'),
        calcAt(start: DateTime.utc(2026, 12, 18, 0, 1)),
        calcAt(length: const Duration(hours: 23)),
      ]) {
        expect(await owned.readCalculation(ticket, other), isNull,
            reason: other.wire);
      }
      expect(
          FetchedPayloadKey.tryCreate(
              kind: 'detail',
              source: 'sbdb',
              release: 'r1',
              solution: 's1',
              schema: '2')!.wire,
          isNot(fetchedKey('detail').wire));
      expect(CalculationKey.tryCreate(
          model: 'm', solution: 's', latitude: 91, longitude: 0,
          elevationMeters: 0, context: 'c',
          startUtc: DateTime.utc(2026), endUtc: DateTime.utc(2027)), isNull);
      expect(calcAt(length: const Duration(hours: 1)).interval,
          const Duration(hours: 1));
      await store.dispose();
    });

    test(
        'quarantine and pruning never touch the ledger, the identity notes or another owner',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final CatalogueIdentityNotes notesStore = CatalogueIdentityNotes.open(box: notes);
      await notesStore.write(note(1));
      await notesStore.flush();
      final List<OwnershipToken> tokens = await fill(store, 2);
      await owned.putFetched(tokens[1], fetchedKey('detail'), 'other owner');
      final String ledgerBefore = ledger.get(CatalogueRecentsStore.ledgerKey)!;
      final Map<dynamic, String> notesBefore = notes.toMap().cast<dynamic, String>();
      final String otherBefore =
          payloads.get(CatalogueRecentsStore.payloadKeyFor(tokens[1]))!;

      await owned.putFetched(tokens[0], fetchedKey('detail'),
          'x' * (CatalogueLimits.ownedFetchedMaxBytes + 1));
      await owned.putCalculation(tokens[0], calcAt(length: const Duration(days: 9)), 'x');
      expect(owned.quarantinedCount, 2);
      expect(ledger.get(CatalogueRecentsStore.ledgerKey), ledgerBefore);
      expect(notes.toMap(), notesBefore);
      expect(payloads.get(CatalogueRecentsStore.payloadKeyFor(tokens[1])), otherBefore);
      expect(ownerKeys(payloads),
          <String>[CatalogueRecentsStore.payloadKeyFor(tokens[1])]);
      await store.dispose();
    });

    test('a damaged owner record is never offered and the next write replaces it',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueOwnedCache owned = cacheOn(store);
      final OwnershipToken ticket = (await fill(store, 1)).single;
      final String key = CatalogueRecentsStore.payloadKeyFor(ticket);
      await payloads.put(key, '{"v":1,"n":3,"e":[{"k":"a"}]}');
      await calculations.put(key, 'not json');
      expect(owned.readFetched(ticket, fetchedKey('detail')), isNull);
      expect(await owned.readCalculation(ticket, calcAt()), isNull);
      expect(await owned.putFetched(ticket, fetchedKey('detail'), 'fresh'),
          RetainOutcome.retained);
      expect(await owned.putCalculation(ticket, calcAt(), 'fresh'),
          RetainOutcome.retained);
      expect(owned.readFetched(ticket, fetchedKey('detail')), 'fresh');
      expect(await owned.readCalculation(ticket, calcAt()), 'fresh');
      await store.dispose();
    });
  });

  group('transient query cache', () {
    final QueryCacheKey base = QueryCacheKey.tryCreate(
        source: 'astr', release: 'r1', mode: 'name', term: 'andromeda')!;
    QueryResponse response(List<int> ids, {String name = 'Name'}) =>
        QueryResponse(<QueryCandidate>[
          for (final int i in ids) QueryCandidate(idOf(i), name)
        ]);
    DateTime clock = DateTime.utc(2026, 12, 18, 12);
    CatalogueQueryCache cache() => CatalogueQueryCache(now: () => clock);
    setUp(() => clock = DateTime.utc(2026, 12, 18, 12));

    test('holds 32 responses and drops the least recently used for the 33rd',
        () {
      final CatalogueQueryCache queries = cache();
      final int generation = queries.begin();
      QueryCacheKey keyOf(int i) => QueryCacheKey.tryCreate(
          source: 'astr', release: 'r1', mode: 'name', term: 't$i')!;
      for (int i = 0; i < 32; i++) {
        expect(queries.put(generation, keyOf(i), response(<int>[i])),
            QueryCacheOutcome.stored);
      }
      expect(queries.length, 32);
      expect(queries.get(keyOf(0)), isNotNull, reason: 'a read is a use');
      expect(queries.put(generation, keyOf(32), response(<int>[32])),
          QueryCacheOutcome.stored);
      expect(queries.length, 32);
      expect(queries.get(keyOf(1)), isNull);
      expect(queries.get(keyOf(0)), isNotNull);
      expect(queries.get(keyOf(32)), isNotNull);
    });

    test('a response is kept at 24 KiB and refused one byte above', () {
      final QueryCacheKey key = base;
      QueryResponse sized(int total) {
        final int empty = response(<int>[1], name: '').encodedBytes;
        return QueryResponse(
            <QueryCandidate>[QueryCandidate(idOf(1), 'x' * (total - empty))]);
      }
      final int limit = CatalogueLimits.queryResponseMaxBytes;
      expect(sized(limit).encodedBytes, limit);
      final CatalogueQueryCache queries = cache();
      final int generation = queries.begin();
      expect(queries.put(generation, key, sized(limit - 1)),
          QueryCacheOutcome.stored);
      expect(queries.put(generation, key, sized(limit)),
          QueryCacheOutcome.stored);
      expect(queries.put(generation, key, sized(limit + 1)),
          QueryCacheOutcome.tooLarge);
      expect(queries.get(key)!.encodedBytes, limit,
          reason: 'the earlier answer is not replaced by an oversize one');
    });

    test('50 candidates are kept and 51 are refused', () {
      final CatalogueQueryCache queries = cache();
      final int generation = queries.begin();
      expect(
          queries.put(generation, base,
              response(<int>[for (int i = 1; i <= 50; i++) i])),
          QueryCacheOutcome.stored);
      expect(
          queries.put(generation, base,
              response(<int>[for (int i = 1; i <= 51; i++) i])),
          QueryCacheOutcome.tooManyCandidates);
      expect(queries.get(base)!.candidates, hasLength(50));
    });

    test('a response expires after five minutes, not before', () {
      final CatalogueQueryCache queries = cache();
      queries.put(queries.begin(), base, response(<int>[1]));
      clock = clock.add(const Duration(minutes: 4, seconds: 59));
      expect(queries.get(base), isNotNull);
      clock = DateTime.utc(2026, 12, 18, 12, 5);
      expect(queries.get(base), isNull);
      expect(queries.length, 0, reason: 'an expired response is dropped');
    });

    test('incomplete, truncated and failed answers are never cached; a complete empty one is',
        () {
      final CatalogueQueryCache queries = cache();
      final int generation = queries.begin();
      for (final QueryResponse bad in <QueryResponse>[
        const QueryResponse(<QueryCandidate>[], complete: false),
        const QueryResponse(<QueryCandidate>[], truncated: true),
        const QueryResponse(<QueryCandidate>[], failed: true),
      ]) {
        expect(queries.put(generation, base, bad), QueryCacheOutcome.notCacheable);
        expect(queries.get(base), isNull,
            reason: 'never becomes a successful miss');
      }
      expect(queries.put(generation, base, const QueryResponse(<QueryCandidate>[])),
          QueryCacheOutcome.stored);
      expect(queries.get(base)!.candidates, isEmpty);
    });

    test('every part of the key matters', () {
      final CatalogueQueryCache queries = cache();
      queries.put(queries.begin(), base, response(<int>[1]));
      QueryCacheKey? alter(
              {String source = 'astr',
              String release = 'r1',
              String mode = 'name',
              String term = 'andromeda',
              String? family,
              String? namespace,
              String? cursor}) =>
          QueryCacheKey.tryCreate(
              source: source,
              release: release,
              mode: mode,
              term: term,
              family: family,
              namespace: namespace,
              cursor: cursor);
      for (final QueryCacheKey? other in <QueryCacheKey?>[
        alter(source: 'other'),
        alter(release: 'r2'),
        alter(mode: 'designation'),
        alter(term: 'andromed'),
        alter(family: 'deepSky'),
        alter(namespace: 'messier'),
        alter(cursor: 'page2'),
      ]) {
        expect(queries.get(other!), isNull);
      }
      expect(queries.get(alter()!), isNotNull);
      expect(
          QueryCacheKey.tryCreate(
              source: 'a|b', release: 'r', mode: 'm', term: 't'),
          isNull);
    });

    test('a changed version clears the cache and a late answer for the old generation is refused',
        () {
      final CatalogueQueryCache queries = cache();
      queries.setVersion('astr', 'r1');
      final int first = queries.begin();
      expect(queries.put(first, base, response(<int>[1])),
          QueryCacheOutcome.stored);
      queries.setVersion('astr', 'r1');
      expect(queries.get(base), isNotNull,
          reason: 'the same version changes nothing');

      final int inFlight = queries.begin();
      queries.setVersion('astr', 'r2');
      expect(queries.get(base), isNull);
      expect(queries.generation, greaterThan(first));
      expect(queries.put(inFlight, base, response(<int>[2])),
          QueryCacheOutcome.staleGeneration);
      expect(queries.get(base), isNull, reason: 'it did not overwrite');
      expect(queries.put(queries.begin(), base, response(<int>[3])),
          QueryCacheOutcome.stored);
      queries.clear();
      expect(queries.length, 0);
    });

    test('stripping an evicted object drops the responses that list it and no others',
        () {
      final CatalogueQueryCache queries = cache();
      final int generation = queries.begin();
      QueryCacheKey keyOf(String t) => QueryCacheKey.tryCreate(
          source: 'astr', release: 'r1', mode: 'name', term: t)!;
      queries.put(generation, keyOf('a'), response(<int>[1, 2]));
      queries.put(generation, keyOf('b'), response(<int>[2, 3]));
      queries.put(generation, keyOf('c'), response(<int>[3, 4]));
      expect(queries.stripObject(idOf(2)), 2);
      expect(queries.get(keyOf('a')), isNull);
      expect(queries.get(keyOf('b')), isNull);
      expect(queries.get(keyOf('c')), isNotNull);
      expect(queries.stripObject(idOf(9)), 0);
    });

    test('an eviction strips the query references and leaves the installed index and notes alone',
        () async {
      final CatalogueRecentsStore store = await open();
      final CatalogueIdentityNotes notesStore = CatalogueIdentityNotes.open(box: notes);
      await notesStore.write(note(1));
      await notesStore.flush();
      final Map<dynamic, String> notesBefore = notes.toMap().cast<dynamic, String>();
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[
            catalogueRecentsStoreProvider.overrideWithValue(store),
          ]);
      addTearDown(container.dispose);
      final CatalogueQueryCache queries =
          container.read(catalogueQueryCacheProvider);
      queries.put(queries.begin(), base, response(<int>[1, 2]));
      final QueryCacheKey other = QueryCacheKey.tryCreate(
          source: 'astr', release: 'r1', mode: 'name', term: 'other')!;
      queries.put(queries.begin(), other, response(<int>[30]));

      await fill(store, 41);
      await store.flush();
      for (int i = 0; i < 4; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(queries.get(base), isNull, reason: 'object 1 was evicted');
      expect(queries.get(other), isNotNull);
      expect(notes.toMap(), notesBefore,
          reason: 'discoverability does not depend on detail ownership');
      await store.dispose();
    });
  });
}
