// Provenance (D-14): a SourceRecord is never created without a licence and an
// attribution reference, and a malformed hash is rejected. Validation is done
// by tryCreate returning null, not by assert, so it still holds in release.
// The M31 and M45 fixtures carry the OpenNGC v20260501 pins that
// scripts/catalogue_identity_check.py compares with the rights matrix.
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/source_record.dart';
import 'package:flutter_test/flutter_test.dart';

import 'identity_fixtures.dart';

const String kNgcCsvSha256 = '840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e';
const String kAddendumSha256 = '1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983';

SourceRecord? build({
  String upstreamId = 'NGC0224',
  String release = 'v20260501',
  String sha256 = kNgcCsvSha256,
  String licenceRef = 'CC-BY-SA-4.0',
  String attributionRef = 'openngc',
  String? url = 'https://example.invalid/NGC.csv',
}) =>
    SourceRecord.tryCreate(
      namespace: AliasNamespace.ngc,
      upstreamId: upstreamId,
      release: release,
      url: url,
      retrievedAt: DateTime.utc(2026, 12, 6),
      sha256: sha256,
      licenceRef: licenceRef,
      attributionRef: attributionRef,
    );

void main() {
  final VectorCatalogLookup lookup = VectorCatalogLookup(loadLookupSuite());

  CatalogObject objectNamed(String id) => lookup.objects.firstWhere((CatalogObject o) => o.id.value == id);

  group('SourceRecord.tryCreate', () {
    test('a complete record round-trips its fields', () {
      final SourceRecord? record = build();

      expect(record, isNotNull);
      expect(record!.namespace, AliasNamespace.ngc);
      expect(record.upstreamId, 'NGC0224');
      expect(record.release, 'v20260501');
      expect(record.sha256, kNgcCsvSha256);
      expect(record.licenceRef, 'CC-BY-SA-4.0');
      expect(record.attributionRef, 'openngc');
      expect(record.retrievedAt, DateTime.utc(2026, 12, 6));
      expect(record.retrievedAt.isUtc, isTrue);
    });

    test('an empty licence reference is rejected', () => expect(build(licenceRef: ''), isNull));
    test('a blank licence reference is rejected', () => expect(build(licenceRef: '   '), isNull));
    test('an empty attribution reference is rejected', () => expect(build(attributionRef: ''), isNull));
    test('an empty release is rejected', () => expect(build(release: ''), isNull));
    test('an empty upstream id is rejected', () => expect(build(upstreamId: ''), isNull));

    test('a hash that is not 64 lowercase hex characters is rejected', () {
      expect(build(sha256: kNgcCsvSha256.substring(1)), isNull, reason: 'too short');
      expect(build(sha256: '${kNgcCsvSha256}0'), isNull, reason: 'too long');
      expect(build(sha256: kNgcCsvSha256.toUpperCase()), isNull, reason: 'uppercase');
      expect(build(sha256: 'g${kNgcCsvSha256.substring(1)}'), isNull, reason: 'not hex');
      expect(build(sha256: ''), isNull, reason: 'empty');
    });

    test('a record converts a local retrieval time to UTC', () {
      final SourceRecord? record = SourceRecord.tryCreate(
        namespace: AliasNamespace.ngc,
        upstreamId: 'NGC0224',
        release: 'v20260501',
        retrievedAt: DateTime(2026, 12, 6, 12),
        sha256: kNgcCsvSha256,
        licenceRef: 'CC-BY-SA-4.0',
        attributionRef: 'openngc',
      );

      expect(record!.retrievedAt.isUtc, isTrue);
      expect(record.url, isNull);
    });
  });

  group('FieldPrecedence', () {
    test('keeps the order in which sources win', () {
      final FieldPrecedence? precedence = FieldPrecedence.tryCreate(field: 'dec', sourceOrder: <String>['legacy_seed', 'legacy_sqlite_star']);

      expect(precedence, isNotNull);
      expect(precedence!.field, 'dec');
      expect(precedence.sourceOrder, <String>['legacy_seed', 'legacy_sqlite_star']);
    });

    test('rejects an empty or duplicated source list and an empty field or source', () {
      expect(FieldPrecedence.tryCreate(field: 'dec', sourceOrder: <String>[]), isNull);
      expect(FieldPrecedence.tryCreate(field: 'dec', sourceOrder: <String>['a', 'a']), isNull);
      expect(FieldPrecedence.tryCreate(field: '', sourceOrder: <String>['a']), isNull);
      expect(FieldPrecedence.tryCreate(field: 'dec', sourceOrder: <String>['a', '']), isNull);
    });

    test('the first available source wins, shown on the Vega declination disagreement', () {
      // Vega's declination is 38.784 in the seed and 38.783 in the SQLite table:
      // the documented example of two sources disagreeing. Precedence says
      // which one a reader gets; it does not say which is more accurate.
      final FieldPrecedence precedence = FieldPrecedence.tryCreate(field: 'dec', sourceOrder: <String>['legacy_seed', 'legacy_sqlite_star'])!;
      const Map<String, double> declinationBySource = <String, double>{'legacy_seed': 38.784, 'legacy_sqlite_star': 38.783};

      expect(declinationBySource[precedence.winnerAmong(declinationBySource.keys)], 38.784);
      expect(precedence.winnerAmong(<String>['legacy_sqlite_star']), 'legacy_sqlite_star');
      expect(precedence.winnerAmong(<String>['hip']), isNull);
    });
  });

  group('CatalogObject provenance', () {
    test('M31 and M45 carry the pinned OpenNGC records under CC-BY-SA-4.0', () {
      final SourceRecord m31 = objectNamed('1FXT000000M31').sources.single;
      final SourceRecord m45 = objectNamed('1FXT000000M45').sources.single;

      expect(m31.sha256, kNgcCsvSha256);
      expect(m45.sha256, kAddendumSha256);
      for (final SourceRecord record in <SourceRecord>[m31, m45]) {
        expect(record.licenceRef, 'CC-BY-SA-4.0');
        expect(record.attributionRef, 'openngc');
        expect(record.release, 'v20260501');
      }
    });

    test('other fixtures carry no upstream record', () {
      for (final CatalogObject object in lookup.objects) {
        if (object.id.value == '1FXT000000M31' || object.id.value == '1FXT000000M45') continue;
        expect(object.sources, isEmpty, reason: object.id.value);
      }
    });

    test('the source and precedence lists are unmodifiable', () {
      final CatalogObject m31 = objectNamed('1FXT000000M31');

      expect(() => m31.sources.add(m31.sources.first), throwsUnsupportedError);
      expect(m31.fieldPrecedence.clear, throwsUnsupportedError);
    });
  });
}
