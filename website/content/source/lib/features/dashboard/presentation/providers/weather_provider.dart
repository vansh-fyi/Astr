import 'dart:async';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_elevation.dart';
import '../../../context/domain/entities/observer_timezone.dart';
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

/// The selected place's hours, from [weatherForecastProvider], so every
/// consumer shares one request per change. A failure keeps its kind.
final FutureProvider<List<HourlyForecast>> hourlyForecastProvider = FutureProvider<List<HourlyForecast>>((Ref ref) async {
  final DataEnvelope<WeatherForecast> envelope = await ref.watch(weatherForecastProvider.future);
  final List<HourlyForecast>? hours = envelope.payload?.hours;
  if (hours != null && hours.isNotEmpty) return hours;
  final String message = envelope.message ?? 'Weather unavailable.';
  throw switch (envelope.reason) {
    FailureReason.timeout => TimeoutFailure(message),
    FailureReason.unsupportedRequest || FailureReason.persistenceFailure => CacheFailure(message),
    _ => ServerFailure(message),
  };
});

/// Weather for the selected location with availability and provenance.
///
/// The cache owns the envelope. Any other repository answers through the
/// legacy hourly adapter: its failure keeps its own reason rather than being
/// reported as unsupported coverage, and its hours carry no provenance.
/// Coverage of a requested hour is decided by [WeatherGuidanceEligibility].
final FutureProvider<DataEnvelope<WeatherForecast>> weatherForecastProvider =
    FutureProvider<DataEnvelope<WeatherForecast>>((Ref ref) async {
  ref.watch(weatherRevisionProvider);
  final AstrContext context = await ref.watch(astrContextProvider.future);
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  if (repository is CachedWeatherRepository) return repository.getForecast(context.location);
  final Either<Failure, List<HourlyForecast>> result = await repository.getHourlyForecast(context.location);
  return result.fold(
    (Failure failure) => DataEnvelope<WeatherForecast>.failed(
        failure is TimeoutFailure ? FailureReason.timeout : FailureReason.providerUnavailable,
        message: failure.message),
    (List<HourlyForecast> hours) => DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        payload: WeatherForecast(
            hours: hours,
            grid: WeatherGrid(latitude: context.location.latitude, longitude: context.location.longitude))),
  );
});

/// The calendar window the weather cache retains for a place: today ±10 local
/// days (docs/runtime-contracts.md, "Cache ownership"). A time outside it is
/// unsupported coverage, not a transient outage, so Retry is not offered.
final Provider<(DateTime, DateTime) Function(GeoLocation)> weatherSupportedWindowProvider =
    Provider<(DateTime, DateTime) Function(GeoLocation)>((Ref ref) {
  final DateTime Function() clock = ref.watch(observerClockProvider);
  return (GeoLocation location) => weatherWindow(location, clock());
});

/// Weather age has no established scientific usability limit (10-RESEARCH,
/// open question 1). The policy is recorded as unresolved: no age cutoff is
/// applied, and the 30-minute refresh cadence is maintenance only.
enum WeatherAgePolicy { unresolved }

/// Whether weather can support guidance for the requested hours, and why not.
///
/// Decided from the requested covered hours, validated values and the
/// supported coverage window, never from the refresh cadence: a covered,
/// valid hour stays usable through a failed or due refresh. Elapsed age alone
/// withholds nothing, because no age limit is established ([agePolicy]).
class WeatherGuidanceEligibility extends Equatable {
  const WeatherGuidanceEligibility._({
    required this.usable,
    required this.reasons,
    required this.retryable,
    required this.refreshDue,
    this.availability,
    this.reason,
    this.provenance,
  });

  final bool usable;

  /// Why guidance is withheld, in order of relevance; empty when usable.
  final List<InputLimitation> reasons;

  /// Whether Retry can help. Unsupported coverage and denial cannot.
  final bool retryable;

  /// A covered hour is past the refresh cadence or has no trustworthy fetch
  /// time. Maintenance only: never shown and never a reason to withhold.
  final bool refreshDue;

  /// The source envelope's availability, reason and provenance, preserved.
  final Availability? availability;
  final FailureReason? reason;
  final Provenance? provenance;

  static const WeatherAgePolicy agePolicy = WeatherAgePolicy.unresolved;

  /// The limit to report beside dependent guidance, or null when usable.
  InputLimit? get limit => usable
      ? null
      : InputLimit(GuidanceInput.weather, reasons.first, retryable: retryable);

  /// The forecast hour holding [instant] (hours may fall on :30 or :45 UTC).
  static HourlyForecast? hourAt(WeatherForecast? forecast, DateTime instant) {
    if (forecast == null) return null;
    final DateTime t = instant.toUtc();
    for (final HourlyForecast h in forecast.hours) {
      if (!t.isBefore(h.time) && t.isBefore(h.time.add(const Duration(hours: 1)))) return h;
    }
    return null;
  }

