// AtmosphericsSheet over the keyed inputs it shares with Home: the night,
// the Moon's curve, the day's events, the hour's weather, the weather hours,
// the prime view and the darkness each follow their own identity, so an open
// sheet never shows one place's values under another. Weather is optional to
// the astronomy: an outage keeps the events and the night's curves, and
// explains itself locally with Retry. No night, a failed night and a pending
// night stay distinct. The readouts are VISIBILITY (the zone), DARKNESS,
// HUMIDITY and TEMP; the hourly rows list the night only.
//
// Phase 11 (D-03, D-04, D-07, D-10, D-13): the graph's night, the Moon's
// geometric curve and its certified rise markers are typed outcomes of the
// qualified boundary, each its own layer. A pending, unsupported or
// indeterminate rise leaves the curve, the axes, the sibling event and the
// weather; the night's own outcomes are local statuses with Retry only for a
// recoverable failure. The four cells are the typed day (AstrEventTimes).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/repositories/cached_air_quality_repository.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/space_weather_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/air_quality_words.dart';
import 'package:astr/features/dashboard/presentation/widgets/atmospherics_sheet.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_graph.dart';
import 'package:astr/features/dashboard/presentation/widgets/hourly_forecast_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'conditions_card_test.dart' show ControlledSky, ControlledWeather, FailingWeather, FixedObserver;

const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

/// The Moon's phase and position, on the coordinate-only and the shared-site
/// seams. [moonMissing] withholds the Moon's position.
class SheetEngine extends Fake implements IAstroEngine, IQualifiedAstroEngine {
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

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite({
    required CelestialBody body,
    required DateTime time,
    required AstronomyObserverSite site,
  }) =>
      getPosition(body: body, time: time, latitude: site.latitudeDegrees, longitude: site.longitudeDegrees);
}

class _NoService extends Mock implements ILightPollutionService {}

class _MockAirQualityRepository extends Mock implements CachedAirQualityRepository {}

/// A measured zone for one place only.
class ZoneFor extends VisibilityNotifier {
  ZoneFor(GeoLocation place) : super(_NoService()) {
    state = VisibilityState(
        lightPollution: const LightPollution(
            visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
        availability: Availability.available,
        location: place);
  }
}

const AstronomyProvenance scriptedProvenance = AstronomyProvenance(
    kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

/// The scripted night of [ControlledSky]: 18:00 to 06:00 UTC from the selected date.
NightInterval scriptedNight(DateTime instant) {
  final DateTime d = instant.toUtc();
  final DateTime start = DateTime.utc(d.year, d.month, d.day, 18);
  return NightInterval(
      civilDate: DateTime(d.year, d.month, d.day),
      frameStart: DateTime.utc(d.year, d.month, d.day, 12),
      frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 12),
      start: start,
      end: start.add(const Duration(hours: 12)),
      hasSunset: true,
      hasSunrise: true);
}

/// A polar-day frame: the Sun does not set.
AstronomyOutcome<ObservingNight> polarDay(DateTime d) => AstronomyComputed<ObservingNight>(
    NoNight(
        civilDate: DateTime(d.year, d.month, d.day),
        frameStart: DateTime.utc(d.year, d.month, d.day, 12),
        frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 12)),
    scriptedProvenance);

/// One typed Moon day starting at [day] (UTC midnight, London in January).
AstronomyOutcome<DailyAstronomyEvents> moonDay(DateTime day, {required AstronomyEventSlot rise, required AstronomyEventSlot set}) {
  List<AstronomyCrossing> of(AstronomyEventSlot slot) =>
      slot is AstronomyEventCrossings ? slot.crossings : const <AstronomyCrossing>[];
  return AstronomyComputed<DailyAstronomyEvents>(
      DailyAstronomyEvents(
          startUtc: day,
          endUtc: day.add(const Duration(days: 1)),
          crossings: <AstronomyCrossing>[...of(rise), ...of(set)]
            ..sort((AstronomyCrossing a, AstronomyCrossing b) => a.utc.compareTo(b.utc)),
          rise: rise,
          set: set),
      scriptedProvenance);
}

AstronomyEventCrossings rises(List<DateTime> times) => AstronomyEventCrossings(
    <AstronomyCrossing>[for (final DateTime t in times) AstronomyCrossing(AstronomyCrossingKind.rise, t)]);
AstronomyEventCrossings sets(List<DateTime> times) => AstronomyEventCrossings(
    <AstronomyCrossing>[for (final DateTime t in times) AstronomyCrossing(AstronomyCrossingKind.set, t)]);

/// The Moon's scripted geometric altitude over the night: below the horizon
/// until 21:30 UTC, where it is -0.8°, its standard rise, then climbing.
double scriptedMoonAltitude(DateTime t) {
  final int m = t.toUtc().hour * 60 + t.toUtc().minute;
  final int since = (m - 21 * 60 - 30 + 1440) % 1440;
  if (since > 9 * 60) return -20;
  return since == 0 ? -0.8 : since / 6;
}

/// The sheet's typed sky over [ControlledSky]: the graph's night ([night]
/// replaces the scripted one), the Moon's geometric curve ([curve] replaces
/// it) and the Moon's typed days by UTC day of the month ([moonDays], which
/// also feed the time cells). [nightGate] holds the next typed nights and
/// [moonGate] the scripted Moon days, so a pending layer can be shown. A place
/// in [hold] waits for its release, as in [ControlledSky].
class PlotSky extends ControlledSky {
  PlotSky({this.night});
  AstronomyOutcome<ObservingNight>? night;
  AstronomyOutcome<AstronomyTrajectory>? curve;
  final Map<int, AstronomyOutcome<DailyAstronomyEvents>> moonDays = <int, AstronomyOutcome<DailyAstronomyEvents>>{};
  Completer<void>? nightGate;
  Completer<void>? moonGate;

  /// A night outcome for one selected UTC day of the month, before [night].
  final Map<int, AstronomyOutcome<ObservingNight>> nightsByDay = <int, AstronomyOutcome<ObservingNight>>{};

