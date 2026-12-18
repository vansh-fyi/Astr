import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/repositories/catalog_repository_impl.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import 'catalogue_artifacts_provider.dart';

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