  static bool _valid(HourlyForecast h) =>
      h.cloudCover.isFinite && h.cloudCover >= 0 && h.cloudCover <= 100 &&
      h.temperatureC.isFinite && h.windSpeedKph.isFinite && h.windSpeedKph >= 0 &&
      h.humidity >= 0 && h.humidity <= 100;

  static WeatherGuidanceEligibility evaluate({
    required DataEnvelope<WeatherForecast> envelope,
    required List<DateTime> instants,
    required DateTime now,
    (DateTime, DateTime)? supported,
  }) {
    WeatherGuidanceEligibility withheld(InputLimitation why, {required bool retryable}) =>
        WeatherGuidanceEligibility._(
          usable: false,
          reasons: <InputLimitation>[why],
          retryable: retryable,
          refreshDue: false,
          availability: envelope.availability,
          reason: envelope.reason,
          provenance: envelope.provenance,
        );
    if (supported != null &&
        instants.any((DateTime t) => t.isBefore(supported.$1) || !t.isBefore(supported.$2))) {
      return withheld(InputLimitation.unsupported, retryable: false);
    }
    final WeatherForecast? forecast = envelope.payload;
    if (forecast == null) {
      if (envelope.availability == Availability.missingCoverage ||
          envelope.availability == Availability.confirmedAbsence ||
          envelope.reason == FailureReason.unsupportedRequest) {
        return withheld(InputLimitation.unsupported, retryable: false);
      }
      if (envelope.availability == Availability.corrupt) {
        return withheld(InputLimitation.corrupt, retryable: true);
      }
      return withheld(InputLimitation.retrievalFailed, retryable: envelope.reason != FailureReason.denied);
    }
    if (instants.isEmpty) return withheld(InputLimitation.notCovered, retryable: true);
    final List<HourlyForecast> covered = <HourlyForecast>[];
    for (final DateTime t in instants) {
      final HourlyForecast? h = hourAt(forecast, t);
      if (h == null) return withheld(InputLimitation.notCovered, retryable: true);
      covered.add(h);
    }
    if (!covered.every(_valid)) return withheld(InputLimitation.invalidValues, retryable: true);
    final DateTime utc = now.toUtc();
    bool due(DateTime? fetchedAt) {
      if (fetchedAt == null) return true;
      final Duration age = utc.difference(fetchedAt);
      return age.isNegative || age >= CachedWeatherRepository.refreshInterval;
    }
    return WeatherGuidanceEligibility._(
      usable: true,
      reasons: const <InputLimitation>[],
      retryable: false,
      refreshDue: envelope.availability == Availability.stale ||
          covered.any((HourlyForecast h) => due(h.lastUpdated)),
      availability: envelope.availability,
      reason: envelope.reason,
      provenance: envelope.provenance,
    );
  }

  @override
  List<Object?> get props =>
      <Object?>[usable, reasons, retryable, refreshDue, availability, reason, provenance];
}

/// Weather that cannot support guidance for the selected time. Extends
/// [CacheFailure] for the legacy adapters; the eligibility keeps the detail.
class WeatherUnavailableFailure extends CacheFailure {
  const WeatherUnavailableFailure(this.eligibility, [super.message = 'Weather unavailable for the selected time.']);
  final WeatherGuidanceEligibility eligibility;
}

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

final Expando<WeatherGuidanceEligibility> _decisions = Expando<WeatherGuidanceEligibility>('weather decision');

/// The decision behind a [Weather] value [WeatherNotifier] produced; null for
/// values from elsewhere, such as test doubles.
WeatherGuidanceEligibility? weatherEligibilityOf(Weather value) => _decisions[value];

/// The selected hour's weather, from the envelope-bearing forecast. A value is
/// returned only when [WeatherGuidanceEligibility] finds the hour usable;
/// otherwise [WeatherUnavailableFailure] carries the decision and its reasons.
class WeatherNotifier extends AsyncNotifier<Weather> {
  @override
  Future<Weather> build() async {
    final AstrContext context = await ref.watch(astrContextProvider.future);
    final DataEnvelope<WeatherForecast> forecast = await ref.watch(weatherForecastProvider.future);
    final DateTime instant = context.selectedDate.toUtc();
    final IWeatherRepository repository = ref.read(weatherRepositoryProvider);
    final WeatherGuidanceEligibility eligibility = WeatherGuidanceEligibility.evaluate(
      envelope: forecast,
      instants: <DateTime>[instant],
      now: ref.read(observerClockProvider)(),
      // Only the cache defines a retention window; a legacy source has none.
      supported: repository is CachedWeatherRepository
          ? ref.read(weatherSupportedWindowProvider)(context.location)
          : null,
    );
    final HourlyForecast? h = WeatherGuidanceEligibility.hourAt(forecast.payload, instant);
    if (!eligibility.usable || h == null) throw WeatherUnavailableFailure(eligibility);
    final Weather value = Weather(cloudCover: h.cloudCover, temperatureC: h.temperatureC,
      humidity: h.humidity.toDouble(), windSpeedKph: h.windSpeedKph,
      seeingScore: h.seeingScore, seeingLabel: h.seeingLabel,
      isStale: h.isStale, lastUpdated: h.lastUpdated);
    _decisions[value] = eligibility;
    return value;
  }

