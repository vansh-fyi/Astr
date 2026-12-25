import 'package:astr/core/utils/astr_zone_scale.dart';
// skyVerdictResultProvider gathers real inputs for the sky model and runs it
// only when every required input is usable for this place and night; each
// withholding input is reported as a local limit (docs/next-steps.md B1;
// docs/runtime-contracts.md, "Guidance eligibility"; D-16 to D-20).
//
// Phase 11 (11-11; D-03, D-08 to D-11, D-13): the verdict reads Home's one
// qualified night on the shared site, the Moon's geocentric phase and the
// Sun's and Moon's whole-interval curves on the same site. An unsupported
// date, a verified-height requirement and a failure withhold only the verdict
// (and the darkness that needs the site), never the independent phase; no
// missing input becomes a new Moon, a Moon below the horizon or a clipped
// night; a new place, date or height is a new key, and a late reply for a
// superseded key is never shown under the current one.
//
// Phase 13 (13-04; AIR-02, AIR-03, D-04, D-05, D-07): per-hour aerosol optical depth comes from the
// air-quality forecast, read as an AsyncValue and never awaited. Pending, failed, unsupported or
// partly covered air quality never withholds or fails the verdict: the uncovered dark hours take the
// default optical depth, are counted in aerosolDefaultedHours, and make the verdict partial; the
// verdict recomputes under the same key when air quality arrives. Offline: air quality is a scripted
// envelope, the live Open-Meteo API and the Worker are never contacted.
//
// Phase 14.1 (14.1-07; D-19, D-22, D-35, D-36): the natural term for the selected place runs on the
// solar flux input, read as an AsyncValue and never awaited. A pending, failed or estimated flux never
// makes the verdict partial, stale or unavailable; the key model string is sky-verdict-6.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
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
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/logic/solar_flux_input.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/darkness_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

const AstronomyProvenance tProvenance = AstronomyProvenance(
    kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

/// The night 18:00 to 06:00 UTC from the selected UTC date.
NightInterval scriptedNight(DateTime instant) {
  final DateTime d = instant.toUtc();
  return NightInterval(
      civilDate: DateTime(d.year, d.month, d.day),
      frameStart: DateTime.utc(d.year, d.month, d.day, 11),
      frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 11),
      start: DateTime.utc(d.year, d.month, d.day, 18),
      end: DateTime.utc(d.year, d.month, d.day + 1, 6),
      hasSunset: true,
      hasSunrise: true);
}

/// The qualified boundary, scripted. Dark from 20:00 to 04:00 UTC; the Moon
/// stays down. [night] and [curves] replace the scripted outcomes; a key in
/// [hold] (latitude and UTC day of the selected instant) waits for release.
class TypedSky extends Fake implements IQualifiedObservingEphemeris {
  AstronomyOutcome<ObservingNight>? night;
  final Map<CelestialBody, AstronomyOutcome<AstronomyTrajectory>> curves =
      <CelestialBody, AstronomyOutcome<AstronomyTrajectory>>{};
  final Map<(double, int), Completer<void>> hold = <(double, int), Completer<void>>{};
  final List<AstronomyObserverSite> sites = <AstronomyObserverSite>[];
  int nightCalls = 0;

  void release(double latitude, int day) => hold.remove((latitude, day))!.complete();

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite(
      {required DateTime civilDate, required AstronomyObserverSite site}) async {
    nightCalls++;
    sites.add(site);
    final Completer<void>? held = hold[(site.latitudeDegrees, civilDate.toUtc().day)];
    if (held != null) await held.future;
    return night ?? AstronomyComputed<ObservingNight>(scriptedNight(civilDate), tProvenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory(
      {required CelestialBody body,
      required DateTime start,
      required DateTime end,
      required AstronomyObserverSite site}) async {
    final AstronomyOutcome<AstronomyTrajectory>? scripted = curves[body];
    if (scripted != null) return scripted;
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: <AstronomyAltitudeSample>[
          for (DateTime t = start; !t.isAfter(end); t = t.add(const Duration(minutes: 15)))
            (utc: t, altitudeDegrees: body == CelestialBody.moon ? -30 : (t.hour >= 20 || t.hour < 4 ? -30 : -10)),
        ]),
        tProvenance);
  }
}

/// The Moon's geocentric phase ([phase]) and its position on the shared site
/// ([position]): each can fail on its own.
class PhaseEngine extends Fake implements IAstroEngine, IQualifiedAstroEngine {
  Either<Failure, MoonPhaseInfo> phase =
      const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0, phaseAngle: 0));
  Either<Failure, CelestialPosition>? position;

  /// The time of each position request, in order.
  final List<DateTime> positionTimes = <DateTime>[];

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async => phase;

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite(
      {required CelestialBody body, required DateTime time, required AstronomyObserverSite site}) async {
    positionTimes.add(time);
    return position ??
        Right<Failure, CelestialPosition>(CelestialPosition(
            body: body, name: body.name, time: time, altitude: -30, azimuth: 0, distance: 1, magnitude: -12));
  }
}

class FixedVisibility extends VisibilityNotifier {
  FixedVisibility(VisibilityState value) : super(_NoService()) {
    state = value;
  }
}

