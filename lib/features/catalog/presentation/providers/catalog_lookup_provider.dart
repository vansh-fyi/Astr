import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/artifacts/catalogue_release_reader.dart';
import '../../data/legacy/legacy_catalog_lookup_adapter.dart';
import '../../data/legacy/natural_satellite_lookup.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../../domain/repositories/i_natural_satellite_directory.dart';
import 'catalog_repository_provider.dart';
import 'catalogue_artifacts_provider.dart';

/// The moons of other planets, listed from the bundled JPL snapshot over the
/// installed and seed lookup paths.
final Provider<NaturalSatelliteLookup> _naturalSatelliteLookupProvider = Provider<NaturalSatelliteLookup>((Ref ref) {
  final ICatalogRepository repository = ref.watch(catalogRepositoryProvider);
  return NaturalSatelliteLookup(InstalledFirstCatalogLookup(
    installed: ref.watch(installedCatalogueProvider),
    repository: repository,
    fallback: LegacyCatalogLookupAdapter(repository),
  ));
});

/// The stable [ICatalogLookup] contract.
///
/// Exact canonical names and namespaced aliases an installed release lists are
/// resolved from its index ahead of the legacy adapter; everything else is
/// answered from the bundled seed through [LegacyCatalogLookupAdapter] on top of
/// [catalogRepositoryProvider] (D-13). [NaturalSatelliteLookup] adds the moons
/// of other planets, which keep their own identity (Phase 16, D-01).
///
/// No screen consumes this yet: Phase 18 switches discovery and detail to the
/// contract. It is deliberately not wired into the route or the object detail
/// notifier, which keep reading [catalogRepositoryProvider].
final Provider<ICatalogLookup> catalogLookupProvider =
    Provider<ICatalogLookup>((Ref ref) => ref.watch(_naturalSatelliteLookupProvider));

/// Listing and exact name search over the same moons.
final Provider<INaturalSatelliteDirectory> naturalSatelliteDirectoryProvider =
    Provider<INaturalSatelliteDirectory>((Ref ref) => ref.watch(_naturalSatelliteLookupProvider));
