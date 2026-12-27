// The legacy-ID table is the permanent redirect target for every legacy
// identifier (plan 12-10, D-09). These tests prove it is complete against the
// repository inventory, joins objects only through stated namespace keys, and
// equals the owner-approved genesis ledger it was generated from.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table_data.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

/// One expected entry read straight from the ledger file.
class _LedgerEntry {
  _LedgerEntry(this.idText, this.name, this.family);

  final String idText;
  final String name;
  final String family;
  final List<(String, String)> keys = <(String, String)>[];
}

/// Reads mint and bind lines of docs/data/catalogue-id-ledger.jsonl (the test
/// runs from the repository root).
List<_LedgerEntry> _readLedger() {
  final List<String> lines = File('docs/data/catalogue-id-ledger.jsonl').readAsLinesSync().where((String l) => l.isNotEmpty).toList();
  final Map<String, _LedgerEntry> entries = <String, _LedgerEntry>{};
  for (final String line in lines) {
    final Map<String, Object?> record = jsonDecode(line) as Map<String, Object?>;
    final String id = record['id']! as String;
    final String kind = record['kind']! as String;
    if (kind == 'mint') {
      entries[id] = _LedgerEntry(id, record['name']! as String, record['family']! as String);
    }
    if (kind == 'mint' || kind == 'bind') {
      entries[id]!.keys.add((record['ns']! as String, record['key']! as String));
    }
  }
  return entries.values.toList();
}

ObjectId? _canonical(AliasNamespace namespace, String key) => LegacyIdTable.genesis.canonicalFor(namespace, key);

