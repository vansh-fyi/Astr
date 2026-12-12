import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart' show astronomyObserverSiteProvider;
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/astr_aurora_model.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart' show AstronomyObserverSite;
import '../../../astronomy/domain/entities/celestial_body.dart' show CelestialBody;
import '../../../astronomy/domain/entities/celestial_position.dart' show CelestialPosition;
import '../../../astronomy/domain/repositories/i_astro_engine.dart' show IQualifiedAstroEngine;
import '../../../astronomy/presentation/providers/astro_engine_provider.dart' show qualifiedAstroEngineProvider;
import '../../../context/domain/entities/astr_context.dart' show AstrContext;
import '../../../context/domain/entities/geo_location.dart' show GeoLocation;
import '../../../context/presentation/providers/astr_context_provider.dart' show astrContextProvider, observerClockProvider;
import '../../data/datasources/noaa_space_weather_service.dart';
import '../../data/models/weather_cache_entry.dart';
import '../../data/repositories/cached_space_weather_repository.dart';
import '../../data/repositories/space_weather_repository_impl.dart';
import '../../domain/entities/solar_cycle_table.dart';
import '../../domain/entities/space_weather.dart' show KpBin, KpForecast, KpStatus, SolarFlux30Day;
import '../../domain/logic/solar_flux_input.dart';
import 'home_facts_provider.dart' show moonPhaseStateProvider;
import 'visibility_provider.dart' show VisibilityState, visibilityProvider;
import 'weather_provider.dart' show dioProvider, weatherInputStateProvider;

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
// The flux providers above hold the flux only and read no place. The aurora providers at the end are a separate
// family in the same file (Phase 14.1): [auroraEligibleProvider] reads the selected place and nothing else and
// decides whether the aurora row exists (D-40); the Kp providers are read only after that decision says it does.
//
// Independence (D-34): this file imports no sky model and no verdict file, and no verdict, sky-model or
// best-window file reads an aurora provider. The aurora chance is a viewing note beside the sky state, never an
// input to it. The Sun, cloud, Moon and zone only add a note to a reading that already exists; a missing, pending
// or failed one adds nothing and never fails the Kp input.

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
final FutureProvider<SolarFluxInput> solarFluxInputProvider = FutureProvider<SolarFluxInput>((Ref ref) {
  try {
    ref.watch(spaceWeatherRevisionProvider);
    final CachedSpaceWeatherRepository repository = ref.watch(spaceWeatherRepositoryProvider);
    final DateTime Function() clock = ref.watch(observerClockProvider);
    final AsyncValue<SolarCycleTable?> table = ref.watch(solarCycleTableProvider);
    final DateTime now = clock().toUtc();
    final DataEnvelope<SolarFlux30Day>? live = repository.usableSolarFluxEnvelope();
    final DateTime nextChange = live?.provenance?.fetchedAt?.add(CachedSpaceWeatherRepository.fluxMaxAge) ??
        DateTime.utc(now.year, now.month + 1);
    final Timer timer = Timer(nextChange.difference(now), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    return SolarFluxResolver.resolve(live: live?.payload, now: now, table: table.valueOrNull);
  } on Object catch (error) {
    debugPrint('[SolarFluxInput] falling back to the reference flux: $error');
    return SolarFluxInput.reference;
  }
});

/// Whether the aurora row exists for the selected place (D-40): a pure function of the place's latitude and
/// longitude through [AstrAuroraModel.eligible], false while no observer is loaded.
///
/// It reads no repository, no cache and no network and depends on nothing but the place, so the answer never
/// depends on a fetch, a date, an hour or a forecast and cannot flicker across nights. For an ineligible place
/// the Atmospherics sheet builds no aurora cell, pill, hint or credit at all.
final Provider<bool> auroraEligibleProvider = Provider<bool>((Ref ref) {
  final GeoLocation? place = ref.watch(astrContextProvider.select((AsyncValue<AstrContext> v) => v.valueOrNull?.location));
  return place != null && AstrAuroraModel.eligible(place.latitude, place.longitude);
});

/// The aurora chance for the selected hour: the Kp bin that contains it, the place's level from
/// [AstrAuroraModel.assess], and the first viewing note, kept apart (D-24, D-31, D-32).
///
/// The level never depends on the note and the note never depends on the Kp: [withBlocker] changes only the note.
class AuroraReading extends Equatable {
  /// Creates a reading for the Kp bin that starts at [binStart].
  const AuroraReading({
    required this.binStart,
    required this.kp,
    required this.status,
    required this.level,
    required this.blocker,
    this.fetchedAt,
  });

  /// Start of the three-hour UTC Kp bin that holds the selected hour.
  final DateTime binStart;

  /// The bin's planetary Kp in thirds, as NOAA publishes it. Display rounds with [AstrAuroraModel.kpDisplay];
  /// the chance always uses this value.
  final double kp;

  /// Whether NOAA marks the bin observed, estimated or predicted.
  final KpStatus status;

  /// The chance word's level at this place for [kp].
  final AuroraLevel level;

  /// The first viewing note that applies, or [AuroraBlocker.none].
  final AuroraBlocker blocker;

  /// When the forecast this bin came from was fetched, in UTC; null when unknown.
  final DateTime? fetchedAt;

  /// The same reading with another viewing note. The level and the Kp are untouched.
  AuroraReading withBlocker(AuroraBlocker next) => AuroraReading(
        binStart: binStart,
        kp: kp,
        status: status,
        level: level,
        blocker: next,
        fetchedAt: fetchedAt,
      );

  @override
  List<Object?> get props => <Object?>[binStart, kp, status, level, blocker, fetchedAt];
}

/// The viewing conditions for the selected hour. Each field is null when its source is missing, pending or
/// failed, and a null claims nothing: it can never add a note and never fails the Kp reading (D-32).
class AuroraViewing extends Equatable {
  /// Creates the viewing conditions; every field is optional.
  const AuroraViewing({
    this.sunAltitudeDeg,
    this.cloudFraction,
    this.moonAltitudeDeg,
    this.moonIlluminatedFraction,
    this.zone,
  });

  /// No viewing input at all: no note.
  static const AuroraViewing none = AuroraViewing();

  /// The Sun's altitude in degrees at the middle of the hour.
  final double? sunAltitudeDeg;

  /// Cloud cover as a fraction from 0 to 1.
  final double? cloudFraction;

  /// The Moon's altitude in degrees at the middle of the hour.
  final double? moonAltitudeDeg;

  /// The Moon's illuminated fraction from 0 to 1.
  final double? moonIlluminatedFraction;

  /// The place's Astr zone, 1 to 9.
  final int? zone;

  /// The first note that applies, in the order daylight, cloud, Moon, zone (docs/astr_aurora_chance.md).
  AuroraBlocker get blocker => AstrAuroraModel.blocker(
        sunAltitudeDeg: sunAltitudeDeg,
        cloudFraction: cloudFraction,
        moonAltitudeDeg: moonAltitudeDeg,
        moonIllumination: moonIlluminatedFraction,
        zone: zone,
      );

  @override
  List<Object?> get props => <Object?>[sunAltitudeDeg, cloudFraction, moonAltitudeDeg, moonIlluminatedFraction, zone];
}

/// Space weather that cannot be shown for the selected time. Extends [CacheFailure] like the air-quality failure
/// of the same role. It is never a chance: nothing is shown as a last-known value, a zero or "no aurora" (D-33).
class AuroraUnavailableFailure extends CacheFailure {
  /// [unsupported] marks an hour the forecast does not cover; [retryable] says whether Retry can help (never for
  /// unsupported); [beyondCoverage] marks an hour after the last covered bin.
  const AuroraUnavailableFailure({
    this.unsupported = false,
    this.retryable = true,
    this.beyondCoverage = false,
    String message = 'Space weather is not available for the selected time.',
  }) : super(message);

  /// The selected hour is outside what the forecast covers.
  final bool unsupported;

  /// Whether an explicit Retry can help.
  final bool retryable;

  /// The hour is after the last covered bin, so no forecast reaches that far ahead.
  final bool beyondCoverage;
}

/// Decides whether the usable Kp forecast supports a reading for one selected instant.
///
/// Decided from the bin that contains the instant only: an hour the forecast does not cover is unsupported and
/// never borrows a neighbouring bin (D-33).
abstract final class AuroraEligibility {
  /// The reading for [instant] at [place], or the reason there is none (exactly one of the two is non-null).
  ///
  /// [forecast] is the usable forecast, null when none is (absent, too old, rejected or failed). [viewing]
  /// supplies the note; the level never depends on it.
  static (AuroraReading?, AuroraUnavailableFailure?) evaluate({
    required KpForecast? forecast,
    required DateTime instant,
    required GeoLocation place,
    AuroraViewing viewing = AuroraViewing.none,
    DateTime? fetchedAt,
  }) {
    const AuroraUnavailableFailure recoverable = AuroraUnavailableFailure(
      message: 'Space weather is not available right now.',
    );
    if (forecast == null) return (null, recoverable);
    final DateTime t = instant.toUtc();
    final KpBin? bin = forecast.binFor(t);
    if (bin == null) {
      return (
        null,
        AuroraUnavailableFailure(
          unsupported: true,
          retryable: false,
          beyondCoverage: !t.isBefore(forecast.coveredUntil),
          message: 'Space weather does not cover the selected time.',
        ),
      );
    }
    final AuroraAssessment? assessment = AstrAuroraModel.assess(
      bin.kp,
      place.latitude,
      place.longitude,
      sunAltitudeDeg: viewing.sunAltitudeDeg,
      cloudFraction: viewing.cloudFraction,
      moonAltitudeDeg: viewing.moonAltitudeDeg,
      moonIllumination: viewing.moonIlluminatedFraction,
      zone: viewing.zone,
    );
    if (assessment == null) return (null, recoverable);
    return (
      AuroraReading(
        binStart: bin.start,
        kp: bin.kp,
        status: bin.status,
        level: assessment.level,
        blocker: assessment.blocker,
        fetchedAt: fetchedAt,
      ),
      null,
    );
  }
}

/// The aurora input's identity: the place and the UTC hour of the selected time, under the model string
/// `aurora-chance-1`. Null unless the place is eligible (D-40): for an ineligible place no key exists, so nothing
/// keyed on it can be built. Minute ticks and a reverse-geocoded display name do not change it.
final Provider<ObserverInputKey?> auroraInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  if (!ref.watch(auroraEligibleProvider)) return null;
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey.fromContext(observer, model: 'aurora-chance-1', instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// The selected hour's Kp reading, tagged with the key captured before any await. A thrown error is a failed
/// input for that key.
///
/// The eligibility and key check is the first statement: for an ineligible place it returns pending before any
/// repository, cache, network, Sun, Moon, cloud or zone provider is read (D-40). The viewing conditions are not
/// read here, so a viewing input that lands later cannot reload this value or repeat the Kp request.
final FutureProvider<CurrentInput<AuroraReading>> auroraInputResultProvider =
    FutureProvider<CurrentInput<AuroraReading>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(auroraInputKeyProvider);
  if (key == null || key.instant == null) return const CurrentInput<AuroraReading>.pending(null);
  final GeoLocation? place =
      ref.watch(astrContextProvider.select((AsyncValue<AstrContext> state) => state.asData?.value.location));
  if (place == null) return CurrentInput<AuroraReading>.pending(key);
  try {
    ref.watch(spaceWeatherRevisionProvider);
    final DataEnvelope<KpForecast> envelope = await ref.watch(spaceWeatherRepositoryProvider).getKpForecast();
    final (AuroraReading? reading, AuroraUnavailableFailure? failure) = AuroraEligibility.evaluate(
      forecast: envelope.payload,
      instant: key.instant!,
      place: place,
      fetchedAt: envelope.provenance?.fetchedAt,
    );
    if (reading != null) {
      return CurrentInput<AuroraReading>.ready(key, reading,
          availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
    }
    return CurrentInput<AuroraReading>.failed(key, failure,
        availability: envelope.availability, reason: envelope.reason, provenance: envelope.provenance);
  } on Object catch (error) {
    return CurrentInput<AuroraReading>.failed(key, error);
  }
});

/// The Sun's and the Moon's altitudes in degrees at the middle of the selected hour. Either may be null.
class AuroraAltitudes extends Equatable {
  /// Creates the altitudes; a null claims nothing.
  const AuroraAltitudes({this.sunAltitudeDeg, this.moonAltitudeDeg});

  /// The Sun's altitude, or null when it could not be calculated.
  final double? sunAltitudeDeg;

  /// The Moon's altitude, or null when it could not be calculated.
  final double? moonAltitudeDeg;

  @override
  List<Object?> get props => <Object?>[sunAltitudeDeg, moonAltitudeDeg];
}

/// The Sun's and Moon's altitudes at the middle of the keyed hour on the shared site, as darkness obtains the
/// Moon's (`getPositionForSite`). Keyed like the reading; a body whose position fails is simply null, so a
/// failure here only removes a note. Only read after a reading exists.
final FutureProvider<CurrentInput<AuroraAltitudes>> auroraAltitudesResultProvider =
    FutureProvider<CurrentInput<AuroraAltitudes>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(auroraInputKeyProvider);
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  final DateTime? hour = key?.instant;
  if (key == null || hour == null || site == null) return CurrentInput<AuroraAltitudes>.pending(key);
  final IQualifiedAstroEngine engine = ref.watch(qualifiedAstroEngineProvider);
  final DateTime middle = hour.add(const Duration(minutes: 30));
  Future<double?> altitude(CelestialBody body) async {
    try {
      return (await engine.getPositionForSite(body: body, time: middle, site: site))
          .fold((Failure _) => null, (CelestialPosition position) => position.altitude.isFinite ? position.altitude : null);
    } on Object {
      return null;
    }
  }

  final List<double?> both = await Future.wait<double?>(<Future<double?>>[altitude(CelestialBody.sun), altitude(CelestialBody.moon)]);
  return CurrentInput<AuroraAltitudes>.ready(key, AuroraAltitudes(sunAltitudeDeg: both[0], moonAltitudeDeg: both[1]));
});

