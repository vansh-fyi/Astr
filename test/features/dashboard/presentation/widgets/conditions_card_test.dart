import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

/// A zone service that is never asked: the sheet's Visibility readout reads
/// `visibilityProvider`, whose real notifier opens the zone cache in Hive.
class _NoZoneService extends Mock implements ILightPollutionService {}

class MockWeatherNotifier extends AsyncNotifier<Weather>
    implements WeatherNotifier {
  @override
  Future<Weather> build() async {
    return const Weather(cloudCover: 10);
  }

  @override
  Future<void> refresh() async {}
}

class FakeObjectDetailNotifier extends ObjectDetailNotifier {
  FakeObjectDetailNotifier(CelestialObject object)
      : super(
          _FakeCatalogRepository(object),
          _FakeRef(),
          '',
        );
}

class _FakeCatalogRepository implements ICatalogRepository {
  _FakeCatalogRepository(this._object);
  final CelestialObject _object;

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async {
    return Right<Failure, CelestialObject>(_object);
  }

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async =>
      DataEnvelope<CelestialObject>(
          availability: Availability.available, payload: _object);

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async {
    return Right<Failure, List<CelestialObject>>(<CelestialObject>[_object]);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
      CelestialType type) async {
    return Right<Failure, List<CelestialObject>>(<CelestialObject>[_object]);
  }
}

class _FakeRef implements Ref {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this.location, {DateTime? date, this.current = true}) : date = date ?? DateTime.utc(2025, 1, 1, 20);
  final GeoLocation location;
  final DateTime date;
  final bool current;
  @override
  Future<AstrContext> build() async =>
      AstrContext(selectedDate: date, location: location, isCurrentTime: current);

  void select(GeoLocation next) => state = AsyncData<AstrContext>(
      AstrContext(selectedDate: state.requireValue.selectedDate, location: next));

  void selectDate(DateTime date) => state = AsyncData<AstrContext>(AstrContext(
      selectedDate: date, location: state.requireValue.location, isCurrentTime: false));
}

const AstronomyProvenance _scripted = AstronomyProvenance(
    kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

/// A scripted sky. Rise and set fall at 06:00 and 18:00 UTC plus one minute
/// per day of the month, so another date gives other times. The night runs
/// 18:00 to 06:00 UTC with eight dark hours, the Moon up for three of them.
/// A place listed in [hold] waits for [release]; [fail] makes every typed day
/// a calculation failure and every compatibility call throw. [outcomes]
/// replaces one body's typed day.
class ControlledSky extends Fake implements IObservingEphemeris, IQualifiedObservingEphemeris {
  ControlledSky({this.fail = false});
  bool fail;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  final Map<CelestialBody, AstronomyOutcome<DailyAstronomyEvents>> outcomes =
      <CelestialBody, AstronomyOutcome<DailyAstronomyEvents>>{};
  int eventCalls = 0;

  void release(double latitude) => hold.remove(latitude)!.complete();

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    eventCalls++;
    final Completer<void>? gate = hold[site.latitudeDegrees];
    if (gate != null) await gate.future;
    if (fail) {
      return const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false);
    }
    final AstronomyOutcome<DailyAstronomyEvents>? scripted = outcomes[body];
    if (scripted != null) return scripted;
    final DateTime d = instant.toUtc();
    final AstronomyCrossing rise = AstronomyCrossing(AstronomyCrossingKind.rise, DateTime.utc(d.year, d.month, d.day, 6, d.day - 1));
    final AstronomyCrossing set = AstronomyCrossing(AstronomyCrossingKind.set, DateTime.utc(d.year, d.month, d.day, 18, d.day - 1));
    return AstronomyComputed<DailyAstronomyEvents>(
        DailyAstronomyEvents(
          startUtc: DateTime.utc(d.year, d.month, d.day),
          endUtc: DateTime.utc(d.year, d.month, d.day + 1),
          crossings: <AstronomyCrossing>[rise, set],
          rise: AstronomyEventCrossings(<AstronomyCrossing>[rise]),
          set: AstronomyEventCrossings(<AstronomyCrossing>[set]),
        ),
        _scripted);
  }

  @override
  Future<Map<String, DateTime?>> calculateRiseSetTransit({
    required CelestialBody body,
    String? starName,
    required DateTime date,
    required double lat,
    required double long,
  }) async {
    eventCalls++;
    final Completer<void>? gate = hold[lat];
    if (gate != null) await gate.future;
    if (fail) throw StateError('ephemeris unavailable');
    final DateTime d = date.toUtc();
    return <String, DateTime?>{
      'rise': DateTime.utc(d.year, d.month, d.day, 6, d.day - 1),
      'set': DateTime.utc(d.year, d.month, d.day, 18, d.day - 1),
    };
  }

  @override
  Future<ObservingNight> getObservingNight({required DateTime instant, required double lat, required double long}) async {
    if (fail) throw StateError('ephemeris unavailable');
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
          GraphPoint(time: startTime.add(Duration(minutes: m)), value: _altitude(body, m ~/ 60)),
      ];

  static double _altitude(CelestialBody body, int hour) => body == CelestialBody.sun
      ? (hour >= 2 && hour < 10 ? -30 : -10)
      : (hour >= 2 && hour < 5 ? 20 : -20);
}

