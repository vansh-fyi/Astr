// catalogLookupProvider exposes the stable lookup contract over the existing
// catalogue repository (plan 12-10, D-13). No screen consumes it yet.
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalogLookupProvider resolves the legacy seed alias orion to the constellation', () async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    final ICatalogLookup lookup = container.read(catalogLookupProvider);
    final CatalogLookup result = await lookup.resolveAlias(
      NamespacedAlias.tryCreate(namespaceWire: 'legacy_seed', text: 'orion', key: 'orion', normaliserVersion: 'legacy-1')!,
    );

    expect(result, isA<CatalogResolved>());
    final CatalogResolved resolved = result as CatalogResolved;
    expect(resolved.object.family, ObjectFamily.constellation);
    expect(resolved.object.displayName, 'Orion');
  });
}
