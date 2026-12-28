// The observing night as a keyed family (19-10, D-21): a place plus a frame date.
// The verdict, the samples, the night and the Moon's phase of any night come
// from one code path; Home reads the member for the observer's selected frame.
//
// What this proves (offline, scripted seams; no network, no Worker):
//  - the member for the selected frame is the value Home shows;
//  - a night read while another is selected equals Home's answer after the
//    observer selects it (state, cause, window, dark hours), with a Moon whose
//    illumination depends on the requested instant;
//  - the Moon instant rule: the selected night is read at the selected instant,
//    every other night at its 22:00 local anchor floored to the UTC hour;
//  - staleness (D-05): a new place or date is pending in the same frame, a late
//    reply for a superseded key is dropped;
//  - bounded work (Pitfall 7): at most two night gatherings at once.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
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
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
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

  void release(double latitude, int day) => hold.remove((latitude, day))!.complete();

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

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation tKolkata = GeoLocation(latitude: 22.57, longitude: 88.36);
  final LightPollution tDark = LightPollution(
      visibilityIndex: 1,
      artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05),
      radiance: 0.05,
      mpsas: 21.9,
      source: LightPollutionSource.precise,
      zone: '1');
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1);
  // London is on BST (UTC+1): 21:00 UTC is 22:00 local on 11 October.
  final AstrContext tObserver = AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: tPlace);
  final DateTime oct11 = DateTime.utc(2026, 10, 11);
  final DateTime oct12 = DateTime.utc(2026, 10, 12);

  /// Hourly weather from 7 October 12:00 UTC for [count] hours, [cloudAt] by hour.
  DataEnvelope<WeatherForecast> weather({int count = 240, double Function(DateTime hour)? cloudAt, DateTime? from}) {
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

  DataEnvelope<AirQualityForecast> airQuality() => DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <AirQualityHour>[
            for (int i = 0; i < 240; i++)
              AirQualityHour(time: DateTime.utc(2026, 10, 7, 12).add(Duration(hours: i)), usAqi: 400, aod550: AstrSkyModel.aodReference),
          ],
        ),
        provenance: tProv,
      );

  Future<void> pump() async {
    for (int i = 0; i < 40; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  ProviderContainer containerFor({
    required SkyFake sky,
    required DatedPhaseEngine engine,
    FixedContext? context,
    DataEnvelope<WeatherForecast>? forecast,
  }) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context ?? FixedContext(tObserver)),
      observerElevationProvider.overrideWith((Ref ref) async => const DataEnvelope<ObserverElevation>(
          availability: Availability.available,
          payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))),
      // Each place has its own measured zone.
      visibilityProvider.overrideWith((Ref ref) {
        final GeoLocation? place = ref.watch(astrContextProvider).valueOrNull?.location;
        return FixedVisibility(VisibilityState(
            lightPollution: tDark, availability: Availability.available, location: place ?? tPlace));
      }),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      weatherSupportedWindowProvider
          .overrideWithValue((GeoLocation _) => (DateTime.utc(2026, 10, 1), DateTime.utc(2026, 10, 30))),
      observerClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 11, 21)),
      airQualityForecastProvider.overrideWith((Ref ref) async => airQuality()),
      solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      astroEngineProvider.overrideWithValue(engine),
      qualifiedAstroEngineProvider.overrideWithValue(engine),
    ]);
    addTearDown(container.dispose);
    // Home's reader is alive, as in the app.
    container.listen(skyVerdictStateProvider, (_, __) {});
    return container;
  }

  /// A container with the observer resolved and Home's providers settled.
  Future<ProviderContainer> settled({
    SkyFake? sky,
    DatedPhaseEngine? engine,
    FixedContext? context,
    DataEnvelope<WeatherForecast>? forecast,
  }) async {
    final Gauge gauge = Gauge();
    final ProviderContainer container = containerFor(
        sky: sky ?? SkyFake(gauge), engine: engine ?? DatedPhaseEngine(gauge), context: context, forecast: forecast);
    await container.read(astrContextProvider.future);
    await container.read(observerElevationProvider.future);
    await pump();
    return container;
  }

  void expectSameVerdict(SkyVerdict actual, SkyVerdict expected, {String? reason}) {
    expect(actual.state, expected.state, reason: reason);
    expect(actual.cause!.primary, expected.cause!.primary, reason: reason);
    expect(actual.cause!.moonLoss, expected.cause!.moonLoss, reason: reason);
    expect(actual.windowStart, expected.windowStart, reason: reason);
    expect(actual.windowEnd, expected.windowEnd, reason: reason);
    expect(actual.darkHours, expected.darkHours, reason: reason);
    expect(actual.moonUpHours, expected.moonUpHours, reason: reason);
    expect(actual.now, expected.now, reason: reason);
  }

  group('the selected frame is a member of the family', () {
    test("the family member for the selected frame is the value Home's state shows", () async {
      final ProviderContainer container = await settled();
      final CurrentInput<SkyVerdict> member = await container.read(skyVerdictResultFamily(oct11).future);
      final CurrentInput<SkyVerdict> home = container.read(skyVerdictStateProvider);
      expect(member.value, isNotNull, reason: '${member.limits}');
      expect(home.value, same(member.value));
      expect(home.key, member.key);
      expect(container.read(skyVerdictInputKeyProvider), container.read(skyVerdictInputKeyFamily(oct11)));
      expect(container.read(skySamplesInputKeyProvider), container.read(skySamplesInputKeyFamily(oct11)));
      expect(container.read(nightPlotInputKeyProvider), container.read(nightPlotInputKeyFamily(oct11)));
      final CurrentInput<SkySampleSet> samples = await container.read(skySamplesResultFamily(oct11).future);
      expect((await container.read(skySamplesResultProvider.future)).value, same(samples.value));
    });

    test('the site night key is the family key at the selected frame (no change to the key)', () {
      const AstronomyObserverSite site =
          AstronomyObserverSite(latitudeDegrees: 51.5, longitudeDegrees: 0, timeZoneId: 'Europe/London');
      expect(siteNightKey(tObserver, site, model: 'm'), nightKeyFor(site, oct11, model: 'm'));
      expect(nightKeyFor(site, oct11, model: 'm').instant, oct11);
      expect(nightKeyFor(site, oct12, model: 'm'), isNot(nightKeyFor(site, oct11, model: 'm')));
    });

    test('a minute tick keeps every family key and member', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = await settled(context: context);
      final ObserverInputKey? before = container.read(skyVerdictInputKeyFamily(oct12));
      context.select(AstrContext(selectedDate: tObserver.selectedDate.add(const Duration(minutes: 1)), location: tPlace));
      expect(container.read(skyVerdictInputKeyFamily(oct12)), before);
      expect(container.read(skyVerdictInputKeyProvider), container.read(skyVerdictInputKeyFamily(oct11)));
    });
  });

  group('a night read as a non-selected row equals Home after selecting it', () {
    test('verdict for 12 October read while 11 October is selected equals Home after updateDate', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = await settled(context: context, forecast: weather(cloudAt: (DateTime h) => h.day == 12 ? 20 : 5));

      final CurrentInput<SkyVerdict> today = container.read(skyVerdictStateProvider);
      final CurrentInput<SkyVerdict> row = await container.read(skyVerdictResultFamily(oct12).future);
      expect(row.value, isNotNull, reason: '${row.limits}');
      expect(row.key!.instant, oct12);
      expect(row.key, container.read(skyVerdictInputKeyFamily(oct12)));
      // The Moon is brighter on the 12th, so the night is not Today's.
      expect(row.value!.cause!.moonLoss, greaterThan(today.value!.cause!.moonLoss));

      // The observer selects that night through updateDate (22:00 local, the stepper's instant).
      context.updateDate(DateTime(2026, 10, 12, 22));
      await pump();
      final CurrentInput<SkyVerdict> home = container.read(skyVerdictStateProvider);
      expect(home.key, row.key);
      expect(home.value, isNotNull);
      expectSameVerdict(home.value!, row.value!, reason: 'one code path for every night');
    });

    test('the same equality holds for the samples', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = await settled(context: context);
      final CurrentInput<SkySampleSet> row = await container.read(skySamplesResultFamily(oct12).future);
      expect(row.value, isNotNull, reason: '${row.limits}');
      context.updateDate(DateTime(2026, 10, 12, 22));
      await pump();
      final CurrentInput<SkySampleSet> home = await container.read(skySamplesResultProvider.future);
      expect(home.key, row.key);
      expect(home.value!.moonIllumination, row.value!.moonIllumination);
      expect(home.value!.samples.length, row.value!.samples.length);
      expect(<double?>[for (final SkySample s in home.value!.samples) s.limitingMagnitude],
          <double?>[for (final SkySample s in row.value!.samples) s.limitingMagnitude]);
    });
  });

  group('the Moon instant rule', () {
    test('the selected night is read at the selected instant, another night at its 22:00 anchor', () async {
      // 23:30 local on 11 October, a current time inside the selected frame.
      final AstrContext lateEvening = AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 22, 30), location: tPlace);
      final Gauge gauge = Gauge();
      final DatedPhaseEngine engine = DatedPhaseEngine(gauge);
      final ProviderContainer container = await settled(engine: engine, sky: SkyFake(gauge), context: FixedContext(lateEvening));

      final CurrentInput<MoonPhaseInfo> selected = await container.read(nightMoonPhaseFamily(oct11).future);
      expect(selected.key!.instant, DateTime.utc(2026, 10, 11, 22), reason: "Home's key: the selected UTC hour");
      expect(engine.times.map((DateTime t) => t.toUtc()), contains(DateTime.utc(2026, 10, 11, 22, 30)));
      expect((await container.read(moonPhaseResultProvider.future)).value, same(selected.value));

      engine.times.clear();
      final CurrentInput<MoonPhaseInfo> other = await container.read(nightMoonPhaseFamily(oct12).future);
      expect(other.key!.instant, DateTime.utc(2026, 10, 12, 21), reason: 'the 22:00 BST anchor, floored to the UTC hour');
      expect(engine.times.map((DateTime t) => t.toUtc()), <DateTime>[DateTime.utc(2026, 10, 12, 21)]);
      expect(other.value!.illumination, DatedPhaseEngine.illuminationAt(DateTime.utc(2026, 10, 12, 21)));
    });

    test('a half-hour zone anchors at 22:00 local and is floored to the UTC hour', () async {
      final AstrContext india = AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 16, 30), location: tKolkata);
      final ProviderContainer container = await settled(context: FixedContext(india));
      // 22:00 IST on 12 October is 16:30 UTC; the key is the 16:00 UTC hour.
      final ObserverInputKey? key = container.read(nightMoonPhaseInputKeyFamily(oct12));
      expect(key!.instant, DateTime.utc(2026, 10, 12, 16));
      expect(key.model, container.read(moonPhaseInputKeyProvider)!.model);
      final CurrentInput<MoonPhaseInfo> phase = await container.read(nightMoonPhaseFamily(oct12).future);
      expect(phase.value!.illumination, DatedPhaseEngine.illuminationAt(DateTime.utc(2026, 10, 12, 16, 30)));
    });

    test('a selected non-current night is already at its anchor, so both rules agree', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = await settled(context: context);
      final CurrentInput<MoonPhaseInfo> asRow = await container.read(nightMoonPhaseFamily(oct12).future);
      context.updateDate(DateTime(2026, 10, 12, 22));
      await pump();
      final CurrentInput<MoonPhaseInfo> asSelected = await container.read(nightMoonPhaseFamily(oct12).future);
      expect(asSelected.key, asRow.key);
      expect(asSelected.value!.illumination, asRow.value!.illumination);
      expect((await container.read(moonPhaseResultProvider.future)).value!.illumination, asRow.value!.illumination);
    });
  });
}
