import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/iss_observer_site_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../data/repositories/celestrak_orbit_client.dart';
import '../../data/repositories/orbit_provider_transport.dart';
import '../../data/repositories/orbit_solution_repository.dart';
import '../../data/services/satellite_observing.dart';
import '../../domain/services/i_catalogue_observing.dart' show SatelliteMeanElements;
import 'catalogue_observing_provider.dart';

typedef SatelliteDetailOrbitKey = ({String norad, bool savedOnly});
typedef SatelliteDetailOrbit = ({CelestrakSolution? orbit, OrbitFetchFailure? failure});
typedef SatelliteElements = ({DateTime epoch, SatelliteMeanElements elements});

/// The cached map orbit is preferred when it covers the current time. An
/// explicit detail visit can ask for just this NORAD number through the same
/// request policy. Local position ticks never fetch elements.
final satelliteDetailOrbitProvider = FutureProvider.autoDispose
    .family<SatelliteDetailOrbit, SatelliteDetailOrbitKey>((Ref ref, SatelliteDetailOrbitKey key) async {
  final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(key.norad);
  if (number == null) return (orbit: null, failure: OrbitFetchFailure.noRecord);
  bool closed = false;
  ref.onDispose(() => closed = true);
  final DateTime instant = ref.watch(orbitClockProvider)().toUtc();
  final OrbitProviderClients clients = await ref.watch(orbitProviderClientsProvider.future);
  final CelestrakOrbitClient client = clients.celestrak;
  final CelestrakActiveCopy? copy = await client.latestActiveGroup();
  final CelestrakSolution? saved = copy == null || closed ? null : await compute(_findOrbit, (copy, key.norad));
  if (closed || key.savedOnly ||
      (saved != null && instant.difference(saved.epochUtc).abs() <= const Duration(days: 1) &&
          instant.difference(saved.fetchedAt).abs() < CelestrakDataset.gp.cadence)) {
    return (orbit: saved, failure: null);
  }
  return switch (await client.fetch(number)) {
    OrbitFetched(orbit: final CelestrakSolution orbit) =>
      (orbit: saved != null && orbit.epochUtc.isBefore(saved.epochUtc) ? saved : orbit, failure: null),
    OrbitNotFetched(:final OrbitFetchFailure failure) => (orbit: saved, failure: failure),
    _ => (orbit: saved, failure: OrbitFetchFailure.unsupportedSolution),
  };
});

CelestrakSolution? _findOrbit((CelestrakActiveCopy, String) query) {
  final (CelestrakActiveCopy copy, String norad) = query;
  try {
    for (final CelestrakSolution orbit in CelestrakParser.active(copy.body, fetchedAt: copy.requestedAt)) {
      if (orbit.identity.providerId == norad) return orbit;
    }
  } on FormatException {
    return null;
  }
  return null;
}

final satelliteDetailSiteProvider = Provider.autoDispose<AstronomyObserverSite?>((Ref ref) {
  final AstronomyObserverSite? base = ref.watch(astronomyObserverSiteProvider);
  return base == null ? null : satellitePositionSite(base, ref.watch(issObserverSiteProvider).value);
});

/// Build once for an orbit and site, then sample repeatedly on the device clock.
final satelliteDetailSamplerProvider = Provider.autoDispose
    .family<SatelliteLook? Function(DateTime)?, SatelliteElements>((Ref ref, SatelliteElements orbit) {
  final AstronomyObserverSite? site = ref.watch(satelliteDetailSiteProvider);
  return site == null ? null : SatelliteObserving().provisionalPosition(site, orbit.epoch, orbit.elements);
});

/// Runs only while a live approximate position is displayed.
final satelliteDetailTickProvider = StreamProvider.autoDispose<int>((Ref ref) =>
    Stream<int>.periodic(const Duration(seconds: 1), (int tick) => tick));
