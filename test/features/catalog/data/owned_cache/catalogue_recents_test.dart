// CatalogueRecentsStore (CAT-06, D-09, D-10): the newest 40 distinct opened
// objects and their ownership generations live in one Hive ledger record that
// a restart restores. Real Hive boxes in a temporary directory, closed and
// reopened; nothing here touches a network.
import 'dart:io';

import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// A distinct, valid hosted ID for index [n] (below 1,024).
ObjectId idOf(int n) => ObjectId.parse('1${'0' * 10}${_alphabet[(n ~/ 32) % 32]}${_alphabet[n % 32]}');

void main() {
  late Directory directory;
  late Box<String> ledger;
  late Box<String> payloads;

  Future<CatalogueRecentsStore> open() async {
    if (!ledger.isOpen) ledger = await Hive.openBox<String>('ledger');
    if (!payloads.isOpen) payloads = await Hive.openBox<String>('payloads');
    return CatalogueRecentsStore.open(ledgerBox: ledger, payloadBox: payloads);
  }

  /// A restart: both boxes close and open again from disk.
  Future<CatalogueRecentsStore> restart(CatalogueRecentsStore store) async {
    await store.dispose();
    await ledger.close();
    await payloads.close();
    return open();
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-recents-test-');
    Hive.init(directory.path);
    ledger = await Hive.openBox<String>('ledger');
    payloads = await Hive.openBox<String>('payloads');
  });
  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  group('one visit', () {
    test('is recorded once and restored after a restart with the same token', () async {
      CatalogueRecentsStore store = await open();
      final RecentsVisitOutcome outcome = await store.visit(idOf(1), sequence: store.nextVisitSequence());
      expect(outcome, isA<RecentsVisited>());
      final OwnershipToken token = (outcome as RecentsVisited).token;
      expect(store.recents, <ObjectId>[idOf(1)]);

      store = await restart(store);
      expect(store.recents, <ObjectId>[idOf(1)]);
      expect(store.tokenFor(idOf(1)), token);
      expect(store.isCurrent(token), isTrue);
      expect(ledger.keys, <String>['ledger'], reason: 'one ledger record, not a record per object');
      await store.dispose();
    });

    test('opening it again promotes the entry, keeps its token and adds no duplicate', () async {
      final CatalogueRecentsStore store = await open();
      final OwnershipToken first = ((await store.visit(idOf(1), sequence: store.nextVisitSequence())) as RecentsVisited).token;
      await store.visit(idOf(2), sequence: store.nextVisitSequence());
      final RecentsVisited again = (await store.visit(idOf(1), sequence: store.nextVisitSequence())) as RecentsVisited;
      expect(again.promoted, isTrue);
      expect(again.token, first);
      expect(store.recents, <ObjectId>[idOf(1), idOf(2)]);
      await store.dispose();
    });
  });

  group('the cap', () {
    test('the 41st distinct open evicts the oldest and leaves exactly 40', () async {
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
}
