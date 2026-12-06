// CatalogLookup: the sealed lookup result and ICatalogLookup (D-11).
// An alias resolves, an outage is unavailable and never a miss, and an
// incomplete miss is not a confirmed miss. The cases come from the shared
// vectors in docs/data/catalogue-identity-vectors.json.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'identity_fixtures.dart';

/// An exhaustive switch with no default arm: it stops compiling if a fifth
/// variant is added or one is removed.
String describe(CatalogLookup result) => switch (result) {
      CatalogResolved() => 'resolved',
      CatalogAmbiguous() => 'ambiguous',
      CatalogNotFound() => 'not_found',
      CatalogUnavailable() => 'unavailable',
    };

void main() {
  final Map<String, dynamic> suite = loadLookupSuite();
  final ICatalogLookup lookup = VectorCatalogLookup(suite);

  Map<String, dynamic> caseNamed(String id) =>
      (suite['cases'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((Map<String, dynamic> c) => c['id'] == id);

  Future<CatalogLookup> run(String id) => lookup.resolveAlias(vectorAlias(caseNamed(id)['query'] as Map<String, dynamic>));

  group('CatalogLookup', () {
    test('an alias resolves to the one object it names', () async {
      final CatalogLookup result = await run('m31_messier');

      expect(result, isA<CatalogResolved>());
      final CatalogObject object = (result as CatalogResolved).object;
      expect(object.id.value, '1FXT000000M31');
      expect(object.family, ObjectFamily.deepSky);
      expect(object.displayName, 'Andromeda Galaxy');
    });

    test('a timeout is unavailable and never a not found', () async {
      final CatalogLookup result = await run('outage_timeout');

      expect(result, isA<CatalogUnavailable>());
      expect(result, isNot(isA<CatalogNotFound>()));
      expect((result as CatalogUnavailable).reason, FailureReason.timeout);
    });

    test('a miss in an incomplete scope is not a confirmed miss', () async {
      final CatalogLookup result = await run('miss_incomplete');

      expect(result, isA<CatalogNotFound>());
      expect((result as CatalogNotFound).isConfirmedMiss, isFalse);
      expect(result.scope.sourceReleases, <String>{'bundled-seed'});
      expect(result.scope.mode, QueryMode.exact);
    });

    test('a switch over the four variants needs no default arm', () async {
      expect(describe(await run('m31_messier')), 'resolved');
      expect(describe(await run('outage_timeout')), 'unavailable');
      expect(describe(await run('miss_incomplete')), 'not_found');
      expect(
        describe(const CatalogAmbiguous(candidates: <CatalogCandidate>[], reason: AmbiguityReason.aliasCollision)),
        'ambiguous',
      );
    });
  });

  group('CoverageScope', () {
    test('a complete scope must name a source release', () {
      expect(
        () => CoverageScope(sourceReleases: const <String>{}, mode: QueryMode.exact, complete: true),
        throwsA(isA<AssertionError>()),
      );
    });

    test('a typo-mode scope is never complete', () {
      expect(
        () => CoverageScope(sourceReleases: const <String>{'x'}, mode: QueryMode.typo, complete: true),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
