// IdentityRecord: the minimal per-device identity note (D-15). Five keys only,
// at most 512 bytes serialised, no timestamps or physical data, redirect-aware
// on read, and a live-only (device scope) object always carries a provider
// alias. The cases come from the "identity_records" suite of
// docs/data/catalogue-identity-vectors.json, which
// scripts/catalogue_identity_check.py replays.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

import 'identity_fixtures.dart';

/// Vectors write long text as `{"repeat": char, "count": n}`.
String _text(Object? raw) => raw is Map<String, dynamic> ? (raw['repeat'] as String) * (raw['count'] as int) : raw! as String;

List<IdentityAlias> _aliases(List<dynamic> raw) => <IdentityAlias>[
      for (final dynamic a in raw)
        IdentityAlias(namespaceWire: (a as Map<String, dynamic>)['ns'] as String, text: _text(a['text'])),
    ];

/// A text that is not a canonical ObjectId can never reach tryCreate (its
/// parameter is an ObjectId), so it counts as a rejected record.
IdentityRecord? _create(Map<String, dynamic> input) {
  final ObjectId? id = ObjectId.tryParse(input['id'] as String);
  if (id == null) return null;
  return IdentityRecord.tryCreate(
    id: id,
    family: ObjectFamily.values.byName(input['family'] as String),
    name: _text(input['name']),
    aliases: _aliases(input['aliases'] as List<dynamic>),
  );
}

IdentityRecord _must(Map<String, dynamic> input) {
  final IdentityRecord? record = _create(input);
  expect(record, isNotNull, reason: 'fixture record must be valid: ${json.encode(input)}');
  return record!;
}

