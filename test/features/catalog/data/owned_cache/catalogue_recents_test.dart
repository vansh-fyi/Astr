// CatalogueRecentsStore (CAT-06, D-09, D-10): the newest 40 distinct opened
// objects and their ownership generations live in one Hive ledger record that
// a restart restores. Real Hive boxes in a temporary directory, closed and
// reopened; nothing here touches a network.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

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

IdentityRecord note(int n, {String? name}) => IdentityRecord.tryCreate(
    id: idOf(n), family: ObjectFamily.star, name: name ?? 'Star $n')!;

void main() {
  late Directory directory;
  late Box<String> ledger;
  late Box<String> payloads;
  late Box<String> notes;

  Future<CatalogueRecentsStore> open() async {
    if (!ledger.isOpen) ledger = await Hive.openBox<String>('ledger');
    if (!payloads.isOpen) payloads = await Hive.openBox<String>('payloads');
    if (!notes.isOpen) notes = await Hive.openBox<String>('notes');
    return CatalogueRecentsStore.open(ledgerBox: ledger, payloadBox: payloads);
  }

  /// A restart: both boxes close and open again from disk.
  Future<CatalogueRecentsStore> restart(CatalogueRecentsStore store) async {
    await store.dispose();
    await ledger.close();
    await payloads.close();
    await notes.close();
    return open();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-recents-test-');
    Hive.init(directory.path);
    ledger = await Hive.openBox<String>('ledger');
    payloads = await Hive.openBox<String>('payloads');
    notes = await Hive.openBox<String>('notes');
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
}
