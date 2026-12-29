// The state of a night when weather cannot supply it (19-13, D-04): the cloud-free astronomical
// state, the family that carries it, and the rating horizon.
//
// What this proves (offline, scripted seams; no network, no Worker):
//  - a night whose every hour has usable weather returns exactly the verdict Home shows
//    (skyVerdictResultFamily), with cloudFree false;
//  - a night beyond weather coverage, or with a failed fetch, returns the cloud-free state with
//    cloudFree true, weatherUsable false and the weather limit for the one pill;
//  - the horizon is one constant counted from the place's civil date, the same day the calendar's
//    bounds count from (OQ-3, owner: rate every covered night, so plus 10 is rated and a covered
//    night beyond it is cloud-free with usable weather), also between local midnight and noon and
//    in a zone far from UTC (IN-05);
//  - polar day is a computed answer with no state; a zone limit and an unsupported night keep their
//    limits; aerosol gaps are still counted; a new place is pending in the same frame (D-21).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/core/utils/astr_zone_scale.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/domain/entities/observing_night_date.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const AstronomyProvenance tProvenance = AstronomyProvenance(
    kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

/// Counts calculations in flight, to show the work gate's bound.
class Gauge {
  int inFlight = 0;
  int peak = 0;
  int started = 0;

  Future<T> track<T>(Future<T> Function() work, {Duration delay = Duration.zero}) async {
    inFlight++;
    started++;
    if (inFlight > peak) peak = inFlight;
    try {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      return await work();
    } finally {
      inFlight--;
    }
  }
}

/// The qualified boundary, scripted. The night is 18:00 to 06:00 UTC from the
/// frame date; the Sun is below -18 degrees from 20:00 to 04:00 UTC and the
/// Moon is up until 24:00 UTC, so the Moon's illumination matters to the verdict.
class SkyFake extends Fake implements IQualifiedObservingEphemeris {
  SkyFake(this.gauge, {this.curveDelay = Duration.zero});

  final Gauge gauge;
  final Duration curveDelay;
  final Map<(double, int), Completer<void>> hold = <(double, int), Completer<void>>{};


  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite(
      {required DateTime civilDate, required AstronomyObserverSite site}) async {
    final Completer<void>? held = hold[(site.latitudeDegrees, civilDate.toUtc().day)];
    if (held != null) await held.future;
    final DateTime d = civilDate.toUtc();
    return AstronomyComputed<ObservingNight>(
        NightInterval(
            civilDate: DateTime(d.year, d.month, d.day),
            frameStart: DateTime.utc(d.year, d.month, d.day, 11),
            frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 11),
            start: DateTime.utc(d.year, d.month, d.day, 18),
            end: DateTime.utc(d.year, d.month, d.day + 1, 6),
            hasSunset: true,
            hasSunrise: true),
        tProvenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory(
      {required CelestialBody body,
      required DateTime start,
      required DateTime end,
      required AstronomyObserverSite site}) =>
      gauge.track(() async {
        double altitude(DateTime t) => body == CelestialBody.moon
            ? (t.day == start.day && t.hour >= 18 ? 30 : -30)
            : (t.hour >= 20 || t.hour < 4 ? -30 : -10);
        return AstronomyComputed<AstronomyTrajectory>(
            AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: <AstronomyAltitudeSample>[
              for (DateTime t = start; !t.isAfter(end); t = t.add(const Duration(minutes: 15)))
                (utc: t, altitudeDegrees: altitude(t)),
            ]),
            tProvenance);
      }, delay: curveDelay);
}

/// The Moon's phase for any requested instant: it brightens with the day of the
/// month, so a night read at the wrong instant gives another answer.
class DatedPhaseEngine extends Fake implements IAstroEngine, IQualifiedAstroEngine {
  DatedPhaseEngine(this.gauge, {this.delay = Duration.zero});

  final Gauge gauge;
  final Duration delay;

  /// The time of each phase request, in order.
  final List<DateTime> times = <DateTime>[];

  static double illuminationAt(DateTime time) => (time.toUtc().day * 0.03).clamp(0.0, 1.0);

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) {
    times.add(time);
    return gauge.track(
        () async => Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: illuminationAt(time), phaseAngle: 0)),
        delay: delay);
  }

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite(
          {required CelestialBody body, required DateTime time, required AstronomyObserverSite site}) async =>
      Right<Failure, CelestialPosition>(
          CelestialPosition(body: body, name: body.name, time: time, altitude: -30, azimuth: 0, distance: 1, magnitude: -12));
}

