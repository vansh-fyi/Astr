import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_elevation.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/datasources/open_meteo_weather_service.dart';
import '../../data/models/weather_cache_entry.dart';
import '../../data/repositories/cached_weather_repository.dart';
import '../../data/repositories/weather_repository_impl.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/repositories/i_weather_repository.dart';

final Provider<Dio> dioProvider = Provider<Dio>((Ref ref) {
  final Dio dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10)));
  ref.onDispose(dio.close);
  return dio;
});
final Provider<OpenMeteoWeatherService> weatherServiceProvider = Provider<OpenMeteoWeatherService>(
  (Ref ref) => OpenMeteoWeatherService(ref.watch(dioProvider)));

final Provider<IWeatherRepository> weatherRepositoryProvider = Provider<IWeatherRepository>((Ref ref) {
  final CachedWeatherRepository repository = CachedWeatherRepository(
    innerRepository: WeatherRepositoryImpl(ref.watch(weatherServiceProvider)),
    cacheBox: Hive.box<WeatherCacheEntry>('weatherCache'),
    now: ref.read(observerClockProvider),
  );
  ref.onDispose(repository.dispose);
  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (AsyncValue<AstrContext>? previous, AsyncValue<AstrContext> next) {
    final GeoLocation? location = next.asData?.value.location;
    final GeoLocation? old = previous?.asData?.value.location;
    if (location != null && (old == null || CachedWeatherRepository.locationKey(old) != CachedWeatherRepository.locationKey(location))) {
      unawaited(repository.selectLocation(location).then((_) => repository.refreshEligible()));
    }
  }, fireImmediately: true);
  return repository;
});

final StreamProvider<void> weatherRevisionProvider = StreamProvider<void>((Ref ref) {
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  return repository is CachedWeatherRepository ? repository.changes : const Stream<void>.empty();
});

final FutureProvider<List<HourlyForecast>> hourlyForecastProvider = FutureProvider<List<HourlyForecast>>((Ref ref) async {
  ref.watch(weatherRevisionProvider);
  final AstrContext context = await ref.watch(astrContextProvider.future);
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  final Either<Failure, List<HourlyForecast>> result = await repository.getHourlyForecast(context.location);
  return result.fold((Failure failure) => throw failure, (List<HourlyForecast> hours) => hours);
});

/// Weather for the selected location with availability and provenance.
final FutureProvider<DataEnvelope<WeatherForecast>> weatherForecastProvider =
    FutureProvider<DataEnvelope<WeatherForecast>>((Ref ref) async {
  ref.watch(weatherRevisionProvider);
  final AstrContext context = await ref.watch(astrContextProvider.future);
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  if (repository is! CachedWeatherRepository) {
    return const DataEnvelope<WeatherForecast>.failed(FailureReason.unsupportedRequest);
  }
  return repository.getForecast(context.location);
});

/// Elevation of the selected observer, from the weather grid cell. Terrain does
/// not go stale with the weather, so a retained cell elevation stays available.
final FutureProvider<DataEnvelope<ObserverElevation>> observerElevationProvider =
    FutureProvider<DataEnvelope<ObserverElevation>>((Ref ref) async {
  final DataEnvelope<WeatherForecast> forecast = await ref.watch(weatherForecastProvider.future);
  final double? metres = forecast.payload?.grid.elevationM;
  final Provenance? provenance = forecast.provenance;
  if (metres == null || provenance == null) {
    return DataEnvelope<ObserverElevation>.failed(forecast.reason ?? FailureReason.providerUnavailable,
        message: 'Elevation unavailable.');
  }
  return DataEnvelope<ObserverElevation>(
    availability: Availability.available,
    payload: ObserverElevation(metres: metres, source: ElevationSource.weatherGrid, provenance: provenance),
    provenance: provenance,
  );
});

class WeatherNotifier extends AsyncNotifier<Weather> {
  @override
  Future<Weather> build() async {
    final AstrContext context = await ref.watch(astrContextProvider.future);
    final List<HourlyForecast> hours = await ref.watch(hourlyForecastProvider.future);
    final DateTime instant = context.selectedDate.toUtc();
    for (final HourlyForecast h in hours) {
      if (!instant.isBefore(h.time) && instant.isBefore(h.time.add(const Duration(hours: 1)))) {
        return Weather(cloudCover: h.cloudCover, temperatureC: h.temperatureC,
          humidity: h.humidity.toDouble(), windSpeedKph: h.windSpeedKph,
          seeingScore: h.seeingScore, seeingLabel: h.seeingLabel,
          isStale: h.isStale, lastUpdated: h.lastUpdated);
      }
    }
    throw const CacheFailure('Weather unavailable for the selected time.');
  }

  Future<void> refresh() async {
    final IWeatherRepository repository = ref.read(weatherRepositoryProvider);
    final AstrContext? context = ref.read(astrContextProvider).asData?.value;
    state = const AsyncLoading<Weather>().copyWithPrevious(state);
    try {
      if (context != null && repository is CachedWeatherRepository) {
        await repository.refreshLocation(context.location);
      }
      ref.invalidate(hourlyForecastProvider);
      ref.invalidateSelf();
    } on Object catch (error, stack) {
      state = AsyncError<Weather>(error, stack);
    }
  }
}

final AsyncNotifierProvider<WeatherNotifier, Weather> weatherProvider =
    AsyncNotifierProvider<WeatherNotifier, Weather>(WeatherNotifier.new);

/// Hourly weather is constant within its UTC hour. Minute ticks and a reverse
/// geocoded display name do not invalidate an otherwise matching measurement.
final Provider<ObserverInputKey?> weatherInputKeyProvider =
    Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey.fromContext(observer,
      model: 'weather-hour-v1',
      instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// Capture identity before awaiting work. Riverpod may retain this tagged value
/// during reload, but it can never be mistaken for a different observer's data.
final FutureProvider<CurrentInput<Weather>> weatherInputResultProvider =
    FutureProvider<CurrentInput<Weather>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(weatherInputKeyProvider);
  if (key == null) return const CurrentInput<Weather>.pending(null);
  try {
    final Weather value = await ref.watch(weatherProvider.future);
    return CurrentInput<Weather>.ready(key, value);
  } on Object catch (error) {
    return CurrentInput<Weather>.failed(key, error);
  }
});

final Provider<CurrentInput<Weather>> weatherInputStateProvider =
    Provider<CurrentInput<Weather>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(weatherInputKeyProvider);
  final AsyncValue<CurrentInput<Weather>> result =
      ref.watch(weatherInputResultProvider);
  if (result.isLoading && !(result.valueOrNull?.hasValue ?? false)) {
    return CurrentInput<Weather>.pending(key);
  }
  return result.valueOrNull?.forKey(key) ?? CurrentInput<Weather>.pending(key);
});
