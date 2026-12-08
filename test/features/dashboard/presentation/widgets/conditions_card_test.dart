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
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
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
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/repositories/cached_air_quality_repository.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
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
/// A place listed in [hold] waits for [release]; [fail] makes every typed
/// day, night and curve a calculation failure. [outcomes]
/// replaces one body's typed day. A site with a verified height gives times
/// an hour later, so a superseded site's reply is told apart; [gate] holds
/// every typed day until it completes.
class ControlledSky extends Fake implements IQualifiedObservingEphemeris {
  ControlledSky({this.fail = false});
  bool fail;
  final Map<double, Completer<void>> hold = <double, Completer<void>>{};
  final Map<CelestialBody, AstronomyOutcome<DailyAstronomyEvents>> outcomes =
      <CelestialBody, AstronomyOutcome<DailyAstronomyEvents>>{};
  Completer<void>? gate;
  int eventCalls = 0;
  int nightCalls = 0;

  void release(double latitude) => hold.remove(latitude)!.complete();

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    eventCalls++;
    final Completer<void>? held = hold[site.latitudeDegrees];
    if (held != null) await held.future;
    final Completer<void>? all = gate;
    if (all != null) await all.future;
    if (fail) {
      return const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false);
    }
    final AstronomyOutcome<DailyAstronomyEvents>? scripted = outcomes[body];
    if (scripted != null) return scripted;
    final DateTime d = instant.toUtc();
    final int later = site.verifiedHeight == null ? 0 : 1;
    final AstronomyCrossing rise =
        AstronomyCrossing(AstronomyCrossingKind.rise, DateTime.utc(d.year, d.month, d.day, 6 + later, d.day - 1));
    final AstronomyCrossing set =
        AstronomyCrossing(AstronomyCrossingKind.set, DateTime.utc(d.year, d.month, d.day, 18 + later, d.day - 1));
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

  /// The scripted night on the qualified boundary: 18:00 to 06:00 UTC on
  /// the selected UTC date, on the shared site. A place in [hold]
  /// waits for its release; [fail] is a calculation failure.
  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite(
      {required DateTime civilDate, required AstronomyObserverSite site}) async {
    nightCalls++;
    final Completer<void>? held = hold[site.latitudeDegrees];
    if (held != null) await held.future;
    if (fail) return const AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false);
    final DateTime d = civilDate.toUtc();
    final DateTime start = DateTime.utc(d.year, d.month, d.day, 18);
    return AstronomyComputed<ObservingNight>(
        NightInterval(
            civilDate: DateTime(d.year, d.month, d.day),
            frameStart: DateTime.utc(d.year, d.month, d.day, 12),
            frameEnd: DateTime.utc(d.year, d.month, d.day + 1, 12),
            start: start,
            end: start.add(const Duration(hours: 12)),
            hasSunset: true,
            hasSunrise: true),
        _scripted);
  }

  /// The scripted altitudes on the qualified boundary: whole-interval curves
  /// every 15 minutes from [start], with the last sample at [end].
  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory(
      {required CelestialBody body,
      required DateTime start,
      required DateTime end,
      required AstronomyObserverSite site}) async {
    if (fail) return const AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false);
    final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
    for (DateTime t = start;; t = t.add(const Duration(minutes: 15))) {
      final DateTime at = t.isBefore(end) ? t : end;
      samples.add((utc: at, altitudeDegrees: _altitude(body, at.difference(start).inMinutes ~/ 60)));
      if (at == end) break;
    }
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: samples), _scripted);
  }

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

