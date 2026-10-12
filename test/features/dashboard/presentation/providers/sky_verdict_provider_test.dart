// skyVerdictProvider gathers real inputs for the sky model and reports gaps
// and staleness through the envelope (docs/next-steps.md B1).
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/models/sky_state.dart';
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

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0);
  final NightInterval tNight = NightInterval(
      civilDate: DateTime(2026, 10, 11), frameStart: DateTime.utc(2026, 10, 11, 11), frameEnd: DateTime.utc(2026, 10, 12, 11),
      start: DateTime.utc(2026, 10, 11, 18), end: DateTime.utc(2026, 10, 12, 6), hasSunset: true, hasSunrise: true);
  const LightPollution tDark = LightPollution(
      visibilityIndex: 1, brightnessRatio: 0.05, mpsas: 21.9, source: LightPollutionSource.precise, zone: '1');
  const Provenance tProv = Provenance(provider: 'open-meteo', schemaVersion: 1);

  /// [phase] shifts the hour marks off the UTC hour, as Open-Meteo's local hours are in UTC+5:30;
  /// [count] hours from 17:00 UTC (plus [phase]).
  DataEnvelope<WeatherForecast> weather({
    double cloud = 5,
    Availability availability = Availability.available,
    Duration phase = Duration.zero,
    int count = 14,
  }) =>
      DataEnvelope<WeatherForecast>(
        availability: availability,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <HourlyForecast>[
            for (int i = 0; i < count; i++)
              HourlyForecast(
                time: DateTime.utc(2026, 10, 11, 17).add(phase).add(Duration(hours: i)),
                cloudCover: cloud, temperatureC: 10, humidity: 50, windSpeedKph: 5, seeingScore: 5, seeingLabel: 'Good'),
          ],
        ),
        provenance: tProv,
      );

  Future<DataEnvelope<SkyVerdict>> verdict({
    ObservingNight? night,
    VisibilityState? zone,
    DataEnvelope<WeatherForecast>? forecast,
    bool elevationKnown = true,
  }) async {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      observerSelectionProvider.overrideWith((Ref ref) async => ObserverSelection(
            context: AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: tPlace),
            night: night ?? tNight,
            elevation: elevationKnown
                ? const DataEnvelope<ObserverElevation>(
                    availability: Availability.available,
                    payload: ObserverElevation(metres: 30, source: ElevationSource.weatherGrid, provenance: tProv))
                : null,
          )),
      visibilityProvider.overrideWith((Ref ref) => FixedVisibility(
          zone ?? const VisibilityState(lightPollution: tDark, availability: Availability.available))),
      weatherForecastProvider.overrideWith((Ref ref) async => forecast ?? weather()),
      astronomyProvider.overrideWith(FixedAstronomy.new),
      observingEphemerisProvider.overrideWithValue(FakeEphemeris()),
    ]);
    addTearDown(container.dispose);
    return container.read(skyVerdictProvider.future);
  }

  test('real inputs give a state, a window and a cause', () async {
    final DataEnvelope<SkyVerdict> result = await verdict();
    expect(result.availability, Availability.available);
    expect(result.payload!.state, SkyState.milkyWayVisible);
    expect(result.payload!.windowStart, DateTime.utc(2026, 10, 11, 20));
    expect(result.payload!.darkHours, 8);
  });

  test('a forecast on half-hour UTC marks still covers the night', () async {
    // India (UTC+5:30): Open-Meteo's local hours fall at :30 UTC.
    final DataEnvelope<SkyVerdict> result = await verdict(forecast: weather(phase: const Duration(minutes: 30)));
    expect(result.payload, isNotNull, reason: result.message);
    expect(result.payload!.state, SkyState.milkyWayVisible);
  });

  test('a forecast that stops before sunrise withholds the verdict', () async {
    final DataEnvelope<SkyVerdict> result = await verdict(forecast: weather(count: 6));
    expect(result.payload, isNull);
    expect(result.message, 'Weather does not cover tonight');
  });

  test('missing zone coverage withholds the verdict', () async {
    final DataEnvelope<SkyVerdict> result = await verdict(
        zone: VisibilityState(lightPollution: LightPollution.unknown(), availability: Availability.missingCoverage));
    expect(result.availability, Availability.missingCoverage);
    expect(result.payload, isNull);
  });

  test('a weather failure withholds the verdict with its reason', () async {
    final DataEnvelope<SkyVerdict> result =
        await verdict(forecast: const DataEnvelope<WeatherForecast>.failed(FailureReason.offline));
    expect(result.payload, isNull);
    expect(result.reason, FailureReason.offline);
  });

  test('unknown elevation is reported as partial, not hidden', () async {
    final DataEnvelope<SkyVerdict> result = await verdict(elevationKnown: false);
    expect(result.availability, Availability.partial);
    expect(result.payload, isNotNull);
  });

  test('stale weather makes the verdict stale', () async {
    final DataEnvelope<SkyVerdict> result = await verdict(forecast: weather(availability: Availability.stale));
    expect(result.availability, Availability.stale);
  });

  test('polar day has no night and no verdict', () async {
    final DataEnvelope<SkyVerdict> result = await verdict(
        night: NoNight(civilDate: DateTime(2026, 6, 21), frameStart: DateTime.utc(2026, 6, 21, 11), frameEnd: DateTime.utc(2026, 6, 22, 11)));
    expect(result.payload!.hasAstronomicalNight, isFalse);
    expect(result.payload!.state, isNull);
  });
}
