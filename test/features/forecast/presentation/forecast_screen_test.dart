// Forecast rows follow the shared place and date: a new selection shows its
// own nights loading in the first frame, independent facts stay through
// missing inputs, a withheld rating says why beside it, Retry is local and
// only for recoverable failures, and recovery is quiet (D-07/D-08, D-16 to
// D-20; 10-UI-SPEC S3/S4).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/forecast_screen.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Illumination 0.25 + (day % 5) / 10: 12 November is 45%, 13 is 55%, 14 is 65%.
class FakeEngine extends Fake implements IAstroEngine {
  FakeEngine({this.answer});

  final Future<Either<Failure, MoonPhaseInfo>>? Function(DateTime)? answer;

  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async =>
      await answer?.call(time) ??
      Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.25 + (time.day % 5) / 10, phaseAngle: 90));
}

class _NoService extends Mock implements ILightPollutionService {}

class _NoWeather extends Fake implements IWeatherRepository {}

/// A measured zone 3 that follows the selected place.
class FollowingZone extends VisibilityNotifier {
  FollowingZone(GeoLocation place) : super(_NoService()) {
    at(place);
  }
  void at(GeoLocation place) => state = VisibilityState(
      lightPollution: const LightPollution(
          visibilityIndex: 3, artificialRatio: 0.3, radiance: 0.3, mpsas: 21.2, source: LightPollutionSource.precise, zone: '3'),
      availability: Availability.available,
      location: place);
}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.initial);
  final AstrContext initial;
  DateTime? requested;
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
  @override
  void updateDate(DateTime date) {
    requested = date;
    select(state.value!.copyWith(selectedDate: date, isCurrentTime: false));
  }
}

/// Weather Retry held open by [gate], so its busy state can be seen.
class GatedWeather extends WeatherNotifier {
  static Completer<void> gate = Completer<void>();
  static int refreshes = 0;
  @override
  Future<void> refresh() async {
    refreshes++;
    await gate.future;
    ref.invalidate(weatherForecastProvider);
  }
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  const GeoLocation tLondon = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
  const GeoLocation tMadrid = GeoLocation(latitude: 40.4, longitude: -3.7, name: 'Madrid');
  final DateTime tNow = DateTime.utc(2026, 11, 10, 15);
  final (DateTime, DateTime) tWindow = (DateTime.utc(2026, 11, 8), DateTime.utc(2026, 11, 13));
  const DataEnvelope<WeatherForecast> tOffline = DataEnvelope<WeatherForecast>.failed(FailureReason.offline);