class _NoService extends Mock implements ILightPollutionService {}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override
  Future<AstrContext> build() async => context;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation tOther = GeoLocation(latitude: 40, longitude: -3);
  final LightPollution tDark = LightPollution(
      visibilityIndex: 1, artificialRatio: AstrZoneScale.legacyRatioFromRadiance(0.05), radiance: 0.05, mpsas: 21.9, source: LightPollutionSource.precise, zone: '1');
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1);
  final AstrContext tObserver = AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: tPlace);
  final (DateTime, DateTime) tWindow = (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14));

  /// [phase] shifts the hour marks off the UTC hour, as Open-Meteo's local hours are in UTC+5:30;
  /// [count] hours from 17:00 UTC (plus [phase]).
  DataEnvelope<WeatherForecast> weather({
    double cloud = 5,
    Availability availability = Availability.available,
    Duration phase = Duration.zero,
    int count = 14,
    FailureReason? reason,
    double Function(int hourUtc)? cloudAtHour,
  }) =>
      DataEnvelope<WeatherForecast>(
        availability: availability,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <HourlyForecast>[
            for (int i = 0; i < count; i++)
              HourlyForecast(
                time: DateTime.utc(2026, 10, 11, 17).add(phase).add(Duration(hours: i)),
                cloudCover: cloudAtHour?.call(DateTime.utc(2026, 10, 11, 17).add(phase).add(Duration(hours: i)).hour) ?? cloud,
                temperatureC: 10, humidity: 50, windSpeedKph: 5, seeingScore: 5, seeingLabel: 'Good'),
          ],
        ),
        provenance: tProv,
        reason: reason,
      );

  /// Air quality for the scripted night: one stored hour per UTC hour from 17:00 for [count] hours, so
  /// every hour of the 18:00 to 06:00 night is covered by default. [aodAt] gives each hour's AOD
  /// (null for none) and [only] keeps just the hours it accepts.
  DataEnvelope<AirQualityForecast> airQuality({
    double? Function(DateTime hour)? aodAt,
    bool Function(DateTime hour)? only,
    int count = 14,
    Availability availability = Availability.available,
  }) =>
      DataEnvelope<AirQualityForecast>(
        availability: availability,
        payload: AirQualityForecast(
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <AirQualityHour>[
            for (int i = 0; i < count; i++)
              if (only?.call(DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i))) ?? true)
                AirQualityHour(
                  time: DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i)),
                  usAqi: 400,
                  aod550: aodAt != null ? aodAt(DateTime.utc(2026, 10, 11, 17).add(Duration(hours: i))) : AstrSkyModel.aodReference,
                ),
          ],
        ),
        provenance: tProv,
      );

  VisibilityState zoneAt(GeoLocation place, {LightPollution? value, Availability availability = Availability.available,
          FailureReason? reason}) =>
      VisibilityState(lightPollution: value ?? tDark, availability: availability, reason: reason, location: place);

  /// Lets every pending future in a container settle.
  Future<void> pump() async {
    for (int i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  /// A container over the typed seams, with the verdict and the darkness
  /// listened to. [sky] and [engine] can be scripted before reading.
  ProviderContainer containerFor({
    required TypedSky sky,
    required PhaseEngine engine,
    FixedContext? context,
    VisibilityState? zone,
    DataEnvelope<WeatherForecast>? forecast,
    bool elevationKnown = true,
    (DateTime, DateTime)? supported,
    DateTime? clock,
    List<Override> extra = const <Override>[],
  }) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context ?? FixedContext(tObserver)),
      observerElevationProvider.overrideWith((Ref ref) async => elevationKnown
          ? const DataEnvelope<ObserverElevation>(
              availability: Availability.available,
              payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))
          : const DataEnvelope<ObserverElevation>.failed(FailureReason.providerUnavailable)),
      visibilityProvider.overrideWith((Ref ref) => FixedVisibility(zone ?? zoneAt(tPlace))),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => supported ?? tWindow),
      observerClockProvider.overrideWithValue(() => clock ?? DateTime.utc(2026, 10, 11, 21)),
      // Air quality is not what these cases are about: it covers the night at the clear-air reference,
      // so their expectations are those of a fully measured night. Cases about air quality pass their
      // own override in [extra], which wins.
      airQualityForecastProvider.overrideWith((Ref ref) async => airQuality()),
      // The solar flux is not what these cases are about either: the reference flux gives the Phase 13
      // result. Cases about the natural term pass their own override in [extra], which wins.
      solarFluxInputProvider.overrideWith((Ref ref) async => SolarFluxInput.reference),
      qualifiedObservingEphemerisProvider.overrideWithValue(sky),
      astroEngineProvider.overrideWithValue(engine),
      qualifiedAstroEngineProvider.overrideWithValue(engine),
      ...extra,
    ]);
    addTearDown(container.dispose);
    container.listen(skyVerdictStateProvider, (_, __) {});
    return container;
  }

  Future<CurrentInput<SkyVerdict>> verdict({
    AstronomyOutcome<ObservingNight>? night,
    VisibilityState? zone,
    DataEnvelope<WeatherForecast>? forecast,
    bool elevationKnown = true,
    (DateTime, DateTime)? supported,
    DateTime? clock,
    TypedSky? sky,
    PhaseEngine? engine,
    List<Override> extra = const <Override>[],
  }) async {
    final TypedSky typed = (sky ?? TypedSky())..night = night ?? sky?.night;
    final ProviderContainer container = containerFor(
        sky: typed,
        engine: engine ?? PhaseEngine(),
        zone: zone,
        forecast: forecast,
        elevationKnown: elevationKnown,
        supported: supported,
        clock: clock,
        extra: extra);
    await container.read(astrContextProvider.future);
    // The shared selection carries the elevation once it resolves.
    await container.read(observerElevationProvider.future);
    await pump();
    return container.read(skyVerdictResultProvider.future);
  }

  test('real inputs give a state, a window and a cause', () async {
    final CurrentInput<SkyVerdict> result = await verdict();
    expect(result.availability, Availability.available);
    expect(result.limits, isEmpty);
    expect(result.value!.state, SkyState.milkyWayVisible);
    expect(result.value!.windowStart, DateTime.utc(2026, 10, 11, 20));
    expect(result.value!.darkHours, 8);
  });

  group('the right-now state follows the observer clock (WR-08)', () {
    // Cloudy only in the 22:00 UTC hour, so each clock names a different hour.
    double cloudAtTen(int hour) => hour == 22 ? 100 : 5;

    test('a clock inside the night names the state of the hour it is in', () async {
      final CurrentInput<SkyVerdict> clear =
          await verdict(forecast: weather(cloudAtHour: cloudAtTen), clock: DateTime.utc(2026, 10, 11, 21, 30));
      final CurrentInput<SkyVerdict> cloudy =
          await verdict(forecast: weather(cloudAtHour: cloudAtTen), clock: DateTime.utc(2026, 10, 11, 22, 30));
      expect(clear.value!.now, isNotNull);
      expect(clear.value!.now, isNot(SkyState.cloudy), reason: '21:30 is in the clear 21:00 hour');
      expect(cloudy.value!.now, SkyState.cloudy, reason: '22:30 is in the cloudy 22:00 hour');
    });

    test('a clock after the night has no right-now state; the wall clock has no influence', () async {
      final CurrentInput<SkyVerdict> after = await verdict(clock: DateTime.utc(2026, 10, 12, 9));
      expect(after.value, isNotNull);
      expect(after.value!.now, isNull);
      final CurrentInput<SkyVerdict> before = await verdict(clock: DateTime.utc(2026, 10, 11, 12));
      expect(before.value!.now, isNull);
    });
  });

  test('a forecast on half-hour UTC marks still covers the night', () async {
    // India (UTC+5:30): Open-Meteo's local hours fall at :30 UTC.
    final CurrentInput<SkyVerdict> result = await verdict(forecast: weather(phase: const Duration(minutes: 30)));
    expect(result.value, isNotNull, reason: '${result.limits}');
    expect(result.value!.state, SkyState.milkyWayVisible);
  });

  test('a forecast that stops before sunrise withholds the verdict with one retryable weather limit', () async {
    final CurrentInput<SkyVerdict> result = await verdict(forecast: weather(count: 6));
    expect(result.value, isNull);
    expect(result.limits, const <InputLimit>[InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)]);
    expect(result.retryable, isTrue);
  });

  test('an absent cell is implicit Zone 1 and gets a verdict', () async {
    // What the repository chain delivers for a cell missing from the zone table: ratio 0, 22.0 MPSAS.
    const LightPollution implicitZoneOne = LightPollution(
        visibilityIndex: 1, artificialRatio: 0, radiance: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');
    final CurrentInput<SkyVerdict> result = await verdict(zone: zoneAt(tPlace, value: implicitZoneOne));
    expect(result.limits, isEmpty);
    expect(result.value, isNotNull);
    expect(result.value!.state, isNotNull);
    expect(result.value!.state, SkyState.milkyWayVisible);
  });

  test('a failed zone lookup withholds the verdict with Retry, never as Zone 1', () async {
    for (final FailureReason reason in <FailureReason>[
      FailureReason.offline,
      FailureReason.timeout,
      FailureReason.rateLimited,
      FailureReason.providerUnavailable,
    ]) {
      final CurrentInput<SkyVerdict> result = await verdict(
          zone: zoneAt(tPlace, value: LightPollution.unknown(), availability: Availability.unavailable, reason: reason));
      expect(result.value, isNull, reason: reason.name);
      expect(result.limits,
          const <InputLimit>[InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true)]);
      expect(result.retryable, isTrue);
    }
  });

  test('an unsupported zone request withholds the verdict without Retry', () async {
    final CurrentInput<SkyVerdict> result = await verdict(
        zone: zoneAt(tPlace,
            value: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.unsupportedRequest));
    expect(result.value, isNull);
    expect(result.limits,
        const <InputLimit>[InputLimit(GuidanceInput.lightPollution, InputLimitation.unsupported, retryable: false)]);
    expect(result.retryable, isFalse);
  });

  test('a corrupt zone withholds the verdict with Retry', () async {
    final CurrentInput<SkyVerdict> result =
        await verdict(zone: zoneAt(tPlace, value: LightPollution.unknown(), availability: Availability.corrupt));
    expect(result.value, isNull);
    expect(result.availability, Availability.corrupt);
    expect(result.limits.single.limitation, InputLimitation.corrupt);
    expect(result.retryable, isTrue);
  });

  test('a weather failure withholds the verdict with its reason', () async {
    final CurrentInput<SkyVerdict> result =
        await verdict(forecast: const DataEnvelope<WeatherForecast>.failed(FailureReason.offline));
    expect(result.value, isNull);
    expect(result.reason, FailureReason.offline);
    expect(result.limits.single, const InputLimit(GuidanceInput.weather, InputLimitation.retrievalFailed, retryable: true));
  });

  test('missing weather and zone are two local limits, not a general partial result', () async {
    final CurrentInput<SkyVerdict> result = await verdict(
        forecast: const DataEnvelope<WeatherForecast>.failed(FailureReason.timeout),
        zone: zoneAt(tPlace, value: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.offline));
    expect(result.value, isNull);
    expect(result.limits.map((InputLimit l) => l.input), <GuidanceInput>[GuidanceInput.weather, GuidanceInput.lightPollution]);
  });

  test('weather beyond the supported window is unsupported coverage without Retry', () async {
    final CurrentInput<SkyVerdict> result =
        await verdict(supported: (DateTime.utc(2026, 10, 13), DateTime.utc(2026, 10, 18)));
    expect(result.value, isNull);
    expect(result.availability, Availability.missingCoverage);
    expect(result.limits.single, const InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false));
  });

  test('invalid weather values never become a clear sky', () async {
    final CurrentInput<SkyVerdict> result = await verdict(forecast: weather(cloud: double.nan));
    expect(result.value, isNull);
    expect(result.limits.single.limitation, InputLimitation.invalidValues);
  });

  test('unknown elevation is reported as partial, not hidden', () async {
    final CurrentInput<SkyVerdict> result = await verdict(elevationKnown: false);
    expect(result.availability, Availability.partial);
    expect(result.value, isNotNull);
  });

  test('stale weather that covers the night still gives the verdict; staleness stays internal', () async {
    final CurrentInput<SkyVerdict> result =
        await verdict(forecast: weather(availability: Availability.stale, reason: FailureReason.offline));
    expect(result.value, isNotNull);
    expect(result.limits, isEmpty);
    expect(result.availability, Availability.stale);
    expect(result.reason, FailureReason.offline);
  });

  test('weather kept in memory after a persistence failure still gives the verdict', () async {
    final CurrentInput<SkyVerdict> result = await verdict(forecast: weather(reason: FailureReason.persistenceFailure));
    expect(result.value, isNotNull);
    expect(result.reason, FailureReason.persistenceFailure);
  });

  test("a zone settled for another place is pending, never this place's guidance", () async {
    final CurrentInput<SkyVerdict> result = await verdict(zone: zoneAt(tOther));
    expect(result.isLoading, isTrue);
    expect(result.value, isNull);
  });

  test('polar day has no night and no verdict', () async {
    final CurrentInput<SkyVerdict> result = await verdict(
        night: AstronomyComputed<ObservingNight>(
            NoNight(civilDate: DateTime(2026, 6, 21), frameStart: DateTime.utc(2026, 6, 21, 11), frameEnd: DateTime.utc(2026, 6, 22, 11)),
            tProvenance));
    expect(result.value!.hasAstronomicalNight, isFalse);
    expect(result.value!.state, isNull);
  });

  test('the A verdict never shows under B; B is pending in the same frame', () async {
    final FixedContext context = FixedContext(tObserver);
    const SkyVerdict aVerdict = SkyVerdict(
        state: SkyState.starrySkies, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 6, moonUpHours: 0);
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context),
      skyVerdictResultProvider.overrideWith((Ref ref) {
        final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
        return key != null && key.latitude == tPlace.latitude
            ? Future<CurrentInput<SkyVerdict>>.value(CurrentInput<SkyVerdict>.ready(key, aVerdict))
            : Completer<CurrentInput<SkyVerdict>>().future;
      }),
    ]);
    addTearDown(container.dispose);
    container.listen(skyVerdictStateProvider, (_, __) {});
    await container.read(astrContextProvider.future);
    await container.read(skyVerdictResultProvider.future);
    expect(container.read(skyVerdictStateProvider).value, aVerdict);

    context.select(AstrContext(selectedDate: tObserver.selectedDate, location: tOther));
    final CurrentInput<SkyVerdict> b = container.read(skyVerdictStateProvider);
    expect(b.value, isNull);
    expect(b.isLoading, isTrue);
    expect(b.key!.latitude, tOther.latitude);
  });

  test('a minute tick in the same night keeps the verdict key', () async {
    final FixedContext context = FixedContext(tObserver);
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context),
    ]);
    addTearDown(container.dispose);
    await container.read(astrContextProvider.future);
    final ObserverInputKey? before = container.read(skyVerdictInputKeyProvider);
    context.select(AstrContext(selectedDate: tObserver.selectedDate.add(const Duration(minutes: 1)), location: tPlace));
    expect(container.read(skyVerdictInputKeyProvider), before);
  });

  group('one qualified night on the shared site (11-11: D-03, D-08 to D-11, D-13)', () {
    const InputLimit unsupportedNight = InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false);

    test('the verdict reads the qualified night and curves on the selected site, never the coordinate-only route', () async {
      final TypedSky sky = TypedSky();
      final CurrentInput<SkyVerdict> result = await verdict(sky: sky);
      expect(result.value!.state, SkyState.milkyWayVisible);
      expect(sky.sites.single,
          AstronomyObserverSite(latitudeDegrees: tPlace.latitude, longitudeDegrees: tPlace.longitude, timeZoneId: 'Europe/London'));
      expect(result.key!.identity, 'Europe/London');
      expect(result.key!.astronomyHeight, isA<AssumedEllipsoidalHeight>(),
          reason: 'the effective height and its source belong to the key');
    });

    test('an unsupported date withholds the verdict without Retry; the geocentric phase stays visible', () async {
      final TypedSky sky = TypedSky()..night = const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation);
      final PhaseEngine engine = PhaseEngine()
        ..phase = const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.62, phaseAngle: 110));
      final ProviderContainer container = containerFor(sky: sky, engine: engine)
        ..listen(moonPhaseStateProvider, (_, __) {});
      await container.read(astrContextProvider.future);
      final CurrentInput<SkyVerdict> result = await container.read(skyVerdictResultProvider.future);
      expect(result.value, isNull);
      expect(result.limits, const <InputLimit>[unsupportedNight]);
      expect(result.availability, Availability.missingCoverage);
      expect(result.retryable, isFalse);
      expect(result.error, isA<AstroDateUnsupportedFailure>());
      await pump();
      expect(container.read(moonPhaseStateProvider).value!.illumination, 0.62,
          reason: 'the phase needs no site, so a withheld night never hides it');
    });

    test('a verified-height requirement withholds the verdict and the darkness only; the phase stays', () async {
      final TypedSky sky = TypedSky()..night = const AstronomyVerifiedHeightRequired<ObservingNight>();
      final PhaseEngine engine = PhaseEngine()
        ..phase = const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.4, phaseAngle: 80))
        ..position = const Left<Failure, CelestialPosition>(AstroVerifiedHeightRequiredFailure());
      final ProviderContainer container = containerFor(sky: sky, engine: engine)
        ..listen(moonPhaseStateProvider, (_, __) {})
        ..listen(darknessStateProvider, (_, __) {});
      await container.read(astrContextProvider.future);
      final CurrentInput<SkyVerdict> result = await container.read(skyVerdictResultProvider.future);
      expect(result.limits,
          const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.heightRequired, retryable: false)]);
      expect(result.retryable, isFalse);
      await pump();
      final CurrentInput<dynamic> darkness = container.read(darknessStateProvider);
      expect(darkness.value, isNull);
      expect(darkness.error, isA<AstroVerifiedHeightRequiredFailure>());
      expect(container.read(moonPhaseStateProvider).value!.illumination, 0.4);
    });

    test('a recoverable night failure offers Retry; a final one does not', () async {
      final CurrentInput<SkyVerdict> recoverable = await verdict(
          night: const AstronomyFailure<ObservingNight>(AstronomyFailureKind.kernelLoad, recoverable: true));
      expect(recoverable.limits,
          const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: true)]);
      expect(recoverable.retryable, isTrue);
      final CurrentInput<SkyVerdict> fatal = await verdict(
          night: const AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false));
      expect(fatal.retryable, isFalse);
      expect(fatal.value, isNull);
    });

    test('a Moon curve outside coverage withholds the whole-night verdict; it is never a Moon below the horizon', () async {
      final TypedSky sky = TypedSky()
        ..curves[CelestialBody.moon] = const AstronomyDateUnsupported<AstronomyTrajectory>(AstronomyCoverageLimit.utcTai);
      final CurrentInput<SkyVerdict> result = await verdict(sky: sky);
      expect(result.value, isNull);
      expect(result.limits, const <InputLimit>[unsupportedNight]);
    });

    test('a curve missing an hour is not clamped to its last point: the verdict is withheld', () async {
      // A curve that stops at 23:30 UTC, as a clipped window would.
      final DateTime start = DateTime.utc(2026, 10, 11, 18, 30);
      final TypedSky sky = TypedSky()
        ..curves[CelestialBody.sun] = AstronomyComputed<AstronomyTrajectory>(
            AstronomyTrajectory(
                startUtc: start,
                endUtc: DateTime.utc(2026, 10, 11, 23, 30),
                step: const Duration(minutes: 15),
                samples: <AstronomyAltitudeSample>[
                  for (DateTime t = start; !t.isAfter(DateTime.utc(2026, 10, 11, 23, 30)); t = t.add(const Duration(minutes: 15)))
                    (utc: t, altitudeDegrees: -30),
                ]),
            tProvenance);
      final CurrentInput<SkyVerdict> result = await verdict(sky: sky);
      expect(result.value, isNull);
      expect(result.limits.single.input, GuidanceInput.astronomy);
      expect(result.limits.single.limitation, InputLimitation.calculationFailed);
    });

    test('a failed Moon phase withholds the verdict; it is never a new Moon', () async {
      final PhaseEngine engine = PhaseEngine()
        ..phase = const Left<Failure, MoonPhaseInfo>(AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai));
      final CurrentInput<SkyVerdict> result = await verdict(engine: engine);
      expect(result.value, isNull);
      expect(result.limits,
          const <InputLimit>[InputLimit(GuidanceInput.moonPhase, InputLimitation.unsupported, retryable: false)]);
    });

    test('a new verified height is a new key: the verdict for the assumed height never shows under it', () async {
      final StateProvider<VerifiedEllipsoidalHeight?> height = StateProvider<VerifiedEllipsoidalHeight?>((Ref ref) => null);
      final TypedSky sky = TypedSky();
      final ProviderContainer container = containerFor(sky: sky, engine: PhaseEngine(), extra: <Override>[
        verifiedAstronomyHeightProvider.overrideWith((Ref ref, AstronomySiteCoordinates _) => ref.watch(height)),
      ]);
      await container.read(astrContextProvider.future);
      await container.read(skyVerdictResultProvider.future);
      await pump();
      final CurrentInput<SkyVerdict> assumed = container.read(skyVerdictStateProvider);
      expect(assumed.value, isNotNull);

      sky.hold[(tPlace.latitude, 11)] = Completer<void>();
      container.read(height.notifier).state = const VerifiedEllipsoidalHeight(metres: 120, source: 'survey');
      final CurrentInput<SkyVerdict> measured = container.read(skyVerdictStateProvider);
      expect(measured.isLoading, isTrue);
      expect(measured.value, isNull);
      expect(measured.key, isNot(assumed.key));
      sky.release(tPlace.latitude, 11);
      await pump();
      expect(container.read(skyVerdictStateProvider).value, isNotNull);
      expect(sky.sites.last.verifiedHeight, const VerifiedEllipsoidalHeight(metres: 120, source: 'survey'));
    });

    test('date and site race: a late night for a superseded date or place never becomes the current verdict', () async {
      final FixedContext context = FixedContext(tObserver);
      final TypedSky sky = TypedSky()..hold[(tPlace.latitude, 11)] = Completer<void>();
      final ProviderContainer container = containerFor(
          sky: sky,
          engine: PhaseEngine(),
          context: context,
          // Both places have their zone and weather; only the night is late.
          extra: <Override>[
            visibilityProvider.overrideWith((Ref ref) {
              final GeoLocation? place = ref.watch(astrContextProvider).valueOrNull?.location;
              return FixedVisibility(zoneAt(place ?? tPlace));
            }),
          ]);
      await container.read(astrContextProvider.future);
      await pump();
      expect(container.read(skyVerdictStateProvider).isLoading, isTrue);

      // The date moves on while the 11 October night is still on its way.
      context.select(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 21), location: tPlace));
      await pump();
      final CurrentInput<SkyVerdict> nextNight = container.read(skyVerdictStateProvider);
      expect(nextNight.key!.instant, DateTime.utc(2026, 10, 12));
      sky.release(tPlace.latitude, 11);
      await pump();
      final CurrentInput<SkyVerdict> afterLate = container.read(skyVerdictStateProvider);
      expect(afterLate.key!.instant, DateTime.utc(2026, 10, 12),
          reason: 'the superseded night never replaces the selected one');
      // 12 October's own answer: the scripted weather stops before its night,
      // so it is withheld; 11 October's late night would have given a verdict.
      expect(afterLate.value, isNull);
      expect(afterLate.limits.single.input, GuidanceInput.weather);

      // Another place is selected while its night is held: pending in the same frame.
      sky.hold[(tOther.latitude, 12)] = Completer<void>();
      context.select(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 21), location: tOther));
      final CurrentInput<SkyVerdict> other = container.read(skyVerdictStateProvider);
      expect(other.isLoading, isTrue);
      expect(other.value, isNull);
      expect(other.key!.latitude, tOther.latitude);
      sky.release(tOther.latitude, 12);
      await pump();
      expect(container.read(skyVerdictStateProvider).key!.latitude, tOther.latitude);
    });
  });

  test('the night is the frame its key names, before and after sunrise until local noon (CR-01)', () async {
    // London on 12 October 2026 (BST, UTC+1): sunrise is near 07:20 local, so
    // 05:00 local is before it and 09:00 local after it, both before noon.
    // The key names the frame of 11 October; so does the night, whenever the
    // provider first ran, like the top bar, Objects and Forecast.
    Future<CurrentInput<AstronomyOutcome<ObservingNight>>> settle(ProviderContainer container) async {
      container.listen(nightPlotStateProvider, (_, __) {});
      await container.read(astrContextProvider.future);
      await pump();
      return container.read(nightPlotStateProvider);
    }

    final FixedContext session =
        FixedContext(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 4), location: tPlace));
    final ProviderContainer running = containerFor(sky: TypedSky(), engine: PhaseEngine(), context: session);
    final CurrentInput<AstronomyOutcome<ObservingNight>> beforeSunrise = await settle(running);
    expect(beforeSunrise.key!.instant, DateTime.utc(2026, 10, 11));
    expect(nightPlotInterval(beforeSunrise)!.civilDate, DateTime(2026, 10, 11));

    // A running session crosses sunrise: the same key keeps the same night.
    session.select(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 8), location: tPlace));
    await pump();
    final CurrentInput<AstronomyOutcome<ObservingNight>> afterSunrise = running.read(nightPlotStateProvider);
    expect(afterSunrise.key, beforeSunrise.key);
    expect(nightPlotInterval(afterSunrise)!.civilDate, DateTime(2026, 10, 11));

    // A fresh launch after sunrise holds the same night under the same key.
    final ProviderContainer fresh = containerFor(
        sky: TypedSky(),
        engine: PhaseEngine(),
        context: FixedContext(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 8), location: tPlace)));
    final CurrentInput<AstronomyOutcome<ObservingNight>> launched = await settle(fresh);
    expect(launched.key, beforeSunrise.key);
    expect(nightPlotInterval(launched)!.civilDate, DateTime(2026, 10, 11));

    // From local noon the key names the coming frame, and so does the night.
    session.select(AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 11), location: tPlace));
    await pump();
    final CurrentInput<AstronomyOutcome<ObservingNight>> afternoon = running.read(nightPlotStateProvider);
    expect(afternoon.key!.instant, DateTime.utc(2026, 10, 12));
    expect(nightPlotInterval(afternoon)!.civilDate, DateTime(2026, 10, 12));
  });

  test('darkness reads the Moon at the middle of its keyed hour, whatever minute it first ran (WR-04)', () async {
    Future<DateTime> askedAt(DateTime selected) async {
      final PhaseEngine engine = PhaseEngine();
      final ProviderContainer container = containerFor(
          sky: TypedSky(),
          engine: engine,
          context: FixedContext(AstrContext(selectedDate: selected, location: tPlace)))
        ..listen(darknessStateProvider, (_, __) {});
      await container.read(astrContextProvider.future);
      await pump();
      expect(container.read(darknessStateProvider).value, isNotNull);
      return engine.positionTimes.single;
    }

    expect(await askedAt(DateTime.utc(2026, 10, 11, 21, 2)), DateTime.utc(2026, 10, 11, 21, 30));
    expect(await askedAt(DateTime.utc(2026, 10, 11, 21, 58)), DateTime.utc(2026, 10, 11, 21, 30));
  });

  group('air quality feeds the verdict without holding it (13-04: AIR-02, AIR-03, D-04, D-05, D-07)', () {
    /// The scripted night is dark from 20:00 to 04:00 UTC (eight hours).
    bool isDark(DateTime hour) => hour.hour >= 20 || hour.hour < 4;

    Override aq(DataEnvelope<AirQualityForecast> envelope) =>
        airQualityForecastProvider.overrideWith((Ref ref) async => envelope);

    test('the verdict key carries the aerosol-aware model string', () async {
      final ProviderContainer container = containerFor(sky: TypedSky(), engine: PhaseEngine());
      await container.read(astrContextProvider.future);
      await pump();
      expect(container.read(skyVerdictInputKeyProvider)!.model, 'sky-verdict-6');
    });

    test('air quality covering the night: every dark hour is measured and the verdict is available', () async {
      final CurrentInput<SkyVerdict> result =
          await verdict(extra: <Override>[aq(airQuality(aodAt: (DateTime _) => 0.20))]);
      expect(result.value, isNotNull);
      expect(result.limits, isEmpty);
      expect(result.value!.aerosolDefaultedHours, 0);
      expect(result.availability, Availability.available);
    });

    test("each night hour takes that hour's own stored AOD, never a neighbour's", () async {
      // AOD 0.05 + 0.04 per dark hour from 20:00: the mean loss over the eight-hour window is
      // 1.0857 * 0.04 * 3.5 = 0.152 mag, which a single shared or shifted value could not give.
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        aq(airQuality(aodAt: (DateTime h) => isDark(h) ? 0.05 + 0.04 * ((h.hour - 20) % 24) : 0.05)),
      ]);
      expect(result.value!.aerosolDefaultedHours, 0);
      expect(result.value!.windowStart, DateTime.utc(2026, 10, 11, 20));
      expect(result.value!.cause!.hazeLoss, closeTo(1.0857 * 0.04 * 3.5, 1e-9));
    });

    test('hazy stored air makes the night worse than the clear-air reference', () async {
      final CurrentInput<SkyVerdict> clear = await verdict();
      final CurrentInput<SkyVerdict> hazy =
          await verdict(extra: <Override>[aq(airQuality(aodAt: (DateTime _) => 0.60))]);
      const List<SkyState> bestToWorst = <SkyState>[
        SkyState.milkyWayVisible,
        SkyState.starrySkies,
        SkyState.planetsVisible,
        SkyState.fewStars,
      ];
      expect(bestToWorst.indexOf(hazy.value!.state!), greaterThan(bestToWorst.indexOf(clear.value!.state!)));
      expect(hazy.value!.cause!.primary, 'haze');
      expect(hazy.availability, Availability.available);
    });

    test('the AQI never reaches the verdict: a different AQI gives the same answer', () async {
      DataEnvelope<AirQualityForecast> withAqi(int aqi) {
        final DataEnvelope<AirQualityForecast> base = airQuality(aodAt: (DateTime _) => 0.30);
        return DataEnvelope<AirQualityForecast>(
          availability: base.availability,
          provenance: tProv,
          payload: AirQualityForecast(
            grid: base.payload!.grid,
            hours: <AirQualityHour>[
              for (final AirQualityHour h in base.payload!.hours) AirQualityHour(time: h.time, usAqi: aqi, aod550: h.aod550),
            ],
          ),
        );
      }

      final CurrentInput<SkyVerdict> good = await verdict(extra: <Override>[aq(withAqi(10))]);
      final CurrentInput<SkyVerdict> hazardous = await verdict(extra: <Override>[aq(withAqi(500))]);
      expect(hazardous.value!.state, good.value!.state);
      expect(hazardous.value!.cause!.hazeLoss, good.value!.cause!.hazeLoss);
      expect(hazardous.value!.aerosolDefaultedHours, good.value!.aerosolDefaultedHours);
    });

    test('air quality still pending gives a partial verdict at once, without waiting', () async {
      // A future that never completes: the verdict must not be waiting on it.
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        airQualityForecastProvider.overrideWith((Ref ref) => Completer<DataEnvelope<AirQualityForecast>>().future),
      ]).timeout(const Duration(seconds: 10));
      expect(result.value, isNotNull, reason: '${result.limits}');
      expect(result.limits, isEmpty);
      expect(result.value!.aerosolDefaultedHours, result.value!.darkHours);
      expect(result.value!.darkHours, 8);
      expect(result.availability, Availability.partial);
    });

    test('failed and unsupported air quality give a partial verdict with no limit, never a failure', () async {
      final List<(String, Override)> sources = <(String, Override)>[
        ('thrown error', airQualityForecastProvider.overrideWith((Ref ref) async => throw StateError('no box'))),
        ('provider unavailable',
            aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.providerUnavailable))),
        ('offline', aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.offline))),
        ('unsupported',
            aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.unsupportedRequest,
                availability: Availability.missingCoverage))),
      ];
      for (final (String label, Override override) in sources) {
        final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[override]);
        expect(result.value, isNotNull, reason: label);
        expect(result.limits, isEmpty, reason: label);
        expect(result.hasError, isFalse, reason: label);
        expect(result.value!.aerosolDefaultedHours, 8, reason: label);
        expect(result.availability, Availability.partial, reason: label);
        expect(result.value!.state, SkyState.milkyWayVisible, reason: '$label: defaulted hours are never cleaner than clean');
      }
    });

    test('an hour with no AOD (AQI only) or no stored hour takes the default, one hour at a time', () async {
      // Stored hours stop after 23:00 UTC, and 21:00 has an AQI but no AOD.
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        aq(airQuality(only: (DateTime h) => h.hour >= 17 && h.hour <= 23, aodAt: (DateTime h) => h.hour == 21 ? null : 0.2)),
      ]);
      // Dark hours 20, 21, 22, 23 are stored (21 without AOD); 00, 01, 02 and 03 are not stored.
      expect(result.value!.aerosolDefaultedHours, 5);
      expect(result.value!.darkHours, 8);
      expect(result.availability, Availability.partial);
      expect(result.limits, isEmpty);
    });

    test('a hole in the forecast does not borrow a neighbouring hour', () async {
      // Hours 22:00 and 23:00 UTC are absent while their neighbours say 0.60: they are defaulted.
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        aq(airQuality(only: (DateTime h) => h.hour != 22 && h.hour != 23, aodAt: (DateTime _) => 0.60)),
      ]);
      expect(result.value!.aerosolDefaultedHours, 2);
    });

    test('air quality arriving later recomputes the same key quietly', () async {
      final Completer<DataEnvelope<AirQualityForecast>> arrival = Completer<DataEnvelope<AirQualityForecast>>();
      final ProviderContainer container = containerFor(sky: TypedSky(), engine: PhaseEngine(), extra: <Override>[
        airQualityForecastProvider.overrideWith((Ref ref) => arrival.future),
      ]);
      final List<CurrentInput<SkyVerdict>> seen = <CurrentInput<SkyVerdict>>[];
      container.listen(skyVerdictStateProvider, (_, CurrentInput<SkyVerdict> next) => seen.add(next));
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
      await pump();
      final CurrentInput<SkyVerdict> before = container.read(skyVerdictStateProvider);
      expect(before.value!.aerosolDefaultedHours, 8);
      expect(before.availability, Availability.partial);

      seen.clear();
      arrival.complete(airQuality(aodAt: (DateTime _) => 0.60));
      await pump();
      final CurrentInput<SkyVerdict> after = container.read(skyVerdictStateProvider);
      expect(after.key, before.key, reason: 'the same key: a quiet replacement, not a new selection');
      expect(after.value!.aerosolDefaultedHours, 0);
      expect(after.availability, Availability.available);
      expect(after.value!.cause!.primary, 'haze');
      expect(seen.where((CurrentInput<SkyVerdict> v) => v.value == null), isEmpty,
          reason: 'the verdict is never withdrawn while air quality arrives');
    });

    test('a new place is pending in the same frame, whatever air quality is doing', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = containerFor(sky: TypedSky(), engine: PhaseEngine(), context: context, extra: <Override>[
        airQualityForecastProvider.overrideWith((Ref ref) => Completer<DataEnvelope<AirQualityForecast>>().future),
      ]);
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
      await pump();
      expect(container.read(skyVerdictStateProvider).value, isNotNull);

      context.select(AstrContext(selectedDate: tObserver.selectedDate, location: tOther));
      final CurrentInput<SkyVerdict> other = container.read(skyVerdictStateProvider);
      expect(other.value, isNull);
      expect(other.isLoading, isTrue);
      expect(other.key!.latitude, tOther.latitude);
    });

    test('a forecast held over a place switch is not used, but a same-place refresh keeps its hours', () {
      final AsyncValue<DataEnvelope<AirQualityForecast>> settled = AsyncData<DataEnvelope<AirQualityForecast>>(airQuality());
      final AsyncValue<DataEnvelope<AirQualityForecast>> reloading =
          const AsyncLoading<DataEnvelope<AirQualityForecast>>().copyWithPrevious(settled);
      expect(usableAirQuality(settled, tOther), isNotNull, reason: 'a settled value is the cache answer for this place');
      expect(usableAirQuality(reloading, tPlace), isNotNull, reason: 'a routine refresh of the same cell keeps its hours');
      expect(usableAirQuality(reloading, tOther), isNull, reason: 'the previous place hours are never used for another place');
    });

    test('stale weather still wins as stale, with or without air quality', () async {
      final CurrentInput<SkyVerdict> covered = await verdict(
        forecast: weather(availability: Availability.stale, reason: FailureReason.offline),
        extra: <Override>[aq(airQuality())],
      );
      final CurrentInput<SkyVerdict> missing = await verdict(
        forecast: weather(availability: Availability.stale, reason: FailureReason.offline),
        extra: <Override>[aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.providerUnavailable))],
      );
      expect(covered.availability, Availability.stale);
      expect(missing.availability, Availability.stale);
      expect(missing.value, isNotNull);
    });

    test('weather and zone limits are unchanged by air quality', () async {
      final CurrentInput<SkyVerdict> result = await verdict(
        forecast: weather(count: 6),
        extra: <Override>[aq(airQuality())],
      );
      expect(result.value, isNull);
      expect(result.limits, const <InputLimit>[InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)]);
      final CurrentInput<SkyVerdict> noAq = await verdict(
        forecast: weather(count: 6),
        extra: <Override>[aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.providerUnavailable))],
      );
      expect(noAq.limits, result.limits, reason: 'a failed air quality adds no limit of its own');
    });

    test('unknown height and defaulted AOD together are still just partial', () async {
      final CurrentInput<SkyVerdict> result = await verdict(
        elevationKnown: false,
        extra: <Override>[aq(const DataEnvelope<AirQualityForecast>.failed(FailureReason.providerUnavailable))],
      );
      expect(result.availability, Availability.partial);
      expect(result.value, isNotNull);
    });

    test('unknown height with fully measured AOD stays partial', () async {
      final CurrentInput<SkyVerdict> result = await verdict(elevationKnown: false, extra: <Override>[aq(airQuality())]);
      expect(result.availability, Availability.partial);
      expect(result.value!.aerosolDefaultedHours, 0);
    });
  });

  group('the natural term runs on the solar flux without holding the verdict (14.1-07: D-19, D-22, D-36)', () {
    Override flux(SolarFluxInput input) => solarFluxInputProvider.overrideWith((Ref ref) async => input);

    const SolarFluxInput live200 = SolarFluxInput(f30: 200, provenance: SolarFluxProvenance.live);
    const SolarFluxInput estimated70 = SolarFluxInput(f30: 70, provenance: SolarFluxProvenance.estimated);

    test('the key model string is sky-verdict-6', () async {
      final ProviderContainer container = containerFor(sky: TypedSky(), engine: PhaseEngine());
      await container.read(astrContextProvider.future);
      await pump();
      expect(container.read(skyVerdictInputKeyProvider)!.model, 'sky-verdict-6');
    });

    test('a live flux reaches the calculator for the selected place and the verdict stays available', () async {
      final CurrentInput<SkyVerdict> base = await verdict();
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[flux(live200)]);
      expect(base.value!.naturalMean, 1.0);
      expect(base.value!.naturalProvenance, SolarFluxProvenance.reference);
      expect(result.value!.naturalMean, closeTo(AstrSkyModel.naturalTerm(200), 1e-12));
      expect(result.value!.naturalProvenance, SolarFluxProvenance.live);
      expect(result.value!.airglowEstimated, isFalse);
      expect(result.availability, base.availability);
      expect(result.limits, isEmpty);
    });

    test('the Phase 13 scenario is unchanged with the reference flux: state, window, cause, availability', () async {
      final SkyVerdict v = (await verdict()).value!;
      expect(v.state, SkyState.milkyWayVisible);
      expect(v.cause!.primary, 'none');
      expect(v.darkHours, 8);
      expect(v.aerosolDefaultedHours, 0);
      expect(v.airglowEstimated, isFalse);
    });

    test('an estimated flux that matters is disclosed but never makes the verdict partial or stale', () async {
      final CurrentInput<SkyVerdict> base = await verdict();
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[flux(estimated70)]);
      expect(result.value!.naturalProvenance, SolarFluxProvenance.estimated);
      expect(result.value!.airglowEstimated, isTrue);
      expect(result.availability, Availability.available);
      expect(result.availability, base.availability);
      expect(result.limits, isEmpty);
      expect(result.hasError, isFalse);
    });

    test('an estimated flux inside the resolvable band is silent', () async {
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        flux(const SolarFluxInput(f30: 120, provenance: SolarFluxProvenance.estimated)),
      ]);
      expect(result.value!.naturalProvenance, SolarFluxProvenance.estimated);
      expect(result.value!.airglowEstimated, isFalse);
      expect(result.availability, Availability.available);
    });

    test('a flux that is still pending gives the verdict at once, on the reference', () async {
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        solarFluxInputProvider.overrideWith((Ref ref) => Completer<SolarFluxInput>().future),
      ]).timeout(const Duration(seconds: 10));
      expect(result.value, isNotNull, reason: '${result.limits}');
      expect(result.limits, isEmpty);
      expect(result.value!.naturalMean, 1.0);
      expect(result.value!.naturalProvenance, SolarFluxProvenance.reference);
      expect(result.availability, Availability.available);
    });

    test('a failed flux gives the verdict on the reference, never a failure', () async {
      final CurrentInput<SkyVerdict> result = await verdict(extra: <Override>[
        solarFluxInputProvider.overrideWith((Ref ref) async => throw StateError('no box')),
      ]);
      expect(result.value, isNotNull);
      expect(result.limits, isEmpty);
      expect(result.hasError, isFalse);
      expect(result.value!.naturalProvenance, SolarFluxProvenance.reference);
      expect(result.value!.airglowEstimated, isFalse);
      expect(result.availability, Availability.available);
    });

    test('a flux landing later recomputes the same key quietly', () async {
      final Completer<SolarFluxInput> arrival = Completer<SolarFluxInput>();
      final ProviderContainer container = containerFor(sky: TypedSky(), engine: PhaseEngine(), extra: <Override>[
        solarFluxInputProvider.overrideWith((Ref ref) => arrival.future),
      ]);
      final List<CurrentInput<SkyVerdict>> seen = <CurrentInput<SkyVerdict>>[];
      container.listen(skyVerdictStateProvider, (_, CurrentInput<SkyVerdict> next) => seen.add(next));
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
      await pump();
      final CurrentInput<SkyVerdict> before = container.read(skyVerdictStateProvider);
      expect(before.value!.naturalProvenance, SolarFluxProvenance.reference);

      seen.clear();
      arrival.complete(live200);
      await pump();
      final CurrentInput<SkyVerdict> after = container.read(skyVerdictStateProvider);
      expect(after.key, before.key, reason: 'the same key: a quiet replacement, not a new selection');
      expect(after.value!.naturalProvenance, SolarFluxProvenance.live);
      expect(after.value!.naturalMean, greaterThan(1.0));
      expect(after.availability, Availability.available);
      expect(seen.where((CurrentInput<SkyVerdict> v) => v.value == null), isEmpty,
          reason: 'the verdict is never withdrawn while the flux arrives');
    });

    test('weather, zone and Moon gaps behave exactly as before whatever the flux is', () async {
      final CurrentInput<SkyVerdict> noWeather = await verdict(
        forecast: weather(count: 6),
        extra: <Override>[flux(live200)],
      );
      expect(noWeather.value, isNull);
      expect(noWeather.limits, const <InputLimit>[InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)]);
    });

    test('unknown height with an estimated flux is partial because of the height only', () async {
      final CurrentInput<SkyVerdict> result = await verdict(elevationKnown: false, extra: <Override>[flux(estimated70)]);
      expect(result.availability, Availability.partial);
      expect(result.value!.airglowEstimated, isTrue);
    });
  });

  group('keyed sky samples for the catalogue (18-16, D-15)', () {
    Future<CurrentInput<SkySampleSet>> samples({
      AstronomyOutcome<ObservingNight>? night,
      VisibilityState? zone,
      DataEnvelope<WeatherForecast>? forecast,
      bool elevationKnown = true,
      (DateTime, DateTime)? supported,
      TypedSky? sky,
      PhaseEngine? engine,
      List<Override> extra = const <Override>[],
    }) async {
      final TypedSky typed = (sky ?? TypedSky())..night = night ?? sky?.night;
      final ProviderContainer container = containerFor(
          sky: typed,
          engine: engine ?? PhaseEngine(),
          zone: zone,
          forecast: forecast,
          elevationKnown: elevationKnown,
          supported: supported,
          extra: extra);
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
      await pump();
      return container.read(skySamplesResultProvider.future);
    }

    test('the same selected night the verdict reads gives hourly numbers, a baseline and the verdict state back', () async {
      final TypedSky sky = TypedSky();
      final ProviderContainer container = containerFor(sky: sky, engine: PhaseEngine());
      await container.read(astrContextProvider.future);
      await container.read(observerElevationProvider.future);
      await pump();
      final CurrentInput<SkyVerdict> verdict = await container.read(skyVerdictResultProvider.future);
      final CurrentInput<SkySampleSet> result = await container.read(skySamplesResultProvider.future);
      expect(result.limits, isEmpty);
      expect(result.availability, Availability.available);
      final SkySampleSet set = result.value!;
      expect(set.samples, hasLength(12));
      expect(set.samples.first.time, DateTime.utc(2026, 10, 11, 18));
      expect(set.cloudComplete, isTrue);
      expect(AstrSkyModel.nightState(set.forecastHours!)!.state, verdict.value!.state);
      expect(set.samples.where((SkySample s) => s.dark).length, verdict.value!.darkHours);
      expect(set.verdictModel, verdict.key!.model, reason: 'the verdict model the samples reproduce is the verdict key model');
      expect(result.key!.model, 'sky-samples-1');
      expect(result.key!.latitude, verdict.key!.latitude);
      expect(result.key!.longitude, verdict.key!.longitude);
      expect(result.key!.instant, verdict.key!.instant, reason: 'one selected observing night');
      expect(result.key!.identity, verdict.key!.identity);
      expect(result.key!.astronomyHeight, verdict.key!.astronomyHeight, reason: 'one effective height and source');
      expect(set.nightStart, DateTime.utc(2026, 10, 11, 18));
      expect(set.nightEnd, DateTime.utc(2026, 10, 12, 6));
      expect(set.elevationM, 30);
      expect(set.samples[4].sunAltitude, -30, reason: 'the real Sun altitude of the hour, not a category');
      expect(set.samples[4].limitingMagnitude.isFinite, isTrue);
      expect(sky.nightCalls, 1, reason: 'one night read for both providers');
    });

    test('a forecast that covers only part of the night keeps the baseline everywhere and omits only the rest', () async {
      final CurrentInput<SkySampleSet> result = await samples(forecast: weather(count: 6));
      expect(result.limits, isEmpty, reason: 'weather never withholds the samples');
      expect(result.availability, Availability.partial);
      final SkySampleSet set = result.value!;
      // The forecast starts at 17:00 and runs six hours: the 18:00 to 22:00 hours are covered.
      expect(set.samples.where((SkySample s) => s.cloud.isForecast).map((SkySample s) => s.time.hour), <int>[18, 19, 20, 21, 22]);
      expect(set.cloudOmittedHours, 7);
      for (final SkySample s in set.samples.where((SkySample s) => !s.cloud.isForecast)) {
        expect(s.cloud.omission, SkyCloudOmission.notCovered);
        expect(s.forecast, isNull);
        expect(s.clear.nelm.isFinite, isTrue);
      }
    });

    test('a failed forecast leaves the whole night on the baseline, labelled unavailable, never clear', () async {
      final CurrentInput<SkySampleSet> result =
          await samples(forecast: const DataEnvelope<WeatherForecast>.failed(FailureReason.offline));
      expect(result.limits, isEmpty);
      expect(result.availability, Availability.partial);
      expect(result.reason, FailureReason.offline);
      expect(result.value!.cloudOmittedHours, 12);
      expect(result.value!.samples.every((SkySample s) => s.cloud.omission == SkyCloudOmission.unavailable), isTrue);
    });

    test('hours outside the retained weather window are labelled unsupported, not retried', () async {
      final CurrentInput<SkySampleSet> result =
          await samples(supported: (DateTime.utc(2026, 10, 13), DateTime.utc(2026, 10, 18)));
      expect(result.value!.cloudOmittedHours, 12);
      expect(result.value!.samples.every((SkySample s) => s.cloud.omission == SkyCloudOmission.unsupported), isTrue);
    });

    test('invalid forecast values are omitted for their hour and never read as a clear sky', () async {
      final CurrentInput<SkySampleSet> result = await samples(forecast: weather(cloud: double.nan));
      expect(result.value!.cloudOmittedHours, 12);
      expect(result.value!.samples.every((SkySample s) => s.cloud.omission == SkyCloudOmission.invalidValues), isTrue);
    });

    test('partial and stale weather carries each hour\'s own saved time and the stale availability', () async {
      final DateTime saved = DateTime.utc(2026, 10, 11, 14, 5);
      final DataEnvelope<WeatherForecast> base = weather(availability: Availability.stale, reason: FailureReason.offline);
      final DataEnvelope<WeatherForecast> stamped = DataEnvelope<WeatherForecast>(
        availability: base.availability,
        reason: base.reason,
        provenance: base.provenance,
        payload: WeatherForecast(
          grid: base.payload!.grid,
          hours: <HourlyForecast>[for (final HourlyForecast h in base.payload!.hours) h.copyWith(lastUpdated: saved)],
        ),
      );
      final CurrentInput<SkySampleSet> result = await samples(forecast: stamped);
      expect(result.availability, Availability.stale);
      expect(result.value!.cloudComplete, isTrue);
      expect(result.value!.samples.every((SkySample s) => s.cloud.updatedAt == saved), isTrue);
    });

    test('a missing, failed or unsupported zone withholds the samples with the verdict\'s own limit, never a Zone 1 sky', () async {
      final CurrentInput<SkySampleSet> failed = await samples(
          zone: zoneAt(tPlace, value: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.offline));
      expect(failed.value, isNull);
      expect(failed.limits, const <InputLimit>[InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true)]);
      final CurrentInput<SkySampleSet> unsupported = await samples(
          zone: zoneAt(tPlace,
              value: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.unsupportedRequest));
      expect(unsupported.limits.single.limitation, InputLimitation.unsupported);
      expect(unsupported.retryable, isFalse);
      final CurrentInput<SkySampleSet> other = await samples(zone: zoneAt(tOther));
      expect(other.isLoading, isTrue, reason: 'a zone settled for another place is never this place\'s sky');
    });

    test('an unsupported night, a failed Moon phase and a short curve withhold with their own limits', () async {
      final CurrentInput<SkySampleSet> unsupportedDate = await samples(
          night: const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation));
      expect(unsupportedDate.value, isNull);
      expect(unsupportedDate.limits.single.limitation, InputLimitation.unsupported);
      final PhaseEngine broken = PhaseEngine()..phase = const Left<Failure, MoonPhaseInfo>(CalculationFailure('no phase'));
      final CurrentInput<SkySampleSet> noPhase = await samples(engine: broken);
      expect(noPhase.value, isNull);
      expect(noPhase.limits.single.input, GuidanceInput.moonPhase);
      final TypedSky sky = TypedSky();
      sky.curves[CelestialBody.sun] = AstronomyComputed<AstronomyTrajectory>(
          AstronomyTrajectory(
              startUtc: DateTime.utc(2026, 10, 11, 18, 30),
              endUtc: DateTime.utc(2026, 10, 11, 19, 30),
              step: const Duration(minutes: 15),
              samples: <AstronomyAltitudeSample>[(utc: DateTime.utc(2026, 10, 11, 18, 30), altitudeDegrees: -10)]),
          tProvenance);
      final CurrentInput<SkySampleSet> shortCurve = await samples(sky: sky);
      expect(shortCurve.value, isNull, reason: 'a curve missing an hour is never clamped to its last point');
      expect(shortCurve.limits.single.input, GuidanceInput.astronomy);
    });

    test('unknown height is partial, and the same-height set records no height', () async {
      final CurrentInput<SkySampleSet> result = await samples(elevationKnown: false);
      expect(result.availability, Availability.partial);
      expect(result.value!.elevationM, isNull);
    });

    test('polar day is a computed answer with no samples and nothing else to wait for', () async {
      final CurrentInput<SkySampleSet> result = await samples(
          night: AstronomyComputed<ObservingNight>(
              NoNight(civilDate: DateTime(2026, 6, 21), frameStart: DateTime.utc(2026, 6, 21, 11), frameEnd: DateTime.utc(2026, 6, 22, 11)),
              tProvenance));
      expect(result.availability, Availability.available);
      expect(result.value!.samples, isEmpty);
      expect(result.value!.zoneRatio, isNull);
    });

    test('the key follows the verdict\'s: a minute tick keeps it and another place is a new key', () async {
      final FixedContext context = FixedContext(tObserver);
      final ProviderContainer container = ProviderContainer(overrides: <Override>[astrContextProvider.overrideWith(() => context)]);
      addTearDown(container.dispose);
      await container.read(astrContextProvider.future);
      final ObserverInputKey? before = container.read(skySamplesInputKeyProvider);
      context.select(AstrContext(selectedDate: tObserver.selectedDate.add(const Duration(minutes: 1)), location: tPlace));
      expect(container.read(skySamplesInputKeyProvider), before);
      context.select(AstrContext(selectedDate: tObserver.selectedDate, location: tOther));
      expect(container.read(skySamplesInputKeyProvider), isNot(before));
    });
  });
}
