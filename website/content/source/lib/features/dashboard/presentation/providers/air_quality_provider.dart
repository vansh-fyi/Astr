import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/datasources/open_meteo_air_quality_service.dart';
import '../../data/models/weather_cache_entry.dart';
import '../../data/repositories/air_quality_repository_impl.dart';
import '../../data/repositories/cached_air_quality_repository.dart';
import '../../data/repositories/cached_weather_repository.dart';
import '../../domain/entities/air_quality_forecast.dart';
import '../../domain/repositories/i_weather_repository.dart';
import 'weather_provider.dart' show dioProvider, weatherRepositoryProvider, weatherSupportedWindowProvider;

// Air quality for the selected place and hour, as a keyed [CurrentInput] (AIR-02, D-05, D-08a).
//
// Independence (D-05): this file never reads or awaits the weather forecast, the astronomy providers
// or the sky verdict, and none of them awaits it. The verdict (plan 04) reads [airQualityForecastProvider]
// as an AsyncValue without awaiting it, so a slow, pending or failing source never holds the hero.
// It deliberately imports only dioProvider, weatherRepositoryProvider (the places the weather
// repository retains) and weatherSupportedWindowProvider (the shared retention window) from weather.
//
// No GuidanceInput or InputLimit is added for air quality: guidance inputs stay weather, light
// pollution, astronomy and moon phase. A failure is carried as [AirQualityUnavailableFailure], and
// whether Retry helps is answered by [airQualityCanRetry].
//
// Deferred (RESEARCH OQ8): automatic transport recovery for air quality through InputRecoveryController
// is not built. Recovery is the explicit Retry ([retryAirQuality]) plus the due refresh on open, resume
// and the foreground tick (my_app.dart), which the repository's own 3 hour gate keeps cheap.

/// The Open-Meteo air-quality client over the shared Dio.
final Provider<OpenMeteoAirQualityService> airQualityServiceProvider =
    Provider<OpenMeteoAirQualityService>((Ref ref) => OpenMeteoAirQualityService(ref.watch(dioProvider)));

/// The air-quality cache. Its places are the weather repository's retained places plus the selected
/// place, so there is one owner of which places are kept.
final Provider<CachedAirQualityRepository> airQualityRepositoryProvider =
    Provider<CachedAirQualityRepository>((Ref ref) {
  final CachedAirQualityRepository repository = CachedAirQualityRepository(
    inner: AirQualityRepositoryImpl(ref.watch(airQualityServiceProvider)),
    cacheBox: Hive.box<WeatherCacheEntry>('airQualityCache'),
    now: ref.read(observerClockProvider),
    eligibleLocations: () {
      final IWeatherRepository weather = ref.read(weatherRepositoryProvider);
      if (weather is CachedWeatherRepository) return weather.eligibleLocations;
      final GeoLocation? selected = ref.read(astrContextProvider).asData?.value.location;
      return selected == null ? const <GeoLocation>[] : <GeoLocation>[selected];
    },
  );
  ref.onDispose(repository.dispose);
  // ignore: cascade_invocations
  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (AsyncValue<AstrContext>? previous, AsyncValue<AstrContext> next) {
    final GeoLocation? location = next.asData?.value.location;
    final GeoLocation? old = previous?.asData?.value.location;
    if (location != null &&
        (old == null || CachedWeatherRepository.locationKey(old) != CachedWeatherRepository.locationKey(location))) {
      unawaited(repository.selectLocation(location).then((_) => repository.refreshEligible()));
    }
  }, fireImmediately: true);
  return repository;
});

/// Bumps when the cache changes, so the forecast re-reads it.
final StreamProvider<void> airQualityRevisionProvider =
    StreamProvider<void>((Ref ref) => ref.watch(airQualityRepositoryProvider).changes);

/// Air quality for the selected place with availability and provenance. The cache owns the envelope.
/// Never reads or awaits weather, astronomy or the verdict.
final FutureProvider<DataEnvelope<AirQualityForecast>> airQualityForecastProvider =
    FutureProvider<DataEnvelope<AirQualityForecast>>((Ref ref) async {
  ref.watch(airQualityRevisionProvider);
  final AstrContext context = await ref.watch(astrContextProvider.future);
  return ref.watch(airQualityRepositoryProvider).getForecast(context.location);
});

/// The air quality of one selected hour. The two values are independent: either may be null, and a
/// null is never a zero (D-05).
class AirQualityReading extends Equatable {
  /// Creates a reading for the hour starting at [hourStart].
  const AirQualityReading({required this.hourStart, this.usAqi, this.aod550, this.fetchedAt, this.stale = false});

  /// Start of the stored hour that holds the selected instant, in UTC.
  final DateTime hourStart;

  /// US AQI, 0 to 500; null when absent for this hour.
  final int? usAqi;

