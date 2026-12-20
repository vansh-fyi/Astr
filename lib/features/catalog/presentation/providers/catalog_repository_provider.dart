import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/repositories/catalog_repository_impl.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalogue_artifacts_provider.dart';

/// The Objects screen's exact local lookup: what a typed name opens, or null.
/// Only the International Space Station has one (Phase 17). Nothing is searched.
final Provider<ExactObjectMatch? Function(String query)> exactObjectLookupProvider =
    Provider<ExactObjectMatch? Function(String query)>((Ref ref) => exactIssMatch);

/// Provider for catalog repository.
///
/// An installed catalogue release answers ids it lists; everything else, and
/// every case where no release is installed or it cannot be read, is answered
/// by the bundled seed exactly as before.
final Provider<ICatalogRepository> catalogRepositoryProvider =
    Provider<ICatalogRepository>((ProviderRef<ICatalogRepository> ref) {
  return InstalledCatalogueRepository(
      installed: ref.watch(installedCatalogueProvider), fallback: CatalogRepositoryImpl());
});