  Future<void> refresh() async {
    final IWeatherRepository repository = ref.read(weatherRepositoryProvider);
    final AstrContext? context = ref.read(astrContextProvider).asData?.value;
    state = const AsyncLoading<Weather>().copyWithPrevious(state);
    try {
      if (context != null && repository is CachedWeatherRepository) {
        // The user's Retry skips a wait that only a lost connection caused,
        // never a rate-limit or server backoff (docs/runtime-contracts.md,
        // "Reconnect recovery").
        await repository.refreshLocation(context.location, explicit: true);
      }
      ref.invalidate(hourlyForecastProvider);
      ref.invalidate(weatherForecastProvider);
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
    final WeatherGuidanceEligibility? decision = weatherEligibilityOf(value);
    return CurrentInput<Weather>.ready(key, value,
        availability: decision?.availability, reason: decision?.reason, provenance: decision?.provenance);
  } on WeatherUnavailableFailure catch (failure) {
    final WeatherGuidanceEligibility decision = failure.eligibility;
    return CurrentInput<Weather>.failed(key, failure,
        availability: decision.availability,
        reason: decision.reason,
        provenance: decision.provenance,
        limits: <InputLimit>[if (decision.limit != null) decision.limit!]);
  } on Object catch (error) {
    return CurrentInput<Weather>.failed(key, error);
  }
});

final Provider<CurrentInput<Weather>> weatherInputStateProvider =
    Provider<CurrentInput<Weather>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(weatherInputKeyProvider);
  final AsyncValue<CurrentInput<Weather>> result =
      ref.watch(weatherInputResultProvider);
  // The cloud cell shows its own loading mark while a Retry for a failed hour
  // runs; a usable same-key value stays quietly through a refresh.
  if (result.isLoading && !(result.valueOrNull?.hasValue ?? false)) {
    return CurrentInput<Weather>.pending(key);
  }
  return settledForKey(result, key);
});

/// The weather hours' identity: the place only. The whole retained forecast
/// belongs to one place, so a new date at the same place keeps it.
final Provider<ObserverInputKey?> weatherHoursInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'weather-hours-v1');
});

/// The selected place's weather hours, tagged with the key captured before
/// any await. Missing hours are a failure with the envelope's reason, never
/// an empty forecast; unsupported coverage is not retryable.
final FutureProvider<CurrentInput<List<HourlyForecast>>> weatherHoursResultProvider =
    FutureProvider<CurrentInput<List<HourlyForecast>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(weatherHoursInputKeyProvider);
  if (key == null) return const CurrentInput<List<HourlyForecast>>.pending(null);
  try {
    final DataEnvelope<WeatherForecast> envelope = await ref.watch(weatherForecastProvider.future);
    final List<HourlyForecast>? hours = envelope.payload?.hours;
    if (hours != null && hours.isNotEmpty) {
      return CurrentInput<List<HourlyForecast>>.ready(key, hours,
          availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
    }
    final bool unsupported = envelope.availability == Availability.missingCoverage ||
        envelope.availability == Availability.confirmedAbsence ||
        envelope.reason == FailureReason.unsupportedRequest;
    return CurrentInput<List<HourlyForecast>>.failed(key, null,
        availability: envelope.availability,
        reason: envelope.reason,
        provenance: envelope.provenance,
        limits: <InputLimit>[
          InputLimit(GuidanceInput.weather, unsupported ? InputLimitation.unsupported : InputLimitation.retrievalFailed,
              retryable: !unsupported && envelope.reason != FailureReason.denied),
        ]);
  } on Object catch (error) {
    return CurrentInput<List<HourlyForecast>>.failed(key, error);
  }
});

final Provider<CurrentInput<List<HourlyForecast>>> weatherHoursStateProvider = Provider<CurrentInput<List<HourlyForecast>>>(
    (Ref ref) => settledForKey(ref.watch(weatherHoursResultProvider), ref.watch(weatherHoursInputKeyProvider)));