void main() {
  final LegacyIdTable table = LegacyIdTable.genesis;

  test('the table has 140 entries with 140 distinct hosted ObjectIds and no fixture id', () {
    final List<LegacyIdEntry> entries = table.entries.toList();

    // 34 from genesis, then 106 appended in December 2026 (docs/data/catalogue-growth-2026-12.json).
    expect(entries, hasLength(140));
    expect(entries.map((LegacyIdEntry e) => e.id).toSet(), hasLength(140));
    for (final LegacyIdEntry entry in entries) {
      expect(entry.id.scope, ObjectIdScope.hosted, reason: entry.displayName);
      expect(entry.id.value.startsWith('1FXT'), isFalse, reason: entry.displayName);
    }
  });

  group('inventory coverage', () {
    test('every seed object has a legacy_seed key in the table', () async {
      final List<CelestialObject> seed = (await CatalogRepositoryImpl().getAllObjects()).getOrElse((_) => <CelestialObject>[]);

      expect(seed, hasLength(138));
      for (final CelestialObject object in seed) {
        expect(_canonical(AliasNamespace.legacySeed, object.id), isNotNull, reason: object.id);
      }
    });

    test('every CelestialBody name (including pluto) has a legacy_seed key', () {
      for (final CelestialBody body in CelestialBody.values) {
        expect(_canonical(AliasNamespace.legacySeed, body.name), isNotNull, reason: body.name);
      }
      expect(CelestialBody.values, hasLength(10));
    });

    test('SQLite star rows 1 to 4 and DSO rows 1 to 3 all resolve', () {
      for (final int row in <int>[1, 2, 3, 4]) {
        expect(_canonical(AliasNamespace.legacySqliteStar, '$row'), isNotNull, reason: 'star $row');
      }
      for (final int row in <int>[1, 2, 3]) {
        expect(_canonical(AliasNamespace.legacySqliteDso, '$row'), isNotNull, reason: 'dso $row');
      }
    });
  });

  group('collapses by stated namespace keys', () {
    test('SQLite stars 1, 2 and 3 are the seed Sirius, Vega and Betelgeuse, and their HIP keys agree', () {
      const Map<String, (String, String)> expected = <String, (String, String)>{
        '1': ('sirius', '32349'),
        '2': ('vega', '91262'),
        '3': ('betelgeuse', '27989'),
      };
      for (final MapEntry<String, (String, String)> row in expected.entries) {
        final ObjectId? seedId = _canonical(AliasNamespace.legacySeed, row.value.$1);
        expect(seedId, isNotNull, reason: row.value.$1);
        expect(_canonical(AliasNamespace.legacySqliteStar, row.key), seedId, reason: 'star ${row.key}');
        expect(_canonical(AliasNamespace.hip, row.value.$2), seedId, reason: 'hip ${row.value.$2}');
      }
    });

    test('SQLite DSOs 1, 2 and 3 are the seed Andromeda Galaxy, Orion Nebula and Pleiades, and Messier and NGC keys agree', () {
      const Map<String, (String, String, String?)> expected = <String, (String, String, String?)>{
        '1': ('andromeda-galaxy', 'M31', 'NGC224'),
        '2': ('orion-nebula', 'M42', 'NGC1976'),
        '3': ('pleiades', 'M45', null),
      };
      for (final MapEntry<String, (String, String, String?)> row in expected.entries) {
        final (String slug, String messier, String? ngc) = row.value;
        final ObjectId? seedId = _canonical(AliasNamespace.legacySeed, slug);
        expect(seedId, isNotNull, reason: slug);
        expect(_canonical(AliasNamespace.legacySqliteDso, row.key), seedId, reason: 'dso ${row.key}');
        expect(_canonical(AliasNamespace.messier, messier), seedId, reason: messier);
        if (ngc != null) expect(_canonical(AliasNamespace.ngc, ngc), seedId, reason: ngc);
      }
    });

    test('Polaris (SQLite star 4) has an identity but no legacy_seed key', () {
      final ObjectId polaris = _canonical(AliasNamespace.legacySqliteStar, '4')!;

      expect(table.entryFor(polaris), isNotNull);
      expect(table.seedSlugFor(polaris), isNull);
      expect(table.entryFor(polaris)!.keys.any((LegacyKey k) => k.namespace == AliasNamespace.hip), isTrue);
    });

    test('andromeda (the constellation) and andromeda-galaxy are different objects', () {
      final ObjectId? constellation = _canonical(AliasNamespace.legacySeed, 'andromeda');
      final ObjectId? galaxy = _canonical(AliasNamespace.legacySeed, 'andromeda-galaxy');

      expect(constellation, isNotNull);
      expect(galaxy, isNotNull);
      expect(constellation, isNot(galaxy));
    });

    test('a key matches only inside its own namespace and exactly', () {
      expect(_canonical(AliasNamespace.hip, 'sirius'), isNull);
      expect(_canonical(AliasNamespace.legacySeed, 'Sirius'), isNull);
      expect(_canonical(AliasNamespace.legacySeed, '32349'), isNull);
    });
  });

  test('the generated Dart data equals the genesis ledger entry for entry', () {
    final List<_LedgerEntry> ledger = _readLedger();

    expect(legacyGenesisData, hasLength(ledger.length));
    for (int i = 0; i < ledger.length; i++) {
      final LegacyIdEntryData data = legacyGenesisData[i];
      expect(data.idText, ledger[i].idText, reason: 'entry $i id');
      expect(data.name, ledger[i].name, reason: 'entry $i name');
      expect(data.family, ledger[i].family, reason: 'entry $i family');
      expect(
        <(String, String)>[for (final LegacyKeyData key in data.keys) (key.namespace, key.key)],
        ledger[i].keys,
        reason: 'entry $i keys',
      );
    }
  });

  group('malformed data is rejected rather than guessed', () {
    test('a duplicate legacy key throws', () {
      expect(
        () => LegacyIdTable.fromData(const <LegacyIdEntryData>[
          LegacyIdEntryData(idText: '0000000000001', name: 'A', family: 'star', keys: <LegacyKeyData>[LegacyKeyData('legacy_seed', 'a')]),
          LegacyIdEntryData(idText: '0000000000002', name: 'B', family: 'star', keys: <LegacyKeyData>[LegacyKeyData('legacy_seed', 'a')]),
        ]),
        throwsStateError,
      );
    });

    test('an unrecognised namespace throws', () {
      expect(
        () => LegacyIdTable.fromData(const <LegacyIdEntryData>[
          LegacyIdEntryData(idText: '0000000000001', name: 'A', family: 'star', keys: <LegacyKeyData>[LegacyKeyData('not_a_namespace', 'a')]),
        ]),
        throwsStateError,
      );
    });
  });
}
