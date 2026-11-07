// skyVerdictResultProvider gathers real inputs for the sky model and runs it
// only when every required input is usable for this place and night; each
// withholding input is reported as a local limit (docs/next-steps.md B1;
// docs/runtime-contracts.md, "Guidance eligibility"; D-16 to D-20).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/providers/observer_selection_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_state.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_elevation.dart';
import 'package:astr/features/context/domain/entities/observer_selection.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class FakeEphemeris extends Fake implements IObservingEphemeris {

  /// Dark from 20:00 to 04:00 UTC; the moon stays down.
  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async =>
      <GraphPoint>[
        for (int m = 0; m <= duration.inMinutes; m += 15)
          GraphPoint(
            time: startTime.add(Duration(minutes: m)),
            value: body == CelestialBody.moon
                ? -30
                : (() {
                    final int h = startTime.add(Duration(minutes: m)).hour;
                    return h >= 20 || h < 4 ? -30.0 : -10.0;
                  })(),
          ),
      ];
}

class FixedAstronomy extends AstronomyNotifier {
  @override
  Future<AstronomyState> build() async =>
      const AstronomyState(moonPhaseInfo: MoonPhaseInfo(illumination: 0, phaseAngle: 0));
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
  final NightInterval tNight = NightInterval(
      civilDate: DateTime(2026, 10, 11), frameStart: DateTime.utc(2026, 10, 11, 11), frameEnd: DateTime.utc(2026, 10, 12, 11),
      start: DateTime.utc(2026, 10, 11, 18), end: DateTime.utc(2026, 10, 12, 6), hasSunset: true, hasSunrise: true);
  const LightPollution tDark = LightPollution(
      visibilityIndex: 1, brightnessRatio: 0.05, mpsas: 21.9, source: LightPollutionSource.precise, zone: '1');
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

  VisibilityState zoneAt(GeoLocation place, {LightPollution? value, Availability availability = Availability.available,
          FailureReason? reason}) =>
      VisibilityState(lightPollution: value ?? tDark, availability: availability, reason: reason, location: place);

  Future<CurrentInput<SkyVerdict>> verdict({
    ObservingNight? night,
    VisibilityState? zone,
    DataEnvelope<WeatherForecast>? forecast,
    bool elevationKnown = true,
    (DateTime, DateTime)? supported,
    DateTime? clock,
  }) async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => FixedContext(tObserver)),
      observerSelectionProvider.overrideWith((Ref ref) async => ObserverSelection(
            context: tObserver,
            night: night ?? tNight,
            elevation: elevationKnown
                ? const DataEnvelope<ObserverElevation>(
                    availability: Availability.available,
                    payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))
                : null,
          )),
      visibilityProvider.overrideWith((Ref ref) => FixedVisibility(zone ?? zoneAt(tPlace))),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => supported ?? tWindow),
      observerClockProvider.overrideWithValue(() => clock ?? DateTime.utc(2026, 10, 11, 21)),
      astronomyProvider.overrideWith(FixedAstronomy.new),
      observingEphemerisProvider.overrideWithValue(FakeEphemeris()),
    ]);
    addTearDown(container.dispose);
    await container.read(astrContextProvider.future);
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
        visibilityIndex: 1, brightnessRatio: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');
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

  test('a zone settled for another place is pending, never this place\'s guidance', () async {
    final CurrentInput<SkyVerdict> result = await verdict(zone: zoneAt(tOther));
    expect(result.isLoading, isTrue);
    expect(result.value, isNull);
  });

  test('polar day has no night and no verdict', () async {
    final CurrentInput<SkyVerdict> result = await verdict(
        night: NoNight(civilDate: DateTime(2026, 6, 21), frameStart: DateTime.utc(2026, 6, 21, 11), frameEnd: DateTime.utc(2026, 6, 22, 11)));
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
}
