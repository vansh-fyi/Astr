// Tests for LegacyCatalogLookupAdapter (plan 12-10, D-09, D-11, D-12, D-13).
//
// Task 1 covers the tracer: the approved ledger identifies the bundled seed's
// Sirius and the adapter resolves it through the real CatalogRepositoryImpl.
import 'package:astr/features/catalog/data/legacy/legacy_catalog_lookup_adapter.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

NamespacedAlias _alias(AliasNamespace namespace, String key) =>
    NamespacedAlias.tryCreate(namespaceWire: namespace.wire, text: key, key: key, normaliserVersion: 'legacy-1')!;

bool _hasAlias(CatalogObject object, AliasNamespace namespace, String key) =>
    object.aliases.any((NamespacedAlias a) => a.namespace == namespace && a.key == key);

void main() {
  late LegacyCatalogLookupAdapter adapter;
  late ObjectId siriusId;

  setUp(() {
    adapter = LegacyCatalogLookupAdapter(CatalogRepositoryImpl());
    siriusId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
  });

  group('tracer: sirius through the real seed', () {
    test('resolveAlias on the legacy seed slug resolves to the canonical Sirius', () async {
      final CatalogLookup result = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'sirius'));

      expect(result, isA<CatalogResolved>());
      final CatalogResolved resolved = result as CatalogResolved;
      expect(resolved.object.id, siriusId);
      expect(resolved.object.displayName, 'Sirius');
      expect(resolved.object.family, ObjectFamily.star);
      expect(resolved.object.status, ObjectStatus.active);
      expect(resolved.provenance.provider, 'bundled-seed');
      expect(resolved.freshness, ResolutionFreshness.current);
    });

    test('resolveId with the canonical id returns the same object', () async {
      final CatalogLookup byAlias = await adapter.resolveAlias(_alias(AliasNamespace.legacySeed, 'sirius'));
      final CatalogLookup byId = await adapter.resolveId(siriusId);

      expect(byId, isA<CatalogResolved>());
      expect((byId as CatalogResolved).object, (byAlias as CatalogResolved).object);
    });

    test('the resolved object carries the seed, SQLite and HIP aliases of Sirius', () async {
      final CatalogResolved resolved = await adapter.resolveId(siriusId) as CatalogResolved;

      expect(_hasAlias(resolved.object, AliasNamespace.legacySeed, 'sirius'), isTrue);
      expect(_hasAlias(resolved.object, AliasNamespace.legacySqliteStar, '1'), isTrue);
      expect(_hasAlias(resolved.object, AliasNamespace.hip, '32349'), isTrue);
    });
  });
}
