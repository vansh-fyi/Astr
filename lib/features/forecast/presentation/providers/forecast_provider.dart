import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/domain/entities/observing_night_date.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/domain/entities/weather_forecast.dart';
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../../dashboard/presentation/providers/visibility_provider.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../data/repositories/forecast_repository.dart';
import '../../domain/entities/daily_forecast.dart';
import '../../domain/entities/forecast_night.dart';
import '../../domain/logic/forecast_logic.dart';
import '../../domain/repositories/i_forecast_repository.dart';

// Forecast follows the shared place and date (D-07/D-08): its nights start at
// the night the observer is in (the observing frame), each fact is revealed as it is ready, and a missing
// input withholds only what depends on it (D-16 to D-20). The weather and
// zone decisions are the shared ones Home uses. See docs/runtime-contracts.md,
// "Guidance eligibility" (Forecast).

final Provider<ForecastLogic> forecastLogicProvider = Provider<ForecastLogic>((Ref ref) => ForecastLogic());

final Provider<IForecastRepository> forecastRepositoryProvider = Provider<IForecastRepository>(
    (Ref ref) => ForecastRepository(ref.watch(astroEngineProvider), ref.watch(forecastLogicProvider)));

/// The forecast's identity: the place and the observing frame date, the same
/// frame every other night provider keys on (`observingFrameDate`). Before
/// local noon that is the night in progress, which began the previous evening.
/// A minute tick or a display-name change keeps it; a new place or night is
/// pending in the same frame.
final Provider<ObserverInputKey?> forecastInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'forecast-nights-v1', instant: observingFrameDate(observer));
});

/// The [kForecastNights] nights from the key's frame date, each the evening of
/// its civil date ([observingNightInstant], which owns the 22:00 arithmetic)
/// placed in the place's time zone. The selected night is never moved into the
/// weather window. Throws when the time zone is unknown.
List<DateTime> forecastNights(ObserverInputKey key) {
  final tz.Location zone = observerTimezone(GeoLocation(latitude: key.latitude, longitude: key.longitude));
  final DateTime frame = key.instant!;
  return <DateTime>[
    for (int d = 0; d < kForecastNights; d++)
      () {
        final DateTime evening = observingNightInstant(DateTime.utc(frame.year, frame.month, frame.day + d));
        return tz.TZDateTime(zone, evening.year, evening.month, evening.day, evening.hour);
      }(),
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
/// state is pending, and a withheld zone is a failed or unsupported lookup
/// (a cell absent from the zone table is a Zone 1 measurement).
ForecastZone forecastZoneOf(VisibilityState state, GeoLocation place) {
  final ZoneGuidance guidance = state.guidanceFor(place);
  if (guidance.pending) return const ForecastZone.pending();
  final InputLimit? limit = guidance.limit;
  if (limit != null) return ForecastZone.withheld(limit, availability: state.availability, reason: state.reason);
  return ForecastZone.usable(state.lightPollution.visibilityIndex, availability: state.availability, reason: state.reason);
}

bool _samePlace(ObserverInputKey? a, ObserverInputKey b) =>
    a != null && a.latitude == b.latitude && a.longitude == b.longitude;

/// The selected nights and their independent weather while astronomy settles.
/// The inputs also seed the repository so both views use the same weather
/// eligibility decision for each sampled instant.
final Provider<List<ForecastDayState>> forecastNightInputsProvider =
    Provider<List<ForecastDayState>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
  if (key == null) return const <ForecastDayState>[];
  final GeoLocation place = GeoLocation(latitude: key.latitude, longitude: key.longitude);
  final List<DateTime> nights = forecastNights(key);
  // Equality-filtered: an equal envelope from a quiet refresh changes nothing.
  final (bool, DataEnvelope<WeatherForecast>?, Object?) w = ref.watch(forecastWeatherStateProvider.select(
      (CurrentInput<DataEnvelope<WeatherForecast>> s) =>
          _samePlace(s.key, key) && !s.isLoading ? (false, s.value, s.error) : (true, null, null)));
  final CurrentInput<DataEnvelope<WeatherForecast>> weather = w.$1
      ? CurrentInput<DataEnvelope<WeatherForecast>>.pending(key)
      : w.$2 != null
          ? CurrentInput<DataEnvelope<WeatherForecast>>.ready(key, w.$2)
          : CurrentInput<DataEnvelope<WeatherForecast>>.failed(key, w.$3);
  final DateTime now = ref.read(observerClockProvider)();
  final (DateTime, DateTime) supported = ref.read(weatherSupportedWindowProvider)(place);
  return <ForecastDayState>[
    for (final DateTime night in nights)
      ForecastDayState(
        night: night,
        weather: forecastWeatherAt(key: key, weather: weather, night: night, now: now, supported: supported),
        moon: CurrentInput<double>.pending(key),
        rating: CurrentInput<int>.pending(key),
      ),
  ];
});