  /// Aerosol optical depth at 550 nm; null when absent for this hour.
  final double? aod550;

  /// When the data was last fetched successfully, in UTC; null when unknown.
  final DateTime? fetchedAt;

  /// Whether the data is past the stale label age. A label only: the reading is still usable.
  final bool stale;

  @override
  List<Object?> get props => <Object?>[hourStart, usAqi, aod550, fetchedAt, stale];
}

/// Air quality that cannot be shown for the selected time. Extends [CacheFailure] for the legacy
/// adapters, like the weather's failure of the same role.
class AirQualityUnavailableFailure extends CacheFailure {
  /// [unsupported] marks a time or place the source does not cover; [retryable] says whether Retry
  /// can help (never for unsupported).
  const AirQualityUnavailableFailure({
    this.unsupported = false,
    this.retryable = true,
    String message = 'Air quality unavailable for the selected time.',
  }) : super(message);

  /// The selected time or place is outside what the cache retains or the provider covers.
  final bool unsupported;

  /// Whether an explicit Retry can help.
  final bool retryable;
}

/// Decides whether the retained air quality supports a reading for one selected instant.
///
/// Decided from the covered hour only, never from the refresh cadence: a covered, valid hour stays
/// usable through a failed or due refresh, and an hour the cache does not hold is unavailable and
/// never borrows a neighbour (D-08a).
class AirQualityEligibility {
  const AirQualityEligibility._();

  /// The first instant a request can no longer return: the local midnight, in UTC, that closes the last
  /// of the [OpenMeteoAirQualityService.forecastDays] days the request asks for, counting the place's
  /// civil date at [now] as the first. Null when the zone of [location] cannot be resolved.
  ///
  /// Built from calendar fields, so a day that gains or loses an hour still ends at a local midnight.
  static DateTime? requestableEnd({required GeoLocation location, required DateTime now}) {
    try {
      final tz.TZDateTime local = observerTime(location, now);
      return tz.TZDateTime(local.location, local.year, local.month, local.day + OpenMeteoAirQualityService.forecastDays)
          .toUtc();
    } on Object {
      return null;
    }
  }

  /// Whether [instant] is at or after a known [requestableEnd]. The one comparison [evaluate] and the
  /// provider's error arm share, so a missing hour and a thrown error end at the same place.
  static bool _beyond(DateTime instant, DateTime? requestableEnd) =>
      requestableEnd != null && !instant.toUtc().isBefore(requestableEnd);

  /// The failure for an hour no request can bring: the same kind as a hole, but not retryable. It is not
  /// `unsupported`, which would change the words to a date the source does not cover.
  static const AirQualityUnavailableFailure _neverReturned = AirQualityUnavailableFailure(
    retryable: false,
    message: 'Air quality is not available for this hour.',
  );

  /// The reading for [instant], or the reason there is none (exactly one of the two is non-null).
  ///
  /// A missing hour at or after [requestableEnd] (a hole, no forecast at all, or both values null) is not
  /// retryable, because the request never reaches it. An hour the cache holds is always used.
  static (AirQualityReading?, AirQualityUnavailableFailure?) evaluate({
    required DataEnvelope<AirQualityForecast> envelope,
    required DateTime instant,
    required DateTime now,
    (DateTime, DateTime)? supported,
    DateTime? requestableEnd,
  }) {
    const AirQualityUnavailableFailure unsupported = AirQualityUnavailableFailure(
      unsupported: true,
      retryable: false,
      message: 'Air quality is not available for this time or place.',
    );
    final DateTime t = instant.toUtc();
    final AirQualityUnavailableFailure recoverable = _beyond(t, requestableEnd)
        ? _neverReturned
        : const AirQualityUnavailableFailure(message: 'Air quality is not available for this hour yet.');
    if (supported != null && (t.isBefore(supported.$1) || !t.isBefore(supported.$2))) {
      return (null, unsupported);
    }
    if (envelope.reason == FailureReason.unsupportedRequest ||
        envelope.availability == Availability.missingCoverage ||
        envelope.availability == Availability.confirmedAbsence) {
      return (null, unsupported);
    }
    final AirQualityForecast? forecast = envelope.payload;
    if (forecast == null) return (null, recoverable);
    final AirQualityHour? hour = CachedAirQualityRepository.hourAt(forecast, t);
    if (hour == null || (hour.usAqi == null && hour.aod550 == null)) return (null, recoverable);
    final DateTime? fetchedAt = envelope.provenance?.fetchedAt;
    final bool old = fetchedAt == null ||
        now.toUtc().difference(fetchedAt).isNegative ||
        now.toUtc().difference(fetchedAt) >= CachedAirQualityRepository.staleAfter;
    return (
      AirQualityReading(
        hourStart: hour.time,
        usAqi: hour.usAqi,
        aod550: hour.aod550,
        fetchedAt: fetchedAt,
        stale: envelope.availability == Availability.stale || old,
      ),
      null,
    );
  }