  /// Holds the typed night of one selected UTC day of the month until completed.
  final Map<int, Completer<void>> nightHolds = <int, Completer<void>>{};
  bool nightNeverAnswers = false;
  int plotNightCalls = 0;
  int curveCalls = 0;

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite(
      {required DateTime civilDate, required AstronomyObserverSite site}) async {
    plotNightCalls++;
    final Completer<void>? held = hold[site.latitudeDegrees];
    if (held != null) await held.future;
    final Completer<void>? gate = nightGate;
    if (gate != null) await gate.future;
    if (nightNeverAnswers) await Completer<void>().future;
    final Completer<void>? dayHold = nightHolds[civilDate.toUtc().day];
    if (dayHold != null) await dayHold.future;
    return nightsByDay[civilDate.toUtc().day] ??
        night ??
        AstronomyComputed<ObservingNight>(scriptedNight(civilDate), scriptedProvenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory(
      {required CelestialBody body,
      required DateTime start,
      required DateTime end,
      required AstronomyObserverSite site}) async {
    curveCalls++;
    return curve ??
        AstronomyComputed<AstronomyTrajectory>(
            AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: <AstronomyAltitudeSample>[
              for (DateTime t = start; !t.isAfter(end); t = t.add(const Duration(minutes: 15)))
                (utc: t, altitudeDegrees: scriptedMoonAltitude(t)),
            ]),
            scriptedProvenance);
  }

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents(
      {required CelestialBody body, required DateTime instant, required AstronomyObserverSite site}) async {
    final AstronomyOutcome<DailyAstronomyEvents>? scripted =
        body == CelestialBody.moon ? moonDays[instant.toUtc().day] : null;
    if (scripted == null) return super.dailyEvents(body: body, instant: instant, site: site);
    final Completer<void>? gate = moonGate;
    if (gate != null) await gate.future;
    return scripted;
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  setUpAll(() async {
    tz_data.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });

  late FixedObserver observer;
  late Forecasts forecasts;

  Future<void> pumpSheet(
    WidgetTester tester, {
    ControlledSky? sky,
    AsyncNotifier<Weather> Function()? weather,
    SheetEngine? engine,
    VisibilityNotifier Function()? zone,
    DateTime? now,
    DateTime? date,
    double textScale = 1,
    JplObservingEphemeris? adapter,
    CurrentInput<AirQualityReading>? aq,
    int defaultedHours = 0,
    DateTime? firstDefaulted,
    bool airglowEstimated = false,
    Future<bool> Function(Uri)? opener,
    bool realAirQuality = false,
    List<Override> extra = const <Override>[],
    Size? size,
    GlobalKey? frame,
    bool red = false,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size ?? const Size(1200, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    observer = date == null ? FixedObserver(london) : FixedObserver(london, date: date, current: false);
    forecasts = Forecasts();
    final ControlledSky typed = sky ?? PlotSky();
    final SheetEngine positions = engine ?? SheetEngine();
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => observer),
        // This harness isolates the other readouts. The aurora tracer uses the real
        // eligibility provider with Tromso, Mumbai and Denpasar.
        auroraEligibleProvider.overrideWithValue(false),
        qualifiedObservingEphemerisProvider.overrideWithValue(adapter ?? typed),
        if (now != null) observerClockProvider.overrideWithValue(() => now),
        astroEngineProvider.overrideWithValue(positions),
        qualifiedAstroEngineProvider.overrideWithValue(positions),
        visibilityProvider.overrideWith((Ref ref) => zone?.call() ?? ZoneFor(london)),
        weatherProvider.overrideWith(weather as WeatherNotifier Function()? ?? ControlledWeather.new),
        // Air quality is its own keyed input; without a value it is pending, so the sheet
        // never reaches for the Hive box, and the verdict only tells how many hours defaulted.
        if (!realAirQuality) ...<Override>[
          airQualityInputStateProvider.overrideWithValue(aq ?? const CurrentInput<AirQualityReading>.pending(null)),
          airQualityInputResultProvider.overrideWith(
              (Ref ref) async => aq ?? const CurrentInput<AirQualityReading>.pending(null)),
        ],
        skyVerdictStateProvider.overrideWithValue(CurrentInput<SkyVerdict>.ready(
            null,
            SkyVerdict(
                state: null,
                cause: null,
                windowStart: null,
                windowEnd: null,
                now: null,
                darkHours: 8,
                moonUpHours: 3,
                aerosolDefaultedHours: defaultedHours,
                firstAerosolDefaulted: firstDefaulted,
                airglowEstimated: airglowEstimated))),
        ...extra,
        weatherForecastProvider.overrideWith((Ref ref) async {
          final GeoLocation place = (await ref.watch(astrContextProvider.future)).location;
          return forecasts.forPlace(place.latitude);
        }),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(textScale)),
            child: frame == null
                ? Scaffold(body: AtmosphericsSheet(openLink: opener ?? (Uri _) async => true))
                : RepaintBoundary(
                    key: frame,
                    child: RedModeOverlay(
                        enabled: red,
                        child: Scaffold(body: AtmosphericsSheet(openLink: opener ?? (Uri _) async => true))))),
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
    final PlotSky sky = PlotSky();
    late ControlledWeather weather;
    await pumpSheet(tester, sky: sky, weather: () => weather = ControlledWeather());
    forecasts.reply(london);
    await settle(tester);

    // London's events in London's time: 06:00 and 18:00 UTC in January.
    expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['06:00', '18:00', '06:00', '18:00']);
    expect(timeCells(tester).every((AstrTimeCell c) => c.state == AstrDataState.data), isTrue);
    expect(find.byType(ConditionsGraph), findsOneWidget);
    expect(find.byType(AstrHourlyList), findsOneWidget);
    // London's weather hour is still on its way; its zone is measured.
    expect(readout(tester, 'HUMIDITY').state, AstrDataState.loading);
    expect(readout(tester, 'TEMP').state, AstrDataState.loading);
    expect(readout(tester, 'VISIBILITY').state, AstrDataState.data);

    sky.hold[delhi.latitude] = Completer<void>();
    observer.select(delhi);
    await tester.pump();

    // First frame for Delhi: nothing of London's remains.
    expect(timeCells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
    expect(find.byType(ConditionsGraph), findsNothing);
    expect(find.byType(AstrGraphEmpty), findsOneWidget);
    expect(find.text('Loading…'), findsOneWidget);
    expect(find.byType(AstrHourlyList), findsNothing);
    // The zone in hand is London's, so Delhi's Visibility waits like the rest.
    for (final String label in <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP']) {
      expect(readout(tester, label).state, AstrDataState.loading, reason: label);
    }

    // London's late weather reply is rejected.
    weather.requests[london.latitude]!.complete(goodWeather);
    await settle(tester);
    expect(readout(tester, 'TEMP').state, AstrDataState.loading);
    expect(find.text('15°C'), findsNothing);

    // Delhi's own answers arrive region by region, in Delhi's time (UTC+5:30).
    sky.release(delhi.latitude);
    await settle(tester);
    expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['11:30', '23:30', '11:30', '23:30']);
    expect(find.byType(AstrHourlyList), findsNothing);
    weather.requests[delhi.latitude]!.complete(goodWeather);
    forecasts.reply(delhi);
    await settle(tester);
    expect(readout(tester, 'TEMP').value, '15°C');
    expect(find.byType(AstrHourlyList), findsOneWidget);
    // Delhi has no measured zone here: darkness and Visibility wait for it.
    expect(readout(tester, 'DARKNESS').state, AstrDataState.loading);
    expect(readout(tester, 'VISIBILITY').state, AstrDataState.loading);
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
    // Visibility depends on the zone, not on the weather.
    expect(readout(tester, 'VISIBILITY').state, AstrDataState.data);
    expect(readout(tester, 'VISIBILITY').badge, 'Zone 4');
    for (final String label in <String>['HUMIDITY', 'TEMP']) {
      expect(readout(tester, label).state, AstrDataState.unavailable, reason: label);
    }
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Hourly forecast unavailable'), findsOneWidget);
  });

  testWidgets('no night, a failed night and a pending night stay distinct', (WidgetTester tester) async {
    const String noNight = 'No night on this date';
    final Map<String, String> expected = <String, String>{
      'none': noNight,
      'failed': 'Not available',
      'pending': 'Loading…',
    };
    for (final MapEntry<String, String> mode in expected.entries) {
      final PlotSky sky = PlotSky(
          night: switch (mode.key) {
        'none' => polarDay(DateTime.utc(2025)),
        'failed' => const AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false),
        _ => null,
      })
        ..nightNeverAnswers = mode.key == 'pending';
      await pumpSheet(tester, sky: sky, weather: ControlledWeather.new);
      await settle(tester);
      for (final String text in expected.values) {
        expect(find.text(text), text == mode.value ? findsOneWidget : findsNothing, reason: '${mode.key}: $text');
      }
      expect(find.byType(ConditionsGraph), findsNothing);
      // The frame keeps its empty plot; the spinner only while loading.
      expect(find.byType(AstrGraphEmpty), findsOneWidget);
      expect(tester.widget<AstrGraphEmpty>(find.byType(AstrGraphEmpty)).loading, mode.key == 'pending');
      expect(find.descendant(of: find.byType(AstrGraphFrame), matching: find.byType(AstrStatus)), findsNothing);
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

  testWidgets('seeing is no readout now: it is the label word in the hourly rows', (WidgetTester tester) async {
    late ControlledWeather weather;
    await pumpSheet(tester, weather: () => weather = ControlledWeather());
    weather.requests[london.latitude]!.complete(
        const Weather(cloudCover: 0, temperatureC: 15, humidity: 60, windSpeedKph: 5, seeingScore: 9, seeingLabel: 'Excellent'));
    forecasts.reply(london);
    await settle(tester);
    // SEEING is still the hourly list's column title, but no readout carries it.
    expect(find.descendant(of: find.byType(AstrReadout), matching: find.text('SEEING')), findsNothing);
    // The four weather and zone readouts come first; AIR QUALITY and HAZE follow them (Phase 13).
    expect(
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label),
        <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE']);
    expect(find.text('15°C'), findsOneWidget);
    // The rows name seeing in words, one per night hour.
    final List<AstrHour> hours = tester.widget<AstrHourlyList>(find.byType(AstrHourlyList)).hours;
    expect(hours, isNotEmpty);
    expect(hours.every((AstrHour h) => h.seeing == 'Good'), isTrue);
    expect(find.text('Good'), findsNWidgets(hours.length));
    expect(find.byType(AstrStatus), findsNothing);
  });

  group('the Visibility readout', () {
    testWidgets('shows the zone badge, the sky label, the sky brightness in MPSAS and the rating bars',
        (WidgetTester tester) async {
      await pumpSheet(tester);
      forecasts.reply(london);
      await settle(tester);
      final AstrReadout visibility = readout(tester, 'VISIBILITY');
      expect(visibility.state, AstrDataState.data);
      expect(visibility.badge, 'Zone 4');
      expect(visibility.value, AstrVisibilityCard.skyLabel(4));
      expect(visibility.detail, matches(RegExp(r'^\d+\.\d{2} MPSAS$')));
      expect(visibility.detail, '21.30 MPSAS');
      expect(visibility.bars, AstrVisibilityCard.activeBars(4));
    });

    testWidgets('is loading while the zone for the place is pending', (WidgetTester tester) async {
      await pumpSheet(tester, zone: () => VisibilityNotifier(_NoService()));
      forecasts.reply(london);
      await settle(tester);
      final AstrReadout visibility = readout(tester, 'VISIBILITY');
      expect(visibility.state, AstrDataState.loading);
      expect(visibility.value, isNull);
      expect(visibility.badge, isNull);
    });

    testWidgets('is unavailable with No zone data when no usable zone exists', (WidgetTester tester) async {
      await pumpSheet(
          tester,
          zone: () => _FixedZone(VisibilityState(
              lightPollution: LightPollution.unknown(), availability: Availability.missingCoverage, location: london)));
      forecasts.reply(london);
      await settle(tester);
      final AstrReadout visibility = readout(tester, 'VISIBILITY');
      expect(visibility.state, AstrDataState.unavailable);
      expect(visibility.detail, 'No zone data');
      expect(visibility.badge, isNull);
      expect(visibility.bars, isNull);
    });
  });

  testWidgets('no header sits over the four time cells', (WidgetTester tester) async {
    await pumpSheet(tester);
    forecasts.reply(london);
    await settle(tester);
    expect(find.text('RISE AND SET'), findsNothing);
    expect(timeCells(tester).map((AstrTimeCell c) => c.label), <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']);
  });

  testWidgets('the Refresh tile is space grey, has no hit target around it and sits f3 from Close',
      (WidgetTester tester) async {
    await pumpSheet(tester);
    forecasts.reply(london);
    await settle(tester);
    final Finder refresh = find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.label == 'Refresh');
    final Finder close = find.byWidgetPredicate((Widget w) => w is AstrGlassTile && w.label == 'Close');
    expect(refresh, findsOneWidget);
    expect(close, findsOneWidget);
    expect(tester.widget<AstrGlassTile>(refresh).tone, AstrTone.spaceGrey);
    expect(find.ancestor(of: refresh, matching: find.byType(AstrHitTarget)), findsNothing);
    expect(tester.getTopLeft(close).dx - tester.getTopRight(refresh).dx, AstrSpace.f3);
  });

  group('the graph keeps a valid curve apart from its markers (D-04, D-07)', () {
    final DateTime jan1 = DateTime.utc(2025);
    final DateTime jan2 = DateTime.utc(2025, 1, 2);
    final DateTime now = DateTime.utc(2025, 1, 1, 20);
    ConditionsGraph graph(WidgetTester tester) => tester.widget<ConditionsGraph>(find.byType(ConditionsGraph));
    Future<ControlledWeather> withWeather(WidgetTester tester, PlotSky sky) async {
      late ControlledWeather weather;
      await pumpSheet(tester, sky: sky, now: now, weather: () => weather = ControlledWeather());
      weather.requests[london.latitude]!.complete(goodWeather);
      forecasts.reply(london);
      await settle(tester);
      return weather;
    }

    testWidgets('a valid curve, the sibling moonset and the weather survive an unsupported and an indeterminate moonrise',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky();
      sky.moonDays[1] = moonDay(jan1,
          rise: const AstronomyEventIndeterminate(AstronomyEventUncertainty.insufficientExclusion),
          set: sets(<DateTime>[DateTime.utc(2025, 1, 1, 8, 2)]));
      sky.moonDays[2] = const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation);
      await withWeather(tester, sky);

      // The plot: the night's axes, the whole geometric curve, the cloud and
      // no marker, because neither date certified a rise.
      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(graph(tester).startTime, DateTime.utc(2025, 1, 1, 18));
      expect(graph(tester).endTime, DateTime.utc(2025, 1, 2, 6));
      expect(graph(tester).moonCurve, hasLength(49));
      expect(graph(tester).moonRises, isEmpty);
      expect(graph(tester).cloudCoverData, isNotEmpty);
      expect(find.byType(AstrStatus), findsNothing);
      // The sibling event keeps its time; the cells say why moonrise has none.
      expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String?>['06:00', '18:00', null, '08:02']);
      expect(find.text('Moonrise unavailable today'), findsOneWidget);
      // The cells cannot show the night's second date, so the graph's pill
      // names it; the selected date is not repeated there.
      expect(find.widgetWithText(AstrPill, 'Moonrise unavailable after midnight'), findsOneWidget);
      // The weather is its own input.
      expect(readout(tester, 'TEMP').value, '15°C');
      // An optional marker is never a reason for a Retry.
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('certified rises on both local dates are kept in order and only inside the night, and a rise below 0° keeps its time',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky();
      // A near-grazing pair: the Moon rises, sets and rises again in one night.
      sky.moonDays[1] = moonDay(jan1,
          rise: rises(<DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]), set: sets(<DateTime>[DateTime.utc(2025, 1, 1, 8, 2)]));
      sky.moonDays[2] = moonDay(jan2,
          rise: rises(<DateTime>[DateTime.utc(2025, 1, 2, 4, 50), DateTime.utc(2025, 1, 2, 6, 40)]),
          set: sets(<DateTime>[DateTime.utc(2025, 1, 2, 2, 10)]));
      await withWeather(tester, sky);

      expect(graph(tester).moonRises, <DateTime>[DateTime.utc(2025, 1, 1, 21, 30), DateTime.utc(2025, 1, 2, 4, 50)]);
      // The standard rise at 21:30 is -0.8° geometric: the curve keeps that
      // value (drawn on the baseline) and the marker keeps its own time.
      final GraphPoint atRise =
          graph(tester).moonCurve!.firstWhere((GraphPoint p) => p.time == DateTime.utc(2025, 1, 1, 21, 30));
      expect(atRise.value, -0.8);
      expect(graph(tester).moonCurve, hasLength(49));
      expect(timeCells(tester)[2].time, '21:30');
    });

    testWidgets('a pending marker leaves the plot drawn, and a late marker for a superseded place is dropped',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()..moonGate = Completer<void>();
      sky.moonDays[1] = moonDay(jan1,
          rise: rises(<DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]), set: sets(<DateTime>[DateTime.utc(2025, 1, 1, 8, 2)]));
      await withWeather(tester, sky);

      // The night and the curve are in; the Moon days are not.
      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(graph(tester).moonCurve, hasLength(49));
      expect(graph(tester).moonRises, isEmpty);
      expect(find.text('Loading…'), findsNothing);

      // A new place while London's markers are still on their way.
      sky.hold[delhi.latitude] = Completer<void>();
      observer.select(delhi);
      await tester.pump();
      expect(find.byType(ConditionsGraph), findsNothing);
      expect(find.text('Loading…'), findsOneWidget);
      // London's late markers arrive: nothing of London is drawn.
      sky.moonGate!.complete();
      await settle(tester);
      expect(find.byType(ConditionsGraph), findsNothing);

      // Delhi's own night, curve and marker.
      sky.release(delhi.latitude);
      await settle(tester);
      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(graph(tester).location, delhi);
      expect(graph(tester).moonRises, <DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]);
    });

    testWidgets('a missing Moon curve on a valid night keeps the axes, the cloud and the certified marker with one pill',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..curve = const AstronomyDateUnsupported<AstronomyTrajectory>(AstronomyCoverageLimit.kernel);
      sky.moonDays[1] = moonDay(jan1,
          rise: rises(<DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]), set: sets(<DateTime>[DateTime.utc(2025, 1, 1, 8, 2)]));
      await withWeather(tester, sky);

      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(graph(tester).moonCurve, isNull);
      expect(graph(tester).moonRises, <DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]);
      expect(graph(tester).cloudCoverData, isNotEmpty);
      expect(find.widgetWithText(AstrPill, 'Moon altitude not supported for this date'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a recoverable Moon curve failure retries the curve alone', (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..curve = AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.kernelLoad,
            recoverable: true, cause: StateError('kernel read'));
      await withWeather(tester, sky);
      expect(find.widgetWithText(AstrPill, 'Moon altitude unavailable'), findsOneWidget);
      final Finder retry = find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');
      expect(retry, findsOneWidget);

      final int nights = sky.plotNightCalls;
      final int events = sky.eventCalls;
      sky.curve = null;
      await tester.tap(retry);
      await settle(tester);
      expect(sky.plotNightCalls, nights);
      expect(sky.eventCalls, events);
      expect(graph(tester).moonCurve, hasLength(49));
      expect(find.text('Moon altitude unavailable'), findsNothing);
      expect(retry, findsNothing);
    });
  });

  group('the production adapter', () {
    // London, 17 January 2025: the night runs 16:23 to 07:55 UTC and the Moon
    // rises at 20:37:55 UTC, below 0° geometric at its standard altitude; it
    // sets at 09:46 UTC. The 15-minute curve samples fall at 20:23:50 and
    // 20:38:50, so a failed Moon geometry from 20:30 to 20:38 leaves the curve
    // whole and the rise between them uncertified.
    final DateTime selected = DateTime.utc(2025, 1, 17, 20);
    double tdb(DateTime t) => EphemerisTime.utcToTdbSeconds(t, LeapSeconds.at(t).offset);
    JplObservingEphemeris adapter({bool failRise = false}) => JplObservingEphemeris(
        loadKernel: () async => kernel,
        evaluateBody: (TopocentricFrame frame, int target) {
          if (failRise &&
              target == 301 &&
              frame.tdb >= tdb(DateTime.utc(2025, 1, 17, 20, 30)) &&
              frame.tdb <= tdb(DateTime.utc(2025, 1, 17, 20, 38))) {
            throw StateError('Geometry unavailable');
          }
          return frame.body(target);
        });
    ConditionsGraph graph(WidgetTester tester) => tester.widget<ConditionsGraph>(find.byType(ConditionsGraph));
    Future<void> pumpReal(WidgetTester tester, JplObservingEphemeris jpl) async {
      late ControlledWeather weather;
      await pumpSheet(tester, date: selected, adapter: jpl, weather: () => weather = ControlledWeather());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      for (int i = 0; i < 40 && find.byType(ConditionsGraph).evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      for (int i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      weather.requests[london.latitude]!.complete(goodWeather);
      forecasts.reply(london);
      await settle(tester);
    }

    testWidgets('a certified moonrise inside the night is drawn at its time on the geometric curve',
        (WidgetTester tester) async {
      await pumpReal(tester, adapter());
      expect(graph(tester).moonCurve, isNotEmpty);
      expect(graph(tester).moonRises, hasLength(1));
      final DateTime rise = graph(tester).moonRises.single;
      expect(rise.difference(DateTime.utc(2025, 1, 17, 20, 37, 56)).inSeconds.abs(), lessThan(2));
      // The next local date's rise, 21:49 on the 18th, is after the night.
      expect(rise.isAfter(graph(tester).startTime) && rise.isBefore(graph(tester).endTime), isTrue);
      expect(timeCells(tester)[2].time, '20:37');
    });

    testWidgets('an uncertified moonrise leaves the whole curve, the moonset and the weather', (WidgetTester tester) async {
      await pumpReal(tester, adapter(failRise: true));
      // The curve is a whole-night claim and none of its samples failed.
      final ConditionsGraph shown = graph(tester);
      expect(shown.moonCurve!.first.time.isAtSameMomentAs(shown.startTime), isTrue);
      expect(shown.moonCurve!.last.time.isAtSameMomentAs(shown.endTime), isTrue);
      expect(shown.moonRises, isEmpty);
      expect(find.descendant(of: find.byType(AstrGraphFrame), matching: find.byType(AstrStatus)), findsNothing);
      expect(timeCells(tester)[2].time, isNull);
      expect(timeCells(tester)[3].time, '09:46');
      expect(find.text('Moonrise unavailable on this date'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(readout(tester, 'TEMP').value, '15°C');
    });
  });

  group('one pill under the graph says what the cells cannot', () {
    final DateTime jan1 = DateTime.utc(2025);
    final AstronomyOutcome<DailyAstronomyEvents> unsettled =
        moonDay(jan1, rise: const AstronomyEventIndeterminate(AstronomyEventUncertainty.modelSensitivity), set: sets(<DateTime>[DateTime.utc(2025, 1, 1, 8, 2)]));
    Finder graphPill() => find.byWidgetPredicate((Widget w) => w is AstrPill && w.text.contains('Moon'));

    testWidgets('an uncertified rise on the selected date is left to the cells', (WidgetTester tester) async {
      final PlotSky sky = PlotSky();
      sky.moonDays[1] = unsettled;
      await pumpSheet(tester, sky: sky, now: DateTime.utc(2025, 1, 1, 20));
      forecasts.reply(london);
      await settle(tester);
      expect(find.text('Moonrise unavailable today'), findsOneWidget);
      expect(find.textContaining('midnight'), findsNothing);
      expect(graphPill(), findsOneWidget, reason: 'only the cells pill names the Moon');
    });

    testWidgets('after midnight the night began on the previous date: its uncertified rise is before midnight',
        (WidgetTester tester) async {
      // 02:00 on 2 January is still the night of 1 January; the cells show 2 January.
      final PlotSky sky = PlotSky(night: AstronomyComputed<ObservingNight>(scriptedNight(jan1), scriptedProvenance));
      sky.moonDays[1] = unsettled;
      await pumpSheet(tester, sky: sky, date: DateTime.utc(2025, 1, 2, 2), now: DateTime.utc(2025, 1, 2, 2));
      forecasts.reply(london);
      await settle(tester);
      expect(find.widgetWithText(AstrPill, 'Moonrise unavailable before midnight'), findsOneWidget);
      // The cells' own date, 2 January, certified its rise at 06:01.
      expect(timeCells(tester)[2].time, '06:01');
    });

    testWidgets('an incomplete day whose only certified rise is outside the night is not settled (WR-03)',
        (WidgetTester tester) async {
      // 2 January certified a rise at 14:00, after the night, but left part of
      // the day unresolved: it may hide an uncertified rise inside the night.
      final DateTime jan2 = DateTime.utc(2025, 1, 2);
      final DateTime afternoon = DateTime.utc(2025, 1, 2, 14);
      final DateTime morning = DateTime.utc(2025, 1, 2, 4);
      final PlotSky sky = PlotSky();
      sky.moonDays[2] = AstronomyComputed<DailyAstronomyEvents>(
          DailyAstronomyEvents(
              startUtc: jan2,
              endUtc: jan2.add(const Duration(days: 1)),
              crossings: <AstronomyCrossing>[
                AstronomyCrossing(AstronomyCrossingKind.set, morning),
                AstronomyCrossing(AstronomyCrossingKind.rise, afternoon),
              ],
              rise: rises(<DateTime>[afternoon]),
              set: sets(<DateTime>[morning]),
              limitation: const AstronomyEventIndeterminate(AstronomyEventUncertainty.modelSensitivity)),
          scriptedProvenance);
      await pumpSheet(tester, sky: sky, now: DateTime.utc(2025, 1, 1, 20));
      forecasts.reply(london);
      await settle(tester);
      expect(find.widgetWithText(AstrPill, 'Moonrise unavailable after midnight'), findsOneWidget);
    });

    testWidgets('a missing curve and a late uncertified rise share the one pill, joined with a middle dot',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..curve = AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.kernelLoad,
            recoverable: true, cause: StateError('kernel read'));
      sky.moonDays[2] = const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation);
      await pumpSheet(tester, sky: sky, now: DateTime.utc(2025, 1, 1, 20));
      forecasts.reply(london);
      await settle(tester);
      expect(find.widgetWithText(AstrPill, 'Moon altitude unavailable · Moonrise unavailable after midnight'), findsOneWidget);
      // One pill under the graph and one Retry, for the curve.
      expect(find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry'), findsOneWidget);
    });
  });

  group('a missing night keeps the empty frame and one pill (D-03, D-10, D-13)', () {
    final DateTime now = DateTime.utc(2025, 1, 1, 20);
    Finder retry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');
    final Map<String, (AstronomyOutcome<ObservingNight>, String, String, bool)> outcomes =
        <String, (AstronomyOutcome<ObservingNight>, String, String, bool)>{
      'polar day': (
        polarDay(DateTime.utc(2025)),
        'No night on this date',
        'No night on this date. The Sun does not set here on this date, so there is no night',
        false
      ),
      'unsupported date': (
        const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation),
        'Not supported',
        'Night not supported for this date',
        false
      ),
      'height required': (
        const AstronomyVerifiedHeightRequired<ObservingNight>(),
        'Needs verified height',
        'The night needs a verified observer height',
        false
      ),
      'failure': (
        const AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false),
        'Not available',
        'Night not available',
        false
      ),
      'recoverable failure': (
        AstronomyFailure<ObservingNight>(AstronomyFailureKind.kernelLoad, recoverable: true, cause: StateError('kernel read')),
        'Not available',
        'Night not available',
        true
      ),
    };
    for (final MapEntry<String, (AstronomyOutcome<ObservingNight>, String, String, bool)> o in outcomes.entries) {
      testWidgets('${o.key}: the empty plot, "${o.value.$2}" in the pill, ${o.value.$4 ? 'with' : 'without'} Retry, and the rest stays',
          (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        late ControlledWeather weather;
        await pumpSheet(tester, sky: PlotSky(night: o.value.$1), now: now, weather: () => weather = ControlledWeather());
        weather.requests[london.latitude]!.complete(goodWeather);
        forecasts.reply(london);
        await settle(tester);

        // The frame keeps its plot: the grid and --:-- slots, no spinner, no status.
        expect(find.byType(ConditionsGraph), findsNothing);
        expect(find.descendant(of: find.byType(AstrGraphFrame), matching: find.byType(AstrGraphEmpty)), findsOneWidget);
        expect(tester.widget<AstrGraphEmpty>(find.byType(AstrGraphEmpty)).loading, isFalse);
        expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
        expect(find.byType(AstrStatus), findsNothing);
        // One pill under the graph: short words shown, the full meaning heard.
        final Finder pill = find.widgetWithText(AstrPill, o.value.$2);
        expect(pill, findsOneWidget);
        expect(tester.widget<AstrPill>(pill).spoken, o.value.$3);
        expect(find.descendant(of: find.byType(AstrGraphFrame), matching: find.byType(AstrPill)), findsNothing);
        expect(find.bySemanticsLabel(RegExp(RegExp.escape(o.value.$3))), findsOneWidget);
        expect(retry(), o.value.$4 ? findsOneWidget : findsNothing);
        // The day's times, the weather and the zone do not depend on the night.
        expect(timeCells(tester).map((AstrTimeCell c) => c.time), <String>['06:00', '18:00', '06:00', '18:00']);
        expect(readout(tester, 'TEMP').value, '15°C');
        expect(readout(tester, 'VISIBILITY').state, AstrDataState.data);
        expect(observer.state.requireValue.selectedDate, DateTime.utc(2025, 1, 1, 20));
        semantics.dispose();
      });
    }

    testWidgets('loading: the empty plot with the spinner, and Loading… seen but announced once, by the spinner',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpSheet(tester, sky: PlotSky()..nightNeverAnswers = true, now: now);
      await settle(tester);
      expect(tester.widget<AstrGraphEmpty>(find.byType(AstrGraphEmpty)).loading, isTrue);
      expect(find.descendant(of: find.byType(AstrGraphEmpty), matching: find.byType(AstrSpinner)), findsOneWidget);
      expect(find.text('Loading…'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading…'), findsNothing);
      expect(retry(), findsNothing);
      semantics.dispose();
    });

    testWidgets('a recoverable failure: one Retry runs the night again, shows the Loading variant and recovers quietly',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky(
          night: AstronomyFailure<ObservingNight>(AstronomyFailureKind.kernelLoad,
              recoverable: true, cause: StateError('kernel read')));
      await pumpSheet(tester, sky: sky, now: now);
      forecasts.reply(london);
      await settle(tester);
      expect(retry(), findsOneWidget);

      final int nights = sky.plotNightCalls;
      final int events = sky.eventCalls;
      sky
        ..night = null
        ..nightGate = Completer<void>();
      await tester.tap(retry());
      await tester.pump();
      // While it runs the region is the night's Loading variant: the empty
      // plot with its spinner and the Loading… pill, and nothing to press.
      expect(tester.widget<AstrGraphEmpty>(find.byType(AstrGraphEmpty)).loading, isTrue);
      expect(find.widgetWithText(AstrPill, 'Loading…'), findsOneWidget);
      expect(find.widgetWithText(AstrPill, 'Not available'), findsNothing);
      expect(retry(), findsNothing, reason: 'nothing to press twice');
      expect(sky.plotNightCalls, nights + 1);

      sky.nightGate!.complete();
      await settle(tester);
      // The plot fills the frame and the pill goes; nothing announces success.
      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(find.byType(AstrGraphEmpty), findsNothing);
      expect(find.text('Not available'), findsNothing);
      expect(retry(), findsNothing);
      expect(sky.plotNightCalls, nights + 1);
      // Only the night's own operations ran again: the markers' two Moon
      // days, not the day's times.
      expect(sky.eventCalls, events + 2);
    });
  });

  group('night outcomes stay distinct through date changes (Task 2: D-03, D-13)', () {
    Finder retry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');

    testWidgets('supported no-night, an unsupported whole night and a recoverable failure differ on one open sheet; weather and the date stay',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..nightsByDay[1] = polarDay(DateTime.utc(2025))
        ..nightsByDay[2] = const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation)
        ..nightsByDay[3] = AstronomyFailure<ObservingNight>(AstronomyFailureKind.kernelLoad,
            recoverable: true, cause: StateError('kernel read'));
      late ControlledWeather weather;
      await pumpSheet(tester, sky: sky, weather: () => weather = ControlledWeather());
      weather.requests[london.latitude]!.complete(goodWeather);
      forecasts.reply(london);
      await settle(tester);

      final Map<int, (String, bool)> expected = <int, (String, bool)>{
        1: ('No night on this date', false),
        2: ('Not supported', false),
        3: ('Not available', true),
        4: ('', false),
      };
      for (final MapEntry<int, (String, bool)> day in expected.entries) {
        if (day.key > 1) {
          observer.selectDate(DateTime.utc(2025, 1, day.key, 20));
          await settle(tester);
        }
        final String reason = 'January ${day.key}';
        if (day.value.$1.isEmpty) {
          // A supported night: the graph, no night pill, no Retry.
          expect(find.byType(ConditionsGraph), findsOneWidget, reason: reason);
          expect(find.byType(AstrGraphEmpty), findsNothing, reason: reason);
        } else {
          expect(find.byType(AstrGraphEmpty), findsOneWidget, reason: reason);
          expect(find.widgetWithText(AstrPill, day.value.$1), findsOneWidget, reason: reason);
          for (final (String, bool) other in expected.values) {
            if (other.$1.isNotEmpty && other.$1 != day.value.$1) {
              expect(find.widgetWithText(AstrPill, other.$1), findsNothing, reason: '$reason: ${other.$1}');
            }
          }
        }
        expect(retry(), day.value.$2 ? findsOneWidget : findsNothing, reason: reason);
        // The weather, the zone and the hourly rows are their own inputs.
        expect(readout(tester, 'TEMP').value, '15°C', reason: reason);
        expect(readout(tester, 'VISIBILITY').state, AstrDataState.data, reason: reason);
        expect(find.byType(AstrHourlyList), findsOneWidget, reason: reason);
        // The selected date is the one chosen, and its cells are that date's.
        expect(observer.state.requireValue.selectedDate, DateTime.utc(2025, 1, day.key, 20), reason: reason);
        expect(timeCells(tester).first.time, '06:0${day.key - 1}', reason: reason);
      }
    });

    testWidgets("a late night for the previous date is dropped and the new date's own outcome is shown",
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..nightsByDay[2] = const AstronomyDateUnsupported<ObservingNight>(AstronomyCoverageLimit.earthRotation)
        ..nightHolds[1] = Completer<void>();
      await pumpSheet(tester, sky: sky, now: DateTime.utc(2025, 1, 1, 20));
      forecasts.reply(london);
      await settle(tester);
      expect(find.text('Loading…'), findsOneWidget);

      observer.selectDate(DateTime.utc(2025, 1, 2, 20));
      await settle(tester);
      expect(find.widgetWithText(AstrPill, 'Not supported'), findsOneWidget);

      // The first date's night answers late: nothing of it is drawn.
      sky.nightHolds.remove(1)!.complete();
      await settle(tester);
      expect(find.byType(ConditionsGraph), findsNothing);
      expect(find.widgetWithText(AstrPill, 'Not supported'), findsOneWidget);
      expect(find.text('Loading…'), findsNothing);
    });

    testWidgets('at 200% text in a narrow sheet the pill and its Retry wrap under the fixed frame without overflow',
        (WidgetTester tester) async {
      final PlotSky sky = PlotSky()
        ..curve = AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.kernelLoad,
            recoverable: true, cause: StateError('kernel read'));
      sky.moonDays[2] = const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation);
      await pumpSheet(tester, sky: sky, now: DateTime.utc(2025, 1, 1, 20), textScale: 2);
      tester.view.physicalSize = const Size(320, 3200);
      forecasts.reply(london);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
      final Finder pill = find.widgetWithText(AstrPill, 'Moon altitude unavailable · Moonrise unavailable after midnight');
      expect(pill, findsOneWidget);
      // The Retry wraps under the pill and both sit under the frame, in reading order.
      expect(tester.getTopLeft(retry()).dy, greaterThan(tester.getBottomLeft(pill).dy - 1));
      expect(tester.getTopLeft(pill).dy, greaterThan(tester.getBottomLeft(find.byType(AstrGraphFrame)).dy));

      // The empty frame with its pill wraps the same way.
      sky.night = AstronomyFailure<ObservingNight>(AstronomyFailureKind.kernelLoad,
          recoverable: true, cause: StateError('kernel read'));
      observer.selectDate(DateTime.utc(2025, 1, 3, 20));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AstrGraphEmpty), findsOneWidget);
      expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
      expect(find.widgetWithText(AstrPill, 'Not available'), findsOneWidget);
      expect(retry(), findsOneWidget);
    });
  });

  group('air quality: AIR QUALITY and HAZE, the statement and the rows (AIR-05, D-04, D-05, D-08a)', () {
    final DateTime clock = DateTime.utc(2025, 1, 1, 10);

    AirQualityReading reading({int? aqi = 42, double? aod = 0.12, bool stale = false, DateTime? fetchedAt}) =>
        AirQualityReading(
          hourStart: DateTime.utc(2025, 1, 1, 20),
          usAqi: aqi,
          aod550: aod,
          fetchedAt: fetchedAt ?? DateTime.utc(2025, 1, 1, 9),
          stale: stale,
        );

    CurrentInput<AirQualityReading> ready(AirQualityReading r) => CurrentInput<AirQualityReading>.ready(null, r);
    CurrentInput<AirQualityReading> failed({bool unsupported = false}) => CurrentInput<AirQualityReading>.failed(
        null, AirQualityUnavailableFailure(unsupported: unsupported, retryable: !unsupported));

    Future<void> open(
      WidgetTester tester,
      CurrentInput<AirQualityReading>? aq, {
      int defaulted = 0,
      bool estimated = false,
      Future<bool> Function(Uri)? opener,
      List<Override> extra = const <Override>[],
    }) async {
      await pumpSheet(
          tester, now: clock, aq: aq, defaultedHours: defaulted, airglowEstimated: estimated, opener: opener, extra: extra);
      forecasts.reply(london);
      await settle(tester);
    }

    final Finder retry = find.byType(AstrBusyAction);
    final Finder statementPill = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info && w.quiet);
    String? statement(WidgetTester tester) =>
        statementPill.evaluate().isEmpty ? null : tester.widget<AstrPill>(statementPill).text;

    testWidgets('a covered hour adds AIR QUALITY and HAZE after the four readouts, with no meter, bars or icon',
        (WidgetTester tester) async {
      await open(tester, ready(reading()));
      expect(
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label).toList(),
        <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE'],
      );
      final AstrReadout air = readout(tester, 'AIR QUALITY');
      expect((air.state, air.badge, air.value, air.detail), (AstrDataState.data, null, '42', 'Good'));
      expect(air.onInfo, isNotNull);
      final AstrReadout haze = readout(tester, 'HAZE');
      expect((haze.state, haze.badge, haze.value, haze.detail),
          (AstrDataState.data, null, '0.12', 'Stars dimmed 0.1 mag'));
      expect(haze.onInfo, isNotNull);
      for (final AstrReadout r in <AstrReadout>[air, haze]) {
        expect(r.meter, isNull, reason: r.label);
        expect(r.bars, isNull, reason: r.label);
        expect(r.icon, isNull, reason: r.label);
      }
      expect(statement(tester), isNull);
      expect(retry, findsNothing);
    });

    testWidgets('each readout speaks its label, value and words, and its info button names the standard', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await open(tester, ready(reading(aqi: 162)));
      String spoken(String label) => tester
          .getSemantics(find.byWidgetPredicate((Widget w) => w is AstrReadout && w.label == label))
          .label
          .replaceAll('\n', ', ');
      expect(spoken('AIR QUALITY'), contains('AIR QUALITY, 162, Unhealthy'));
      expect(spoken('AIR QUALITY'), contains('About air quality, US AQI'));
      expect(spoken('HAZE'), contains('HAZE, 0.12, Stars dimmed 0.1 mag'));
      expect(spoken('HAZE'), contains('About haze, aerosol optical depth'));
      semantics.dispose();
    });

    testWidgets('a stale reading keeps both readouts and states when it was updated, with no Retry',
        (WidgetTester tester) async {
      await open(tester, ready(reading(stale: true)));
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.stale);
      expect(readout(tester, 'AIR QUALITY').value, '42');
      expect(readout(tester, 'HAZE').state, AstrDataState.stale);
      expect(statement(tester), 'Air quality updated 09:00');
      expect(retry, findsNothing);
    });

    testWidgets('a missing AQI alone shows -- with its info button, the statement and a Retry; HAZE is unchanged',
        (WidgetTester tester) async {
      await open(tester, ready(reading(aqi: null, fetchedAt: DateTime.utc(2025, 1, 1, 5))));
      final AstrReadout air = readout(tester, 'AIR QUALITY');
      expect((air.state, air.placeholder, air.badge), (AstrDataState.unavailable, '--', null));
      expect(air.onInfo, isNotNull);
      expect(readout(tester, 'HAZE').state, AstrDataState.data);
      expect(readout(tester, 'HAZE').value, '0.12');
      expect(statement(tester), 'Air quality unavailable');
      expect(retry, findsOneWidget);
    });

    testWidgets('a missing AOD alone shows -- with its info button and says clear air was assumed; AIR QUALITY is unchanged',
        (WidgetTester tester) async {
      await open(tester, ready(reading(aod: null, fetchedAt: DateTime.utc(2025, 1, 1, 5))));
      final AstrReadout haze = readout(tester, 'HAZE');
      expect((haze.state, haze.placeholder, haze.badge), (AstrDataState.unavailable, '--', null));
      expect(haze.onInfo, isNotNull);
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.data);
      expect(readout(tester, 'AIR QUALITY').value, '42');
      expect(statement(tester), 'Haze unavailable, assuming clear air (AOD 0.05) for the selected hour');
      expect(retry, findsOneWidget);
    });

    testWidgets('the air quality info button opens a dialog that names the standard, the times and the credit',
        (WidgetTester tester) async {
      final List<Uri> opened = <Uri>[];
      await open(tester, ready(reading()), opener: (Uri url) async {
        opened.add(url);
        return true;
      });
      tester.widget<AstrReadout>(find.byWidgetPredicate((Widget w) => w is AstrReadout && w.label == 'AIR QUALITY')).onInfo!();
      await tester.pumpAndSettle();
      expect(find.text('Air quality'), findsOneWidget);
      expect(find.textContaining('US AQI is a health index'), findsOneWidget);
      expect(find.textContaining('Valid 20:00'), findsOneWidget);
      expect(find.textContaining('CAMS via Open-Meteo.com'), findsOneWidget);
      await tester.tap(find.text('Open Open-Meteo.com'));
      await tester.pumpAndSettle();
      expect(opened, <Uri>[Uri.parse('https://open-meteo.com/')]);
    });

    testWidgets('Close in the info dialog opens nothing', (WidgetTester tester) async {
      final List<Uri> opened = <Uri>[];
      await open(tester, ready(reading()), opener: (Uri url) async {
        opened.add(url);
        return true;
      });
      tester.widget<AstrReadout>(find.byWidgetPredicate((Widget w) => w is AstrReadout && w.label == 'HAZE')).onInfo!();
      await tester.pumpAndSettle();
      expect(find.textContaining('aerosol optical depth (AOD) at 550 nm'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    });

    testWidgets('a present AOD while the verdict defaulted some dark hours adds that disclosure',
        (WidgetTester tester) async {
      await open(tester, ready(reading()), defaulted: 3);
      expect(readout(tester, 'HAZE').state, AstrDataState.data);
      expect(statement(tester), 'Haze unavailable for some hours, assuming clear air');
    });

    testWidgets('the parts share one pill in order, joined with a middle dot', (WidgetTester tester) async {
      await open(tester, ready(reading(stale: true, aqi: null)), defaulted: 2);
      expect(
        statement(tester),
        'Air quality updated 09:00 · Air quality unavailable · Haze unavailable for some hours, assuming clear air',
      );
      expect(statementPill, findsOneWidget);
    });

    testWidgets('a measured flux or one that does not matter adds no words', (WidgetTester tester) async {
      await open(tester, ready(reading()));
      expect(statement(tester), isNull, reason: 'a covered fresh hour with nothing estimated says nothing');
      expect(statementPill, findsNothing);
      expect(find.byType(AstrPill).evaluate().length, 1, reason: 'the sheet already carries one other pill');
    });

    testWidgets('an estimated solar flux that matters adds exactly one statement part and no new readout or pill',
        (WidgetTester tester) async {
      await open(tester, ready(reading()), estimated: true);
      expect(statement(tester), 'Solar activity estimated');
      expect(statementPill, findsOneWidget);
      expect(find.byType(AstrPill).evaluate().length, 2, reason: 'the one statement pill on top of the one already there');
      // The same six readouts as without it: no natural-sky readout, MPSAS value or pill (D-35).
      expect(
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label).toList(),
        <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE'],
      );
      expect(retry, findsNothing, reason: 'the part is no air-quality failure, so there is nothing to retry');
    });

    testWidgets('the estimated part joins the other parts last, in the same pill', (WidgetTester tester) async {
      await open(tester, ready(reading(stale: true, aqi: null)), defaulted: 2, estimated: true);
      expect(
        statement(tester),
        'Air quality updated 09:00 · Air quality unavailable · Haze unavailable for some hours, assuming clear air'
        ' · Solar activity estimated',
      );
      expect(statementPill, findsOneWidget);
    });

    testWidgets('an unsupported date shows both cells as -- with its own statement and no Retry',
        (WidgetTester tester) async {
      await open(tester, failed(unsupported: true));
      for (final String label in <String>['AIR QUALITY', 'HAZE']) {
        expect(readout(tester, label).state, AstrDataState.unavailable, reason: label);
        expect(readout(tester, label).placeholder, '--', reason: label);
      }
      expect(statement(tester), 'Air quality not supported for this date');
      expect(retry, findsNothing);
    });

    testWidgets('a recoverable failure shows -- in both cells with one statement and a Retry',
        (WidgetTester tester) async {
      await open(tester, failed());
      expect(readout(tester, 'AIR QUALITY').placeholder, '--');
      expect(readout(tester, 'HAZE').placeholder, '--');
      expect(statement(tester),
          'Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour');
      expect(retry, findsOneWidget);
    });

    testWidgets('loading shows both readouts as Loading, with no statement and no Retry',
        (WidgetTester tester) async {
      await open(tester, null);
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.loading);
      expect(readout(tester, 'HAZE').state, AstrDataState.loading);
      expect(statementPill, findsNothing);
      expect(retry, findsNothing);
    });

    testWidgets('while Retry runs both readouts show Loading and the statement and Retry go', (WidgetTester tester) async {
      await open(tester, failed(), extra: <Override>[airQualityRetryingProvider.overrideWith((Ref ref) => true)]);
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.loading);
      expect(readout(tester, 'HAZE').state, AstrDataState.loading);
      expect(statementPill, findsNothing);
      expect(retry, findsNothing);
    });

    testWidgets('Retry asks the repository to refresh the place once', (WidgetTester tester) async {
      final _MockAirQualityRepository repository = _MockAirQualityRepository();
      final Completer<DataEnvelope<AirQualityForecast>> refreshed = Completer<DataEnvelope<AirQualityForecast>>();
      final DataEnvelope<AirQualityForecast> covering = DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          hours: <AirQualityHour>[AirQualityHour(time: DateTime.utc(2025, 1, 1, 20), usAqi: 42, aod550: 0.12)],
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0),
        ),
      );
      when(() => repository.refreshLocation(london, explicit: true)).thenAnswer((_) => refreshed.future);
      await open(tester, failed(), extra: <Override>[
        airQualityRepositoryProvider.overrideWithValue(repository),
        airQualityForecastProvider.overrideWith((Ref ref) async => covering),
      ]);
      await tester.tap(retry);
      await tester.pump();
      verify(() => repository.refreshLocation(london, explicit: true)).called(1);
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.loading);
      expect(retry, findsNothing);
      refreshed.complete(covering);
      await settle(tester);
    });

    final Map<String, CurrentInput<AirQualityReading> Function()> unavailableShapes =
        <String, CurrentInput<AirQualityReading> Function()>{
      'a recoverable failure': failed,
      'an unsupported date': () => failed(unsupported: true),
      'a missing AQI': () => ready(reading(aqi: null)),
      'a missing AOD': () => ready(reading(aod: null)),
    };
    for (final MapEntry<String, CurrentInput<AirQualityReading> Function()> shape in unavailableShapes.entries) {
      testWidgets('no air-quality cell draws the word Unavailable for ${shape.key}', (WidgetTester tester) async {
        await open(tester, shape.value());
        for (final String label in <String>['AIR QUALITY', 'HAZE']) {
          expect(
            find.descendant(
                of: find.byWidgetPredicate((Widget w) => w is AstrReadout && w.label == label),
                matching: find.text('Unavailable')),
            findsNothing,
            reason: label,
          );
        }
      });
    }

    testWidgets('a new place is pending in the same frame, never the previous place air quality (D-08a)',
        (WidgetTester tester) async {
      final _MockAirQualityRepository repository = _MockAirQualityRepository();
      final Completer<DataEnvelope<AirQualityForecast>> delhiForecast = Completer<DataEnvelope<AirQualityForecast>>();
      DataEnvelope<AirQualityForecast> covering(GeoLocation place, int aqi) => DataEnvelope<AirQualityForecast>(
            availability: Availability.available,
            provenance: Provenance(provider: 'test', schemaVersion: 1, fetchedAt: DateTime.utc(2025, 1, 1, 9)),
            payload: AirQualityForecast(
              hours: <AirQualityHour>[AirQualityHour(time: DateTime.utc(2025, 1, 1, 20), usAqi: aqi, aod550: 0.12)],
              grid: AirQualityGrid(latitude: place.latitude, longitude: place.longitude),
            ),
          );
      when(() => repository.changes).thenAnswer((_) => const Stream<void>.empty());
      when(() => repository.getForecast(london)).thenAnswer((_) async => covering(london, 42));
      when(() => repository.getForecast(delhi)).thenAnswer((_) => delhiForecast.future);
      await pumpSheet(tester, now: clock, realAirQuality: true, extra: <Override>[
        airQualityRepositoryProvider.overrideWithValue(repository),
      ]);
      forecasts.reply(london);
      await settle(tester);
      expect(readout(tester, 'AIR QUALITY').value, '42');

      observer.select(delhi);
      await tester.pump();
      expect(readout(tester, 'AIR QUALITY').state, AstrDataState.loading, reason: 'first frame for Delhi');
      expect(readout(tester, 'AIR QUALITY').value, isNull);
      expect(readout(tester, 'HAZE').state, AstrDataState.loading);
      expect(find.text('42'), findsNothing);
    });
  });

  group('the hourly list is given the night', () {
    // The scripted night runs 18:00 to 06:00 UTC; the forecast holds 18:00 to
    // 08:00 (fifteen hours), so only twelve of them are in the night.
    NightInterval? given(WidgetTester tester) => tester.widget<HourlyForecastList>(find.byType(HourlyForecastList)).night;

    testWidgets('a ready night is passed and the list holds only its hours', (WidgetTester tester) async {
      await pumpSheet(tester);
      forecasts.reply(london);
      await settle(tester);
      final NightInterval? night = given(tester);
      expect(night, isNotNull);
      final List<AstrHour> hours = tester.widget<AstrHourlyList>(find.byType(AstrHourlyList)).hours;
      expect(hours.map((AstrHour h) => h.time).toList(), <String>[
        for (int h = 18; h < 24; h++) '$h:00',
        for (int h = 0; h < 6; h++) '0$h:00',
      ]);
      expect(night!.end.difference(night.start), const Duration(hours: 12));
      expect(hours, hasLength(12));
    });

    for (final String mode in <String>['none', 'failed', 'pending']) {
      testWidgets('a $mode night passes null', (WidgetTester tester) async {
        final PlotSky sky = PlotSky(
            night: switch (mode) {
          'none' => polarDay(DateTime.utc(2025)),
          'failed' => const AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false),
          _ => null,
        })
          ..nightNeverAnswers = mode == 'pending';
        await pumpSheet(tester, sky: sky);
        forecasts.reply(london);
        await settle(tester);
        expect(given(tester), isNull);
      });
    }
  });
  testWidgets('a sheet whose place has no aurora row reads no aurora provider and draws none of it',
      (WidgetTester tester) async {
    await pumpSheet(tester, extra: <Override>[
      auroraInputStateProvider.overrideWith((Ref ref) => throw StateError('aurora state was read')),
      auroraRetryingProvider.overrideWith((Ref ref) => throw StateError('aurora retry was read')),
    ]);
    await settle(tester);
    expect(find.text('AURORA'), findsNothing);
    expect(find.textContaining(RegExp('aurora|space weather', caseSensitive: false)), findsNothing);
    expect(tester.widgetList<AstrReadout>(find.byType(AstrReadout)).map((AstrReadout r) => r.label),
        <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE']);
  });

  // Plan 19-24 (CONTEXT D-09, D-19): the plus or minus 10 range, the aerosol limit near plus 4, and narrow widths.
  // "Today" is 1 January 2025 10:00 UTC in London (UTC+0). The retained air quality ends on the evening of the
  // 5th, today plus 4, as the provider's data does; the weather covers every night of the range.
  group('plan 19-24: the range, the aerosol limit and the narrow width', () {
    final DateTime clock = DateTime.utc(2025, 1, 1, 10);
    DateTime nightOf(int plus) => DateTime.utc(2025, 1, 1 + plus, 20);

    DataEnvelope<WeatherForecast> weatherFor(DateTime from) => DataEnvelope<WeatherForecast>(
          availability: Availability.available,
          payload: WeatherForecast(
            hours: <HourlyForecast>[
              for (int h = 0; h <= 14; h++)
                HourlyForecast(
                    time: from.add(Duration(hours: h)),
                    cloudCover: 30,
                    temperatureC: 15,
                    humidity: 60,
                    windSpeedKph: 5,
                    seeingScore: 8,
                    seeingLabel: 'Good'),
            ],
            grid: const WeatherGrid(latitude: 51.5, longitude: 0),
          ),
        );

    /// The air quality the provider holds on [clock]: every hour from the 22nd to the end of the 5th, less the
    /// hours [keep] refuses.
    AirQualityForecast heldAirQuality({bool Function(DateTime)? keep}) => AirQualityForecast(
          hours: <AirQualityHour>[
            for (DateTime h = DateTime.utc(2024, 12, 22); h.isBefore(DateTime.utc(2025, 1, 6)); h = h.add(const Duration(hours: 1)))
              if (keep == null || keep(h)) AirQualityHour(time: h, usAqi: 42, aod550: 0.12),
          ],
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0),
        );

    /// Opens the sheet on the night [plus] days from today with the weather answered for that night.
    Future<void> openAt(
      WidgetTester tester,
      int plus, {
      CurrentInput<AirQualityReading>? aq,
      bool realAirQuality = false,
      List<Override> extra = const <Override>[],
      int defaulted = 0,
      DateTime? firstDefaulted,
      double scale = 1,
      Size? size,
    }) async {
      late ControlledWeather weather;
      await pumpSheet(tester,
          now: clock,
          date: nightOf(plus),
          weather: () => weather = ControlledWeather(),
          aq: aq,
          realAirQuality: realAirQuality,
          extra: extra,
          defaultedHours: defaulted,
          firstDefaulted: firstDefaulted,
          textScale: scale);
      if (size != null) tester.view.physicalSize = size;
      weather.requests[london.latitude]!.complete(goodWeather);
      forecasts.requests[london.latitude]!.complete(weatherFor(DateTime.utc(2025, 1, 1 + plus, 18)));
      await settle(tester);
    }

    final Finder statementPill = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info && w.quiet);

    /// A repository that holds [heldAirQuality] and nothing else.
    _MockAirQualityRepository holding({bool Function(DateTime)? keep, DateTime? fetchedAt}) {
      final _MockAirQualityRepository repository = _MockAirQualityRepository();
      when(() => repository.changes).thenAnswer((_) => const Stream<void>.empty());
      when(() => repository.getForecast(london)).thenAnswer((_) async => DataEnvelope<AirQualityForecast>(
            availability: Availability.available,
            provenance: Provenance(provider: 'test', schemaVersion: 1, fetchedAt: fetchedAt ?? DateTime.utc(2025, 1, 1, 9)),
            payload: heldAirQuality(keep: keep),
          ));
      return repository;
    }

    /// A repository whose forecast read throws.
    _MockAirQualityRepository throwing() {
      final _MockAirQualityRepository repository = _MockAirQualityRepository();
      when(() => repository.changes).thenAnswer((_) => const Stream<void>.empty());
      when(() => repository.getForecast(london)).thenAnswer((_) async => throw StateError('the read failed'));
      return repository;
    }

    // Plan 19-38 (finding 3.2): the request asks for today and four more days, so no Retry is offered for a
    // night it can never return. The words are the ones a recoverable failure has.
    const String missingWords =
        'Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour';

    testWidgets("plus 10: the sheet and its graph read that night's weather, and nothing says it is missing",
        (WidgetTester tester) async {
      await openAt(tester, 10);
      expect(readout(tester, 'HUMIDITY').value, '60%');
      expect(readout(tester, 'TEMP').value, '15°C');
      expect(find.text('Weather unavailable'), findsNothing);
      expect(find.text('Hourly forecast unavailable'), findsNothing);
      final ConditionsGraph graph = tester.widget<ConditionsGraph>(find.byType(ConditionsGraph));
      expect(graph.cloudCoverData, isNotEmpty, reason: "the cloud line is drawn from that night's hours");
      expect(graph.startTime, DateTime.utc(2025, 1, 11, 18));
      expect(tester.widget<AstrHourlyList>(find.byType(AstrHourlyList)).hours, hasLength(12));
    });

    test('the retained weather window holds the whole night of minus 10 and the whole night of plus 10, and offers no plus 11', () {
      final (DateTime start, DateTime end) = weatherWindow(london, clock);
      // The calendar offers 21 nights (night_picker_sheet_test.dart); the window starts at the local midnight of minus 10
      // and ends, excluded, at the local noon that closes the frame of plus 10.
      expect(start, DateTime.utc(2024, 12, 22));
      expect(end, DateTime.utc(2025, 1, 12, 12));
      bool covered(DateTime t) => !t.isBefore(start) && t.isBefore(end);
      expect(covered(scriptedNight(DateTime.utc(2024, 12, 22)).start), isTrue, reason: 'minus 10, 18:00');
      expect(covered(scriptedNight(DateTime.utc(2024, 12, 22)).end.subtract(const Duration(hours: 1))), isTrue, reason: 'minus 10, 05:00');
      expect(covered(DateTime.utc(2025, 1, 11, 18)), isTrue, reason: 'plus 10, 18:00');
      expect(covered(DateTime.utc(2025, 1, 12, 5)), isTrue, reason: 'plus 10, 05:00, after the local midnight that opens plus 11');
      expect(covered(DateTime.utc(2025, 1, 12, 20)), isFalse, reason: 'plus 11 is outside, and the calendar offers no such night');
    });

    test('plus 10: every hour of the night is inside the retained weather window', () {
      final (DateTime start, DateTime end) = weatherWindow(london, clock);
      final NightInterval night = scriptedNight(DateTime.utc(2025, 1, 11));
      for (DateTime h = night.start; h.isBefore(night.end); h = h.add(const Duration(hours: 1))) {
        expect(!h.isBefore(start) && h.isBefore(end), isTrue, reason: '$h');
      }
    });

    testWidgets('plus 6, beyond the air quality: both cells are -- with one short pill in the statement words, and no aerosol number',
        (WidgetTester tester) async {
      final _MockAirQualityRepository repository = holding();
      await openAt(tester, 6,
          realAirQuality: true,
          defaulted: 8,
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(repository)]);
      for (final String label in <String>['AIR QUALITY', 'HAZE']) {
        final AstrReadout r = readout(tester, label);
        expect((r.state, r.placeholder, r.value, r.detail), (AstrDataState.unavailable, '--', null, null), reason: label);
        expect(r.onInfo, isNotNull, reason: label);
      }
      expect(statementPill, findsOneWidget, reason: 'exactly one statement pill');
      final String said = tester.widget<AstrPill>(statementPill).text;
      expect(said, 'Air quality unavailable · Haze unavailable, assuming clear air (AOD 0.05) for the selected hour');
      // The same words the shared helper builds for that input (air_quality_words.dart owns them).
      expect(
          said,
          AirQualityWords.statement(
                  const CurrentInput<AirQualityReading>.failed(null, AirQualityUnavailableFailure(retryable: false)),
                  location: london,
                  now: clock)!
              .text);
      expect(said, missingWords, reason: 'the same words as a hole the Retry could fill');
      expect(find.byType(AstrBusyAction), findsNothing, reason: 'no new request can bring a night past the requested days');
      // No aerosol value of the held data (AOD 0.12, AQI 42) is drawn for a night it does not cover.
      expect(find.text('0.12'), findsNothing);
      expect(find.text('42'), findsNothing);
      expect(find.textContaining('Stars dimmed'), findsNothing);
      // The weather of that night is still the sheet's.
      expect(readout(tester, 'HUMIDITY').value, '60%');
      expect(tester.widget<ConditionsGraph>(find.byType(ConditionsGraph)).cloudCoverData, isNotEmpty);
    });

    testWidgets('plus 6 with the forecast read throwing: the same pill, the same words, and no Retry', (WidgetTester tester) async {
      await openAt(tester, 6,
          realAirQuality: true,
          defaulted: 8,
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(throwing())]);
      expect(statementPill, findsOneWidget);
      expect(tester.widget<AstrPill>(statementPill).text, missingWords);
      expect(find.byType(AstrBusyAction), findsNothing);
      for (final String label in <String>['AIR QUALITY', 'HAZE']) {
        expect(readout(tester, label).state, AstrDataState.unavailable, reason: label);
      }
    });

    testWidgets('plus 3 with the forecast read throwing: the same words and a Retry', (WidgetTester tester) async {
      await openAt(tester, 3,
          realAirQuality: true,
          defaulted: 8,
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(throwing())]);
      expect(tester.widget<AstrPill>(statementPill).text, missingWords);
      expect(find.byType(AstrBusyAction), findsOneWidget);
    });

    testWidgets('plus 3 with a hole in the held data keeps its Retry and the same words', (WidgetTester tester) async {
      final DateTime hole = DateTime.utc(2025, 1, 4, 20);
      await openAt(tester, 3,
          realAirQuality: true,
          defaulted: 1,
          extra: <Override>[
            airQualityRepositoryProvider.overrideWithValue(holding(keep: (DateTime t) => t != hole)),
          ]);
      expect(tester.widget<AstrPill>(statementPill).text, missingWords);
      expect(find.byType(AstrBusyAction), findsOneWidget, reason: 'a request can fill an hour inside the requested days');
    });

    // The night of plus 4 crosses the end of the request: the evening is held, the hours after midnight are not.
    // The data was fetched 5 hours before the clock, so a request could run (the 3 hour fresh window is over).
    final DateTime fiveHoursAgo = DateTime.utc(2025, 1, 1, 5);
    const String someHours = 'Haze unavailable for some hours, assuming clear air';

    testWidgets('plus 4, the night crosses the end: the disclosure is drawn and no Retry for hours that can never come',
        (WidgetTester tester) async {
      await openAt(tester, 4,
          realAirQuality: true,
          defaulted: 7,
          firstDefaulted: DateTime.utc(2025, 1, 6),
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(holding(fetchedAt: fiveHoursAgo))]);
      expect(readout(tester, 'AIR QUALITY').value, '42', reason: 'the selected evening hour is held');
      expect(statementPill, findsOneWidget);
      expect(tester.widget<AstrPill>(statementPill).text, someHours);
      expect(find.byType(AstrBusyAction), findsNothing);
    });

    testWidgets('plus 3 with defaulted hours that a request can fill keeps the same words and its Retry', (WidgetTester tester) async {
      await openAt(tester, 3,
          realAirQuality: true,
          defaulted: 2,
          firstDefaulted: DateTime.utc(2025, 1, 5, 22),
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(holding(fetchedAt: fiveHoursAgo))]);
      expect(tester.widget<AstrPill>(statementPill).text, someHours);
      expect(find.byType(AstrBusyAction), findsOneWidget);
    });

    testWidgets('plus 3, inside the air quality: both cells keep their values and no pill is drawn', (WidgetTester tester) async {
      final _MockAirQualityRepository repository = holding();
      await openAt(tester, 3,
          realAirQuality: true,
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(repository)]);
      expect(readout(tester, 'AIR QUALITY').value, '42');
      expect(readout(tester, 'HAZE').value, '0.12');
      expect(statementPill, findsNothing);
    });

    test('the verdict for a night at plus 6 is partial on the default optical depth, never unavailable', () {
      final AirQualityForecast held = heldAirQuality();
      final DateTime t0 = DateTime.utc(2025, 1, 7, 16);
      List<SkyHourInput> night(int plus) => <SkyHourInput>[
            for (int i = 0; i < 12; i++)
              SkyHourInput(
                time: t0.add(Duration(days: plus - 6, hours: i)),
                sunAltitude: i >= 2 && i < 10 ? -30 : -10,
                moonAltitude: -30,
                cloudPercent: 10,
                aod550: AirQualityEligibility.aod550At(held, t0.add(Duration(days: plus - 6, hours: i))),
              ),
          ];
      (SkyVerdict?, SkyVerdictGap?) rate(List<SkyHourInput> hours) => SkyVerdictCalculator.compute(
          hours: hours, rArt: 0, moonIllumination: 0, elevationM: 30, now: t0);

      final (SkyVerdict? beyond, SkyVerdictGap? gap) = rate(night(6));
      expect(gap, isNull);
      expect(beyond, isNotNull, reason: 'a night beyond the air quality is still rated');
      expect(beyond!.state, isNotNull);
      expect(beyond.darkHours, greaterThan(0));
      expect(beyond.aerosolDefaultedHours, beyond.darkHours, reason: 'every dark hour took the default optical depth');

      final SkyVerdict inside = rate(night(3)).$1!;
      expect(inside.aerosolDefaultedHours, 0, reason: 'a night inside the data keeps its own values');
      expect(inside.state, beyond.state, reason: 'the default is the clear-air reference, so a clear night reads the same');
    });

    testWidgets('at 320 wide and 200 percent text the whole sheet reflows with no overflow, in data and beyond the air quality',
        (WidgetTester tester) async {
      await openAt(tester, 0, aq: const CurrentInput<AirQualityReading>.pending(null), scale: 2, size: const Size(320, 6400));
      expect(tester.takeException(), isNull);
      expect(find.byType(ConditionsGraph), findsOneWidget);
      expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
      for (final String label in <String>['VISIBILITY', 'DARKNESS', 'HUMIDITY', 'TEMP', 'AIR QUALITY', 'HAZE']) {
        expect(readout(tester, label).label, label);
      }
      await tester.pumpWidget(const SizedBox.shrink());

      final _MockAirQualityRepository repository = holding();
      await openAt(tester, 6,
          realAirQuality: true,
          defaulted: 8,
          scale: 2,
          size: const Size(320, 6400),
          extra: <Override>[airQualityRepositoryProvider.overrideWithValue(repository)]);
      expect(tester.takeException(), isNull);
      expect(statementPill, findsOneWidget);
      expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
      expect(readout(tester, 'HAZE').placeholder, '--');
    });

    // ---- Evidence captures (opt-in) ----------------------------------------------------------------------------
    //
    // Not a check. With ASTR_CAPTURE_DIR set, the real sheet is drawn in the states that cannot be reached live at the
    // phone width (390) and the 320 narrow width, plain and under the Red Mode overlay, with the real fonts, and written
    // as PNG files. They are widget-rendered fixtures, not a device and not the running app.
    final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
    group('evidence captures (plan 19-24)', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
      final GlobalKey frame = GlobalKey();

      Future<void> fonts(WidgetTester tester) async {
        Future<void> load(String family, List<String> assets) async {
          final FontLoader loader = FontLoader(family);
          for (final String a in assets) {
            loader.addFont(rootBundle.load(a));
          }
          await loader.load();
        }

        await tester.runAsync(() async {
          await load('Inter', <String>['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']);
          await load('Satoshi', <String>[
            'assets/fonts/Satoshi-Bold.ttf',
            'assets/fonts/Satoshi-Medium.ttf',
            'assets/fonts/Satoshi-Regular.ttf',
            'assets/fonts/Satoshi-Light.ttf',
          ]);
          await load('packages/tabler_icons_plus/tabler-icons', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
          await load('packages/tabler_icons_plus/tabler-icons-filled', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf']);
        });
      }

      Future<void> shot(WidgetTester tester, String name) async {
        await tester.pump(const Duration(milliseconds: 600));
        tester.takeException();
        final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
        await tester.runAsync(() async {
          final ui.Image image = await boundary.toImage(pixelRatio: 2);
          final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory(captureDir!).createSync(recursive: true);
          File('$captureDir/astr-19-24-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      AirQualityReading held({bool stale = false}) => AirQualityReading(
          hourStart: DateTime.utc(2025, 1, 1, 20), usAqi: 42, aod550: 0.12, fetchedAt: DateTime.utc(2025, 1, 1, 9), stale: stale);

      // One scene is the sheet's state; each is drawn at both widths, plain and red.
      final Map<String, Future<void> Function(WidgetTester, Size, {required bool red})> scenes = <String, Future<void> Function(WidgetTester, Size, {required bool red})>{
        'data': (WidgetTester t, Size size, {required bool red}) async {
          late ControlledWeather weather;
          await pumpSheet(t,
              now: clock,
              weather: () => weather = ControlledWeather(),
              aq: CurrentInput<AirQualityReading>.ready(null, held()),
              size: size, frame: frame, red: red, theme: AstrTheme.dark);
          weather.requests[london.latitude]!.complete(goodWeather);
          forecasts.reply(london);
          await settle(t);
        },
        'loading': (WidgetTester t, Size size, {required bool red}) async {
          await pumpSheet(t, now: clock, size: size, frame: frame, red: red, theme: AstrTheme.dark);
          await settle(t);
        },
        'error': (WidgetTester t, Size size, {required bool red}) async {
          await pumpSheet(t, now: clock, weather: FailingWeather.new, size: size, frame: frame, red: red, theme: AstrTheme.dark);
          forecasts.fail(london);
          await settle(t);
        },
        'stale': (WidgetTester t, Size size, {required bool red}) async {
          late ControlledWeather weather;
          await pumpSheet(t,
              now: clock,
              weather: () => weather = ControlledWeather(),
              aq: CurrentInput<AirQualityReading>.ready(null, held(stale: true)),
              size: size, frame: frame, red: red, theme: AstrTheme.dark);
          weather.requests[london.latitude]!.complete(goodWeather);
          forecasts.reply(london);
          await settle(t);
        },
        'polar': (WidgetTester t, Size size, {required bool red}) async {
          late ControlledWeather weather;
          await pumpSheet(t,
              sky: PlotSky(night: polarDay(DateTime.utc(2025))),
              now: clock,
              weather: () => weather = ControlledWeather(),
              size: size, frame: frame, red: red, theme: AstrTheme.dark);
          weather.requests[london.latitude]!.complete(goodWeather);
          forecasts.reply(london);
          await settle(t);
        },
        'aerosol-plus6': (WidgetTester t, Size size, {required bool red}) async {
          late ControlledWeather weather;
          await pumpSheet(t,
              now: clock,
              date: nightOf(6),
              weather: () => weather = ControlledWeather(),
              realAirQuality: true,
              defaultedHours: 8,
              extra: <Override>[airQualityRepositoryProvider.overrideWithValue(holding())],
              size: size, frame: frame, red: red, theme: AstrTheme.dark);
          weather.requests[london.latitude]!.complete(goodWeather);
          forecasts.requests[london.latitude]!.complete(weatherFor(DateTime.utc(2025, 1, 7, 18)));
          await settle(t);
        },
      };

      for (final MapEntry<String, Future<void> Function(WidgetTester, Size, {required bool red})> scene in scenes.entries) {
        for (final (String width, Size size) in const <(String, Size)>[('phone', Size(390, 2600)), ('narrow', Size(320, 3000))]) {
          for (final bool red in <bool>[false, true]) {
            testWidgets('${scene.key} at the $width width${red ? ' under Red Mode' : ''}', (WidgetTester tester) async {
              await fonts(tester);
              await scene.value(tester, size, red: red);
              await shot(tester, 'atmospherics-${scene.key}-$width${red ? '-red' : ''}');
            });
          }
        }
      }
    });
  });
}

/// A zone state that never changes.
class _FixedZone extends VisibilityNotifier {
  _FixedZone(VisibilityState value) : super(_NoService()) {
    state = value;
  }
}