class _MockAirQualityRepository extends Mock implements CachedAirQualityRepository {}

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
    double textScale = 1,
    List<Override> extra = const <Override>[],
    CurrentInput<AirQualityReading>? aq,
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
          qualifiedObservingEphemerisProvider.overrideWithValue(events ?? scripted),
          if (now != null) observerClockProvider.overrideWithValue(() => now),
          astrContextProvider
              .overrideWith(() => selection ?? FixedObserver(observer)),
          weatherProvider.overrideWith(weather as WeatherNotifier Function()? ??
              MockWeatherNotifier.new),
          // The cards read the keyed air-quality state; without a value it is pending, so
          // nothing reaches for the Hive box.
          airQualityInputStateProvider.overrideWithValue(aq ?? const CurrentInput<AirQualityReading>.pending(null)),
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
        child: MaterialApp(
            builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
            home: const Scaffold(body: SingleChildScrollView(child: ConditionsCard()))),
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

  /// The cell under [label].
  AstrTimeCell timeCell(WidgetTester tester, String label) =>
      tester.widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)));

  /// What the cell under [label] shows.
  String cell(WidgetTester tester, String label) {
    final AstrTimeCell c = timeCell(tester, label);
    return c.state == AstrDataState.data ? (c.time ?? '--:--') : c.state == AstrDataState.loading ? 'Loading' : 'Unavailable';
  }

  /// The four cells are drawn and show nothing but a time or `--:--`.
  void onlyTimesOrDashes(WidgetTester tester) {
    expect(find.byType(AstrTimeCell), findsNWidgets(4), reason: 'the four cells are always there');
    for (final String label in <String>['SUNRISE', 'SUNSET', 'MOONRISE', 'MOONSET']) {
      expect(cell(tester, label), matches(RegExp(r'^(\d\d:\d\d(, \d\d:\d\d)*|--:--)$')), reason: label);
    }
    expect(find.byType(AstrStatus), findsNothing, reason: 'no status block in place of the cells');
    for (final String text in <String>[
      'Unavailable',
      'No set today',
      'No rise today',
      'No set on this date',
      'No rise on this date',
      'Stays above the horizon',
      'Stays below the horizon',
    ]) {
      expect(find.text(text), findsNothing, reason: '$text is never drawn in a cell');
    }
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

  testWidgets('a whole failed operation keeps four --:-- cells with one note, and the cloud stays',
      (WidgetTester tester) async {
    await pump(tester, sky: ControlledSky(fail: true));
    onlyTimesOrDashes(tester);
    expect(find.text('--:--'), findsNWidgets(4), reason: 'no fake event times');
    expect(note(tester), matches(RegExp(r'^Rise and set times unavailable (today|on this date)$')));
    expect(find.text('Rise and set unavailable'), findsNothing);
    expect(find.textContaining("doesn't"), findsNothing, reason: 'a failure is never an absence');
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
    expect(timeCell(tester, 'SUNSET').spoken, isNull, reason: 'heard as Unavailable, not as an absence');
    onlyTimesOrDashes(tester);
    expect(note(tester), 'Sunset unavailable on this date', reason: 'the pill under the cells says which and why');
    expect(find.textContaining("doesn't"), findsNothing, reason: 'indeterminate is not absence');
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
    expect(cell(tester, 'MOONSET'), '--:--', reason: 'nothing but a time or --:-- in a cell');
    expect(timeCell(tester, 'MOONSET').spoken, 'No set on this date', reason: 'a screen reader still hears the answer');
    expect(find.bySemanticsLabel(RegExp(r'MOONSET\s+No set on this date')), findsOneWidget);
    onlyTimesOrDashes(tester);
    expect(note(tester), "The Moon doesn't set on this date", reason: 'the pill states the fact plainly');
  });

  testWidgets("today's absence follows the place's own civil date, not UTC", (WidgetTester tester) async {
    // 16:30 UTC on 23 July is already 01:30 on 24 July in Tokyo.
    await pump(tester,
        selection: FixedObserver(tokyo, date: DateTime.utc(2026, 7, 24, 3), current: false),
        events: jpl(),
        now: DateTime.utc(2026, 7, 23, 16, 30));
    await settle(tester);
    expect(cell(tester, 'MOONSET'), '--:--');
    expect(timeCell(tester, 'MOONSET').spoken, 'No set today');
    expect(note(tester), "The Moon doesn't set today");
  });

  testWidgets('an unsupported date keeps the date and every independent fact, with no Retry',
      (WidgetTester tester) async {
    await pump(tester,
        selection: FixedObserver(london, date: DateTime.utc(2027, 3, 15, 20), current: false), events: jpl());
    await settle(tester);
    onlyTimesOrDashes(tester);
    expect(find.text('--:--'), findsNWidgets(4));
    expect(note(tester), 'Rise and set times not supported for this date');
    expect(find.text('Date not supported'), findsNothing, reason: 'no status block in place of the cells');
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Selected night'), findsOneWidget, reason: 'the selected date is kept');
    expect(find.text('Sky data is missing'), findsOneWidget, reason: 'the night facts need the same supported night (D-13)');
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
    expect(note(tester), 'Moonrise and moonset not supported for this date');
    onlyTimesOrDashes(tester);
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
    onlyTimesOrDashes(tester);
  });

  testWidgets('verified height for both bodies keeps the four cells with one note', (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    for (final CelestialBody body in <CelestialBody>[CelestialBody.sun, CelestialBody.moon]) {
      sky.outcomes[body] = const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>();
    }
    await pump(tester, sky: sky);
    onlyTimesOrDashes(tester);
    expect(find.text('--:--'), findsNWidgets(4));
    expect(note(tester), 'Rise and set times need a verified observer height');
    expect(find.text('Verified observer height required'), findsNothing);
  });

  // Task 2 (D-01 to D-03, D-10, T-11-09): local recovery on the real Home
  // route. Only a recoverable failure offers Retry, beside the pill; it runs
  // the same key's day once, stays busy and in place, and recovers quietly.

  /// The Retry beside the times note, if any.
  Finder timesRetry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');

  testWidgets('a recoverable failure offers one Retry beside the pill that reloads the kernel and recovers quietly',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    int loads = 0;
    final Completer<SpkType2> second = Completer<SpkType2>();
    // The production adapter: the first kernel read fails in a way a new
    // attempt can fix; the second waits, so the busy state can be seen.
    final JplObservingEphemeris adapter = JplObservingEphemeris(loadKernel: () async {
      loads++;
      if (loads == 1) throw StateError('Kernel could not be read');
      return second.future;
    });
    final ControlledSky sky = ControlledSky();
    await pump(tester,
        sky: sky,
        selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 12), current: false),
        events: adapter);
    await settle(tester);
    final DayEventSlots slots = container(tester).read(dayEventSlotsStateProvider).value!;
    expect(slots.sun, isA<AstronomyFailure<DailyAstronomyEvents>>());
    expect((slots.sun as AstronomyFailure<DailyAstronomyEvents>).recoverable, isTrue);
    onlyTimesOrDashes(tester);
    expect(find.text('--:--'), findsNWidgets(4), reason: 'no fake event times');
    expect(note(tester), 'Rise and set times unavailable on this date');
    expect(timesRetry(), findsOneWidget, reason: 'one local Retry for the times');
    expect(find.descendant(of: find.byType(AstrTimeCell), matching: find.text('Retry')), findsNothing,
        reason: 'never inside a cell');
    final Rect pill = tester.getRect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
    final Rect retry = tester.getRect(timesRetry());
    final Rect cells = tester.getRect(find.ancestor(of: find.text('SUNRISE'), matching: find.byType(IntrinsicHeight)));
    expect(retry.top, greaterThanOrEqualTo(cells.bottom), reason: 'with the pill, below the cells');
    // The test font is wider than Satoshi, so here the long note fills the
    // line and the Retry wraps under it; astr_widgets_test checks beside.
    expect(retry.overlaps(pill), isFalse, reason: 'beside or under the pill, never over it');
    expect(retry.left >= pill.right || retry.top >= pill.bottom, isTrue);
    expect(find.text('Sky data is missing'), findsOneWidget, reason: 'the night facts read the same failed kernel');
    expect(find.text('10%'), findsOneWidget, reason: 'the weather sibling stays');
    final int nights = sky.nightCalls;

    await tester.tap(timesRetry());
    await tester.pump();
    expect(loads, 2, reason: 'Retry reads the kernel again for the same key');
    // While it runs the times are exactly their Loading variant (owner, 4 December 2026).
    expect(find.descendant(of: find.byType(AstrTimeCell), matching: find.byType(AstrSpinner)), findsNWidgets(4));
    expect(note(tester), isNull, reason: 'no note while loading');
    expect(timesRetry(), findsNothing, reason: 'nothing to press twice');
    expect(find.text('--:--'), findsNothing, reason: 'no previous value, no placeholder time');
    expect(find.text('10%'), findsOneWidget, reason: 'the cloud stays');

    second.complete(kernel);
    await settle(tester);
    expect(cell(tester, 'SUNRISE'), matches(RegExp(r'^\d\d:\d\d$')));
    expect(cell(tester, 'MOONRISE'), matches(RegExp(r'^\d\d:\d\d$')));
    expect(note(tester), isNull, reason: 'the times replace the note quietly');
    expect(timesRetry(), findsNothing);
    expect(find.textContaining('Updated'), findsNothing, reason: 'no success message');
    expect(sky.nightCalls, nights, reason: 'Retry does not rerun the night or other regions');
    expect(find.text('Selected night'), findsOneWidget, reason: 'the selected date is kept');
    semantics.dispose();
  });

  testWidgets('one body with a recoverable failure keeps its sibling, the times load during Retry, and they reflow at 200% text',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ControlledSky sky = ControlledSky();
    sky.outcomes[CelestialBody.sun] = const AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.kernelLoad, recoverable: true);
    await pump(tester, sky: sky, textScale: 2);
    expect(tester.takeException(), isNull, reason: 'nothing overflows at 200%');
    expect(cell(tester, 'SUNRISE'), '--:--');
    expect(cell(tester, 'MOONRISE'), '06:00', reason: 'the Moon keeps its times');
    expect(note(tester), matches(RegExp(r'^Sunrise and sunset unavailable (today|on this date)$')));
    expect(timesRetry(), findsOneWidget);
    final Rect pill = tester.getRect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
    final Rect retry = tester.getRect(timesRetry());
    final Rect card = tester.getRect(find.byType(AstrConditionsCard));
    expect(retry.top, greaterThanOrEqualTo(pill.bottom), reason: 'at 200% the Retry wraps under the pill');
    expect(retry.center.dx, closeTo(card.center.dx, 1), reason: 'still centred');
    expect(retry.right, lessThanOrEqualTo(card.right));
    expect(pill.right, lessThanOrEqualTo(card.right));

    sky.outcomes.clear();
    sky.gate = Completer<void>();
    await tester.tap(timesRetry());
    await tester.pump();
    expect(cell(tester, 'MOONRISE'), 'Loading', reason: 'a running Retry is the times\' Loading variant');
    expect(timesRetry(), findsNothing);
    expect(find.text('8 dark hours, moon up for 3'), findsOneWidget, reason: 'the facts stay');
    expect(tester.takeException(), isNull);
    sky.gate!.complete();
    await settle(tester);
    expect(cell(tester, 'SUNRISE'), '06:00');
    expect(note(tester), isNull);
    expect(timesRetry(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deterministic outcomes offer no Retry', (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    sky.outcomes[CelestialBody.sun] = const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.kernel);
    sky.outcomes[CelestialBody.moon] = const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>();
    await pump(tester, sky: sky);
    expect(note(tester), matches(RegExp(r'^Rise and set times unavailable (today|on this date)$')));
    expect(timesRetry(), findsNothing, reason: 'an unsupported date and a height requirement are not retried');
    sky.outcomes[CelestialBody.sun] = const AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.kernelLoad, recoverable: false);
    container(tester).invalidate(dayEventSlotsResultProvider);
    await settle(tester);
    expect(timesRetry(), findsNothing, reason: 'a malformed kernel would fail again');
  });

  testWidgets('a site without a verified height needs one on the real route, with no Retry',
      (WidgetTester tester) async {
    // Production sites are ground sites with an assumed 0 m height; a site
    // that is not on the ground needs a verified WGS84 height (D-10).
    await pump(tester,
        selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 12), current: false),
        events: jpl(),
        extra: <Override>[
          astronomyObserverSiteProvider.overrideWithValue(const AstronomyObserverSite(
              latitudeDegrees: 51.4779, longitudeDegrees: -0.0015, timeZoneId: 'Europe/London', isGroundSite: false)),
        ]);
    await settle(tester);
    final DayEventSlots slots = container(tester).read(dayEventSlotsStateProvider).value!;
    expect(slots.sun, isA<AstronomyVerifiedHeightRequired<DailyAstronomyEvents>>());
    expect(slots.moon, isA<AstronomyVerifiedHeightRequired<DailyAstronomyEvents>>());
    onlyTimesOrDashes(tester);
    expect(note(tester), 'Rise and set times need a verified observer height');
    expect(timesRetry(), findsNothing);
    expect(find.text('Sky data is missing'), findsOneWidget, reason: 'the night facts need the same verified height (D-10)');
    expect(find.text('10%'), findsOneWidget);
  });

  testWidgets('a new effective height is a new key: pending at once, and the superseded reply is dropped',
      (WidgetTester tester) async {
    const AstronomyObserverSite ground =
        AstronomyObserverSite(latitudeDegrees: 51.5, longitudeDegrees: 0, timeZoneId: 'Europe/London');
    const AstronomyObserverSite surveyed = AstronomyObserverSite(
        latitudeDegrees: 51.5,
        longitudeDegrees: 0,
        timeZoneId: 'Europe/London',
        verifiedHeight: VerifiedEllipsoidalHeight(metres: 120, source: 'survey'));
    final StateProvider<AstronomyObserverSite> site = StateProvider<AstronomyObserverSite>((Ref ref) => ground);
    final ControlledSky sky = ControlledSky();
    await pump(tester, sky: sky, extra: <Override>[
      astronomyObserverSiteProvider.overrideWith((Ref ref) => ref.watch(site)),
    ]);
    expect(find.text('06:00'), findsNWidgets(2));
    final ProviderContainer c = container(tester);

    sky.gate = Completer<void>();
    c.read(site.notifier).state = surveyed;
    await tester.pump();
    expect(c.read(dayEventSlotsInputKeyProvider)!.astronomyHeight, isA<VerifiedEllipsoidalHeight>());
    expect(find.text('06:00'), findsNothing, reason: "the old height's times are not shown under the new key");
    expect(find.text('Retry'), findsNothing);

    // Back to the ground site before the surveyed reply arrives.
    c.read(site.notifier).state = ground;
    await tester.pump();
    sky.gate!.complete();
    await settle(tester);
    expect(find.text('07:00'), findsNothing, reason: "the superseded site's late reply is never shown");
    expect(find.text('06:00'), findsNWidgets(2));
  });

  testWidgets('a whole day above and a missing set are stated together in one pill',
      (WidgetTester tester) async {
    final ControlledSky sky = ControlledSky();
    final DateTime start = DateTime.utc(2025);
    final DateTime end = DateTime.utc(2025, 1, 2);
    sky.outcomes[CelestialBody.sun] = AstronomyComputed<DailyAstronomyEvents>(
        DailyAstronomyEvents(
          startUtc: start,
          endUtc: end,
          crossings: const <AstronomyCrossing>[],
          rise: const AstronomyEventAbsent(),
          set: const AstronomyEventAbsent(),
          wholeDayState: AstronomyHorizonState.alwaysAbove,
        ),
        _scripted);
    final AstronomyCrossing moonrise = AstronomyCrossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 9));
    sky.outcomes[CelestialBody.moon] = AstronomyComputed<DailyAstronomyEvents>(
        DailyAstronomyEvents(
          startUtc: start,
          endUtc: end,
          crossings: <AstronomyCrossing>[moonrise],
          rise: AstronomyEventCrossings(<AstronomyCrossing>[moonrise]),
          set: const AstronomyEventAbsent(),
        ),
        _scripted);
    await pump(tester, sky: sky);
    onlyTimesOrDashes(tester);
    expect(cell(tester, 'SUNRISE'), '--:--');
    expect(timeCell(tester, 'SUNRISE').spoken, 'Stays above the horizon');
    expect(cell(tester, 'MOONRISE'), '09:00');
    expect(timeCell(tester, 'MOONSET').spoken, matches(RegExp(r'^No set (today|on this date)$')));
    expect(note(tester), matches(RegExp(r"^The Sun stays up all day( on this date)? · The Moon doesn't set (today|on this date)$")));
    expect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info), findsOneWidget, reason: 'one pill, not a stack');
  });

  group('timesNote says why cells have no time in one plain line', () {
    const EventCell time = EventCell(AstrTimeValue.time('06:00'));
    const EventCell gap = EventCell.missing(EventGap.unavailable);
    const EventCell date = EventCell.missing(EventGap.dateUnsupported);
    const EventCell height = EventCell.missing(EventGap.heightRequired);
    const EventCell noSet = EventCell(AstrTimeValue.none('No set today'));
    String? words(BodyEvents sun, BodyEvents moon, {bool today = true}) =>
        ConditionsCard.timesNote(sun: sun, moon: moon, today: today);

    test('every time known: no note', () {
      expect(words(const BodyEvents(time, time), const BodyEvents(time, time)), isNull);
    });
    test('one missing names the event and the date', () {
      expect(words(const BodyEvents(time, time), const BodyEvents(time, gap)), 'Moonset unavailable today');
      expect(words(const BodyEvents(time, time), const BodyEvents(time, gap), today: false),
          'Moonset unavailable on this date');
    });
    test('several missing are one phrase in time-cell order', () {
      expect(words(const BodyEvents(time, gap), const BodyEvents(time, gap)), 'Sunset and moonset unavailable today');
      expect(words(const BodyEvents(time, gap), const BodyEvents(gap, gap), today: false),
          'Sunset, moonrise and moonset unavailable on this date');
    });
    test('all four with one cause are the rise and set times', () {
      expect(words(const BodyEvents(gap, gap), const BodyEvents(gap, gap)), 'Rise and set times unavailable today');
      expect(words(const BodyEvents(gap, gap), const BodyEvents(gap, gap), today: false),
          'Rise and set times unavailable on this date');
      expect(words(const BodyEvents(date, date), const BodyEvents(date, date)),
          'Rise and set times not supported for this date');
      expect(words(const BodyEvents(height, height), const BodyEvents(height, height)),
          'Rise and set times need a verified observer height');
    });
    test('one body with a date or height limitation is named plainly', () {
      expect(words(const BodyEvents(time, time), const BodyEvents(date, date)),
          'Moonrise and moonset not supported for this date');
      expect(words(const BodyEvents(time, time), const BodyEvents(height, height)),
          'Moonrise and moonset need a verified observer height');
      expect(words(const BodyEvents(time, gap), const BodyEvents(date, date)),
          'Sunset, moonrise and moonset unavailable today', reason: 'mixed causes read as plain unavailable');
    });
    test('a confirmed answer is stated after the missing events, in the same pill', () {
      expect(words(const BodyEvents(time, time), const BodyEvents(time, noSet, "The Moon doesn't set today")),
          "The Moon doesn't set today");
      expect(words(const BodyEvents(time, gap), const BodyEvents(time, noSet, "The Moon doesn't set today")),
          "Sunset unavailable today · The Moon doesn't set today");
      expect(
          words(const BodyEvents(noSet, noSet, 'The Sun stays up all day'),
              const BodyEvents(time, noSet, "The Moon doesn't set today")),
          "The Sun stays up all day · The Moon doesn't set today");
    });
  });

  group('eventCells puts no words in a cell', () {
    String? local(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    AstronomyComputed<DailyAstronomyEvents> day(AstronomyEventSlot rise, AstronomyEventSlot set,
            {AstronomyHorizonState? whole}) =>
        AstronomyComputed<DailyAstronomyEvents>(
            DailyAstronomyEvents(
              startUtc: DateTime.utc(2025),
              endUtc: DateTime.utc(2025, 1, 2),
              crossings: const <AstronomyCrossing>[],
              rise: rise,
              set: set,
              wholeDayState: whole,
            ),
            _scripted);

    test('absence of both events', () {
      final BodyEvents e = ConditionsCard.eventCells(day(const AstronomyEventAbsent(), const AstronomyEventAbsent()),
          body: 'Moon', today: false, local: local);
      expect(e.rise.value.time, isNull);
      expect(e.rise.value.spoken, 'No rise on this date');
      expect(e.set.value.spoken, 'No set on this date');
      expect(e.fact, "The Moon doesn't rise or set on this date");
    });
    test('a whole day below the horizon', () {
      final BodyEvents e = ConditionsCard.eventCells(
          day(const AstronomyEventAbsent(), const AstronomyEventAbsent(), whole: AstronomyHorizonState.alwaysBelow),
          body: 'Sun',
          today: true,
          local: local);
      expect(e.rise.value.time, isNull);
      expect(e.rise.value.spoken, 'Stays below the horizon');
      expect(e.fact, 'The Sun stays below the horizon all day');
      expect(e.rise.gap, isNull, reason: 'an answer, not a missing value');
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
    expect(cell(tester, 'SUNRISE'), '--:--');
    expect(cell(tester, 'SUNSET'), '--:--');
    expect(note(tester), 'Rise and set times unavailable on this date', reason: 'both topocentric days failed');
    onlyTimesOrDashes(tester);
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

  group('the AQI foot of the cloud bar (AIR-04, D-02, D-03)', () {
    final DateTime clock = DateTime.utc(2025, 1, 1, 10);

    AirQualityReading reading({int? aqi = 42, bool stale = false, DateTime? fetchedAt}) => AirQualityReading(
          hourStart: DateTime.utc(2025, 1, 1, 20),
          usAqi: aqi,
          aod550: 0.1,
          fetchedAt: fetchedAt ?? DateTime.utc(2025, 1, 1, 9),
          stale: stale,
        );

    CurrentInput<AirQualityReading> ready(AirQualityReading r) => CurrentInput<AirQualityReading>.ready(null, r);
    CurrentInput<AirQualityReading> failed({bool unsupported = false}) => CurrentInput<AirQualityReading>.failed(
        null, AirQualityUnavailableFailure(unsupported: unsupported, retryable: !unsupported));

    AstrCloudAqi? foot(WidgetTester tester) => tester.widget<AstrConditionsCard>(find.byType(AstrConditionsCard)).aqi;
    final Finder retry = find.byType(AstrBusyAction);

    testWidgets('pending is the loading foot', (WidgetTester tester) async {
      await pump(tester, now: clock);
      expect(foot(tester)!.state, AstrDataState.loading);
      expect(retry, findsNothing);
    });

    testWidgets('a covered hour is a toned badge with the value, no note and no Retry', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: ready(reading()));
      expect(foot(tester)!.state, AstrDataState.data);
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsOneWidget);
      expect(note(tester), isNull);
      expect(retry, findsNothing);
    });

    testWidgets('a stale reading keeps its value with the note Air quality updated 09:00', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: ready(reading(stale: true)));
      expect(foot(tester)!.state, AstrDataState.stale);
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsOneWidget);
      expect(note(tester), 'Air quality updated 09:00');
      expect(retry, findsNothing);
    });

    testWidgets('the updated time is the observed place time, not the phone time', (WidgetTester tester) async {
      await pump(tester, observer: tokyo, now: clock, aq: ready(reading(stale: true)));
      expect(note(tester), 'Air quality updated 18:00');
    });

    testWidgets('a fetch on another local date carries the date', (WidgetTester tester) async {
      await pump(tester,
          now: clock, aq: ready(reading(stale: true, fetchedAt: DateTime.utc(2024, 12, 31, 9))));
      expect(note(tester), 'Air quality updated 31 Dec, 09:00');
    });

    testWidgets('a missing US AQI is unavailable with the note and a Retry', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: ready(reading(aqi: null)));
      expect(foot(tester)!.state, AstrDataState.unavailable);
      expect(note(tester), 'Air quality unavailable');
      expect(retry, findsOneWidget);
    });

    testWidgets('a recoverable failure is unavailable with the note and a Retry', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: failed());
      expect(foot(tester)!.state, AstrDataState.unavailable);
      expect(note(tester), 'Air quality unavailable');
      expect(retry, findsOneWidget);
    });

    testWidgets('an unsupported date has its own note and no Retry', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: failed(unsupported: true));
      expect(foot(tester)!.state, AstrDataState.unavailable);
      expect(note(tester), 'Air quality not supported for this date');
      expect(retry, findsNothing);
    });

    testWidgets('a cloud error keeps a data foot, and the cloud Retry is never the AQI Retry',
        (WidgetTester tester) async {
      await pump(tester, now: clock, weather: FailingWeather.new, aq: ready(reading()));
      expect(find.widgetWithText(AstrPill, 'US AQI 42'), findsOneWidget);
      expect(foot(tester)!.onRetry, isNull);
      expect(find.text('Weather service unavailable'), findsOneWidget);
    });

    testWidgets('a cloud data bar keeps its percentage beside an unavailable foot', (WidgetTester tester) async {
      await pump(tester, now: clock, aq: failed());
      expect(find.text('10%'), findsOneWidget);
      expect(find.text('Cloud Cover'), findsOneWidget);
      expect(note(tester), 'Air quality unavailable');
    });

    testWidgets('Retry asks the repository to refresh once and the foot is exactly the loading foot until it settles',
        (WidgetTester tester) async {
      final _MockAirQualityRepository repository = _MockAirQualityRepository();
      final Completer<DataEnvelope<AirQualityForecast>> refreshed = Completer<DataEnvelope<AirQualityForecast>>();
      final DataEnvelope<AirQualityForecast> covering = DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(
          hours: <AirQualityHour>[AirQualityHour(time: DateTime.utc(2025, 1, 1, 20), usAqi: 42, aod550: 0.1)],
          grid: const AirQualityGrid(latitude: 51.5, longitude: 0),
        ),
      );
      when(() => repository.refreshLocation(london, explicit: true)).thenAnswer((_) => refreshed.future);
      await pump(tester, now: clock, aq: failed(), extra: <Override>[
        airQualityRepositoryProvider.overrideWithValue(repository),
        airQualityForecastProvider.overrideWith((Ref ref) async => covering),
      ]);
      await settle(tester);
      expect(retry, findsOneWidget);

      await tester.tap(retry);
      await tester.pump();
      verify(() => repository.refreshLocation(london, explicit: true)).called(1);
      expect(foot(tester)!.retryBusy, isTrue);
      expect(retry, findsNothing, reason: 'the foot draws exactly the loading foot: no note, no Retry');
      expect(note(tester), isNull);

      refreshed.complete(covering);
      await settle(tester);
      expect(foot(tester)!.retryBusy, isFalse);
      expect(retry, findsOneWidget, reason: 'the overridden state still reports the failure');
    });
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