  DataEnvelope<WeatherForecast> weather({double cloud = 20, DateTime? from}) => DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1),
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0),
          hours: <HourlyForecast>[
            for (int i = 0; i < 120; i++)
              HourlyForecast(
                  time: (from ?? DateTime.utc(2026, 11, 8)).add(Duration(hours: i)),
                  cloudCover: cloud,
                  temperatureC: 8,
                  humidity: 70,
                  windSpeedKph: 6,
                  seeingScore: 5,
                  seeingLabel: 'Good',
                  weatherCode: 1,
                  lastUpdated: tNow),
          ],
        ),
      );

  late Map<String, Completer<DataEnvelope<WeatherForecast>>> replies;
  late DataEnvelope<WeatherForecast> Function(GeoLocation) answer;
  late bool deferred;
  late FixedContext context;

  setUp(() {
    replies = <String, Completer<DataEnvelope<WeatherForecast>>>{};
    answer = (GeoLocation _) => weather();
    deferred = false;
    GatedWeather.refreshes = 0;
  });

  List<Override> overrides(DateTime selected, {
    List<Override> extra = const <Override>[],
    DateTime? clock,
    IAstroEngine? engine,
    (DateTime, DateTime)? weatherWindow,
  }) {
    context = FixedContext(AstrContext(selectedDate: selected, location: tLondon));
    return <Override>[
      astrContextProvider.overrideWith(() => context),
      weatherForecastProvider.overrideWith((Ref ref) async {
        final AstrContext observer = await ref.watch(astrContextProvider.future);
        if (!deferred) return answer(observer.location);
        return replies.putIfAbsent(observer.location.name!, Completer<DataEnvelope<WeatherForecast>>.new).future;
      }),
      weatherRepositoryProvider.overrideWithValue(_NoWeather()),
      weatherProvider.overrideWith(GatedWeather.new),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => weatherWindow ?? tWindow),
      observerClockProvider.overrideWithValue(() => clock ?? tNow),
      visibilityProvider.overrideWith((Ref ref) {
        final FollowingZone zone = FollowingZone(tLondon);
        ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (_, AsyncValue<AstrContext> next) {
          final GeoLocation? place = next.valueOrNull?.location;
          if (place != null) zone.at(place);
        });
        return zone;
      }),
      astroEngineProvider.overrideWithValue(engine ?? FakeEngine()),
      ...extra,
    ];
  }

  Widget app(List<Override> overrides, {double textScale = 1}) => ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
          routerConfig: GoRouter(initialLocation: '/forecast', routes: <RouteBase>[
            GoRoute(path: '/', builder: (_, __) => const Text('HOME')),
            GoRoute(path: '/forecast', builder: (_, __) => const ForecastScreen()),
          ]),
        ),
      );

  /// Lets the providers answer; the spinners never settle, so no pumpAndSettle.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Finder bars() => find.byType(AstrRatingBars);

  /// Each row in order: its title, its facts line and the words of the pill
  /// beside it (null when the row shows a rating or a spinner instead).
  List<(String, String?, String?)> rows() => <(String, String?, String?)>[
        for (final AstrListRow row in find.byType(AstrListRow).evaluate().map((Element e) => e.widget as AstrListRow))
          (
            row.title,
            row.subtitle,
            find
                .descendant(of: find.byWidget(row), matching: find.byType(AstrPill))
                .evaluate()
                .map((Element e) => (e.widget as AstrPill).text)
                .firstOrNull,
          ),
      ];

  /// A surface tall enough to lay out all seven rows and the Retry status.
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('each rating is named beside its bars', (WidgetTester tester) async {
    tall(tester);
    const ObserverInputKey key = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'forecast-test');
    final List<ForecastDayState> days = <ForecastDayState>[
      for (int i = 1; i <= 5; i++)
        ForecastDayState(
          night: tz.TZDateTime(tz.getLocation('Europe/London'), 2026, 11, 9 + i, 22),
          weather: const CurrentInput<ForecastWeather>.ready(key, ForecastWeather(cloudCover: 10)),
          moon: const CurrentInput<double>.ready(key, 0.5),
          rating: CurrentInput<int>.ready(key, i),
        ),
    ];
    await tester.pumpWidget(app(overrides(tNow, extra: <Override>[
      forecastStateProvider.overrideWithValue(CurrentInput<List<ForecastDayState>>.ready(key, days)),
    ])));
    await settle(tester);
    expect(find.text('Today'), findsOneWidget);
    for (final String label in <String>['BAD', 'POOR', 'FAIR', 'GOOD', 'EXCELLENT']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.widgetList<AstrRatingBars>(bars()).map((AstrRatingBars b) => b.lit), <int>[1, 2, 3, 4, 5]);
    expect(find.textContaining('Cloud 10%'), findsNWidgets(5));
    expect(find.textContaining('Moon 50% lit'), findsNWidgets(5));
  });

  testWidgets("a new place shows its own nights loading in the first frame, never the previous ratings",
      (WidgetTester tester) async {
    tall(tester);
    deferred = true;
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    replies['London']!.complete(weather());
    await settle(tester);
    expect(bars(), findsNWidgets(3), reason: 'London is rated where the weather is supported');

    context.select(AstrContext(selectedDate: tNow, location: tMadrid));
    await tester.pump();
    expect(bars(), findsNothing, reason: "London's ratings must not appear under Madrid");
    expect(find.textContaining('Cloud 20%'), findsNothing);
    expect(find.text('Today'), findsOneWidget, reason: "Madrid's nights keep their place in the list");
    expect(find.textContaining('Cloud loading'), findsNWidgets(7));

    await settle(tester);
    expect(find.textContaining('Moon 45% lit'), findsOneWidget, reason: 'the Moon shows before the weather');
    expect(find.textContaining('Cloud loading'), findsNWidgets(7));
    expect(bars(), findsNothing);

    replies['Madrid']!.complete(weather(cloud: 90, from: DateTime.utc(2026, 11, 7, 23)));
    await settle(tester);
    expect(find.textContaining('Cloud 90%'), findsNWidgets(3));
    expect(bars(), findsNWidgets(3));
  });

  testWidgets('at 01:00 the list starts at the night in progress and the next row is Today (WR-09)',
      (WidgetTester tester) async {
    tall(tester);
    // 01:00 on Wednesday 11 November in London: the night that began on Tuesday evening.
    final DateTime early = DateTime.utc(2026, 11, 11, 1);
    await tester.pumpWidget(app(overrides(early, clock: early)));
    await settle(tester);
    final List<Widget> rows = tester.widgetList(find.byType(AstrListRow)).toList();
    expect(rows, hasLength(7));
    expect((rows.first as AstrListRow).title, 'Tuesday', reason: 'the night in progress began on 10 November');
    expect((rows[1] as AstrListRow).title, 'Today');
    expect((rows.first as AstrListRow).subtitle, startsWith('Nov 10'));
    expect((rows[1] as AstrListRow).subtitle, startsWith('Nov 11'));
  });

  testWidgets('a new date starts the list at that night in the first frame', (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    expect(find.text('Today'), findsOneWidget);
    context.select(AstrContext(selectedDate: DateTime.utc(2026, 11, 11, 20), location: tLondon, isCurrentTime: false));
    await tester.pump();
    expect(find.text('Today'), findsNothing);
    expect(find.text('Wednesday'), findsOneWidget);
    expect(bars(), findsNothing, reason: 'the previous nights must not show under the new date');
    await settle(tester);
    expect(find.text('Tuesday'), findsOneWidget, reason: 'the seventh night is 17 November');
    expect(bars(), findsNWidgets(2));
  });

  testWidgets('a weather outage keeps the Moon, explains each missing rating and offers one local Retry',
      (WidgetTester tester) async {
    tall(tester);
    // Created inside the test's zone, so completing it runs under the test clock.
    GatedWeather.gate = Completer<void>();
    answer = (GeoLocation _) => tOffline;
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    for (final String moon in <String>['Moon 45% lit', 'Moon 55% lit', 'Moon 65% lit']) {
      expect(find.textContaining(moon), findsOneWidget);
    }
    expect(bars(), findsNothing);
    expect(find.text('Weather unavailable for this time'), findsNWidgets(4), reason: 'three nights and the Retry status');
    expect(find.text('Weather unavailable'), findsNWidgets(4));
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    // While it runs the status is the spinner alone: nothing to press twice.
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(AstrSpinner), findsWidgets);
    expect(GatedWeather.refreshes, 1, reason: 'one Retry at a time');
    expect(find.text('Weather unavailable for this time'), findsNWidgets(3), reason: 'Retry does not flash the rows');

    answer = (GeoLocation _) => weather();
    GatedWeather.gate.complete();
    await settle(tester);
    expect(bars(), findsNWidgets(3));
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(AstrToast), findsNothing, reason: 'recovery is quiet');
    expect(find.textContaining('Updat'), findsNothing);
  });

  testWidgets('unsupported nights keep their astronomy, offer no Retry and leave the date selected',
      (WidgetTester tester) async {
    tall(tester);
    final DateTime far = DateTime.utc(2026, 11, 19, 20);
    await tester.pumpWidget(app(overrides(far)));
    await settle(tester);
    expect(find.text('Weather unavailable'), findsNWidgets(7));
    expect(find.textContaining('% lit'), findsNWidgets(7));
    expect(find.text('Retry'), findsNothing);
    expect(bars(), findsNothing);
    expect(context.state.value!.selectedDate, far);
    expect(find.text('Thursday'), findsOneWidget, reason: 'the list starts at the selected night, 19 November');
  });

  testWidgets('the Moon phase cutoff keeps covered weather and the normal night selection',
      (WidgetTester tester) async {
    tall(tester);
    final DateTime start = DateTime.utc(2027, 6, 30, 15);
    final DateTime cutoff = DateTime.utc(2027, 7);
    final DateTime weatherStart = DateTime.utc(2027, 6, 28);
    final FakeEngine engine = FakeEngine(answer: (DateTime time) {
      expect(time.isUtc, isTrue, reason: 'the geocentric phase is sampled at a UTC instant');
      if (time.isBefore(cutoff)) return null;
      return Future<Either<Failure, MoonPhaseInfo>>.value(const Left<Failure, MoonPhaseInfo>(
          AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai)));
    });
    answer = (GeoLocation _) => weather(from: weatherStart);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(overrides(start,
        clock: start, weatherWindow: (weatherStart, DateTime.utc(2027, 7, 3)), engine: engine)));
    await settle(tester);

    // The supported night is rated; past the cutoff the Moon keeps its place
    // as --% with one pill beside it, and covered weather stays in its row.
    const String both = 'Weather unavailable · Date not supported';
    expect(rows(), <(String, String?, String?)>[
      ('Today', 'Jun 30 · Cloud 20% · Moon 25% lit', null),
      ('Thursday', 'Jul 1 · Cloud 20% · Moon --% lit', 'Date not supported'),
      ('Friday', 'Jul 2 · Cloud 20% · Moon --% lit', 'Date not supported'),
      ('Saturday', 'Jul 3 · Cloud --% · Moon --% lit', both),
      ('Sunday', 'Jul 4 · Cloud --% · Moon --% lit', both),
      ('Monday', 'Jul 5 · Cloud --% · Moon --% lit', both),
      ('Tuesday', 'Jul 6 · Cloud --% · Moon --% lit', both),
    ]);
    expect(bars(), findsOneWidget);
    expect(find.text('Retry'), findsNothing, reason: 'an unsupported date never offers Retry');
    expect(find.byType(AstrStatus), findsNothing, reason: 'the reason stays by its night, never a status block');
    // The row is one button: the pill's words are heard inside its label, in full.
    expect(find.bySemanticsLabel(RegExp('Moon phase not supported for this date')), findsNWidgets(6),
        reason: 'the short words are heard with their context');
    expect(find.bySemanticsLabel(RegExp('Date not supported')), findsNothing);

    await tester.tap(find.text('Thursday'));
    await settle(tester);
    expect(find.text('HOME'), findsOneWidget);
    expect(context.requested!.toUtc(), DateTime.utc(2027, 7, 1, 21), reason: 'the night it names, 22:00 BST');
    expect(context.state.value!.selectedDate, context.requested, reason: 'the selection is kept, not moved');

    GoRouter.of(tester.element(find.text('HOME'))).go('/forecast');
    await settle(tester);
    expect(rows().first, ('Thursday', 'Jul 1 · Cloud 20% · Moon --% lit', 'Date not supported'));
    expect(rows()[1], ('Friday', 'Jul 2 · Cloud 20% · Moon --% lit', 'Date not supported'));
    expect(rows().skip(2).map(((String, String?, String?) r) => r.$3), everyElement(both));
    expect(find.text('Retry'), findsNothing);
    expect(bars(), findsNothing);
    semantics.dispose();
  });

  testWidgets('zero, one and several available facts keep the row order, spacing and one pill each',
      (WidgetTester tester) async {
    tall(tester);
    const ObserverInputKey key = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'forecast-test');
    const InputLimit noDate = InputLimit(GuidanceInput.moonPhase, InputLimitation.unsupported, retryable: false);
    const InputLimit noWeather = InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false);
    tz.TZDateTime night(int day) => tz.TZDateTime(tz.getLocation('Europe/London'), 2026, 11, day, 22);
    final List<ForecastDayState> days = <ForecastDayState>[
      // Several: weather and Moon, and the rating from both.
      ForecastDayState(
          night: night(10),
          weather: const CurrentInput<ForecastWeather>.ready(key, ForecastWeather(cloudCover: 10)),
          moon: const CurrentInput<double>.ready(key, 0.5),
          rating: const CurrentInput<int>.ready(key, 4)),
      // One: weather only, the Moon date unsupported.
      ForecastDayState(
          night: night(11),
          weather: const CurrentInput<ForecastWeather>.ready(key, ForecastWeather(cloudCover: 30)),
          moon: const CurrentInput<double>.failed(key, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
              limits: <InputLimit>[noDate]),
          rating: const CurrentInput<int>.failed(key, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
              limits: <InputLimit>[noDate])),
      // One: the Moon only, the weather unsupported.
      ForecastDayState(
          night: night(12),
          weather: const CurrentInput<ForecastWeather>.failed(key, null, limits: <InputLimit>[noWeather]),
          moon: const CurrentInput<double>.ready(key, 0.6),
          rating: const CurrentInput<int>.failed(key, null, limits: <InputLimit>[noWeather])),
      // Zero: neither.
      ForecastDayState(
          night: night(13),
          weather: const CurrentInput<ForecastWeather>.failed(key, null, limits: <InputLimit>[noWeather]),
          moon: const CurrentInput<double>.failed(key, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
              limits: <InputLimit>[noDate]),
          rating: const CurrentInput<int>.failed(key, AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai),
              limits: <InputLimit>[noWeather, noDate])),
    ];
    await tester.pumpWidget(app(overrides(tNow, extra: <Override>[
      forecastStateProvider.overrideWithValue(CurrentInput<List<ForecastDayState>>.ready(key, days)),
    ])));
    await settle(tester);
    expect(rows(), <(String, String?, String?)>[
      ('Today', 'Nov 10 · Cloud 10% · Moon 50% lit', null),
      ('Wednesday', 'Nov 11 · Cloud 30% · Moon --% lit', 'Date not supported'),
      ('Thursday', 'Nov 12 · Cloud --% · Moon 60% lit', 'Weather unavailable'),
      ('Friday', 'Nov 13 · Cloud --% · Moon --% lit', 'Weather unavailable · Date not supported'),
    ]);
    expect(find.byType(AstrPill), findsNWidgets(3), reason: 'one pill per withheld rating, never a stack');
    expect(find.byType(AstrStatus), findsNothing);
    expect(find.text('Retry'), findsNothing);
    // The rows keep the list's one gap between them whatever they hold.
    final List<double> tops = <double>[
      for (final Element e in find.byType(AstrListRow).evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy,
    ];
    final List<double> bottoms = <double>[
      for (final Element e in find.byType(AstrListRow).evaluate()) tester.getBottomLeft(find.byWidget(e.widget)).dy,
    ];
    for (int i = 1; i < tops.length; i++) {
      expect(tops[i] - bottoms[i - 1], 8, reason: 'AstrSpace.f8 between rows');
    }
  });

  testWidgets('the recoverable Moon failure retries astronomy while keeping valid siblings',
      (WidgetTester tester) async {
    tall(tester);
    final Completer<Either<Failure, MoonPhaseInfo>> retry = Completer<Either<Failure, MoonPhaseInfo>>();
    bool retryRequested = false;
    final FakeEngine engine = FakeEngine(answer: (DateTime time) {
      if (!time.isAtSameMomentAs(DateTime.utc(2026, 11, 10, 22))) return null;
      return retryRequested ? retry.future : Future<Either<Failure, MoonPhaseInfo>>.value(
          const Left<Failure, MoonPhaseInfo>(AstroCalculationFailure(
              'Kernel read failed', AstronomyFailureKind.kernelLoad, recoverable: true)));
    });
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(app(overrides(tNow, engine: engine)));
    await settle(tester);
    expect(find.text('Moon phase unavailable'), findsNWidgets(2), reason: 'the row pill and the shared status');
    expect(rows().first, ('Today', 'Nov 10 · Cloud 20% · Moon --% lit', 'Moon phase unavailable'));
    expect(find.textContaining('Cloud 20%'), findsNWidgets(3));
    expect(find.text('Retry'), findsOneWidget, reason: 'one shared Retry for the recoverable failure');
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind, AstrStatusKind.error);
    expect(bars(), findsNWidgets(2));

    retryRequested = true;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    // In flight the status is the spinner alone, announced, with nothing to
    // press twice; the rows keep every fact and their own pill.
    expect(find.text('Retry'), findsNothing);
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).actionBusy, isTrue);
    expect(find.bySemanticsLabel('Loading'), findsWidgets);
    expect(find.text('Moon phase unavailable'), findsOneWidget);
    expect(rows().first, ('Today', 'Nov 10 · Cloud 20% · Moon --% lit', 'Moon phase unavailable'));
    expect(find.textContaining('Cloud 20%'), findsNWidgets(3));
    expect(bars(), findsNWidgets(2));
    expect(GatedWeather.refreshes, 0);

    retry.complete(const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.32, phaseAngle: 60)));
    await settle(tester);
    expect(rows().first, ('Today', 'Nov 10 · Cloud 20% · Moon 32% lit', null));
    expect(find.text('Moon phase unavailable'), findsNothing);
    expect(find.byType(AstrStatus), findsNothing, reason: 'a recovery quietly replaces the status');
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(AstrToast), findsNothing);
    expect(bars(), findsNWidgets(3));
    semantics.dispose();
  });

  testWidgets('a new date retains its own covered weather while Moon calculations are pending',
      (WidgetTester tester) async {
    tall(tester);
    final Completer<Either<Failure, MoonPhaseInfo>> old = Completer<Either<Failure, MoonPhaseInfo>>();
    final Completer<Either<Failure, MoonPhaseInfo>> next = Completer<Either<Failure, MoonPhaseInfo>>();
    final FakeEngine engine = FakeEngine(answer: (DateTime time) {
      if (time.day == 10) return old.future;
      if (time.day == 17) return next.future;
      return null;
    });
    await tester.pumpWidget(app(overrides(tNow, engine: engine)));
    await settle(tester);
    expect(find.textContaining('Nov 10 · Cloud 20% · Moon loading'), findsOneWidget);

    context.updateDate(DateTime.utc(2026, 11, 11, 22));
    await tester.pump();
    expect(find.textContaining('Nov 10'), findsNothing);
    expect(find.textContaining('Nov 11 · Cloud 20% · Moon loading'), findsOneWidget);
    expect(bars(), findsNothing);

    old.complete(const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.97, phaseAngle: 180)));
    await settle(tester);
    expect(find.textContaining('Moon 97% lit'), findsNothing);
    expect(find.textContaining('Nov 11 · Cloud 20% · Moon loading'), findsOneWidget);

    next.complete(const Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(illumination: 0.51, phaseAngle: 105)));
    await settle(tester);
    expect(bars(), findsNWidgets(2));
    expect(find.textContaining('Nov 11 · Cloud 20% · Moon'), findsOneWidget);
  });

  testWidgets('tapping a night selects it in the shared observer and opens Home', (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    await tester.tap(find.text('Wednesday'));
    await settle(tester);
    expect(find.text('HOME'), findsOneWidget);
    final DateTime picked = context.requested!;
    expect(<int>[picked.year, picked.month, picked.day, picked.hour], <int>[2026, 11, 11, 22]);
  });

  testWidgets('200% text on a narrow screen keeps every reason readable without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    answer = (GeoLocation _) => tOffline;
    await tester.pumpWidget(app(overrides(tNow), textScale: 2));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Weather unavailable for this time', skipOffstage: false), findsWidgets);
    await tester.scrollUntilVisible(find.text('Monday', skipOffstage: false), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('200% text on a narrow screen wraps the Moon pill inside its night, in date order',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final DateTime start = DateTime.utc(2027, 6, 30, 15);
    final DateTime weatherStart = DateTime.utc(2027, 6, 28);
    final FakeEngine engine = FakeEngine(answer: (DateTime time) => time.isBefore(DateTime.utc(2027, 7))
        ? null
        : Future<Either<Failure, MoonPhaseInfo>>.value(
            const Left<Failure, MoonPhaseInfo>(AstroDateUnsupportedFailure(AstronomyCoverageLimit.utcTai))));
    answer = (GeoLocation _) => weather(from: weatherStart);
    await tester.pumpWidget(app(
        overrides(start, clock: start, weatherWindow: (weatherStart, DateTime.utc(2027, 7, 3)), engine: engine),
        textScale: 2));
    await settle(tester);
    expect(tester.takeException(), isNull);
    // Each pill stays inside its own night's row, which grows to hold it.
    void pillsInsideRows() {
      for (final Element e in find.byType(AstrPill).evaluate()) {
        final Rect pill = tester.getRect(find.byWidget(e.widget));
        final Rect row = tester.getRect(find.ancestor(of: find.byWidget(e.widget), matching: find.byType(AstrListRow)));
        expect(row.contains(pill.topLeft) && row.contains(pill.bottomRight - const Offset(1, 1)), isTrue);
      }
    }

    pillsInsideRows();
    expect(rows().take(2).map(((String, String?, String?) r) => r.$1), <String>['Today', 'Thursday']);
    await tester.scrollUntilVisible(find.text('Tuesday', skipOffstage: false), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pump();
    expect(tester.takeException(), isNull);
    pillsInsideRows();
    final List<String> titles = rows().map(((String, String?, String?) r) => r.$1).toList();
    expect(titles.last, 'Tuesday');
    expect(<String>['Today', 'Thursday', 'Friday', 'Saturday', 'Sunday', 'Monday', 'Tuesday'].join(','),
        contains(titles.join(',')), reason: 'the built rows stay in date order');
    expect(find.text('Weather unavailable · Date not supported'), findsWidgets);
  });
}