class ControlledWeather extends WeatherNotifier {
  final Map<double, Completer<Weather>> requests =
      <double, Completer<Weather>>{};

  @override
  Future<Weather> build() {
    final AstrContext observer = ref.watch(astrContextProvider).requireValue;
    return (requests[observer.location.latitude] ??= Completer<Weather>())
        .future;
  }
}

class FailingWeather extends AsyncNotifier<Weather> implements WeatherNotifier {
  @override
  Future<Weather> build() async => throw Exception('offline');
  @override
  Future<void> refresh() async {}
}

class RetryWeatherRepository extends Mock implements IWeatherRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  setUpAll(() async {
    tz_data.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });

  /// The production adapter on the bundled kernel. [evaluate] can make one
  /// body's geometry unusable after an instant, as a disjoint failed span.
  JplObservingEphemeris jpl({JplOperationCoverage coverage = const JplOperationCoverage(),
          HorizontalPosition Function(TopocentricFrame, int)? evaluate}) =>
      JplObservingEphemeris(loadKernel: () async => kernel, coverage: coverage, evaluateBody: evaluate);

  const CelestialObject sunObject = CelestialObject(
      id: 'sun',
      name: 'Sun',
      type: CelestialType.star,
      iconPath: '',
      magnitude: -26.74);
  const CelestialObject moonObject = CelestialObject(
      id: 'moon',
      name: 'Moon',
      type: CelestialType.satellite,
      iconPath: '',
      magnitude: -12.74);
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
  const GeoLocation greenwich = GeoLocation(latitude: 51.4779, longitude: -0.0015);
  const GeoLocation tokyo = GeoLocation(latitude: 35.6762, longitude: 139.6503);

  Future<void> pump(
    WidgetTester tester, {
    GeoLocation observer = london,
    AsyncNotifier<Weather> Function()? weather,
    Override? verdict,
    FixedObserver? selection,
    IWeatherRepository? repository,
    bool useRealWeather = false,
    ControlledSky? sky,
    IQualifiedObservingEphemeris? events,
    DateTime? now,
    List<Override> extra = const <Override>[],
  }) async {
    final ControlledSky scripted = sky ?? ControlledSky();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          nightWindowProvider.overrideWith((Ref ref) async => NoNight(
              civilDate: DateTime(2025),
              frameStart: DateTime(2025),
              frameEnd: DateTime(2025, 1, 2))),
          if (!useRealWeather)
            hourlyForecastProvider
                .overrideWith((Ref ref) async => <HourlyForecast>[]),
          if (repository != null)
            weatherRepositoryProvider.overrideWithValue(repository),
          observingEphemerisProvider.overrideWithValue(scripted),
          qualifiedObservingEphemerisProvider.overrideWithValue(events ?? scripted),
          if (now != null) observerClockProvider.overrideWithValue(() => now),
          astrContextProvider
              .overrideWith(() => selection ?? FixedObserver(observer)),
          weatherProvider.overrideWith(weather as WeatherNotifier Function()? ??
              MockWeatherNotifier.new),
          ...extra,
          verdict ??
              skyVerdictResultProvider.overrideWith((Ref ref) async =>
                  CurrentInput<SkyVerdict>.ready(
                      ref.watch(skyVerdictInputKeyProvider),
                      const SkyVerdict(
                          state: null,
                          cause: null,
                          windowStart: null,
                          windowEnd: null,
                          now: null,
                          darkHours: 8,
                          moonUpHours: 3),
                      availability: Availability.available)),
          objectDetailNotifierProvider.overrideWith((Ref ref, String id) =>
              FakeObjectDetailNotifier(id == 'sun' ? sunObject : moonObject)),
        ],
        child: const MaterialApp(
            home:
                Scaffold(body: SingleChildScrollView(child: ConditionsCard()))),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(ConditionsCard)));

  /// Lets the production adapter finish its synchronous search and the card rebuild.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump();
    }
  }

  /// The note under the cells, or null when there is none.
  String? note(WidgetTester tester) {
    final Finder pill = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info);
    return pill.evaluate().isEmpty ? null : tester.widget<AstrPill>(pill).text;
  }

  /// What the cell under [label] says.
  String cell(WidgetTester tester, String label) {
    final AstrTimeCell c = tester.widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)));
    return c.state == AstrDataState.data ? (c.time ?? c.note ?? '--:--') : c.state == AstrDataState.loading ? 'Loading' : (c.note ?? 'Unavailable');
  }

  testWidgets(
      'cloud Retry calls weather refresh and reveals recovered measurement',
      (WidgetTester tester) async {
    final RetryWeatherRepository source = RetryWeatherRepository();
    final Completer<List<HourlyForecast>> fetched =
        Completer<List<HourlyForecast>>();
    int attempts = 0;
    when(() => source.getHourlyForecast(london)).thenAnswer((_) async {
      attempts++;
      return attempts == 1
          ? const Left<Failure, List<HourlyForecast>>(
              TimeoutFailure('Timed out'))
          : Right<Failure, List<HourlyForecast>>(await fetched.future);
    });
    await pump(tester,
        weather: WeatherNotifier.new, repository: source, useRealWeather: true);
    expect(find.text('Weather request timed out'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('!'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(attempts, 2, reason: 'Retry must issue a new repository fetch');
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    fetched.complete(<HourlyForecast>[
      HourlyForecast(
          time: DateTime.utc(2025, 1, 1, 20),
          cloudCover: 0,
          temperatureC: 10,
          humidity: 50,
          windSpeedKph: 5,
          seeingScore: 3,
          seeingLabel: 'Fair')
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets(
      'unsupported weather coverage shows the cause alone, with no Retry word or control',
      (WidgetTester tester) async {
    await pump(tester, extra: <Override>[
      weatherInputStateProvider.overrideWithValue(
          const CurrentInput<Weather>.failed(null, null,
              availability: Availability.missingCoverage,
              limits: <InputLimit>[
                InputLimit(GuidanceInput.weather, InputLimitation.unsupported,
                    retryable: false)
              ])),
    ]);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.textContaining('Retry'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Retry')), findsNothing);
  });

  testWidgets(
      'shows the night facts, cloud cover and the four times in the observer zone',
      (WidgetTester tester) async {
    await pump(tester);
    expect(find.text('Tonight'), findsOneWidget);
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget);
    expect(find.text('Cloud Cover'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    for (final String label in <String>[
      'SUNRISE',
      'SUNSET',
      'MOONRISE',
      'MOONSET'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('06:00'), findsNWidgets(2));
    expect(find.text('18:00'), findsNWidgets(2));
  });

  testWidgets('a remote place shows its own local time, not the phone time',
      (WidgetTester tester) async {
    await pump(tester, observer: delhi);
    expect(find.text('11:30'), findsNWidgets(2));
    expect(find.text('23:30'), findsNWidgets(2));
  });

  testWidgets('a withheld verdict and failed weather keep the independent night facts and times',
      (WidgetTester tester) async {
    await pump(tester,
        weather: FailingWeather.new,
        verdict: skyVerdictResultProvider.overrideWith((Ref ref) async =>
            CurrentInput<SkyVerdict>.failed(
                ref.watch(skyVerdictInputKeyProvider), null,
                availability: Availability.missingCoverage,
                limits: const <InputLimit>[
                  InputLimit(GuidanceInput.lightPollution,
                      InputLimitation.unsupported,
                      retryable: false)
                ])));
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget,
        reason: 'astronomy does not wait for weather or the zone');
    expect(find.text('06:00'), findsNWidgets(2));
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.textContaining('Clear'), findsNothing);
  });

  testWidgets('a whole failed operation has one local status and no time, and the cloud stays',
      (WidgetTester tester) async {
    await pump(tester, sky: ControlledSky(fail: true));
    expect(find.text('Rise and set unavailable'), findsOneWidget);
    expect(find.byType(AstrTimeCell), findsNothing, reason: 'no fake event times');
    expect(find.text('--:--'), findsNothing);
    expect(find.textContaining('No '), findsNothing, reason: 'a failure is never an absence');
    expect(find.text('Retry'), findsNothing, reason: 'a calculation failure is not recoverable');
    expect(find.text('Sky data is missing'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget, reason: 'the weather sibling stays visible');
  });

  testWidgets('an independently certified rise stays beside an indeterminate set from the production adapter',
      (WidgetTester tester) async {
    // A disjoint span of unusable Sun geometry from 13:00 UTC: the morning
    // search certifies sunrise, the afternoon cannot certify or exclude sunset.
    final DateTime unusable = DateTime.utc(2023, 12, 1, 13);
    final double unusableTdb = EphemerisTime.utcToTdbSeconds(unusable, LeapSeconds.at(unusable).offset);
    final JplObservingEphemeris adapter = jpl(evaluate: (TopocentricFrame frame, int target) {
      if (target == 10 && frame.tdb >= unusableTdb) throw StateError('Geometry unavailable');
      return frame.body(target);
    });
    await pump(tester,
        selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 12), current: false), events: adapter);
    await settle(tester);
    final CurrentInput<DayEventSlots> state = container(tester).read(dayEventSlotsStateProvider);
    final DailyAstronomyEvents sun = (state.value!.sun as AstronomyComputed<DailyAstronomyEvents>).value;
    expect(sun.rise, isA<AstronomyEventCrossings>());
    expect(sun.set, isA<AstronomyEventIndeterminate>());
    final DateTime rise = (sun.rise as AstronomyEventCrossings).crossings.single.utc;
    final String riseText = '${rise.hour.toString().padLeft(2, '0')}:${rise.minute.toString().padLeft(2, '0')}';
    expect(cell(tester, 'SUNRISE'), riseText, reason: 'London is on UTC in December');
    expect(cell(tester, 'SUNSET'), '--:--');
    expect(find.text('Unavailable'), findsNothing, reason: 'no reason inside a cell');
    expect(note(tester), 'Sunset unavailable on this date', reason: 'the pill under the cells says which and why');
    expect(find.textContaining('No set'), findsNothing, reason: 'indeterminate is not absence');
    expect(find.text('Stays above the horizon'), findsNothing);
    expect(find.text('Retry'), findsNothing, reason: 'deterministic uncertainty has no Retry');
    expect(cell(tester, 'MOONRISE'), matches(RegExp(r'^\d\d:\d\d$')));
  });

  testWidgets('a fully certified missing set reads as a confirmed absence for that date',
      (WidgetTester tester) async {
    // Tokyo, 24 July 2026: the Moon rises and does not set in the civil day
    // (pinned in phase11_event_reference.json, "Tokyo Moon rise only").
    final DateTime noon = DateTime.utc(2026, 7, 24, 3);
    await pump(tester,
        selection: FixedObserver(tokyo, date: noon, current: false), events: jpl(), now: DateTime.utc(2026, 8, 2));
    await settle(tester);
    final DailyAstronomyEvents moon =
        (container(tester).read(dayEventSlotsStateProvider).value!.moon as AstronomyComputed<DailyAstronomyEvents>).value;
    expect(moon.isComplete, isTrue);
    expect(moon.set, isA<AstronomyEventAbsent>());
    expect(cell(tester, 'MOONRISE'), matches(RegExp(r'^\d\d:\d\d$')));
    expect(cell(tester, 'MOONSET'), 'No set on this date');
    expect(find.text('Unavailable'), findsNothing);
    expect(note(tester), isNull, reason: 'a confirmed absence needs no explanation');
  });

  testWidgets("today's absence follows the place's own civil date, not UTC", (WidgetTester tester) async {
    // 16:30 UTC on 23 July is already 01:30 on 24 July in Tokyo.
    await pump(tester,
        selection: FixedObserver(tokyo, date: DateTime.utc(2026, 7, 24, 3), current: false),
        events: jpl(),
        now: DateTime.utc(2026, 7, 23, 16, 30));
    await settle(tester);
    expect(cell(tester, 'MOONSET'), 'No set today');
  });

  testWidgets('an unsupported date keeps the date and every independent fact, with no Retry',
      (WidgetTester tester) async {
    await pump(tester,
        selection: FixedObserver(london, date: DateTime.utc(2027, 3, 15, 20), current: false), events: jpl());
    await settle(tester);
    expect(find.text('Date not supported'), findsOneWidget);
    expect(find.byType(AstrTimeCell), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Selected night'), findsOneWidget, reason: 'the selected date is kept');
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
  });

  testWidgets('one unsupported body keeps its certified sibling', (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    sky.outcomes[CelestialBody.moon] =
        const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel);
    await pump(tester, sky: sky);
    expect(find.text('06:00'), findsOneWidget);
    expect(find.text('18:00'), findsOneWidget);
    expect(cell(tester, 'MOONRISE'), '--:--');
    expect(cell(tester, 'MOONSET'), '--:--');
    expect(find.text('Date not supported'), findsNothing, reason: 'no reason inside a cell');
    expect(note(tester), 'Moonrise and moonset: date not supported');
    expect(find.text('Rise and set unavailable'), findsNothing);
  });

  testWidgets('a failed body keeps its sibling and both missing events share one note', (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    sky.outcomes[CelestialBody.sun] = const AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.calculation, recoverable: false);
    await pump(tester, sky: sky);
    expect(cell(tester, 'SUNRISE'), '--:--');
    expect(cell(tester, 'SUNSET'), '--:--');
    expect(find.text('06:00'), findsOneWidget, reason: 'the Moon keeps its times');
    expect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info), findsOneWidget, reason: 'one pill, not a stack');
    expect(note(tester), matches(RegExp(r'^Sunrise and sunset unavailable (today|on this date)$')));
    expect(find.text('Rise and set unavailable'), findsNothing);
  });

  group('timesNote words the missing cells in one plain line', () {
    const EventCell time = EventCell(AstrTimeValue.time('06:00'));
    const EventCell gap = EventCell.missing(EventGap.unavailable);
    Map<String, EventCell> cells(EventCell rise, EventCell set, EventCell moonrise, EventCell moonset) =>
        <String, EventCell>{'Sunrise': rise, 'Sunset': set, 'Moonrise': moonrise, 'Moonset': moonset};

    test('none missing: no note', () {
      expect(ConditionsCard.timesNote(cells(time, time, time, time), today: true), isNull);
    });
    test('one missing names the event and the date as the answers do', () {
      expect(ConditionsCard.timesNote(cells(time, time, time, gap), today: true), 'Moonset unavailable today');
      expect(ConditionsCard.timesNote(cells(time, time, time, gap), today: false), 'Moonset unavailable on this date');
    });
    test('several missing are one sentence in time-cell order', () {
      expect(ConditionsCard.timesNote(cells(time, gap, time, gap), today: true), 'Sunset and moonset unavailable today');
      expect(ConditionsCard.timesNote(cells(time, gap, gap, gap), today: false),
          'Sunset, moonrise and moonset unavailable on this date');
    });
    test('a shared date or height limitation is named', () {
      const EventCell date = EventCell.missing(EventGap.dateUnsupported);
      const EventCell height = EventCell.missing(EventGap.heightRequired);
      expect(ConditionsCard.timesNote(cells(time, time, date, date), today: true), 'Moonrise and moonset: date not supported');
      expect(ConditionsCard.timesNote(cells(time, time, height, height), today: true),
          'Moonrise and moonset: verified observer height required');
      expect(ConditionsCard.timesNote(cells(time, gap, date, date), today: true),
          'Sunset, moonrise and moonset unavailable today', reason: 'mixed causes read as plain unavailable');
    });
  });

  testWidgets('the geocentric Moon phase survives a failed topocentric day', (WidgetTester tester) async {
    final JplObservingEphemeris adapter =
        jpl(evaluate: (TopocentricFrame frame, int target) => throw StateError('Geometry unavailable'));
    await pump(tester,
        selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 20), current: false),
        events: adapter,
        extra: <Override>[
          astroEngineProvider.overrideWithValue(JplAstroEngine(loadKernel: () async => kernel)),
        ]);
    await settle(tester);
    final ProviderContainer c = container(tester);
    final AstronomyOutcome<DailyAstronomyEvents> sun = c.read(dayEventSlotsStateProvider).value!.sun;
    expect(sun, isA<AstronomyFailure<DailyAstronomyEvents>>());
    expect(find.text('Rise and set unavailable'), findsOneWidget);
    final CurrentInput<MoonPhaseInfo> phase = await c.read(moonPhaseResultProvider.future);
    expect(phase.value?.illumination, inInclusiveRange(0, 1));
    expect(phase.value?.provenance?.earthRotation, isNull);
  });

  testWidgets(
      'a new place replaces the times and facts in its first frame and rejects the late reply',
      (WidgetTester tester) async {
    final FixedObserver selection = FixedObserver(london);
    final ControlledSky sky = ControlledSky();
    sky.hold[london.latitude] = Completer<void>();
    await pump(tester, selection: selection, sky: sky);
    expect(find.text('06:00'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Loading')), findsWidgets);
    sky.release(london.latitude);
    await tester.pump();
    await tester.pump();
    expect(find.text('06:00'), findsNWidgets(2));

    sky.hold[delhi.latitude] = Completer<void>();
    selection.select(delhi);
    await tester.pump();
    expect(find.text('06:00'), findsNothing,
        reason: 'B must not show A times under its label');
    expect(find.text('18:00'), findsNothing);
    expect(find.text('Reading the sky'), findsOneWidget);
    expect(find.text('Sky data is missing'), findsNothing);

    selection.select(london);
    await tester.pump();
    selection.select(delhi);
    await tester.pump();
    sky.release(delhi.latitude);
    await tester.pump();
    await tester.pump();
    expect(find.text('11:30'), findsNWidgets(2));
    expect(find.text('06:00'), findsNothing);
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget);
  });

  testWidgets('a new date replaces the times at once; a later minute refreshes quietly',
      (WidgetTester tester) async {
    final FixedObserver selection = FixedObserver(london);
    final ControlledSky sky = ControlledSky();
    await pump(tester, selection: selection, sky: sky);
    expect(find.text('06:00'), findsNWidgets(2));
    final int calls = sky.eventCalls;

    selection.selectDate(DateTime.utc(2025, 1, 1, 20, 1));
    await tester.pump();
    expect(find.text('06:00'), findsNWidgets(2), reason: 'same day: quiet');
    expect(find.bySemanticsLabel(RegExp('Loading')), findsNothing);
    expect(sky.eventCalls, calls, reason: "a minute does not change the day's events");

    selection.selectDate(DateTime.utc(2025, 1, 3, 20));
    await tester.pump();
    expect(find.text('06:00'), findsNothing,
        reason: 'another day must not keep the previous times');
    await tester.pump();
    await tester.pump();
    expect(find.text('06:02'), findsNWidgets(2));
    expect(find.text('Selected night'), findsOneWidget);
  });

  testWidgets('a weather failure shows the cloud bar error, not 0%',
      (WidgetTester tester) async {
    await pump(tester, weather: FailingWeather.new);
    expect(find.text('Weather unavailable'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets(
      'new observer hides old cloud in the first frame and rejects late A',
      (WidgetTester tester) async {
    final FixedObserver selection = FixedObserver(london);
    final ControlledWeather weather = ControlledWeather();
    await pump(tester, selection: selection, weather: () => weather);
    weather.requests[london.latitude]!.complete(const Weather(cloudCover: 25));
    await tester.pump();
    await tester.pump();
    expect(find.text('25%'), findsOneWidget);

    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(ConditionsCard)));
    weather.requests[london.latitude] = Completer<Weather>();
    container.invalidate(weatherProvider);
    await tester.pump();
    expect(find.text('25%'), findsOneWidget,
        reason: 'same-input refresh remains quiet');
    selection.select(delhi);
    await tester.pump();
    expect(find.text('25%'), findsNothing,
        reason: 'B must not inherit A cloud');
    expect(find.text('Cloud Cover'), findsOneWidget);
    weather.requests[london.latitude]!.complete(const Weather(cloudCover: 80));
    await tester.pump();
    expect(find.text('80%'), findsNothing);
    weather.requests[delhi.latitude]!.complete(const Weather(cloudCover: 0));
    await tester.pump();
    await tester.pump();
    expect(find.text('0%'), findsOneWidget,
        reason: 'genuine zero remains measured data');
    expect(find.text('Updating'), findsNothing);
  });

  testWidgets('Explore opens the shared atmospherics sheet',
      (WidgetTester tester) async {
    // The sheet watches `visibilityProvider` for its Visibility readout; the
    // real one reads the Hive zone cache, which this test never opens.
    await pump(tester, extra: <Override>[
      visibilityProvider.overrideWith((Ref ref) => VisibilityNotifier(_NoZoneService())),
    ]);
    await tester.tap(find.text('Explore'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(AstrSheet), findsOneWidget);
    expect(find.text('Atmospherics'), findsOneWidget);
  });
}