/// The settled altitudes for the current key: another key is pending in the same frame.
final Provider<CurrentInput<AuroraAltitudes>> auroraAltitudesStateProvider = Provider<CurrentInput<AuroraAltitudes>>(
    (Ref ref) => settledForKey(ref.watch(auroraAltitudesResultProvider), ref.watch(auroraInputKeyProvider)));

/// The viewing conditions for the selected hour, read from the existing sources as available values: cloud from
/// the weather hour, the Moon's lit fraction from its phase, the Sun's and Moon's altitudes from the engine, and
/// the zone from the visibility state while it is neither pending nor limited. A pending, failed, non-finite or
/// absent source gives null for that one field and nothing else. None of them reads the verdict.
///
/// Only the settled-state provider reads this, and only when a Kp reading exists.
final Provider<AuroraViewing> auroraViewingProvider = Provider<AuroraViewing>((Ref ref) {
  double? finite(double? value) => value != null && value.isFinite ? value : null;
  final ObserverInputKey? key = ref.watch(auroraInputKeyProvider);
  final double? cloudPercent = finite(ref.watch(weatherInputStateProvider).value?.cloudCover);
  final double? lit = finite(ref.watch(moonPhaseStateProvider).value?.illumination);
  final AuroraAltitudes? altitudes = ref.watch(auroraAltitudesStateProvider).value;
  int? zone;
  if (key != null) {
    final VisibilityState state = ref.watch(visibilityProvider);
    final GeoLocation place = GeoLocation(latitude: key.latitude, longitude: key.longitude);
    if (state.guidanceFor(place).usable) zone = state.lightPollution.visibilityIndex;
  }
  return AuroraViewing(
    sunAltitudeDeg: finite(altitudes?.sunAltitudeDeg),
    cloudFraction: cloudPercent == null ? null : cloudPercent / 100,
    moonAltitudeDeg: finite(altitudes?.moonAltitudeDeg),
    moonIlluminatedFraction: lit,
    zone: zone,
  );
});

