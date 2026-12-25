// The device's catalogue observing service: the bundled models, the installed
// and noted identities, the two live orbit providers and the owned cache. The
// ISS projection (iss_tracking_provider.dart) is its first reader; no screen
// calls it directly.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../hive/hive.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../data/owned_cache/catalogue_owned_cache.dart';
import '../../data/owned_cache/catalogue_recents_store.dart';
import '../../data/repositories/catalog_repository_impl.dart' show kIssObjectId;
import '../../data/repositories/celestrak_orbit_client.dart';
import '../../data/repositories/orbit_provider_transport.dart';
import '../../data/repositories/orbit_solution_repository.dart';
import '../../data/repositories/sbdb_orbit_client.dart';
import '../../data/services/catalogue_observing_impl.dart';
import '../../data/services/iss_pass_visibility.dart';
import '../../data/services/satellite_observing.dart';
import '../../data/services/small_body_observing.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/services/i_catalogue_observing.dart';
import 'catalog_lookup_provider.dart';
import 'catalogue_recents_provider.dart';
import 'catalogue_search_provider.dart' show catalogueSearchProviderRegistryProvider;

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
    // The search's JPL requests and this client's take turns in one queue and share one wait.
    sbdb: SbdbOrbitClient(
      transport: transport,
      access: access(sourceApproved: approved.sbdb),
      now: now,
      sharedWith: ref.watch(catalogueSearchProviderRegistryProvider),
    ),
    celestrak: CelestrakOrbitClient(
      transport: transport,
      access: access(sourceApproved: approved.celestrak),
      groupCache: const HiveActiveGroupCache(),
      store: policy == null ? const _NoPolicyStore() : HiveProviderPolicyStore(policy),
      now: now,
      // The search's SATCAT requests, element refreshes and the map's group take turns in one
      // queue and answer to this client's one durable stop.
      sharedWith: ref.watch(catalogueSearchProviderRegistryProvider),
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

/// Class element ages are unmeasured, so no class computes a satellite answer.
/// The one exception is the station's provisional limit (the owner's decision
/// of 2026-12-25), which is not qualified.
final Provider<SatelliteObserving> satelliteObservingProvider =
    Provider<SatelliteObserving>((Ref ref) => SatelliteObserving());

/// The installed catalogue, then the identities this device noted.
final Provider<IdentityNoteLookup> _identityLookupProvider = Provider<IdentityNoteLookup>((Ref ref) {
  return IdentityNoteLookup(
    ref.watch(catalogLookupProvider),
    notes: ref.watch(catalogueIdentityNotesProvider),
    redirects: ref.watch(catalogueRedirectTableProvider),
  );
});

final Provider<CatalogueDeviceObserving> catalogueObservingProvider = Provider<CatalogueDeviceObserving>((Ref ref) {
  return CatalogueDeviceObserving(
    observing: CatalogueObservingImpl(
      lookup: ref.watch(_identityLookupProvider),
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

/// Viewing intervals over the same satellite geometry and planetary Sun as the
/// device's observing service.
final Provider<IssPassVisibility> issPassVisibilityProvider = Provider<IssPassVisibility>((Ref ref) {
  return IssPassVisibility(
    geometry: ref.watch(satelliteObservingProvider),
    sun: ref.watch(jplObservingEphemerisProvider),
  );
});

/// The station only, over the device's real observing service.
///
/// Position goes through [CatalogueDeviceObserving], so the identity lookup,
/// the satellite model and every typed refusal apply as for any object.
/// Predictions add the viewing classification on the same geometry after the
/// same identity check, because [IssPassVisibility] checks none itself. Neither
/// reads or writes the owned cache: [resolveOrbit] and [retainOrbit] are the
/// only way an orbit is obtained or kept.
final class IssObserving {
  const IssObserving({
    required CatalogueDeviceObserving device,
    required IssPassVisibility visibility,
    required ICatalogLookup lookup,
  })  : _device = device,
        _visibility = visibility,
        _lookup = lookup;

  final CatalogueDeviceObserving _device;
  final IssPassVisibility _visibility;
  final ICatalogLookup _lookup;

  /// The canonical identity bound to NORAD 25544.
  static ObjectId get objectId => ObjectId.parse(kIssObjectId);

  /// See [CatalogueDeviceObserving.resolveExactProviderOrbit].
  Future<OrbitLookup> resolveOrbit(NamespacedAlias alias, {bool Function()? inputsCurrent}) =>
      _device.resolveExactProviderOrbit(alias, inputsCurrent: inputsCurrent);

  /// See [CatalogueDeviceObserving.retainOrbit].
  Future<RetainOutcome> retainOrbit(OwnershipToken ticket, OrbitSolutionFound found,
          {bool Function()? inputsCurrent}) =>
      _device.retainOrbit(ticket, found, inputsCurrent: inputsCurrent);

  Future<CatalogueObservation<CelestialPosition>> position(CatalogueObservationRequest request) =>
      _device.position(request);

  /// The passes from the request's instant as far as they can be trusted, each
  /// with its viewing intervals or its reasons.
  Future<CatalogueObservation<IssPredictions>> predictions(CatalogueObservationRequest request) async {
    final CatalogLookup found = await _lookup.resolveId(request.objectId);
    if (found is! CatalogResolved) return CatalogueObservationUnidentified<IssPredictions>(request, found);
    final OrbitInput? orbit = request.orbit;
    if (request.objectId != objectId || found.object.family != ObjectFamily.artificialSatellite) {
      return CatalogueObservationUnsupported<IssPredictions>(
        request,
        cause: CatalogueUnsupportedCause.operationNotOffered,
        detail: 'Viewing intervals are computed for the International Space Station only.',
        identity: found.provenance,
      );
    }
    if (orbit is! SatelliteOrbitInput) {
      return CatalogueObservationUnsupported<IssPredictions>(
        request,
        cause: orbit == null
            ? CatalogueUnsupportedCause.orbitSolutionMissing
            : CatalogueUnsupportedCause.orbitSolutionRejected,
        reason: CapabilityAbsenceReason.noOrbitSolution,
        detail: 'No element set is held for this satellite.',
        identity: found.provenance,
      );
    }
    return _visibility.predictions(request, orbit, identity: found.provenance);
  }
}

final Provider<IssObserving> issObservingProvider = Provider<IssObserving>((Ref ref) {
  return IssObserving(
    device: ref.watch(catalogueObservingProvider),
    visibility: ref.watch(issPassVisibilityProvider),
    lookup: ref.watch(_identityLookupProvider),
  );
});
