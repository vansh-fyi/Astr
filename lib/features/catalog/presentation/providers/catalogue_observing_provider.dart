// The device's catalogue observing service: the bundled models, the installed
// and noted identities, the two live orbit providers and the owned cache. No
// screen calls it yet (Phases 17 and 18).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../hive/hive.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../data/repositories/celestrak_orbit_client.dart';
import '../../data/repositories/orbit_provider_transport.dart';
import '../../data/repositories/orbit_solution_repository.dart';
import '../../data/repositories/sbdb_orbit_client.dart';
import '../../data/services/catalogue_observing_impl.dart';
import '../../data/services/satellite_observing.dart';
import '../../data/services/small_body_observing.dart';
import 'catalog_lookup_provider.dart';
import 'catalogue_recents_provider.dart';

/// The route to the providers; unsupported on the web.
final Provider<IOrbitProviderTransport> orbitProviderTransportProvider =
    Provider<IOrbitProviderTransport>((Ref ref) => createOrbitProviderTransport());

/// The owner's clearance to call each provider from the device
/// (docs/observing-reference-inputs.md, `sbdb-live` and `celestrak-live`).
final Provider<({bool sbdb, bool celestrak})> orbitSourceApprovalProvider =
    Provider<({bool sbdb, bool celestrak})>((Ref ref) => (sbdb: true, celestrak: true));

/// The app's version, for the contact string sent to the providers.
final Provider<Future<String> Function()> orbitAppVersionProvider = Provider<Future<String> Function()>(
    (Ref ref) => () async => (await PackageInfo.fromPlatform()).version);

/// The clock of request limits and refresh intervals.
final Provider<DateTime Function()> orbitClockProvider = Provider<DateTime Function()>((Ref ref) => DateTime.now);

/// One client per provider for the life of the app, so request limits hold.
final FutureProvider<OrbitProviderClients> orbitProviderClientsProvider =
    FutureProvider<OrbitProviderClients>((Ref ref) async {
  final IOrbitProviderTransport transport = ref.watch(orbitProviderTransportProvider);
  final ({bool sbdb, bool celestrak}) approved = ref.watch(orbitSourceApprovalProvider);
  final DateTime Function() now = ref.watch(orbitClockProvider);
  String version = '';
  try {
    version = await ref.watch(orbitAppVersionProvider)();
  } on Object {
    // Without a version there is no approved contact string, so no request.
  }
  OrbitProviderAccess access({required bool sourceApproved}) => OrbitProviderAccess.from(
      sourceApproved: sourceApproved, userAgent: OrbitProviderAccess.userAgentFor(version));
  final Box<String>? policy = orbitProviderPolicyBox;
  return OrbitProviderClients(
    sbdb: SbdbOrbitClient(transport: transport, access: access(sourceApproved: approved.sbdb), now: now),
    celestrak: CelestrakOrbitClient(
      transport: transport,
      access: access(sourceApproved: approved.celestrak),
      store: policy == null ? const _NoPolicyStore() : HiveProviderPolicyStore(policy),
      now: now,
    ),
  );
});

/// Without the record of earlier requests CelesTrak is not asked.
final class _NoPolicyStore implements IProviderPolicyStore {
  const _NoPolicyStore();

  @override
  Future<String?> read() async => throw StateError('No provider policy record');

  @override
  Future<void> write(String value) async => throw StateError('No provider policy record');
}

/// Element ages are unmeasured, so this computes no satellite answer yet.
final Provider<SatelliteObserving> satelliteObservingProvider =
    Provider<SatelliteObserving>((Ref ref) => SatelliteObserving());

final Provider<CatalogueDeviceObserving> catalogueObservingProvider = Provider<CatalogueDeviceObserving>((Ref ref) {
  final IdentityNoteLookup lookup = IdentityNoteLookup(
    ref.watch(catalogLookupProvider),
    notes: ref.watch(catalogueIdentityNotesProvider),
    redirects: ref.watch(catalogueRedirectTableProvider),
  );
  return CatalogueDeviceObserving(
    observing: CatalogueObservingImpl(
      lookup: lookup,
      events: ref.watch(qualifiedObservingEphemerisProvider),
      positions: ref.watch(qualifiedAstroEngineProvider),
      smallBodies: SmallBodyObserving(ephemeris: ref.watch(jplObservingEphemerisProvider)),
      satellites: ref.watch(satelliteObservingProvider),
    ),
    orbits: OrbitSolutionRepository(
      installed: ref.watch(catalogLookupProvider),
      notes: ref.watch(catalogueIdentityNotesProvider),
      redirects: ref.watch(catalogueRedirectTableProvider),
      store: ref.watch(catalogueRecentsStoreProvider),
      cache: ref.watch(catalogueOwnedCacheProvider),
      clients: () => ref.read(orbitProviderClientsProvider.future),
      now: ref.watch(orbitClockProvider),
    ),
  );
});