/// True while an explicit Retry runs, so the state draws its Loading variant until it settles.
final StateProvider<bool> auroraRetryingProvider = StateProvider<bool>((Ref ref) => false);

/// The settled aurora input for the current key, with the viewing note joined on.
///
/// Pending while loading with no settled same-key result or while a Retry runs; a settled same-key result,
/// reading or failure, stays quietly through a routine reload, and any other key is pending in the same frame, so
/// one place's or hour's reading never appears under another. The viewing conditions are joined here by a pure
/// step, so one that lands after the Kp reading changes only the note: the state never returns to loading and the
/// Kp request is not repeated.
final Provider<CurrentInput<AuroraReading>> auroraInputStateProvider = Provider<CurrentInput<AuroraReading>>((Ref ref) {
  final ObserverInputKey? key = ref.watch(auroraInputKeyProvider);
  if (key == null) return const CurrentInput<AuroraReading>.pending(null);
  final AsyncValue<CurrentInput<AuroraReading>> result = ref.watch(auroraInputResultProvider);
  final bool retrying = ref.watch(auroraRetryingProvider);
  final CurrentInput<AuroraReading>? prior = result.valueOrNull;
  final bool quiet = prior != null && !prior.isLoading && prior.key == key;
  if (retrying || (result.isLoading && !quiet)) return CurrentInput<AuroraReading>.pending(key);
  final CurrentInput<AuroraReading> settled = settledForKey(result, key);
  final AuroraReading? reading = settled.value;
  final DateTime? fetchedAt = reading?.fetchedAt ?? settled.provenance?.fetchedAt;
  if (fetchedAt != null) {
    final DateTime now = ref.watch(observerClockProvider)().toUtc();
    final Duration age = now.difference(fetchedAt);
    if (age.isNegative || age >= CachedSpaceWeatherRepository.kpMaxAge) {
      // A routine reload may retain an older result while its replacement is in flight.
      return CurrentInput<AuroraReading>.failed(
        key,
        const AuroraUnavailableFailure(message: 'Space weather is not available right now.'),
        availability: Availability.unavailable,
      );
    }
    final Timer expiry = Timer(CachedSpaceWeatherRepository.kpMaxAge - age, () {
      ref.invalidate(auroraInputResultProvider);
      ref.invalidateSelf();
    });
    ref.onDispose(expiry.cancel);
  }
  if (reading == null) return settled;
  final AuroraBlocker blocker = ref.watch(auroraViewingProvider).blocker;
  return CurrentInput<AuroraReading>.ready(key, reading.withBlocker(blocker),
      availability: settled.availability, reason: settled.reason, provenance: settled.provenance);
});

