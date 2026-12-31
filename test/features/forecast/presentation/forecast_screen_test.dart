// The Forecast screen: one AstrForecastDayRow per observing night, each the night-keyed state Home
// reads (19-19, D-04, D-05). Each night's state is scripted here through skyNightStateStateFamily so
// the screen's own rules are what is tested: Home's words, the cloud at 22:00 or --:--, one pill, a
// covered night selects its night and goes to Home, an uncovered night is a static row, the star
// rating is gone, and one shared Retry appears only for a recoverable limit (owner answers OPEN-1,
// OPEN-7, OQ-1, OQ-9: no subtitle, seven rows, tap goes to Home with no mark, no aerosol note).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_event.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_forecast.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/events/index.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/forecast_screen.dart';
import 'package:astr/features/forecast/presentation/widgets/upcoming_events_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class _NoWeather extends Fake implements IWeatherRepository {}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.initial);
  final AstrContext initial;
  final List<DateTime> requested = <DateTime>[];
  @override
  Future<AstrContext> build() async => initial;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
  @override
  void updateDate(DateTime date) {
    requested.add(date);
    select(state.value!.copyWith(selectedDate: date, isCurrentTime: false));
  }
}

class FailingContext extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async => throw StateError('no place');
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
  final DateTime tNow = DateTime.utc(2026, 11, 10, 15);
  final (DateTime, DateTime) tWindow = (DateTime.utc(2026, 11, 8), DateTime.utc(2026, 11, 13));
  const ObserverInputKey tKey = ObserverInputKey(latitude: 51.5, longitude: 0, model: 'scripted');
  const InputLimit tNoCoverage = InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false);
  const InputLimit tOutage = InputLimit(GuidanceInput.weather, InputLimitation.retrievalFailed, retryable: true);
  const InputLimit tNoDate = InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false);

  DataEnvelope<WeatherForecast> weather({double cloud = 20}) => DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1),
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0),
          hours: <HourlyForecast>[
            for (int i = 0; i < 120; i++)
              HourlyForecast(
                  time: DateTime.utc(2026, 11, 8).add(Duration(hours: i)),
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

  SkyVerdict verdict({SkyState? state = SkyState.starrySkies, String cause = 'moon'}) => SkyVerdict(
      state: state,
      cause: state == null ? null : SkyCause(cause, 0, 0),
      windowStart: null,
      windowEnd: null,
      now: null,
      darkHours: state == null ? 0 : 8,
      moonUpHours: 2);

  CurrentInput<NightSkyState> covered({SkyState? state = SkyState.starrySkies, String cause = 'moon'}) =>
      CurrentInput<NightSkyState>.ready(tKey,
          NightSkyState(verdict: verdict(state: state, cause: cause), cloudFree: false, weatherUsable: true),
          availability: Availability.available);

  CurrentInput<NightSkyState> uncovered({InputLimit limit = tNoCoverage}) => CurrentInput<NightSkyState>.ready(
      tKey,
      NightSkyState(
          verdict: verdict(state: SkyState.fewStars, cause: 'light'), cloudFree: true, weatherUsable: false, weatherLimit: limit),
      availability: Availability.partial);

  // 10, 11 and 12 November have forecast hours; 13 to 16 November do not.
  CurrentInput<NightSkyState> byCoverage(DateTime frame) => frame.day <= 12 ? covered() : uncovered();

  late CurrentInput<NightSkyState> Function(DateTime) script;
  late FixedContext context;
  late bool weatherFails;
  late UpcomingEvents upcoming;

  setUp(() {
    script = byCoverage;
    weatherFails = false;
    upcoming = UpcomingEvents(<UpcomingDate>[
      UpcomingDate(
          frameDate: DateTime.utc(2026, 11, 11),
          night: CurrentInput<EventNight>.ready(
              null,
              EventNight.computed(frameDate: DateTime.utc(2026, 11, 11), rows: <EvaluatedEvent>[
                EvaluatedEvent(
                    event: CelestialEvent.informational(
                        id: 'equinox', type: EventType.equinox, name: 'Equinox', occurrenceUtc: DateTime.utc(2026, 11, 11, 21)),
                    role: EventFrameRole.occurrence,
                    visibility: CurrentInput<EventVisibility>.ready(
                        null, EventVisibility.informational(reference: DateTime.utc(2026, 11, 11, 21)))),
              ]))),
    ]);
    GatedWeather.refreshes = 0;
  });

  List<Override> overrides(DateTime selected, {DateTime? clock, bool failedContext = false}) {
    context = FixedContext(AstrContext(selectedDate: selected, location: tLondon));
    return <Override>[
      if (failedContext) astrContextProvider.overrideWith(FailingContext.new) else astrContextProvider.overrideWith(() => context),
      weatherForecastProvider.overrideWith((Ref ref) async {
        await ref.watch(astrContextProvider.future);
        return weatherFails ? const DataEnvelope<WeatherForecast>.failed(FailureReason.offline) : weather();
      }),
      weatherRepositoryProvider.overrideWithValue(_NoWeather()),
      weatherProvider.overrideWith(GatedWeather.new),
      weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => tWindow),
      observerClockProvider.overrideWithValue(() => clock ?? tNow),
      // The Upcoming events are tested in upcoming_events_section_test.dart; here one scripted date sits under the rows.
      upcomingEventsStateProvider.overrideWithValue(upcoming),
      skyNightStateStateFamily.overrideWith((Ref ref, DateTime frame) {
        // The scripted state recomputes with the weather, as the real family does.
        ref.watch(weatherForecastProvider);
        return script(frame);
      }),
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

  /// A surface tall enough to lay out all seven rows and the Retry status.
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  List<AstrForecastDayRow> rows(WidgetTester tester) => tester.widgetList<AstrForecastDayRow>(find.byType(AstrForecastDayRow)).toList();

  testWidgets('a covered night says its state, one cause and its cloud in Homes words; its state fills the bars, no Moon percent',
      (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all, hasLength(kForecastNights), reason: 'OPEN-1: the row count is unchanged');
    final AstrForecastDayRow first = all.first;
    expect(first.title, 'Today');
    expect(first.date, '10 Nov');
    expect(first.state, 'Starry skies');
    expect(first.cloud, 'Cloud 20%');
    expect(first.note, isNull);
    expect(first.onPressed, isNotNull);
    for (final String legacy in <String>['EXCELLENT', 'GOOD', 'FAIR', 'POOR', 'BAD']) {
      expect(find.text(legacy), findsNothing);
    }
    expect(first.bars, 4);
    expect(find.byType(AstrRatingBars), findsNWidgets(3), reason: 'only the nights with weather are rated');
    expect(find.textContaining('lit'), findsNothing);
    expect(find.text('7-Day Outlook'), findsNothing);
    expect(tester.widget<AstrScreenHeader>(find.byType(AstrScreenHeader)).subtitle, isNull, reason: 'OPEN-1: no subtitle is invented');
    expect(find.byType(AstrStatus), findsNothing);
  });

  testWidgets('a night beyond coverage keeps its astronomical state with --:-- and one pill, and is a static row',
      (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    for (final AstrForecastDayRow row in all.skip(3)) {
      expect(row.state, 'Few stars', reason: row.date);
      expect(row.cloud, isNull, reason: 'no cloud value is invented');
      expect(row.note, 'Weather unavailable');
      expect(row.onPressed, isNull, reason: 'a night without weather cannot select a night');
    }
    expect(find.textContaining('--:--'), findsNWidgets(4));
    expect(find.text('Weather unavailable'), findsNWidgets(4), reason: 'each such night has its own single pill');
    expect(find.byType(AstrStatus), findsNothing, reason: 'no summary banner');
    final AstrListRow row = tester.widgetList<AstrListRow>(find.byType(AstrListRow)).last;
    expect(row.onPressed, isNull);
    await tester.tap(find.text('Sunday, 15 Nov'));
    await settle(tester);
    expect(find.text('HOME'), findsNothing, reason: 'the static row goes nowhere');
    expect(context.requested, isEmpty, reason: 'and selects nothing');
  });

  test('the bars run from the best state to the worst', () {
    expect(SkyState.values.map(ForecastScreen.barsOf).toList()..sort(), <int>[0, 1, 2, 3, 4, 5]);
    expect(ForecastScreen.barsOf(SkyState.milkyWayVisible), 5);
    expect(ForecastScreen.barsOf(SkyState.tooMuchLight), 0);
  });

  testWidgets('tapping a covered night selects it once and goes to Home, with no selected mark',
      (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    expect(rows(tester).every((AstrForecastDayRow r) => !r.selected), isTrue, reason: 'OPEN-7: no selected-night mark');
    await tester.tap(find.text('Wednesday, 11 Nov'));
    await settle(tester);
    expect(context.requested, hasLength(1));
    expect(context.requested.single.toUtc(), DateTime.utc(2026, 11, 11, 22), reason: 'the night it names, 22:00 in London');
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('a night with no astronomical night shows the existing words',
      (WidgetTester tester) async {
    tall(tester);
    script = (DateTime frame) => frame.day == 11 ? covered(state: null) : byCoverage(frame);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final AstrForecastDayRow row = rows(tester)[1];
    expect(row.state, 'No astronomical night');
    expect(row.cloud, 'Cloud 20%');
  });

  testWidgets('a night that is both without a night and beyond coverage shows the one weather pill',
      (WidgetTester tester) async {
    tall(tester);
    script = (DateTime frame) => frame.day == 14
        ? CurrentInput<NightSkyState>.ready(
            tKey, NightSkyState(verdict: verdict(state: null), cloudFree: true, weatherUsable: false, weatherLimit: tNoCoverage))
        : byCoverage(frame);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final AstrForecastDayRow row = rows(tester)[4];
    expect(row.state, 'No astronomical night');
    expect(row.cloud, isNull);
    expect(row.note, 'Weather unavailable');
    expect(find.byType(AstrPill).evaluate().length, 4, reason: 'one pill for each of the four uncovered nights');
  });

  testWidgets('an unsupported date has no state, says Date not supported once, offers no Retry and is static',
      (WidgetTester tester) async {
    tall(tester);
    script = (DateTime frame) => frame.day == 11
        ? const CurrentInput<NightSkyState>.failed(tKey, null,
            availability: Availability.missingCoverage, limits: <InputLimit>[tNoDate])
        : byCoverage(frame);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final AstrForecastDayRow row = rows(tester)[1];
    expect(row.state, isNull);
    expect(row.note, 'Date not supported');
    expect(row.onPressed, isNull);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a pending night is the loading row and a settled night keeps its place', (WidgetTester tester) async {
    tall(tester);
    script = (DateTime frame) =>
        frame.day == 11 ? const CurrentInput<NightSkyState>.pending(tKey) : byCoverage(frame);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    final AstrForecastDayRow row = rows(tester)[1];
    expect(row.loading, isTrue);
    expect(row.state, isNull);
    expect(row.note, isNull);
    expect(row.onPressed, isNull);
    expect(find.descendant(of: find.byType(AstrForecastDayRow), matching: find.byType(AstrSpinner)), findsOneWidget);
    expect(rows(tester).first.state, 'Starry skies');
  });

  testWidgets('a weather outage keeps each nights state, shows one shared Retry and recovers quietly',
      (WidgetTester tester) async {
    tall(tester);
    GatedWeather.gate = Completer<void>();
    script = (DateTime frame) => uncovered(limit: tOutage);
    weatherFails = true;
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    for (final AstrForecastDayRow row in rows(tester)) {
      expect(row.state, 'Few stars');
      expect(row.note, 'Weather unavailable for this time');
      expect(row.cloud, isNull);
    }
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(AstrStatus), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Retry'), findsNothing, reason: 'nothing to press twice while it runs');
    expect(GatedWeather.refreshes, 1);
    expect(rows(tester).first.note, 'Weather unavailable for this time', reason: 'Retry does not flash the rows');

    weatherFails = false;
    script = byCoverage;
    GatedWeather.gate.complete();
    await settle(tester);
    expect(find.text('Retry'), findsNothing);
    expect(find.byType(AstrToast), findsNothing, reason: 'recovery is quiet');
    expect(rows(tester).first.cloud, 'Cloud 20%');
  });

  testWidgets('Upcoming events come after the seven day rows, days first (OPEN-1), with the shared row',
      (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    expect(find.byType(UpcomingEventsSection), findsOneWidget);
    expect(find.text('Upcoming events'), findsOneWidget);
    expect(find.byType(AstrEventRow), findsOneWidget);
    expect(find.text('Equinox'), findsOneWidget);
    expect(find.text('Wednesday 11 November'), findsOneWidget, reason: 'the date card of 11 November');
    final double lastDay = tester.getTopLeft(find.byType(AstrForecastDayRow).last).dy;
    expect(tester.getTopLeft(find.text('Upcoming events')).dy, greaterThan(lastDay), reason: 'days first, then Upcoming events');
    expect(rows(tester), hasLength(kForecastNights), reason: 'the day rows are unchanged');
  });

  testWidgets('a night beyond coverage offers no Retry: it is not a transient outage', (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow)));
    await settle(tester);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a place that cannot be resolved is a whole-forecast failure with Retry', (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow, failedContext: true)));
    await settle(tester);
    expect(find.text('Forecast unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(AstrForecastDayRow), findsNothing);
  });

  testWidgets('at 01:00 the list starts at the night in progress and the next row is Today', (WidgetTester tester) async {
    tall(tester);
    final DateTime early = DateTime.utc(2026, 11, 11, 1);
    await tester.pumpWidget(app(overrides(early, clock: early)));
    await settle(tester);
    final List<AstrForecastDayRow> all = rows(tester);
    expect(all, hasLength(kForecastNights));
    expect(all.first.title, 'Tuesday', reason: 'the night in progress began on 10 November');
    expect(all.first.date, '10 Nov');
    expect(all[1].title, 'Today');
    expect(all[1].date, '11 Nov');
  });

  testWidgets('a long state and pill grow the row at large text and nothing overflows', (WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(app(overrides(tNow), textScale: 2));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Weather unavailable'), findsWidgets);
  });
}