class FixedVisibility extends VisibilityNotifier {
  FixedVisibility(VisibilityState value) : super(_NoService()) {
    state = value;
  }
}

class _NoService extends Mock implements ILightPollutionService {}

/// The observer, with a [select] for a place change and an [updateDate] that
/// does what the real notifier does for a night: the selected instant is the
/// wall-clock time in the place's zone, no longer the current time.
class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override
  Future<AstrContext> build() async => context;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);

  @override
  void updateDate(DateTime date) {
    final AstrContext current = state.requireValue;
    select(current.copyWith(
        selectedDate: tz.TZDateTime(observerTimezone(current.location), date.year, date.month, date.day, date.hour, date.minute),
        isCurrentTime: false));
  }
}

/// A polar-day night: the Sun does not set, so there is no night.
class PolarSkyFake extends SkyFake {
  PolarSkyFake(super.gauge);
  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({required DateTime civilDate, required AstronomyObserverSite site}) async {
    final DateTime d = civilDate.toUtc();
    return AstronomyComputed<ObservingNight>(
        NoNight(civilDate: DateTime(d.year, d.month, d.day), frameStart: DateTime.utc(d.year, d.month, d.day, 11), frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 11)),
        tProvenance);
  }
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation tOther = GeoLocation(latitude: 40, longitude: -3);
  final LightPollution tDark = LightPollution(
      visibilityIndex: 1,
      artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
      radiance: 0.05,
      mpsas: 21.9,
      source: LightPollutionSource.precise,
      zone: '1');
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1);
  // London is on BST (UTC+1): 21:00 UTC is 22:00 local on 11 October, which is today's frame.
  final AstrContext tObserver = AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: tPlace);
  final DateTime oct11 = DateTime.utc(2026, 10, 11);
  final DateTime oct12 = DateTime.utc(2026, 10, 12);

  DataEnvelope<WeatherForecast> weather({int count = 480, double Function(DateTime hour)? cloudAt, DateTime? from}) {
    final DateTime start = from ?? DateTime.utc(2026, 10, 7, 12);
    return DataEnvelope<WeatherForecast>(
      availability: Availability.available,
      payload: WeatherForecast(
        grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
        hours: <HourlyForecast>[
          for (int i = 0; i < count; i++)
            HourlyForecast(
                time: start.add(Duration(hours: i)),
                cloudCover: cloudAt?.call(start.add(Duration(hours: i))) ?? 5,
                temperatureC: 10,
                humidity: 50,
                windSpeedKph: 5,
                seeingScore: 5,
                seeingLabel: 'Good'),
        ],
      ),
      provenance: tProv,
    );
  }

  DataEnvelope<AirQualityForecast> airQuality({bool missing = false}) => DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <AirQualityHour>[
            for (int i = 0; i < 480; i++)
              AirQualityHour(
                  time: DateTime.utc(2026, 10, 7, 12).add(Duration(hours: i)),
                  usAqi: 400,
                  aod550: missing ? null : AstrSkyModel.aodReference),
          ],
        ),
        provenance: tProv,
      );

  Future<void> pump() async {
    for (int i = 0; i < 40; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<ProviderContainer> settled({
    SkyFake? sky,
    FixedContext? context,
    DataEnvelope<WeatherForecast>? forecast,
    VisibilityState? zone,
    bool aerosolMissing = false,
    DateTime? clock,
  }) async {
    final Gauge gauge = Gauge();
    final DatedPhaseEngine engine = DatedPhaseEngine(gauge);
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context ?? FixedContext(tObserver)),
      observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
          availability: Availability.available,
          payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))),
      visibilityProvider.overrideWith((Ref ref) {
        final GeoLocation? place = ref.watch(astrContextProvider).valueOrNull?.location;
        return FixedVisibility(zone ??
            VisibilityState(lightPollution: tDark, availability: Availability.available, location: place ?? tPlace));
      }),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      weatherSupportedWindowProvider
          .overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10), DateTime.utc(2026, 10, 30))),
      observerClockProvider.overrideWithValue(() => clock ?? DateTime.utc(2026, 10, 11, 21)),
      airQualityForecastProvider.overrideWith((Ref ref) async => airQuality(missing: aerosolMissing)),
      solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky ?? SkyFake(gauge)),
      astroEngineProvider.overrideWithValue(engine),
      qualifiedAstroEngineProvider.overrideWithValue(engine),
    ]);
    addTearDown(container.dispose);
    container.listen(skyVerdictStateProvider, (_, __) {});
    await container.read(astrContextProvider.future);
    await container.read(observerElevationProvider.future);
    await pump();
    return container;
  }

  Future<NightSkyState> stateOf(ProviderContainer c, DateTime night) async {
    final CurrentInput<NightSkyState> result = await c.read(skyNightStateFamily(night).future);
    expect(result.value, isNotNull, reason: '${result.limits} ${result.error}');
    return result.value!;
  }

  group('a night with usable weather is exactly the verdict Home shows', () {
    test('the verdict, its availability and its key date equal skyVerdictResultFamily, cloudFree false', () async {
      final ProviderContainer container = await settled(forecast: weather(cloudAt: (DateTime h) => h.day == 12 ? 40 : 5));
      for (final DateTime night in <DateTime>[oct11, oct12]) {
        final NightSkyState state = await stateOf(container, night);
        final CurrentInput<SkyVerdict> family = await container.read(skyVerdictResultFamily(night).future);
        expect(state.cloudFree, isFalse, reason: '$night');
        expect(state.weatherUsable, isTrue);
        expect(state.weatherLimit, isNull);
        expect(state.weatherIncluded, isTrue);
        final SkyVerdict a = state.verdict;
        final SkyVerdict b = family.value!;
        expect(a.state, b.state);
        expect(a.cause!.primary, b.cause!.primary);
        expect(a.cause!.moonLoss, b.cause!.moonLoss);
        expect(a.windowStart, b.windowStart);
        expect(a.windowEnd, b.windowEnd);
        expect(a.now, b.now);
        expect(a.darkHours, b.darkHours);
        expect(a.moonUpHours, b.moonUpHours);
        expect(a.aerosolDefaultedHours, b.aerosolDefaultedHours);
        final CurrentInput<NightSkyState> wrapped = await container.read(skyNightStateFamily(night).future);
        expect(wrapped.availability, family.availability);
        expect(wrapped.key!.instant, night);
      }
    });

    test('a clouded-out covered night is rated cloudy by its cloud, not hidden', () async {
      final ProviderContainer container = await settled(forecast: weather(cloudAt: (_) => 100));
      final NightSkyState state = await stateOf(container, oct11);
      expect(state.cloudFree, isFalse);
      expect(state.verdict.state, SkyState.cloudy);
      expect(state.verdict.cause!.primary, 'cloud');
    });
  });

  group('a night beyond weather coverage is the cloud-free state', () {
    test('beyond the forecast hours: cloudFree, weather not usable, the weather limit for the one pill', () async {
      final ProviderContainer container = await settled(forecast: weather(count: 14, from: DateTime.utc(2026, 10, 11, 17)));
      final NightSkyState covered = await stateOf(container, oct11);
      final NightSkyState beyond = await stateOf(container, oct12);
      expect(covered.cloudFree, isFalse);
      expect(beyond.cloudFree, isTrue);
      expect(beyond.weatherUsable, isFalse);
      expect(beyond.weatherIncluded, isFalse);
      expect(beyond.weatherLimit!.input, GuidanceInput.weather);
      expect(beyond.weatherLimit!.limitation, InputLimitation.notCovered);
      // The night's astronomical state is computed: not cloudy, and never blamed on cloud.
      expect(beyond.verdict.state, isNotNull);
      expect(beyond.verdict.state, isNot(SkyState.cloudy));
      expect(beyond.verdict.cause!.primary, isNot('cloud'));
      expect(beyond.verdict.darkHours, greaterThan(0));
    });

    test('equals the calculator with zero cloud, whatever the forecast would have said', () async {
      final ProviderContainer container = await settled(forecast: weather(count: 14, from: DateTime.utc(2026, 10, 11, 17)));
      final CurrentInput<SkyVerdict> viaFamily = await container.read(skyVerdictResultFamily(oct12).future);
      expect(viaFamily.value, isNull, reason: 'the verdict family still withholds without weather');
      expect(viaFamily.limits.single.input, GuidanceInput.weather);
      final NightSkyState beyond = await stateOf(container, oct12);
      // Same night through compute with all-zero cloud (a weather window that covers it, cloud 0).
      final ProviderContainer clear = await settled(forecast: weather(cloudAt: (_) => 0));
      final SkyVerdict expected = (await stateOf(clear, oct12)).verdict;
      expect(beyond.verdict.state, expected.state);
      expect(beyond.verdict.cause!.primary, expected.cause!.primary);
      expect(beyond.verdict.windowStart, expected.windowStart);
      expect(beyond.verdict.windowEnd, expected.windowEnd);
      expect(beyond.verdict.darkHours, expected.darkHours);
    });

    test('a failed weather fetch gives the cloud-free state with a retryable limit', () async {
      final ProviderContainer container =
          await settled(forecast: const DataEnvelope<WeatherForecast>.failed(FailureReason.offline));
      final CurrentInput<NightSkyState> result = await container.read(skyNightStateFamily(oct11).future);
      final NightSkyState state = result.value!;
      expect(state.cloudFree, isTrue);
      expect(state.weatherUsable, isFalse);
      expect(state.weatherLimit, const InputLimit(GuidanceInput.weather, InputLimitation.retrievalFailed, retryable: true));
      expect(state.verdict.state, isNotNull);
      expect(result.availability, Availability.partial, reason: 'weather is not in it');
    });

    test('a night outside the retained weather window is the cloud-free state with an unsupported limit', () async {
      final ProviderContainer container = await settled(forecast: weather(count: 800));
      final NightSkyState state = await stateOf(container, DateTime.utc(2026, 11, 20));
      expect(state.cloudFree, isTrue);
      expect(state.weatherLimit!.limitation, InputLimitation.unsupported);
      expect(state.weatherLimit!.retryable, isFalse);
    });
  });

  group('the rating horizon (OQ-3: rate every covered night)', () {
    test('the constant is the whole selectable range and one function reads it', () {
      expect(kRatedNightHorizon, 10);
      final DateTime today = DateTime.utc(2026, 10, 11);
      expect(isNightRated(frameDate: DateTime.utc(2026, 10, 21), placeToday: today), isTrue, reason: 'plus 10');
      expect(isNightRated(frameDate: DateTime.utc(2026, 10, 22), placeToday: today), isFalse, reason: 'plus 11');
      expect(isNightRated(frameDate: DateTime.utc(2026, 10, 18), placeToday: today), isTrue, reason: 'plus 7');
      expect(isNightRated(frameDate: DateTime.utc(2026, 10), placeToday: today), isTrue, reason: 'minus 10');
    });

    test('the horizon counts from the civil date, the day the selectable bounds count from', () {
      // The calendar's last selectable night for a place whose civil date is 11 October.
      final DateTime placeToday = DateTime(2026, 10, 11, 3, 30);
      expect(isNightRated(frameDate: observingNightBounds(placeToday).last, placeToday: placeToday), isTrue);
      expect(isNightRated(frameDate: DateTime.utc(2026, 10, 22), placeToday: placeToday), isFalse);
    });

    test('nights plus 8 to plus 10 with usable weather are rated like the earlier ones', () async {
      final ProviderContainer container = await settled(forecast: weather(cloudAt: (_) => 100));
      for (int plus = 0; plus <= 10; plus++) {
        final NightSkyState state = await stateOf(container, DateTime.utc(2026, 10, 11 + plus));
        expect(state.cloudFree, isFalse, reason: 'plus $plus');
        expect(state.weatherUsable, isTrue, reason: 'plus $plus');
        expect(state.verdict.state, SkyState.cloudy, reason: 'plus $plus is rated from its cloud');
      }
    });

    test('a covered night beyond the horizon is cloud-free with weather usable, apart from an uncovered one', () async {
      final ProviderContainer container = await settled(forecast: weather(cloudAt: (_) => 100));
      final NightSkyState beyond = await stateOf(container, DateTime.utc(2026, 10, 22));
      expect(beyond.cloudFree, isTrue);
      expect(beyond.weatherUsable, isTrue);
      expect(beyond.weatherLimit, isNull);
      expect(beyond.verdict.state, isNot(SkyState.cloudy));
    });
  });

  group('the horizon counts from the place civil date (IN-05)', () {
    // Auckland is on NZDT (UTC+13) in October: 12:00 UTC on 11 October is 01:00 on 12 October there.
    const GeoLocation tAuckland = GeoLocation(latitude: -36.85, longitude: 174.76);

    test('between local midnight and noon plus 10 is rated and plus 11 is not', () async {
      // London is on BST: 05:00 UTC is 06:00 on 11 October, before noon, so the frame of 11 October has not
      // begun; the civil date is still 11 October and the calendar offers 21 October as plus 10.
      final ProviderContainer container = await settled(clock: DateTime.utc(2026, 10, 11, 5));
      final NightSkyState plusTen = await stateOf(container, DateTime.utc(2026, 10, 21));
      final NightSkyState plusEleven = await stateOf(container, DateTime.utc(2026, 10, 22));
      expect(plusTen.cloudFree, isFalse, reason: 'plus 10 counted from the civil date is rated');
      expect(plusTen.weatherUsable, isTrue);
      expect(plusEleven.cloudFree, isTrue, reason: 'plus 11 is beyond the horizon');
      expect(plusEleven.weatherUsable, isTrue);
    });

    test('in a zone far from UTC, where the UTC date and the local date differ, plus 10 is rated and plus 11 is not', () async {
      final ProviderContainer container = await settled(
          clock: DateTime.utc(2026, 10, 11, 12),
          context: FixedContext(AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 12), location: tAuckland)));
      // The place's civil date is 12 October, so plus 10 is 22 October and plus 11 is 23 October.
      final NightSkyState plusTen = await stateOf(container, DateTime.utc(2026, 10, 22));
      final NightSkyState plusEleven = await stateOf(container, DateTime.utc(2026, 10, 23));
      expect(plusTen.cloudFree, isFalse, reason: 'plus 10 counted from the place civil date is rated');
      expect(plusTen.weatherUsable, isTrue);
      expect(plusEleven.cloudFree, isTrue, reason: 'plus 11 is beyond the horizon');
      expect(plusEleven.weatherUsable, isTrue);
    });
  });

  group('outcomes that stay distinct', () {
    test('polar day is a computed answer with no state and no weather wait', () async {
      final Gauge gauge = Gauge();
      final ProviderContainer container = await settled(sky: PolarSkyFake(gauge));
      final CurrentInput<NightSkyState> result = await container.read(skyNightStateFamily(oct11).future);
      expect(result.hasError, isFalse);
      final NightSkyState state = result.value!;
      expect(state.verdict.hasAstronomicalNight, isFalse);
      expect(state.verdict.state, isNull);
      expect(state.cloudFree, isFalse);
      expect(result.availability, Availability.available);
    });

    test('a failed zone lookup withholds the state with its own limit, never as Zone 1', () async {
      final ProviderContainer container = await settled(
          zone: VisibilityState(
              lightPollution: LightPollution.unknown(),
              availability: Availability.unavailable,
              reason: FailureReason.offline,
              location: tPlace));
      final CurrentInput<NightSkyState> result = await container.read(skyNightStateFamily(oct11).future);
      expect(result.value, isNull);
      expect(result.limits.single, const InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true));
    });

    test('air-quality gaps do not change this: defaulted hours are counted in both states (D-19)', () async {
      final ProviderContainer container = await settled(aerosolMissing: true, forecast: weather(count: 14, from: DateTime.utc(2026, 10, 11, 17)));
      final NightSkyState covered = await stateOf(container, oct11);
      final NightSkyState beyond = await stateOf(container, oct12);
      expect(covered.verdict.aerosolDefaultedHours, greaterThan(0));
      expect(beyond.verdict.aerosolDefaultedHours, greaterThan(0));
      expect(beyond.verdict.aerosolDefaultedHours, beyond.verdict.darkHours, reason: 'every dark hour is on the default depth');
    });
  });

  group('the type carries the flag (T-19-22)', () {
    test('a state cannot be built as rated without usable weather, and a limit needs unusable weather', () {
      const SkyVerdict v = SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0);
      expect(() => NightSkyState(verdict: v, cloudFree: false, weatherUsable: false), throwsAssertionError);
      expect(
          () => NightSkyState(
              verdict: v,
              cloudFree: true,
              weatherUsable: true,
              weatherLimit: const InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)),
          throwsAssertionError);
      expect(const NightSkyState(verdict: v, cloudFree: true, weatherUsable: false).weatherIncluded, isFalse);
    });
  });

  group('staleness (D-05, D-21)', () {
    test('a new place is pending in the same frame; the previous place state is never returned', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = await settled(context: context);
      await stateOf(container, oct12);
      expect(container.read(skyNightStateStateFamily(oct12)).value, isNotNull);

      context.select(AstrContext(selectedDate: tObserver.selectedDate, location: tOther));
      final CurrentInput<NightSkyState> next = container.read(skyNightStateStateFamily(oct12));
      expect(next.isLoading, isTrue);
      expect(next.value, isNull);
      expect(next.key!.latitude, tOther.latitude);
      expect(container.read(skyNightStateStateFamily(oct11)).isLoading, isTrue);
    });

    test('selecting another date does not move another night: each frame date has its own key', () async {
      final ProviderContainer container = await settled();
      final CurrentInput<NightSkyState> a = await container.read(skyNightStateFamily(oct11).future);
      final CurrentInput<NightSkyState> b = await container.read(skyNightStateFamily(oct12).future);
      expect(a.key!.instant, oct11);
      expect(b.key!.instant, oct12);
      expect(a.key, isNot(b.key));
      expect(a.key!.model, skyNightStateModel);
    });
  });
}