  /// The AOD for the hour holding [instant], for the sky verdict; null when the hour or the field is
  /// missing (the verdict then defaults and discloses it, D-05).
  static double? aod550At(AirQualityForecast? forecast, DateTime instant) =>
      CachedAirQualityRepository.hourAt(forecast, instant)?.aod550;
}

/// The air quality hour's identity: the place and the UTC hour of the selected time. Minute ticks and
/// a reverse-geocoded display name do not change it.
final Provider<ObserverInputKey?> airQualityInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey.fromContext(observer, model: 'air-quality-hour-1', instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// The selected hour's air quality, tagged with the key captured before any await. A thrown error is
/// a failed input for that key.
final FutureProvider<CurrentInput<AirQualityReading>> airQualityInputResultProvider =
    FutureProvider<CurrentInput<AirQualityReading>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(airQualityInputKeyProvider);
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<AirQualityReading>.pending(null);
  // Worked out once, before any await, for this key's place and the clock the sheet reads.
  final DateTime now = ref.read(observerClockProvider)();
  final DateTime? end = AirQualityEligibility.requestableEnd(location: observer.location, now: now);
  try {
    final DataEnvelope<AirQualityForecast> envelope = await ref.watch(airQualityForecastProvider.future);
    final (AirQualityReading? reading, AirQualityUnavailableFailure? failure) = AirQualityEligibility.evaluate(
      envelope: envelope,
      instant: observer.selectedDate,
      now: now,
      supported: ref.read(weatherSupportedWindowProvider)(observer.location),
      requestableEnd: end,
    );
    if (reading != null) {
      return CurrentInput<AirQualityReading>.ready(key, reading,
          availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
    }
    return CurrentInput<AirQualityReading>.failed(key, failure,
        availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
  } on Object catch (error) {
    // An error for an hour no request can bring is that same failure: Retry could only fail again.
    return CurrentInput<AirQualityReading>.failed(
        key, AirQualityEligibility._beyond(observer.selectedDate, end) ? AirQualityEligibility._neverReturned : error);
  }
});

/// True while an explicit Retry runs, so the state draws its Loading variant until it settles.
final StateProvider<bool> airQualityRetryingProvider = StateProvider<bool>((Ref ref) => false);

/// The settled air quality for the current key. Pending while loading with no usable same-key value
/// or while a Retry runs; a covered same-key reading stays quietly through a routine refresh, and any
/// other key is pending in the same frame, so one place's reading never appears under another.
final Provider<CurrentInput<AirQualityReading>> airQualityInputStateProvider =
    Provider<CurrentInput<AirQualityReading>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(airQualityInputKeyProvider);
  final AsyncValue<CurrentInput<AirQualityReading>> result = ref.watch(airQualityInputResultProvider);
  final bool retrying = ref.watch(airQualityRetryingProvider);
  if ((result.isLoading || retrying) && !(result.valueOrNull?.hasValue ?? false)) {
    return CurrentInput<AirQualityReading>.pending(key);
  }
  return settledForKey(result, key);
});

/// Whether Retry can help [input]. No `InputLimit` exists for air quality, so [CurrentInput.retryable]
/// cannot say it: an unsupported failure is not retryable, any other error is.
bool airQualityCanRetry(CurrentInput<AirQualityReading> input) {
  if (!input.hasError) return false;
  final Object? error = input.error;
  return error is! AirQualityUnavailableFailure || error.retryable;
}

/// The user's Retry for a failed hour. See [retryAirQualityIn].
Future<void> retryAirQuality(WidgetRef ref) =>
    retryAirQualityIn(ProviderScope.containerOf(ref.context, listen: false));

/// Retries air quality for the selected place. Returns early while the result is still loading or a
/// Retry is already running. The state draws its Loading variant until the new result settles. An
/// explicit refresh skips only a transport wait, never a provider-side backoff, and never the 3 hour
/// due gate.
Future<void> retryAirQualityIn(ProviderContainer container) async {
  if (container.read(airQualityInputResultProvider).isLoading) return;
  if (container.read(airQualityRetryingProvider)) return;
  final AstrContext? context = container.read(astrContextProvider).asData?.value;
  if (context == null) return;
  final StateController<bool> retrying = container.read(airQualityRetryingProvider.notifier)..state = true;
  try {
    await container.read(airQualityRepositoryProvider).refreshLocation(context.location, explicit: true);
    container
      ..invalidate(airQualityForecastProvider)
      ..invalidate(airQualityInputResultProvider);
    await container.read(airQualityInputResultProvider.future);
  } on Object {
    // The state shows the failure; Retry never throws into the screen.
  } finally {
    retrying.state = false;
  }
}
