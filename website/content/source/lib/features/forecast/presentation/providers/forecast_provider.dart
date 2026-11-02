import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/domain/entities/weather_forecast.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart';
import '../../../dashboard/presentation/providers/visibility_provider.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../data/repositories/forecast_repository.dart';
import '../../domain/entities/daily_forecast.dart';
import '../../domain/logic/forecast_logic.dart';
import '../../domain/repositories/i_forecast_repository.dart';

// Forecast follows the shared place and date (D-07/D-08): its nights start at
// the selected night, each fact is revealed as it is ready, and a missing
// input withholds only what depends on it (D-16 to D-20). The weather and
// zone decisions are the shared ones Home uses. See docs/runtime-contracts.md,
// "Guidance eligibility" (Forecast).

final Provider<ForecastLogic> forecastLogicProvider = Provider<ForecastLogic>((Ref ref) => ForecastLogic());

final Provider<IForecastRepository> forecastRepositoryProvider = Provider<IForecastRepository>(
    (Ref ref) => ForecastRepository(ref.watch(astroEngineProvider), ref.watch(forecastLogicProvider)));

/// The forecast's identity: the place and the selected night's local date.
/// A minute tick or a display-name change keeps it; a new place or date is
/// pending in the same frame.
final Provider<ObserverInputKey?> forecastInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'forecast-nights-v1', instant: observerCivilDate(observer));
});

/// The [kForecastNights] nights from the key's local date, each sampled at
/// [kForecastNightHour] in the place's time zone. The selected date is never
/// moved into the weather window. Throws when the time zone is unknown.
List<DateTime> forecastNights(ObserverInputKey key) {
  final tz.Location zone = observerTimezone(GeoLocation(latitude: key.latitude, longitude: key.longitude));
  final DateTime date = key.instant!;
  return <DateTime>[
    for (int d = 0; d < kForecastNights; d++)
      tz.TZDateTime(zone, date.year, date.month, date.day + d, kForecastNightHour),
  ];
}

/// The weather at [night], decided by the shared [WeatherGuidanceEligibility]
/// from the place's envelope: a usable hour with the envelope's availability,
/// reason and provenance, or a failure with its one limit. Pending weather is
/// pending; a thrown error is a failure with no limit. Never a default value.
CurrentInput<ForecastWeather> forecastWeatherAt({
  required ObserverInputKey? key,
  required CurrentInput<DataEnvelope<WeatherForecast>> weather,
  required DateTime night,
  required DateTime now,
  (DateTime, DateTime)? supported,
}) {
  if (weather.isLoading) return CurrentInput<ForecastWeather>.pending(key);
  final DataEnvelope<WeatherForecast>? envelope = weather.value;
  if (envelope == null) {
    return CurrentInput<ForecastWeather>.failed(key, weather.error ?? StateError('Weather unavailable.'));
  }
  final WeatherGuidanceEligibility decision = WeatherGuidanceEligibility.evaluate(
      envelope: envelope, instants: <DateTime>[night], now: now, supported: supported);
  final HourlyForecast? hour = WeatherGuidanceEligibility.hourAt(envelope.payload, night);
  final InputLimit? limit = decision.limit;
  if (!decision.usable || hour == null) {
    return CurrentInput<ForecastWeather>.failed(key, limit == null ? StateError('Weather unavailable.') : null,
        availability: decision.availability,
        reason: decision.reason,
        provenance: decision.provenance,
        limits: <InputLimit>[if (limit != null) limit]);
  }
  return CurrentInput<ForecastWeather>.ready(key, ForecastWeather(cloudCover: hour.cloudCover, weatherCode: hour.weatherCode),
      availability: decision.availability, reason: decision.reason, provenance: decision.provenance);
}

/// The place's weather envelope, tagged with the place key captured before
/// any await. The envelope is kept whole, failures included, so every
/// distinction reaches the nights.
final FutureProvider<CurrentInput<DataEnvelope<WeatherForecast>>> forecastWeatherResultProvider =
    FutureProvider<CurrentInput<DataEnvelope<WeatherForecast>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(weatherHoursInputKeyProvider);
  if (key == null) return const CurrentInput<DataEnvelope<WeatherForecast>>.pending(null);
  try {
    final DataEnvelope<WeatherForecast> envelope = await ref.watch(weatherForecastProvider.future);
    return CurrentInput<DataEnvelope<WeatherForecast>>.ready(key, envelope,
        availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
  } on Object catch (error) {
    return CurrentInput<DataEnvelope<WeatherForecast>>.failed(key, error);
  }
});

