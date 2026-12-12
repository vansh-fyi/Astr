import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/noaa_space_weather_service.dart';
import '../../data/repositories/cached_space_weather_repository.dart';
import '../../domain/entities/solar_cycle_table.dart';
import '../../domain/logic/solar_flux_input.dart';
import 'weather_provider.dart' show dioProvider;

// Placeholder so the RED test compiles; replaced by the implementation in the GREEN commit.

/// The NOAA client.
final Provider<NoaaSpaceWeatherService> spaceWeatherServiceProvider =
    Provider<NoaaSpaceWeatherService>((Ref ref) => NoaaSpaceWeatherService(ref.watch(dioProvider)));

/// The cache.
final Provider<CachedSpaceWeatherRepository> spaceWeatherRepositoryProvider =
    Provider<CachedSpaceWeatherRepository>((Ref ref) => throw UnimplementedError());

/// Revision.
final StreamProvider<void> spaceWeatherRevisionProvider =
    StreamProvider<void>((Ref ref) => const Stream<void>.empty());

/// Table.
final FutureProvider<SolarCycleTable?> solarCycleTableProvider =
    FutureProvider<SolarCycleTable?>((Ref ref) async => null);

/// Input.
final FutureProvider<SolarFluxInput> solarFluxInputProvider =
    FutureProvider<SolarFluxInput>((Ref ref) async => SolarFluxInput.reference);
