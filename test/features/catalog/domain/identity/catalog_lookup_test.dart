// CatalogLookup: the sealed lookup result and ICatalogLookup (D-11).
// An alias resolves, an outage is unavailable and never a miss, and an
// incomplete miss is not a confirmed miss. The cases come from the shared
// vectors in docs/data/catalogue-identity-vectors.json.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../scripts/astr_catalogue_paths.dart' show normalise;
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
  final VectorCatalogLookup lookup = VectorCatalogLookup(suite);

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
        describe(
          CatalogAmbiguous(
            candidates: const <CatalogCandidate>[],
            reason: AmbiguityReason.bareNumber,
            namespaceChoices: const <AliasNamespace>[AliasNamespace.norad, AliasNamespace.pgc],
          ),
        ),
        'ambiguous',
      );
    });
  });

  group('CatalogAmbiguous', () {
    List<String> ids(CatalogAmbiguous result) =>
        <String>[for (final CatalogCandidate c in result.candidates) c.id.value];

    test('a shared common name is ambiguous between the two real OpenNGC rows', () async {
      final CatalogLookup eagle = await run('ambiguous_eagle');
      final CatalogLookup antennae = await run('ambiguous_antennae');

      expect(eagle, isA<CatalogAmbiguous>());
      expect((eagle as CatalogAmbiguous).reason, AmbiguityReason.sharedCommonName);
      expect(ids(eagle), <String>['1FXT0000C4703', '1FXT0000N6611']);
      expect(eagle.candidates.first.displayName, 'Eagle Nebula');
      expect(eagle.candidates.first.family, ObjectFamily.deepSky);
      expect(ids(antennae as CatalogAmbiguous), <String>['1FXT0000N4038', '1FXT0000N4039']);
    });

    test('PAN-STARRS stays two synthetic candidates and PANSTARRS is a distinct key', () async {
      final CatalogLookup panStarrs = await run('ambiguous_panstarrs');
      final CatalogLookup joined = await run('panstarrs_distinct_key');

      expect(panStarrs, isA<CatalogAmbiguous>());
      expect(ids(panStarrs as CatalogAmbiguous), <String>['1FXT0000PANS1', '1FXT0000PANS2']);
      expect(panStarrs.candidates.every((CatalogCandidate c) => c.family == ObjectFamily.smallBody), isTrue);
      final List<dynamic> objects = suite['objects'] as List<dynamic>;
      final Iterable<Map<String, dynamic>> synthetic = objects
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> o) => (o['id'] as String).startsWith('1FXT0000PANS'));
      expect(synthetic.length, 2);
      expect(synthetic.every((Map<String, dynamic> o) => o['synthetic'] == true), isTrue);

      final String hyphenated = vectorAlias(caseNamed('ambiguous_panstarrs')['query'] as Map<String, dynamic>).key;
      final String joinedKey = vectorAlias(caseNamed('panstarrs_distinct_key')['query'] as Map<String, dynamic>).key;
      expect(hyphenated, isNot(joinedKey));
      expect(joined, isA<CatalogNotFound>());
      expect((joined as CatalogNotFound).isConfirmedMiss, isFalse);
    });

    test('a bare number is ambiguous between explicit namespaces and never resolved', () async {
      final CatalogLookup result = await lookup.resolveBareNumber('25544');

      expect(result, isNot(isA<CatalogResolved>()));
      expect(result, isA<CatalogAmbiguous>());
      final CatalogAmbiguous ambiguous = result as CatalogAmbiguous;
      expect(ambiguous.reason, AmbiguityReason.bareNumber);
      expect(
        ambiguous.namespaceChoices,
        containsAll(<AliasNamespace>[AliasNamespace.norad, AliasNamespace.satcat, AliasNamespace.pgc]),
      );
    });

    test('invariants: a bare number needs two namespace choices, any other reason two candidates', () {
      CatalogCandidate candidate(int n) => CatalogCandidate(
            id: ObjectId.parse('1FXT${n.toString().padLeft(9, '0')}'),
            displayName: 'Object $n',
            family: ObjectFamily.deepSky,
          );

      expect(
        () => CatalogAmbiguous(
          candidates: const <CatalogCandidate>[],
          reason: AmbiguityReason.bareNumber,
          namespaceChoices: const <AliasNamespace>[AliasNamespace.norad],
        ),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => CatalogAmbiguous(candidates: <CatalogCandidate>[candidate(1)], reason: AmbiguityReason.sharedCommonName),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => CatalogAmbiguous(
          candidates: const <CatalogCandidate>[],
          reason: AmbiguityReason.bareNumber,
          namespaceChoices: const <AliasNamespace>[AliasNamespace.norad, AliasNamespace.pgc],
        ),
        returnsNormally,
      );
      expect(
        () => CatalogAmbiguous(
          candidates: <CatalogCandidate>[candidate(1), candidate(2)],
          reason: AmbiguityReason.splitIdentity,
        ),
        returnsNormally,
      );
    });

    test('candidates are capped at the lookup cap with an explicit truncated flag', () {
      CatalogAmbiguous build(int count) => CatalogAmbiguous(
            candidates: <CatalogCandidate>[
              for (int n = 1; n <= count; n++)
                CatalogCandidate(
                  id: ObjectId.parse('1FXT${n.toString().padLeft(9, '0')}'),
                  displayName: 'Object $n',
                  family: ObjectFamily.star,
                ),
            ],
            reason: AmbiguityReason.aliasCollision,
          );

      final CatalogAmbiguous sixty = build(60);
      expect(sixty.candidates.length, CatalogueLimits.lookupCandidateCap);
      expect(sixty.truncated, isTrue);
      expect(sixty.candidates.first.displayName, 'Object 1');

      final CatalogAmbiguous fifty = build(50);
      expect(fifty.candidates.length, 50);
      expect(fifty.truncated, isFalse);
      expect(build(51).truncated, isTrue);
      expect(() => fifty.candidates.add(fifty.candidates.first), throwsUnsupportedError);
    });
  });

  group('comet identity and fragments', () {
    const List<String> variants = <String>['C/2025 R3', 'c/2025 r3', 'c2025r3', 'c2025 r03'];

    test('the typed variants normalise to one key and resolve to one comet', () async {
      for (final String text in variants) {
        final String key = normalise(text);
        expect(key, 'C/2025R3', reason: text);
        final CatalogLookup result = await lookup.resolveAlias(
          NamespacedAlias.tryCreate(namespaceWire: 'sbdb', text: text, key: key, normaliserVersion: 'prototype-1')!,
        );
        expect(result, isA<CatalogResolved>(), reason: text);
        expect((result as CatalogResolved).object.id.value, '1FXT00C2025R3', reason: text);
      }
      for (final String id in <String>['r3_designation', 'r3_lowercase', 'r3_no_slash', 'r3_zero_padded']) {
        final Map<String, dynamic> query = caseNamed(id)['query'] as Map<String, dynamic>;
        expect(query['key'], normalise(query['text'] as String), reason: id);
      }
    });

    test('fragments A and B are distinct objects with distinct keys', () async {
      final CatalogLookup a = await run('r3_fragment_a');
      final CatalogLookup b = await run('r3_fragment_b');

      expect((a as CatalogResolved).object.id.value, '1FXT0C2025R3A');
      expect((b as CatalogResolved).object.id.value, '1FXT0C2025R3B');
      expect(normalise('C/2025 R3-A'), isNot(normalise('C/2025 R3-B')));
      expect(normalise('C/2025 R3-A'), isNot(normalise('C/2025 R3')));
    });

    test('the SBDB spk id resolves inside its own namespace', () async {
      expect(((await run('r3_spkid')) as CatalogResolved).object.id.value, '1FXT00C2025R3');
    });
  });

  group('what a miss means', () {
    test('only a complete, untruncated scope confirms a miss', () async {
      final CatalogNotFound complete = await run('miss_complete') as CatalogNotFound;
      final CatalogNotFound truncated = await run('miss_truncated') as CatalogNotFound;
      final CatalogNotFound incomplete = await run('miss_incomplete') as CatalogNotFound;

      expect(complete.scope.complete, isTrue);
      expect(complete.scope.truncated, isFalse);
      expect(complete.isConfirmedMiss, isTrue);
      expect(truncated.scope.truncated, isTrue);
      expect(truncated.isConfirmedMiss, isFalse);
      expect(incomplete.isConfirmedMiss, isFalse);
    });

    test('a typo-mode miss never reports a confirmed miss', () async {
      final CatalogNotFound typo = await run('miss_typo') as CatalogNotFound;

      expect(typo.scope.mode, QueryMode.typo);
      expect(typo.scope.complete, isFalse);
      expect(typo.isConfirmedMiss, isFalse);
    });
  });

  group('outages', () {
    test('every simulated failure is unavailable, one case per failure reason', () async {
      final List<Map<String, dynamic>> simulated = (suite['cases'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> c) => c.containsKey('simulate'))
          .toList();

      expect(simulated.map((Map<String, dynamic> c) => c['simulate']).toSet(), <String>{
        'offline',
        'timeout',
        'rateLimited',
        'providerUnavailable',
        'malformedResponse',
      });
      for (final Map<String, dynamic> c in simulated) {
        expect(c['expect'], 'unavailable', reason: c['id'] as String);
        final CatalogLookup result = await run(c['id'] as String);
        expect(result, isA<CatalogUnavailable>(), reason: c['id'] as String);
        expect((result as CatalogUnavailable).reason.name, c['simulate']);
      }
    });
  });

  group('shared vectors', () {
    test('every fixture id is a hosted id with the 1FXT prefix', () {
      for (final Map<String, dynamic> o in (suite['objects'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final ObjectId id = ObjectId.parse(o['id'] as String);
        expect(id.value, startsWith('1FXT'));
        expect(id.scope, ObjectIdScope.hosted);
      }
    });

    test('every case gets the outcome the vectors declare', () async {
      for (final Map<String, dynamic> c in (suite['cases'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final Map<String, dynamic> query = c['query'] as Map<String, dynamic>;
        final CatalogLookup result = query.containsKey('bare_number')
            ? await lookup.resolveBareNumber(query['bare_number'] as String)
            : await lookup.resolveAlias(vectorAlias(query));
        final String label = c['id'] as String;

        expect(describe(result), c['expect'], reason: label);
        switch (result) {
          case CatalogResolved():
            expect(result.object.id.value, c['object'], reason: label);
          case CatalogAmbiguous():
            expect(result.reason.name, c['reason'], reason: label);
            expect(<String>[for (final CatalogCandidate x in result.candidates) x.id.value], c['candidates'], reason: label);
          case CatalogNotFound():
            expect(result.isConfirmedMiss, c['confirmed_miss'], reason: label);
            expect(result.scope, vectorScope(c['scope'] as Map<String, dynamic>), reason: label);
          case CatalogUnavailable():
            expect(result.reason.name, c['reason'], reason: label);
        }
      }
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
