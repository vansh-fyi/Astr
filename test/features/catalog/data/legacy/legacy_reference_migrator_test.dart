// Tests for LegacyReferenceMigrator (plan 12-12, CAT-02, D-09): legacy saved
// references move to canonical IDs through the redirect table, caller metadata
// survives, unresolvable references are kept, reruns write nothing, and no
// other persisted data (locations, preferences) is read or written.
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/legacy_reference_migrator.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/identity/saved_object_reference.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const String _kReferencesKey = 'object_references';

/// A store over a map that stands for the whole persisted app state. It only
/// ever touches the object-reference key, and records every key it is asked for.
class SpyReferenceStore implements IReferenceStore {
  SpyReferenceStore(this.state);

  final Map<String, Object?> state;
  final Set<String> accessedKeys = <String>{};
  int writeCount = 0;

  @override
  Future<List<StoredObjectReference>> readAll() async {
    accessedKeys.add(_kReferencesKey);
    final List<Object?> rows = (state[_kReferencesKey] as List<Object?>?) ?? <Object?>[];
    return <StoredObjectReference>[
      for (final Object? row in rows)
        StoredObjectReference(
          rawId: (row! as Map<String, Object?>)['rawId']! as String,
          savedAt: DateTime.parse((row as Map<String, Object?>)['savedAt']! as String),
          metadata: Map<String, Object?>.from((row['metadata']! as Map<Object?, Object?>).cast<String, Object?>()),
        ),
    ];
  }

  /// Called inside [replaceIfUnchanged] before the comparison, to simulate a
  /// reference saved by someone else between the migrator's read and write.
  void Function(Map<String, Object?> state)? beforeCompare;

  @override
  Future<bool> replaceIfUnchanged({required List<StoredObjectReference> expected, required List<StoredObjectReference> next}) async {
    accessedKeys.add(_kReferencesKey);
    beforeCompare?.call(state);
    if (!listEquals(await readAll(), expected)) return false;
    writeCount++;
    state[_kReferencesKey] = <Object?>[
      for (final StoredObjectReference r in next)
        <String, Object?>{'rawId': r.rawId, 'savedAt': r.savedAt.toIso8601String(), 'metadata': r.metadata},
    ];
    return true;
  }
}

Map<String, Object?> _row(String rawId, DateTime savedAt, Map<String, Object?> metadata) =>
    <String, Object?>{'rawId': rawId, 'savedAt': savedAt.toIso8601String(), 'metadata': metadata};