void main() {
  final File file = File('docs/data/catalogue-identity-vectors.json');
  final Map<String, dynamic> vectors = json.decode(file.readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> suite = vectors['identity_records'] as Map<String, dynamic>;
  final Map<String, dynamic> redirects = vectors['redirects'] as Map<String, dynamic>;
  final IdentityRecordResolver resolver = IdentityRecordResolver(IdentityRedirectResolver(VectorRedirectTable(redirects)));

  Map<String, dynamic> named(String list, String id) =>
      (suite[list] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((Map<String, dynamic> c) => c['id'] == id);

  group('IdentityRecord limits mirror the shared constants', () {
    test('suite limits equal CatalogueLimits', () {
      final Map<String, dynamic> limits = suite['limits'] as Map<String, dynamic>;
      expect(limits['max_bytes'], CatalogueLimits.identityRecordMaxBytes);
      expect(limits['max_aliases'], CatalogueLimits.identityRecordMaxAliases);
      expect(limits['alias_max_bytes'], CatalogueLimits.identityRecordAliasMaxBytes);
      expect(limits['name_max_bytes'], CatalogueLimits.identityRecordNameMaxBytes);
    });
  });

  group('IdentityRecord.tryCreate shared vectors', () {
    for (final Map<String, dynamic> c in (suite['create_cases'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      test('${c['id']} is ${c['expect']}', () {
        final IdentityRecord? record = _create(c['input'] as Map<String, dynamic>);
        if (c['expect'] == 'rejected') {
          expect(record, isNull, reason: c['reason'] as String?);
          return;
        }
        expect(record, isNotNull);
        expect(record!.aliases.length, c['alias_count']);
        if (c.containsKey('json')) expect(record.toJson(), c['json']);
        if (c.containsKey('size')) expect(record.serialisedBytes, c['size']);
        if (c.containsKey('max_size')) expect(record.serialisedBytes, lessThanOrEqualTo(c['max_size'] as int));
        if (c.containsKey('first_alias')) expect(record.aliases.first.text, c['first_alias']);
        if (c.containsKey('last_alias')) expect(record.aliases.last.text, c['last_alias']);
      });
    }
  });

  group('IdentityRecord', () {
    test('serialises to exactly the five keys and alias ns and text', () {
      final IdentityRecord record = _must(named('create_cases', 'hosted_valid')['input'] as Map<String, dynamic>);
      final Map<String, Object?> encoded = record.toJson();

      expect(encoded.keys.toSet(), <String>{'v', 'id', 'family', 'name', 'aliases'});
      expect(encoded['v'], 1);
      for (final Object? alias in encoded['aliases']! as List<Object?>) {
        expect((alias! as Map<String, Object?>).keys.toSet(), <String>{'ns', 'text'});
      }
    });

    test('the worst OpenNGC alias set keeps 8 aliases and fits the cap (size recorded)', () {
      final IdentityRecord record = _must(named('create_cases', 'worst_case_openngc')['input'] as Map<String, dynamic>);

      // ignore: avoid_print
      print('IdentityRecord worst-case serialised size: ${record.serialisedBytes} bytes (cap ${CatalogueLimits.identityRecordMaxBytes})');
      expect(record.aliases.length, CatalogueLimits.identityRecordMaxAliases);
      expect(record.serialisedBytes, lessThanOrEqualTo(CatalogueLimits.identityRecordMaxBytes));
    });

    test('the alias list is unmodifiable', () {
      final IdentityRecord record = _must(named('create_cases', 'hosted_valid')['input'] as Map<String, dynamic>);

      expect(() => record.aliases.add(const IdentityAlias(namespaceWire: 'ngc', text: 'NGC1')), throwsUnsupportedError);
    });

    test('toJson then fromJson round trips', () {
      final IdentityRecord record = _must(named('create_cases', 'device_with_provider_accepted')['input'] as Map<String, dynamic>);

      expect(IdentityRecord.fromJson(json.decode(json.encode(record.toJson()))), record);
    });
  });

  group('IdentityRecord.fromJson shared vectors', () {
    for (final Map<String, dynamic> c in (suite['json_cases'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      test('${c['id']} is ${c['expect']}', () {
        final IdentityRecord? record = IdentityRecord.fromJson(c['json']);
        if (c['expect'] == 'accepted') {
          expect(record, isNotNull);
        } else {
          expect(record, isNull, reason: c['reason'] as String?);
        }
      });
    }
  });

  group('IdentityRecordResolver shared vectors', () {
    for (final Map<String, dynamic> c in (suite['read_cases'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      test('${c['id']} reads as ${c['expect']}', () {
        final IdentityRecord record = _must(c['record'] as Map<String, dynamic>);
        final IdentityRecord? survivor = c.containsKey('survivor') ? _must(c['survivor'] as Map<String, dynamic>) : null;

        final IdentityRecordReadResult result = resolver.read(record, survivor: survivor);

        switch (c['expect'] as String) {
          case 'current':
            expect(result, isA<IdentityRecordCurrent>());
            expect((result as IdentityRecordCurrent).record, record);
          case 'rewritten':
            expect(result, isA<IdentityRecordRewritten>());
            final IdentityRecord rewritten = (result as IdentityRecordRewritten).record;
            expect(result.from, record.id);
            expect(rewritten.id.value, c['record_id']);
            expect(rewritten.name, c['name']);
            expect(rewritten.aliases, _aliases(c['aliases'] as List<dynamic>));
          case 'split':
            expect(result, isA<IdentityRecordSplit>());
            expect((result as IdentityRecordSplit).record, record);
            expect(result.targets.map((ObjectId t) => t.value), c['targets']);
          case 'retired':
            expect(result, isA<IdentityRecordRetired>());
            expect((result as IdentityRecordRetired).record.name, c['name']);
            expect(result.reason, c['reason']);
          case 'unreadable':
            expect(result, isA<IdentityRecordUnreadable>());
            expect((result as IdentityRecordUnreadable).fault?.name, c['fault']);
          default:
            fail('unknown expectation ${c['expect']}');
        }
      });
    }
  });

  group('IdentityRecord keeps no payload', () {
    test('the source declares no timestamp and no dynamic-typed container', () {
      final String source = File('lib/features/catalog/domain/identity/identity_record.dart').readAsStringSync();

      expect(source.contains('DateTime'), isFalse);
      expect(source.contains('dynamic'), isFalse);
    });
  });
}
