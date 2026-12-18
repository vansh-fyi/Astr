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
}