/// The keyed weather envelope: a same-place refresh or Retry keeps the settled
/// envelope quietly; another place is pending at once.
final Provider<CurrentInput<DataEnvelope<WeatherForecast>>> forecastWeatherStateProvider =
    Provider<CurrentInput<DataEnvelope<WeatherForecast>>>(
        (Ref ref) => settledForKey(ref.watch(forecastWeatherResultProvider), ref.watch(weatherHoursInputKeyProvider)));

/// The zone input for [place], from the shared zone guidance: another place's
/// state is pending, and absence is never Zone 1.
ForecastZone forecastZoneOf(VisibilityState state, GeoLocation place) {
  final ZoneGuidance guidance = state.guidanceFor(place);
  if (guidance.pending) return const ForecastZone.pending();
  final InputLimit? limit = guidance.limit;
  if (limit != null) return ForecastZone.withheld(limit, availability: state.availability, reason: state.reason);
  return ForecastZone.usable(state.lightPollution.visibilityIndex, availability: state.availability, reason: state.reason);
}

bool _samePlace(ObserverInputKey? a, ObserverInputKey b) =>
    a != null && a.latitude == b.latitude && a.longitude == b.longitude;

/// The forecast nights for the current key. It never waits for the weather or
/// the zone: each is read as it stands (pending, settled or withheld), so the
/// Moon shows at once and the weather and ratings follow. Only a change of the
/// selected inputs' values reruns it.
final FutureProvider<CurrentInput<List<ForecastDayState>>> forecastResultProvider =
    FutureProvider<CurrentInput<List<ForecastDayState>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
  if (key == null) return const CurrentInput<List<ForecastDayState>>.pending(null);
  final GeoLocation place = GeoLocation(latitude: key.latitude, longitude: key.longitude);
  // Equality-filtered: an equal envelope from a quiet refresh changes nothing.
  final (bool, DataEnvelope<WeatherForecast>?, Object?) w = ref.watch(forecastWeatherStateProvider.select(
      (CurrentInput<DataEnvelope<WeatherForecast>> s) =>
          _samePlace(s.key, key) && !s.isLoading ? (false, s.value, s.error) : (true, null, null)));
  final CurrentInput<DataEnvelope<WeatherForecast>> weather = w.$1
      ? CurrentInput<DataEnvelope<WeatherForecast>>.pending(key)
      : w.$2 != null
          ? CurrentInput<DataEnvelope<WeatherForecast>>.ready(key, w.$2)
          : CurrentInput<DataEnvelope<WeatherForecast>>.failed(key, w.$3);
  final ForecastZone zone = ref.watch(visibilityProvider.select((VisibilityState s) => forecastZoneOf(s, place)));
  final IForecastRepository repository = ref.watch(forecastRepositoryProvider);
  try {
    final List<DateTime> nights = forecastNights(key);
    final DateTime now = ref.read(observerClockProvider)();
    final (DateTime, DateTime) supported = ref.read(weatherSupportedWindowProvider)(place);
    final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
      key: key,
      nights: nights,
      weather: <CurrentInput<ForecastWeather>>[
        for (final DateTime night in nights)
          forecastWeatherAt(key: key, weather: weather, night: night, now: now, supported: supported),
      ],
      zone: zone,
    );
    return CurrentInput<List<ForecastDayState>>.ready(key, result.payload,
        availability: result.availability, reason: result.reason, provenance: result.provenance);
  } on Object catch (error) {
    return CurrentInput<List<ForecastDayState>>.failed(key, error, availability: Availability.unavailable);
  }
});

/// The keyed forecast the screen reads. A same-key reload (weather or zone
/// answer, refresh, Retry) keeps the settled nights quietly; a new place or
/// date is pending in the same frame, so one selection's nights never show
/// under another.
final Provider<CurrentInput<List<ForecastDayState>>> forecastStateProvider =
    Provider<CurrentInput<List<ForecastDayState>>>(
        (Ref ref) => settledForKey(ref.watch(forecastResultProvider), ref.watch(forecastInputKeyProvider)));

/// Compatibility list for the current screen: only fully rated nights, as it
/// has always shown them. Removed when the screen reads [forecastStateProvider].
final FutureProvider<List<DailyForecast>> forecastListProvider = FutureProvider<List<DailyForecast>>((Ref ref) async {
  final CurrentInput<List<ForecastDayState>> state = await ref.watch(forecastResultProvider.future);
  final Object? error = state.error;
  if (error != null) return Future<List<DailyForecast>>.error(error);
  return <DailyForecast>[
    for (final ForecastDayState d in state.value ?? const <ForecastDayState>[])
      if (d.rating.hasValue)
        DailyForecast(
            date: d.night,
            cloudCoverAvg: d.weather.value!.cloudCover,
            moonIllumination: d.moon.value!,
            weatherCode: d.weather.value!.weatherCode,
            starRating: d.rating.value!),
  ];
});