/// Whether Retry can help [input]. An unsupported hour is not retryable; any other failure is.
bool auroraCanRetry(CurrentInput<AuroraReading> input) {
  if (!input.hasError) return false;
  final Object? error = input.error;
  return error is! AuroraUnavailableFailure || error.retryable;
}

/// The user's Retry for a failed reading. See [retryAuroraIn].
Future<void> retryAurora(WidgetRef ref) => retryAuroraIn(ProviderScope.containerOf(ref.context, listen: false));

/// Retries the Kp forecast for the selected place. Returns at once for an ineligible place (before any
/// repository is read), while the result is still loading or while a Retry is already running. The state draws
/// its Loading variant until the new result settles. An explicit refresh skips only a transport wait, never a
/// provider-side backoff and never the 60 minute due gate.
Future<void> retryAuroraIn(ProviderContainer container) async {
  if (container.read(auroraInputKeyProvider) == null) return;
  if (container.read(auroraInputResultProvider).isLoading) return;
  if (container.read(auroraRetryingProvider)) return;
  final StateController<bool> retrying = container.read(auroraRetryingProvider.notifier)..state = true;
  try {
    await container.read(spaceWeatherRepositoryProvider).refreshKpForecast(explicit: true);
    container.invalidate(auroraInputResultProvider);
    await container.read(auroraInputResultProvider.future);
  } on Object {
    // The state shows the failure; Retry never throws into the screen.
  } finally {
    retrying.state = false;
  }
}