/// The forecast reads weather and the zone as they stand, so the Moon can
/// show before either settles. The result belongs to the key read before the
/// calculation starts.
final FutureProvider<CurrentInput<List<ForecastDayState>>> forecastResultProvider =
    FutureProvider<CurrentInput<List<ForecastDayState>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
  if (key == null) return const CurrentInput<List<ForecastDayState>>.pending(null);
  final GeoLocation place = GeoLocation(latitude: key.latitude, longitude: key.longitude);
  final ForecastZone zone = ref.watch(visibilityProvider.select((VisibilityState s) => forecastZoneOf(s, place)));
  final IForecastRepository repository = ref.watch(forecastRepositoryProvider);
  try {
    final List<ForecastDayState> inputs = ref.watch(forecastNightInputsProvider);
    final DataEnvelope<List<ForecastDayState>> result = await repository.getForecastData(
      key: key,
      nights: <DateTime>[for (final ForecastDayState day in inputs) day.night],
      weather: <CurrentInput<ForecastWeather>>[for (final ForecastDayState day in inputs) day.weather],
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

/// The frame dates of the Forecast rows: [kForecastNights] consecutive observing nights from the key's
/// frame date, each the UTC midnight of its civil date, which is the key of every night-keyed family
/// (`skyNightStateStateFamily`). Empty while there is no place. A new place or date is a new list in
/// the same frame, and each row below is keyed by its own frame date, so one selection's nights are
/// never shown under another.
final Provider<List<DateTime>> forecastNightRowsProvider = Provider<List<DateTime>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
  if (key == null) return const <DateTime>[];
  final DateTime frame = key.instant!;
  return <DateTime>[
    for (int d = 0; d < kForecastNights; d++) DateTime.utc(frame.year, frame.month, frame.day + d),
  ];
});

/// One Forecast row: the night of `frameDate` as Home reads it (`skyNightStateStateFamily`) and the
/// weather at its 22:00 through the shared weather eligibility. No Forecast-only calculation: the
/// state, its cause and its weather limit are the night-keyed family's own.
final ProviderFamily<ForecastNight, DateTime> forecastNightRowProvider =
    Provider.family<ForecastNight, DateTime>((Ref ref, DateTime frameDate) {
  final ObserverInputKey? key = ref.watch(forecastInputKeyProvider);
  final CurrentInput<NightSkyState> state = ref.watch(skyNightStateStateFamily(frameDate));
  if (key == null) {
    return ForecastNight(
        frameDate: frameDate, instant: null, state: state, weather: const CurrentInput<ForecastWeather>.pending(null));
  }
  final GeoLocation place = GeoLocation(latitude: key.latitude, longitude: key.longitude);
  DateTime? instant;
  try {
    final tz.Location zone = observerTimezone(place);
    final DateTime evening = observingNightInstant(frameDate);
    instant = tz.TZDateTime(zone, evening.year, evening.month, evening.day, evening.hour);
  } on Object {
    // No time zone: nothing can be placed, so the night has no instant and cannot be selected.
  }
  if (instant == null) {
    return ForecastNight(
        frameDate: frameDate, instant: null, state: state, weather: CurrentInput<ForecastWeather>.pending(key));
  }
  // Equality-filtered: an equal envelope from a quiet refresh changes nothing.
  final (bool, DataEnvelope<WeatherForecast>?, Object?) w = ref.watch(forecastWeatherStateProvider.select(
      (CurrentInput<DataEnvelope<WeatherForecast>> s) =>
          _samePlace(s.key, key) && !s.isLoading ? (false, s.value, s.error) : (true, null, null)));
  final CurrentInput<DataEnvelope<WeatherForecast>> envelope = w.$1
      ? CurrentInput<DataEnvelope<WeatherForecast>>.pending(key)
      : w.$2 != null
          ? CurrentInput<DataEnvelope<WeatherForecast>>.ready(key, w.$2)
          : CurrentInput<DataEnvelope<WeatherForecast>>.failed(key, w.$3);
  final (DateTime, DateTime) supported = ref.read(weatherSupportedWindowProvider)(place);
  return ForecastNight(
    frameDate: frameDate,
    instant: instant,
    state: state,
    weather: forecastWeatherAt(
        key: key, weather: envelope, night: instant, now: ref.read(observerClockProvider)(), supported: supported),
  );
});
