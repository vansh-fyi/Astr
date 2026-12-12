import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../../../context/presentation/providers/astr_context_provider.dart' show observerClockProvider;
import '../../data/datasources/noaa_space_weather_service.dart';
import '../../data/models/weather_cache_entry.dart';
import '../../data/repositories/cached_space_weather_repository.dart';
import '../../data/repositories/space_weather_repository_impl.dart';
import '../../domain/entities/solar_cycle_table.dart';
import '../../domain/logic/solar_flux_input.dart';
import 'weather_provider.dart' show dioProvider;

// The solar flux input for the airglow term, with its provenance (NSKY-03, D-22, D-25).
//
// Independence: this file never reads or awaits the weather forecast, the astronomy providers, the
// observer context or the sky verdict, and none of them awaits it. The verdict reads
// [solarFluxInputProvider] as an AsyncValue without awaiting it, so a slow, pending or failing
// source never holds the hero: a missing or failed fetch resolves at once to the bundled table value
// or the reference flux, and a fetch that lands recomputes the input quietly under the same key. It
// deliberately imports only dioProvider from weather.
//
// The input is never missing and never silent: [SolarFluxInput.provenance] is live, estimated or
// reference, and a failed, rejected or late response never replaces the previous good value or reads
// as a measurement. Whether to tell the user the value is estimated is the D-36 rule
// ([SolarFluxResolver.airglowDisclosable]), applied by the verdict, not here.
//
// Later plans extend this file with the geomagnetic (Kp) providers; this one holds the flux only.

/// The path of the bundled predicted solar-cycle table, registered in pubspec.yaml and built by
/// scripts/build_solar_cycle_table.py.
const String solarCycleAsset = 'assets/data/solar_cycle_predicted.json';

/// The NOAA SWPC client over the shared Dio.
final Provider<NoaaSpaceWeatherService> spaceWeatherServiceProvider = Provider<NoaaSpaceWeatherService>(
  (Ref ref) => NoaaSpaceWeatherService(ref.watch(dioProvider), now: ref.read(observerClockProvider)),
);

/// The global space-weather cache. Creating it starts one refresh of the flux when it is due, which
/// never blocks the caller: the cache is readable at once and a landed fetch bumps the revision.
final Provider<CachedSpaceWeatherRepository> spaceWeatherRepositoryProvider =
    Provider<CachedSpaceWeatherRepository>((Ref ref) {
  final CachedSpaceWeatherRepository repository = CachedSpaceWeatherRepository(
    inner: SpaceWeatherRepositoryImpl(ref.watch(spaceWeatherServiceProvider), now: ref.read(observerClockProvider)),
    cacheBox: Hive.box<WeatherCacheEntry>('spaceWeatherCache'),
    now: ref.read(observerClockProvider),
  );
  ref.onDispose(repository.dispose);
  unawaited(repository.refreshDue());
  return repository;
});

/// Bumps when the cache changes, so the flux input re-reads it.
final StreamProvider<void> spaceWeatherRevisionProvider =
    StreamProvider<void>((Ref ref) => ref.watch(spaceWeatherRepositoryProvider).changes);

/// The bundled predicted solar-cycle table, or null when it cannot be read or parsed. A failure is
/// logged and is never an error: the flux input then falls back to the reference.
final FutureProvider<SolarCycleTable?> solarCycleTableProvider = FutureProvider<SolarCycleTable?>((Ref ref) async {
  try {
    return SolarCycleTable.parse(await rootBundle.loadString(solarCycleAsset));
  } on Object catch (error) {
    debugPrint('[SolarCycleTable] bundled table unavailable, using the reference flux: $error');
    return null;
  }
});

/// The solar flux the airglow term runs on, with its provenance: live when the cache holds a usable
/// 30 day mean, else estimated from the bundled table for the current month, else the reference.
///
/// Never throws and never holds on the network: the cache is read, not awaited. The revision is
/// watched before the cache is read, so a fetch that lands in between is seen either way.
final FutureProvider<SolarFluxInput> solarFluxInputProvider = FutureProvider<SolarFluxInput>((Ref ref) async {
  try {
    ref.watch(spaceWeatherRevisionProvider);
    final SolarCycleTable? table = await ref.watch(solarCycleTableProvider.future);
    return SolarFluxResolver.resolve(
      live: ref.watch(spaceWeatherRepositoryProvider).usableSolarFlux(),
      now: ref.read(observerClockProvider)(),
      table: table,
    );
  } on Object catch (error) {
    debugPrint('[SolarFluxInput] falling back to the reference flux: $error');
    return SolarFluxInput.reference;
  }
});
