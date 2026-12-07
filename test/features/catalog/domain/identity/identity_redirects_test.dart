// Identity redirects: merge, split, retire, cycle and depth cap (D-08, V12).
// A split is never one guessed target, retirement is a stated fact and not a
// miss, and a malformed chain is unavailable and never a miss. The table, the
// fixture objects and the cases come from the "redirects" suite of
// docs/data/catalogue-identity-vectors.json, which
// scripts/catalogue_identity_check.py replays.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_limits.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:flutter_test/flutter_test.dart';

import 'identity_fixtures.dart';

void main() {
  final Map<String, dynamic> suite = loadRedirectsSuite();
  final VectorRedirectTable table = VectorRedirectTable(suite);
  final IdentityRedirectResolver resolver = IdentityRedirectResolver(table);
  final RedirectingCatalogLookup lookup = RedirectingCatalogLookup(VectorCatalogLookup(suite), resolver);

  Map<String, dynamic> caseNamed(String id) =>
      (suite['cases'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere((Map<String, dynamic> c) => c['id'] == id);

  Future<CatalogLookup> run(String id) {
    final Map<String, dynamic> c = caseNamed(id);
    return c['call'] == 'resolve_alias'
        ? lookup.resolveAlias(vectorAlias(c['query'] as Map<String, dynamic>))
        : lookup.resolveId(ObjectId.parse(c['input'] as String));
  }

  group('RedirectingCatalogLookup', () {
    test('a merged identity resolves to its target', () async {
      final CatalogLookup result = await run('merge_ic0011');

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).object.id.value, '1FXT0000N0281');
    });

    test('a retired identity resolves with status retired and is not a miss', () async {
      final CatalogLookup result = await run('retired_ic0067');

      expect(result, isA<CatalogResolved>());
      expect(result, isNot(isA<CatalogNotFound>()));
      expect((result as CatalogResolved).object.status, ObjectStatus.retired);
      expect(result.object.id.value, '1FXT0000C0067');
    });

    test('a split identity is ambiguous with both targets and never resolved', () async {
      final CatalogLookup result = await run('split_sprt0');

      expect(result, isNot(isA<CatalogResolved>()));
      expect(result, isA<CatalogAmbiguous>());
      final CatalogAmbiguous ambiguous = result as CatalogAmbiguous;
      expect(ambiguous.reason, AmbiguityReason.splitIdentity);
      expect(ambiguous.candidates.map((CatalogCandidate c) => c.id.value), <String>['1FXT0000SPRTA', '1FXT0000SPRTB']);
    });

    test('a two-node cycle is unavailable (malformedResponse) and never a miss', () async {
      final CatalogLookup result = await run('cycle_two_nodes');

      expect(result, isA<CatalogUnavailable>());
      expect(result, isNot(isA<CatalogNotFound>()));
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });

    test('exactly 8 hops resolve', () async {
      final CatalogLookup result = await run('chain_8_hops');

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).object.id.value, '1FXT0000CHN10');
    });

    test('9 hops are unavailable (malformedResponse)', () async {
      final CatalogLookup result = await run('chain_9_hops');

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
      expect(result.message, RedirectFault.depthExceeded.name);
    });

    test('an alias of a merged object follows the redirect of the resolved id', () async {
      final CatalogLookup result = await run('merged_messier_alias');

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).object.id.value, '1FXT00000M101');
    });

    test('an alias of a retired object stays retired', () async {
      final CatalogLookup result = await run('retired_alias_stays_retired');

      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).object.status, ObjectStatus.retired);
    });

    test('a current identity and an unknown alias pass through unchanged', () async {
      expect(((await run('active_id_unchanged')) as CatalogResolved).object.id.value, '1FXT0000N0281');
      final CatalogLookup miss = await run('unknown_alias_unchanged');
      expect(miss, isA<CatalogNotFound>());
      expect((miss as CatalogNotFound).isConfirmedMiss, isFalse);
    });

    test('a retired entry whose record is not retired is unavailable, not trusted', () async {
      final RedirectingCatalogLookup bad = RedirectingCatalogLookup(
        VectorCatalogLookup(suite),
        IdentityRedirectResolver(_MapTable(<ObjectId, IdentityRedirect>{
          ObjectId.parse('1FXT0000N0281'): const Retired('tampered'),
        })),
      );

      final CatalogLookup result = await bad.resolveId(ObjectId.parse('1FXT0000N0281'));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });

    test('a split target that was merged since is followed and carries the surviving id', () async {
      final CatalogLookup result = await run('split_with_merged_target');

      expect(result, isA<CatalogAmbiguous>());
      final CatalogAmbiguous ambiguous = result as CatalogAmbiguous;
      expect(ambiguous.reason, AmbiguityReason.splitIdentity);
      expect(ambiguous.candidates.map((CatalogCandidate c) => c.id.value), <String>['1FXT0000SPRTA', '1FXT0000SPRTB']);
    });

    test('a split that lists itself is unavailable (depthExceeded), not an endless loop', () async {
      final CatalogLookup result = await run('split_that_lists_itself');

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
      expect(result.message, RedirectFault.depthExceeded.name);
    });

    test('an outage while resolving a split target is the answer, not a malformed table', () async {
      final RedirectingCatalogLookup flaky = RedirectingCatalogLookup(
        _OfflineLookup(),
        IdentityRedirectResolver(_MapTable(<ObjectId, IdentityRedirect>{
          ObjectId.parse('1FXT0000SPRT0'): SplitInto(<ObjectId>[ObjectId.parse('1FXT0000SPRTA'), ObjectId.parse('1FXT0000SPRTB')]),
        })),
      );

      final CatalogLookup result = await flaky.resolveId(ObjectId.parse('1FXT0000SPRT0'));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.offline);
    });

    test('a retired identity with no record is unavailable, never a plain miss', () async {
      final CatalogLookup result = await run('retired_without_record');

      expect(result, isA<CatalogUnavailable>());
      expect(result, isNot(isA<CatalogNotFound>()));
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });

    test('an outage while checking a retired identity stays an outage', () async {
      final RedirectingCatalogLookup flaky = RedirectingCatalogLookup(
        _OfflineLookup(),
        IdentityRedirectResolver(_MapTable(<ObjectId, IdentityRedirect>{
          ObjectId.parse('1FXT0000RTRD0'): const Retired('source states: does not exist'),
        })),
      );

      final CatalogLookup result = await flaky.resolveId(ObjectId.parse('1FXT0000RTRD0'));

      expect((result as CatalogUnavailable).reason, FailureReason.offline);
    });

    test('a split with fewer than two resolvable targets is unavailable', () async {
      final RedirectingCatalogLookup bad = RedirectingCatalogLookup(
        VectorCatalogLookup(suite),
        IdentityRedirectResolver(_MapTable(<ObjectId, IdentityRedirect>{
          ObjectId.parse('1FXT0000SPRT0'): SplitInto(<ObjectId>[ObjectId.parse('1FXT0000SPRTA'), ObjectId.parse('1FXT0000ZZZZZ')]),
        })),
      );

      final CatalogLookup result = await bad.resolveId(ObjectId.parse('1FXT0000SPRT0'));

      expect(result, isA<CatalogUnavailable>());
      expect((result as CatalogUnavailable).reason, FailureReason.malformedResponse);
    });
  });

  group('IdentityRedirectResolver', () {
    test('the depth cap is the shared limit', () {
      expect(resolver.maxDepth, CatalogueLimits.redirectMaxDepth);
    });

    test('hop counts are exact at the boundary', () {
      final RedirectResolution eight = resolver.resolve(ObjectId.parse('1FXT0000CHN02'));
      expect(eight, isA<RedirectFinal>());
      expect((eight as RedirectFinal).hops, 8);

      final RedirectResolution nine = resolver.resolve(ObjectId.parse('1FXT0000CHN01'));
      expect(nine, isA<RedirectInvalid>());
      expect((nine as RedirectInvalid).fault, RedirectFault.depthExceeded);
    });

    test('a cycle is reported as a cycle, including a self-loop', () {
      final RedirectResolution two = resolver.resolve(ObjectId.parse('1FXT0000CYC01'));
      expect((two as RedirectInvalid).fault, RedirectFault.cycle);

      final ObjectId self = ObjectId.parse('1FXT0000CYC01');
      final IdentityRedirectResolver loop = IdentityRedirectResolver(_MapTable(<ObjectId, IdentityRedirect>{self: MergedInto(self)}));
      expect((loop.resolve(self) as RedirectInvalid).fault, RedirectFault.cycle);
    });

    test('a split and a retirement end the chain with their own variant', () {
      expect(resolver.resolve(ObjectId.parse('1FXT0000SPRT0')), isA<RedirectSplit>());
      final RedirectResolution retired = resolver.resolve(ObjectId.parse('1FXT0000C0067'));
      expect(retired, isA<RedirectRetired>());
      expect((retired as RedirectRetired).reason, 'source states: does not exist');
    });

    test('a smaller cap is honoured', () {
      final IdentityRedirectResolver small = IdentityRedirectResolver(table, maxDepth: 1);

      expect(small.resolve(ObjectId.parse('1FXT0000C0011')), isA<RedirectFinal>());
      expect(small.resolve(ObjectId.parse('1FXT0000CHN08')), isA<RedirectInvalid>());
    });
  });

  group('IdentityRedirect', () {
    test('a split needs at least two targets, checked even without asserts', () {
      expect(() => SplitInto(const <ObjectId>[]), throwsArgumentError);
      expect(() => SplitInto(<ObjectId>[ObjectId.parse('1FXT0000SPRTA')]), throwsArgumentError);
    });

    test('a split keeps its targets unmodifiable', () {
      final SplitInto split = SplitInto(<ObjectId>[ObjectId.parse('1FXT0000SPRTA'), ObjectId.parse('1FXT0000SPRTB')]);

      expect(() => split.targets.add(ObjectId.parse('1FXT0000SPRTA')), throwsUnsupportedError);
    });
  });
}

class _OfflineLookup implements ICatalogLookup {
  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => const CatalogUnavailable(FailureReason.offline);

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async => const CatalogUnavailable(FailureReason.offline);
}

class _MapTable implements IRedirectTable {
  _MapTable(this._links);

  final Map<ObjectId, IdentityRedirect> _links;

  @override
  IdentityRedirect? redirectFor(ObjectId id) => _links[id];
}
