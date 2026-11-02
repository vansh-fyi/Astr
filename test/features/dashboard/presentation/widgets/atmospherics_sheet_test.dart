// AtmosphericsSheet over the keyed inputs it shares with Home: the night,
// the Moon's curve, the day's events, the hour's weather, the weather hours,
// the prime view and the darkness each follow their own identity, so an open
// sheet never shows one place's values under another. Weather is optional to
// the astronomy: an outage keeps the events and the night's curves, and
// explains itself locally with Retry. No night, a failed night and a pending
// night stay distinct.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/atmospherics_sheet.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_graph.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'conditions_card_test.dart' show ControlledSky, ControlledWeather, FailingWeather, FixedObserver;

const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

/// The Moon's phase and position. [moonMissing] withholds the Moon's position.
class SheetEngine extends Fake implements IAstroEngine {
  SheetEngine({this.moonMissing = false});
  final bool moonMissing;

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async =>
      const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.5, phaseAngle: 90));

  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async {
    if (body == CelestialBody.moon && moonMissing) {
      return const Left<Failure, CelestialPosition>(CalculationFailure('no moon position'));
    }
    return Right<Failure, CelestialPosition>(CelestialPosition(
        body: body,
        name: body.name,
        time: time,
        altitude: body == CelestialBody.moon ? 30 : -20,
        azimuth: 0,
        distance: 1,
        magnitude: 0));
  }
}

class _NoService extends Mock implements ILightPollutionService {}

/// A measured zone for one place only.
class ZoneFor extends VisibilityNotifier {
  ZoneFor(GeoLocation place) : super(_NoService()) {
    state = VisibilityState(
        lightPollution: const LightPollution(
            visibilityIndex: 4, brightnessRatio: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
        availability: Availability.available,
        location: place);
  }
}

/// A night that is missing, failing or never answered; events still work.
class NightSky extends ControlledSky {
  NightSky(this.mode);
  final String mode;

  @override
  Future<ObservingNight> getObservingNight({required DateTime instant, required double lat, required double long}) {
    final DateTime d = instant.toUtc();
    return switch (mode) {
      'none' => Future<ObservingNight>.value(NoNight(
          civilDate: DateTime(d.year, d.month, d.day),
          frameStart: DateTime.utc(d.year, d.month, d.day, 12),
          frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 12))),
      'failed' => Future<ObservingNight>.error(StateError('night unavailable')),
      _ => Completer<ObservingNight>().future,
    };
  }
}

/// The selected place's weather hours on demand, one reply per latitude.
class Forecasts {
  final Map<double, Completer<DataEnvelope<WeatherForecast>>> requests =
      <double, Completer<DataEnvelope<WeatherForecast>>>{};

  Future<DataEnvelope<WeatherForecast>> forPlace(double latitude) =>
      (requests[latitude] ??= Completer<DataEnvelope<WeatherForecast>>()).future;

  void reply(GeoLocation place, {double cloud = 40}) => requests[place.latitude]!.complete(
        DataEnvelope<WeatherForecast>(
          availability: Availability.available,
          payload: WeatherForecast(
            hours: <HourlyForecast>[
              for (int h = 0; h <= 14; h++)
                HourlyForecast(
                    time: DateTime.utc(2025, 1, 1, 18).add(Duration(hours: h)),
                    cloudCover: cloud,
                    temperatureC: 15,
                    humidity: 60,
                    windSpeedKph: 5,
                    seeingScore: 8,
                    seeingLabel: 'Good'),
            ],
            grid: WeatherGrid(latitude: place.latitude, longitude: place.longitude),
          ),
        ),
      );

  void fail(GeoLocation place) => requests[place.latitude]!
      .complete(const DataEnvelope<WeatherForecast>.failed(FailureReason.offline, message: 'offline'));
}