void main() {
  final LegacyIdTable table = LegacyIdTable.genesis;
  final LegacyReferenceMigrator migrator = LegacyReferenceMigrator(table);
  final ObjectId siriusId = table.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
  final ObjectId vegaId = table.canonicalFor(AliasNamespace.legacySeed, 'vega')!;
  final DateTime t1 = DateTime.utc(2026, 3, 1, 20);
  final DateTime t2 = DateTime.utc(2026, 4, 2, 21, 30);
  final DateTime t3 = DateTime.utc(2026, 5, 3, 22);

  final Map<String, Object?> richMetadata = <String, Object?>{
    'note': 'from Home',
    'tags': <Object?>['a', 'b'],
    'nested': <String, Object?>{'n': 1, 'x': null},
  };

  test('a legacy slug migrates to the canonical ID with metadata and date carried over', () {
    final ReferenceMigrationOutcome outcome =
        migrator.migrateOne(StoredObjectReference(rawId: 'sirius', savedAt: t1, metadata: richMetadata));

    expect(outcome, isA<ReferenceMigrated>());
    final SavedObjectReference saved = (outcome as ReferenceMigrated).reference;
    expect(saved.id, siriusId);
    expect(saved.savedAt, t1);
    expect(saved.metadata, richMetadata);
    expect(saved.metadata['tags'], <Object?>['a', 'b']);
    expect((saved.metadata['nested']! as Map<Object?, Object?>)['x'], isNull);
  });

  test('metadata is a deep copy: changing the caller map afterwards does not change the reference', () {
    final List<Object?> tags = <Object?>['a'];
    final Map<String, Object?> source = <String, Object?>{'tags': tags};
    final StoredObjectReference ref = StoredObjectReference(rawId: 'sirius', savedAt: t1, metadata: source);
    tags.add('b');
    source['extra'] = 1;
    expect(ref.metadata, <String, Object?>{'tags': <Object?>['a']});
    expect(() => ref.metadata['k'] = 1, throwsUnsupportedError);
  });

  test('an already canonical ID is reported as such, including one the table never minted', () {
    final ReferenceMigrationOutcome known = migrator.migrateOne(StoredObjectReference(rawId: siriusId.value, savedAt: t1));
    final ReferenceMigrationOutcome unknown = migrator.migrateOne(StoredObjectReference(rawId: '4000000000000', savedAt: t1));

    expect(known, isA<ReferenceAlreadyCanonical>());
    expect((known as ReferenceAlreadyCanonical).reference.id, siriusId);
    expect(unknown, isA<ReferenceAlreadyCanonical>());
    expect((unknown as ReferenceAlreadyCanonical).reference.id, ObjectId.parse('4000000000000'));
  });

  test('an unknown identifier is unresolvable and carries the original untouched', () {
    final StoredObjectReference original = StoredObjectReference(rawId: 'no-such-object', savedAt: t2, metadata: richMetadata);
    final ReferenceMigrationOutcome outcome = migrator.migrateOne(original);

    expect(outcome, isA<ReferenceUnresolvable>());
    expect((outcome as ReferenceUnresolvable).original, original);
    expect(outcome.original.rawId, 'no-such-object');
    expect(outcome.original.savedAt, t2);
    expect(outcome.original.metadata, richMetadata);
  });

  group('migrateStore', () {
    Map<String, Object?> appState() => <String, Object?>{
          'observer_last_location_v1': <String, Object?>{'lat': 51.5, 'lon': -0.12, 'name': 'London'},
          'gps_reminder_v1': <String, Object?>{'shown': true},
          'tos_accepted': true,
          'hive_locations': <Object?>[
            <String, Object?>{'id': 'loc-1', 'name': 'Home', 'latitude': 51.5, 'longitude': -0.12, 'bortleClass': 4},
          ],
          'sqlite_locations_rows': <Object?>[
            <String, Object?>{'id': 1, 'name': 'Cabin', 'placeName': 'Wales'},
          ],
          _kReferencesKey: <Object?>[
            _row('sirius', t1, richMetadata),
            _row('no-such-object', t2, <String, Object?>{'note': 'keep me'}),
            _row(vegaId.value, t3, <String, Object?>{}),
            _row('vega', t3, <String, Object?>{'tags': <Object?>[]}),
          ],
        };

    test('reports the counts, writes only the reference list and leaves all other state identical', () async {
      final Map<String, Object?> state = appState();
      final Map<String, Object?> untouchedBefore = <String, Object?>{
        for (final MapEntry<String, Object?> e in appState().entries)
          if (e.key != _kReferencesKey) e.key: e.value,
      };
      final SpyReferenceStore store = SpyReferenceStore(state);

      final ReferenceMigrationReport report = await migrator.migrateStore(store);

      expect(report, const ReferenceMigrationReport(migrated: 2, alreadyCanonical: 1, unresolvable: 1));
      expect(store.accessedKeys, <String>{_kReferencesKey});
      expect(store.writeCount, 1);
      for (final MapEntry<String, Object?> e in untouchedBefore.entries) {
        expect(state[e.key], e.value, reason: e.key);
      }
      final List<Object?> rows = state[_kReferencesKey]! as List<Object?>;
      expect((rows[0]! as Map<String, Object?>)['rawId'], siriusId.value);
      expect((rows[0]! as Map<String, Object?>)['metadata'], richMetadata);
      expect((rows[1]! as Map<String, Object?>)['rawId'], 'no-such-object');
      expect((rows[1]! as Map<String, Object?>)['metadata'], <String, Object?>{'note': 'keep me'});
      expect((rows[2]! as Map<String, Object?>)['rawId'], vegaId.value);
      expect((rows[3]! as Map<String, Object?>)['rawId'], vegaId.value);
    });

    test('two rows that name one object stay two rows: migration never merges or drops saved data', () async {
      final Map<String, Object?> state = <String, Object?>{
        _kReferencesKey: <Object?>[
          _row('vega', t1, <String, Object?>{'note': 'first'}),
          _row(vegaId.value, t2, <String, Object?>{'note': 'second'}),
        ],
      };

      await migrator.migrateStore(SpyReferenceStore(state));

      final List<Object?> rows = state[_kReferencesKey]! as List<Object?>;
      expect(rows.length, 2);
      expect(<Object?>[for (final Object? r in rows) (r! as Map<String, Object?>)['rawId']], <String>[vegaId.value, vegaId.value]);
      expect(<Object?>[for (final Object? r in rows) ((r! as Map<String, Object?>)['metadata']! as Map<Object?, Object?>)['note']],
          <String>['first', 'second']);
    });

    test('a reference saved between the read and the write is not lost: the migration re-reads', () async {
      final Map<String, Object?> state = appState();
      final SpyReferenceStore store = SpyReferenceStore(state);
      int calls = 0;
      store.beforeCompare = (Map<String, Object?> s) {
        calls++;
        if (calls == 1) {
          (s[_kReferencesKey]! as List<Object?>).add(_row('altair', t3, <String, Object?>{'note': 'saved meanwhile'}));
        }
      };

      final ReferenceMigrationReport report = await migrator.migrateStore(store);

      final List<Object?> rows = state[_kReferencesKey]! as List<Object?>;
      expect(rows.length, 5);
      expect(<Object?>[for (final Object? r in rows) ((r! as Map<String, Object?>)['metadata']! as Map<Object?, Object?>)['note']],
          contains('saved meanwhile'));
      expect(report.migrated, 3);
      expect(store.writeCount, 1);
    });

    test('a store that keeps changing throws a conflict and writes nothing', () async {
      final Map<String, Object?> state = appState();
      final Object? before = state[_kReferencesKey];
      final SpyReferenceStore store = SpyReferenceStore(state)
        ..beforeCompare = (Map<String, Object?> s) => (s[_kReferencesKey]! as List<Object?>).add(_row('altair', t3, <String, Object?>{}));

      await expectLater(migrator.migrateStore(store), throwsA(isA<ReferenceStoreConflict>()));

      expect(store.writeCount, 0);
      expect(identical(state[_kReferencesKey], before), isTrue);
    });

    test('a second run migrates nothing and does not write', () async {
      final Map<String, Object?> state = appState();
      final SpyReferenceStore store = SpyReferenceStore(state);
      await migrator.migrateStore(store);
      final Object? afterFirst = state[_kReferencesKey];
      store.writeCount = 0;

      final ReferenceMigrationReport second = await migrator.migrateStore(store);

      expect(second.migrated, 0);
      expect(second, const ReferenceMigrationReport(migrated: 0, alreadyCanonical: 3, unresolvable: 1));
      expect(store.writeCount, 0);
      expect(state[_kReferencesKey], afterFirst);
    });

    test('order and saved dates are preserved', () async {
      final Map<String, Object?> state = appState();
      await migrator.migrateStore(SpyReferenceStore(state));

      final List<Object?> rows = state[_kReferencesKey]! as List<Object?>;
      expect(<Object?>[for (final Object? r in rows) (r! as Map<String, Object?>)['savedAt']], <String>[
        t1.toIso8601String(),
        t2.toIso8601String(),
        t3.toIso8601String(),
        t3.toIso8601String(),
      ]);
      expect(rows.length, 4);
    });

    test('an empty store reports zeros and writes nothing', () async {
      final SpyReferenceStore store = SpyReferenceStore(<String, Object?>{});
      final ReferenceMigrationReport report = await migrator.migrateStore(store);
      expect(report, const ReferenceMigrationReport(migrated: 0, alreadyCanonical: 0, unresolvable: 0));
      expect(store.writeCount, 0);
    });
  });
}
