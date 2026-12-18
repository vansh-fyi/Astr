import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/legacy/legacy_catalog_lookup_adapter.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_artifacts_provider.dart';

/// The stable [ICatalogLookup] contract.
///
/// Exact canonical names and namespaced aliases an installed release lists are
/// resolved from its index ahead of the legacy adapter; everything else is
/// answered from the bundled seed through [LegacyCatalogLookupAdapter] on top of
/// [catalogRepositoryProvider] (D-13).
///
/// No screen consumes this yet: Phase 18 switches discovery and detail to the
/// contract. It is deliberately not wired into the route or the object detail
/// notifier, which keep reading [catalogRepositoryProvider].
final Provider<ICatalogLookup> catalogLookupProvider = Provider<ICatalogLookup>((Ref ref) {
  final ICatalogRepository repository = ref.watch(catalogRepositoryProvider);
  return InstalledFirstCatalogLookup(
    installed: ref.watch(installedCatalogueProvider),
    repository: repository,
    fallback: LegacyCatalogLookupAdapter(repository),
  );
});