const Weather goodWeather =
    Weather(cloudCover: 10, temperatureC: 15, humidity: 60, windSpeedKph: 5, seeingScore: 8, seeingLabel: 'Good');

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late FixedObserver observer;
  late Forecasts forecasts;

  Future<void> pumpSheet(
    WidgetTester tester, {
    ControlledSky? sky,
    AsyncNotifier<Weather> Function()? weather,
    IAstroEngine? engine,
  }) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    observer = FixedObserver(london);
    forecasts = Forecasts();
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => observer),
        observingEphemerisProvider.overrideWithValue(sky ?? ControlledSky()),
        astroEngineProvider.overrideWithValue(engine ?? SheetEngine()),
        visibilityProvider.overrideWith((Ref ref) => ZoneFor(london)),
        weatherProvider.overrideWith(weather as WeatherNotifier Function()? ?? ControlledWeather.new),
        weatherForecastProvider.overrideWith((Ref ref) async {
          final GeoLocation place = (await ref.watch(astrContextProvider.future)).location;
          return forecasts.forPlace(place.latitude);
        }),
      ],
      child: const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true), child: Scaffold(body: AtmosphericsSheet())),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  List<AstrTimeCell> timeCells(WidgetTester tester) =>
      tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).toList();

  AstrReadout readout(WidgetTester tester, String label) => tester
      .widgetList<AstrReadout>(find.byType(AstrReadout))
      .firstWhere((AstrReadout r) => r.label == label);

  testWidgets('an open sheet drops the previous place in its first frame and rejects the late reply',
      (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    late ControlledWeather weather;
    await pumpSheet(tester, sky: sky, weather: () => weather = ControlledWeather());
    forecasts.reply(london);
    await settle(tester);

    // London's events in London's time: 06:00 and 18:00 UTC in January.
    expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['06:00', '18:00', '06:00', '18:00']);
    expect(timeCells(tester).every((AstrTimeCell c) => c.state == AstrDataState.data), isTrue);
    expect(find.byType(ConditionsGraph), findsOneWidget);
    expect(find.byType(AstrHourlyList), findsOneWidget);
    // London's weather hour is still on its way.
    expect(readout(tester, 'SEEING').state, AstrDataState.loading);

    sky.hold[delhi.latitude] = Completer<void>();
    observer.select(delhi);
    await tester.pump();

    // First frame for Delhi: nothing of London's remains.
    expect(timeCells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
    expect(find.byType(ConditionsGraph), findsNothing);
    expect(find.text('Reading the night'), findsOneWidget);
    expect(find.byType(AstrHourlyList), findsNothing);
    for (final String label in <String>['SEEING', 'DARKNESS', 'HUMIDITY', 'TEMP']) {
      expect(readout(tester, label).state, AstrDataState.loading, reason: label);
    }

    // London's late weather reply is rejected.
    weather.requests[london.latitude]!.complete(goodWeather);
    await settle(tester);
    expect(readout(tester, 'SEEING').state, AstrDataState.loading);
    expect(find.text('8'), findsNothing);

    // Delhi's own answers arrive region by region, in Delhi's time (UTC+5:30).
    sky.release(delhi.latitude);
    await settle(tester);
    expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['11:30', '23:30', '11:30', '23:30']);
    expect(find.byType(AstrHourlyList), findsNothing);
    weather.requests[delhi.latitude]!.complete(goodWeather);
    forecasts.reply(delhi);
    await settle(tester);
    expect(readout(tester, 'SEEING').value, '8');
    expect(find.byType(AstrHourlyList), findsOneWidget);
    // Delhi has no measured zone here: darkness waits for it.
    expect(readout(tester, 'DARKNESS').state, AstrDataState.loading);
  });

  testWidgets('a weather outage keeps the astronomy, the graph and a local Retry', (WidgetTester tester) async {
    await pumpSheet(tester, weather: FailingWeather.new);
    forecasts.fail(london);
    await settle(tester);

    expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['06:00', '18:00', '06:00', '18:00']);
    expect(find.byType(ConditionsGraph), findsOneWidget);
    // The readouts stay: darkness does not depend on the weather.
    expect(find.ancestor(of: find.text('DARKNESS'), matching: find.byType(AstrReadout)), findsOneWidget);
    expect(readout(tester, 'DARKNESS').state, AstrDataState.data);
    for (final String label in <String>['SEEING', 'HUMIDITY', 'TEMP']) {
      expect(readout(tester, label).state, AstrDataState.unavailable, reason: label);
    }
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Hourly forecast unavailable'), findsOneWidget);
  });

  testWidgets('no night, a failed night and a pending night stay distinct', (WidgetTester tester) async {
    const String noNight = 'The Sun does not set on this date.';
    final Map<String, String> expected = <String, String>{
      'none': noNight,
      'failed': 'Night unavailable',
      'pending': 'Reading the night',
    };
    for (final MapEntry<String, String> mode in expected.entries) {
      await pumpSheet(tester, sky: NightSky(mode.key), weather: () => ControlledWeather());
      await settle(tester);
      for (final String text in expected.values) {
        expect(find.text(text), text == mode.value ? findsOneWidget : findsNothing, reason: '${mode.key}: $text');
      }
      expect(find.byType(ConditionsGraph), findsNothing);
      // The day's events do not depend on the night.
      expect(timeCells(tester).first.time, '06:00', reason: mode.key);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('darkness without the Moon position is unavailable, never a moonless sky',
      (WidgetTester tester) async {
    await pumpSheet(tester, engine: SheetEngine(moonMissing: true));
    await settle(tester);
    final AstrReadout darkness = readout(tester, 'DARKNESS');
    expect(darkness.state, AstrDataState.unavailable);
    expect(darkness.value, isNull);
  });

  testWidgets('Seeing is named in words, without a score colour', (WidgetTester tester) async {
    late ControlledWeather weather;
    await pumpSheet(tester, weather: () => weather = ControlledWeather());
    weather.requests[london.latitude]!.complete(
        const Weather(cloudCover: 0, temperatureC: 15, humidity: 60, windSpeedKph: 5, seeingScore: 9, seeingLabel: 'Excellent'));
    forecasts.reply(london);
    await settle(tester);
    expect(readout(tester, 'SEEING').value, '9');
    expect(find.text('15°C'), findsOneWidget);
    final Text label = tester.widget<Text>(find.descendant(
        of: find.ancestor(of: find.text('SEEING'), matching: find.byType(AstrReadout)),
        matching: find.text('Excellent')));
    // Quality is expressed in words and meter length.
    expect(label.style?.color, AstrRoles.muted);
    expect(find.byType(AstrStatus), findsNothing);
  });
}
