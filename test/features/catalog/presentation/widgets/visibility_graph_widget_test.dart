// The visibility graph reads the keyed graph for its object and the place's
// weather hours. Astronomy never waits for weather: the graph shows without
// clouds and says why they are missing. Pending, failed, no-night and
// unsupported-object graphs are local states inside the documented frame, with
// Retry only where it can help and a busy Retry while it runs. A missing Moon
// curve or moonrise keeps its own outcome, named in one pill under the axis
// with Retry only for a recoverable curve failure (WR-01).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astro_engine_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_painter.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_widget.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart'
    show FixedObserver;
import '../../visibility_fixtures.dart' as fixture;
import '../screens/object_detail_screen_test.dart' show FixedDetail;

const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
const AstroCalculationFailure recoverableFailure = AstroCalculationFailure(
  'down',
  AstronomyFailureKind.kernelLoad,
  recoverable: true,
);

enum _PlotCase {
  data,
  empty,
  noNight,
  unsupported,
  height,
  recoverable,
  terminal
}

class _PlotBoundary extends Fake implements IQualifiedObservingEphemeris {
  _PlotBoundary(this.result);

  _PlotCase result;
  int attempts = 0;
  Completer<AstronomyOutcome<AstronomyTrajectory>>? retry;
  final Completer<AstronomyOutcome<AstronomyTrajectory>> moon =
      Completer<AstronomyOutcome<AstronomyTrajectory>>();

  /// Answers every Moon curve request after the first, once set.
  Completer<AstronomyOutcome<AstronomyTrajectory>>? moonRetry;
  int moonAttempts = 0;
  final Completer<AstronomyOutcome<DailyAstronomyEvents>> firstMoonDay =
      Completer<AstronomyOutcome<DailyAstronomyEvents>>();
  final DateTime rise = DateTime.utc(2026, 10, 13, 0, 0, 31, 800);

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  }) async =>
      AstronomyComputed<ObservingNight>(
        result == _PlotCase.noNight
            ? NoNight(
                civilDate: civilDate,
                frameStart: fixture.night.frameStart,
                frameEnd: fixture.night.frameEnd)
            : fixture.night,
        fixture.provenance(10),
      );

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    if (body == CelestialBody.moon) {
      moonAttempts++;
      return moonAttempts > 1 && moonRetry != null
          ? moonRetry!.future
          : moon.future;
    }
    attempts++;
    if (retry case final Completer<AstronomyOutcome<AstronomyTrajectory>> gate) {
      return gate.future;
    }
    return switch (result) {
      _PlotCase.height =>
        const AstronomyVerifiedHeightRequired<AstronomyTrajectory>(),
      _PlotCase.unsupported =>
        const AstronomyDateUnsupported<AstronomyTrajectory>(
            AstronomyCoverageLimit.earthRotation),
      _PlotCase.recoverable => const AstronomyFailure<AstronomyTrajectory>(
          AstronomyFailureKind.kernelLoad,
          recoverable: true),
      _PlotCase.terminal => const AstronomyFailure<AstronomyTrajectory>(
          AstronomyFailureKind.calculation,
          recoverable: false),
      _PlotCase.empty => fixture.trajectory(4, (_) => 0, empty: true),
      _ => fixture.trajectory(4, (_) => 45),
    };
  }

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    if (body == CelestialBody.sun) {
      return const AstronomyDateUnsupported<DailyAstronomyEvents>(
          AstronomyCoverageLimit.kernel);
    }
    if (instant.toUtc().day == 12) return firstMoonDay.future;
    final AstronomyCrossing crossing =
        AstronomyCrossing(AstronomyCrossingKind.rise, rise);
    const AstronomyEventIndeterminate missing =
        AstronomyEventIndeterminate(AstronomyEventUncertainty.invalidSample);
    return AstronomyComputed<DailyAstronomyEvents>(
        DailyAstronomyEvents(
          startUtc: DateTime.utc(2026, 10, 13),
          endUtc: DateTime.utc(2026, 10, 14),
          crossings: <AstronomyCrossing>[crossing],
          rise: AstronomyEventCrossings(<AstronomyCrossing>[crossing]),
          set: missing,
          limitation: missing,
        ),
        fixture.provenance(301));
  }
}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final DateTime start = DateTime(2026, 10, 12, 18);
  final VisibilityGraphData data =
      VisibilityGraphData(objectCurve: <GraphPoint>[
    GraphPoint(time: start, value: 10),
    GraphPoint(time: start.add(const Duration(hours: 6)), value: 42.3),
    GraphPoint(time: start.add(const Duration(hours: 12)), value: 10),
  ], moonCurve: const <GraphPoint>[], optimalWindows: const <TimeRange>[]);
  final CurrentInput<List<HourlyForecast>> cloudHours =
      CurrentInput<List<HourlyForecast>>.ready(null, <HourlyForecast>[
    HourlyForecast(
        time: start,
        cloudCover: 50,
        temperatureC: 20,
        humidity: 50,
        windSpeedKph: 10,
        seeingScore: 5,
        seeingLabel: 'Good'),
  ]);

  /// [graph] builds the graph's result for its key; a scripted list answers
  /// each (re)calculation in turn, the last repeating.
  Future<void> host(
    WidgetTester tester,
    FutureOr<CurrentInput<VisibilityGraphData>> Function(ObserverInputKey? key)
        graph, {
    CurrentInput<List<HourlyForecast>>? weather,
    TextScaler scaler = TextScaler.noScaling,
    DateTime? clock,
  }) async {
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          if (clock != null) observerClockProvider.overrideWithValue(() => clock),
          visibilityGraphResultProvider('test').overrideWith((Ref ref) async =>
              graph(ref.watch(visibilityGraphInputKeyProvider('test')))),
          weatherHoursStateProvider.overrideWithValue(weather ??
              const CurrentInput<List<HourlyForecast>>.pending(null)),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: MediaQuery(
                data:
                    MediaQueryData(disableAnimations: true, textScaler: scaler),
                child: const Scaffold(
                    body: SingleChildScrollView(
                        child: VisibilityGraphWidget(objectId: 'test')))))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  CurrentInput<VisibilityGraphData> ready(ObserverInputKey? key) =>
      CurrentInput<VisibilityGraphData>.ready(key, data,
          availability: Availability.available);

  Future<void> realPlot(WidgetTester tester, _PlotBoundary boundary,
      {TextScaler scaler = TextScaler.noScaling}) async {
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(
              const GeoLocation(latitude: 0, longitude: 0),
              date: DateTime.utc(2026, 10, 12, 20),
              current: false)),
          astronomyObserverSiteProvider.overrideWithValue(fixture.site),
          qualifiedObservingEphemerisProvider.overrideWithValue(boundary),
          astroEngineProvider.overrideWithValue(fixture.FixedPhase()),
          objectDetailNotifierProvider('mars').overrideWith((Ref ref) =>
              FixedDetail(const ObjectDetailState(object: fixture.mars))),
          weatherHoursStateProvider.overrideWithValue(
              CurrentInput<List<HourlyForecast>>.ready(null, <HourlyForecast>[
            HourlyForecast(
                time: fixture.night.start,
                cloudCover: 50,
                temperatureC: 20,
                humidity: 50,
                windSpeedKph: 10,
                seeingScore: 5,
                seeingLabel: 'Good'),
          ])),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: true, textScaler: scaler),
              child: const Scaffold(
                body: SingleChildScrollView(
                    child: Column(children: <Widget>[
                  Text('Mars'),
                  VisibilityGraphWidget(objectId: 'mars'),
                ])),
              ),
            ))));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  }

  testWidgets(
    'qualified plot and in-range moonrise appear independently of pending and indeterminate layers',
    (WidgetTester tester) async {
      final _PlotBoundary boundary = _PlotBoundary(_PlotCase.data);
      await realPlot(tester, boundary);
      VisibilityGraphData plot() => (tester
              .widget<CustomPaint>(find.byWidgetPredicate(
                (Widget w) =>
                    w is CustomPaint && w.painter is VisibilityGraphPainter,
              ))
              .painter! as VisibilityGraphPainter)
          .data;
      expect(plot().objectCurve, hasLength(49));
      expect(plot().moonCurve, isEmpty,
          reason: 'the Moon trajectory is pending');
      expect(plot().moonDays, hasLength(1),
          reason: 'the first local date is still pending');
      expect(plot().moonCrossings.single.utc, boundary.rise);
      expect(
          (plot().moonDays.single.day
                  as AstronomyComputed<DailyAstronomyEvents>)
              .value
              .set,
          isA<AstronomyEventIndeterminate>());
      expect(
          find.bySemanticsLabel(
              RegExp('Object visibility over the night. Moon rise 00:00')),
          findsOneWidget);
      expect(find.text('CLOUD'), findsOneWidget);
      expect(find.byType(AstrGraphAxis), findsOneWidget);
      expect(
          tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
      expect(find.text('Retry'), findsNothing);

      boundary.firstMoonDay.complete(
          const AstronomyDateUnsupported<DailyAstronomyEvents>(
              AstronomyCoverageLimit.earthRotation));
      boundary.moon.complete(fixture.trajectory(301, (_) => -0.8));
      for (int i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(plot().moonCurve.every((GraphPoint p) => p.value == 0), isTrue);
      expect(plot().moonCrossings.single.utc, boundary.rise,
          reason: 'standard rise may precede 0° geometric altitude');
      expect(plot().moonDays.first.day,
          isA<AstronomyDateUnsupported<DailyAstronomyEvents>>());
      // The first date's moonrise is unknown and the object's rise and set
      // cells are not the Moon's, so the pill names it, with no Retry.
      expect(find.text('Moonrise unavailable before midnight'), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsNothing);
    },
  );

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  testWidgets(
      'a recoverable Moon curve failure keeps the plot, says so in the pill and offers its own Retry (WR-01)',
      (WidgetTester tester) async {
    final _PlotBoundary boundary = _PlotBoundary(_PlotCase.data);
    await realPlot(tester, boundary);
    expect(find.byType(AstrPill), findsNothing,
        reason: 'a loading layer is not named');
    boundary.moon.complete(const AstronomyFailure<AstronomyTrajectory>(
        AstronomyFailureKind.kernelLoad,
        recoverable: true));
    await settle(tester);
    expect(find.text('Moon altitude unavailable'), findsOneWidget);
    expect(find.text('MOON'), findsOneWidget);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.byType(AstrBusyAction), findsOneWidget);

    boundary.moonRetry = Completer<AstronomyOutcome<AstronomyTrajectory>>();
    await tester.tap(find.byType(AstrBusyAction));
    await settle(tester);
    expect(boundary.moonAttempts, 2);
    expect(boundary.attempts, 1, reason: 'the object curve is not recomputed');
    expect(find.text('Moon altitude unavailable'), findsNothing,
        reason: 'the curve is loading until the answer');
    expect(find.byType(AstrBusyAction), findsNothing);
    expect(find.byType(AstrGraphAxis), findsOneWidget);

    boundary.moonRetry!.complete(fixture.trajectory(301, (_) => 10));
    await settle(tester);
    expect(find.text('Moon altitude unavailable'), findsNothing);
    expect(find.byType(AstrBusyAction), findsNothing);
  });

  for (final (AstronomyOutcome<AstronomyTrajectory> outcome, String text)
      in <(AstronomyOutcome<AstronomyTrajectory>, String)>[
    (
      const AstronomyDateUnsupported<AstronomyTrajectory>(
          AstronomyCoverageLimit.earthRotation),
      'Moon altitude not supported for this date'
    ),
    (
      const AstronomyVerifiedHeightRequired<AstronomyTrajectory>(),
      'Moon altitude needs a verified observer height'
    ),
    (
      const AstronomyFailure<AstronomyTrajectory>(
          AstronomyFailureKind.calculation,
          recoverable: false),
      'Moon altitude unavailable'
    ),
  ]) {
    testWidgets('a Moon curve that is $text has no Retry (WR-01)',
        (WidgetTester tester) async {
      final _PlotBoundary boundary = _PlotBoundary(_PlotCase.data);
      await realPlot(tester, boundary);
      boundary.moon.complete(outcome);
      await settle(tester);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(find.byType(AstrGraphAxis), findsOneWidget);
    });
  }

  testWidgets(
      'a missing curve and an unknown moonrise share one pill (WR-01)',
      (WidgetTester tester) async {
    final _PlotBoundary boundary = _PlotBoundary(_PlotCase.data);
    await realPlot(tester, boundary);
    boundary.firstMoonDay.complete(const AstronomyFailure<DailyAstronomyEvents>(
        AstronomyFailureKind.calculation,
        recoverable: false));
    boundary.moon.complete(const AstronomyDateUnsupported<AstronomyTrajectory>(
        AstronomyCoverageLimit.earthRotation));
    await settle(tester);
    expect(
        find.text(
            'Moon altitude not supported for this date · Moonrise unavailable before midnight'),
        findsOneWidget);
    expect(find.byType(AstrPill), findsOneWidget);
  });

  for (final (_PlotCase result, String title, int calls)
      in <(_PlotCase, String, int)>[
    (_PlotCase.noNight, 'No night on this date', 0),
    (_PlotCase.empty, 'No visibility data for this night', 1),
    (_PlotCase.unsupported, 'Date not supported', 1),
    (_PlotCase.height, 'Verified observer height required', 1),
    (_PlotCase.terminal, 'Visibility unavailable', 1),
  ]) {
    testWidgets('qualified graph result shows $title with no Retry',
        (WidgetTester tester) async {
      final _PlotBoundary boundary = _PlotBoundary(result);
      await realPlot(tester, boundary, scaler: const TextScaler.linear(2));
      expect(find.text(title), findsOneWidget);
      expect(find.text('Mars'), findsOneWidget);
      expect(find.byType(AstrGraphAxis), findsNothing);
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(tester.takeException(), isNull);
      expect(boundary.attempts, calls);
    });
  }

  testWidgets('only a recoverable required operation offers the scoped Retry',
      (WidgetTester tester) async {
    final _PlotBoundary boundary = _PlotBoundary(_PlotCase.recoverable);
    await realPlot(tester, boundary);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Visibility unavailable'), findsOneWidget);
    boundary
      ..result = _PlotCase.data
      ..retry = Completer<AstronomyOutcome<AstronomyTrajectory>>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Calculating visibility'), findsOneWidget);
    expect(find.byType(AstrBusyAction), findsNothing);
    expect(boundary.attempts, 2);
    boundary.retry!.complete(fixture.trajectory(4, (_) => 45));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsOneWidget);
    expect(find.byType(AstrBusyAction), findsNothing);
  });

  testWidgets(
      'data uses graph chrome and CLOUD legend when the place\'s weather covers it',
      (WidgetTester tester) async {
    await host(tester, ready, weather: cloudHours);
    expect(find.byType(AstrGraphHead), findsOneWidget);
    expect(find.byType(AstrGraphFrame), findsOneWidget);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsOneWidget);
    expect(find.text('Cloud forecast unavailable'), findsNothing);
  });

  testWidgets(
      'without weather the graph still shows and says why the cloud layer is missing',
      (WidgetTester tester) async {
    await host(tester, ready,
        weather: CurrentInput<List<HourlyForecast>>.failed(null, 'offline'));
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('OBJECT'), findsOneWidget);
    expect(find.text('MOON'), findsOneWidget);
    expect(find.text('CLOUD'), findsNothing);
    expect(find.text('Cloud forecast unavailable'), findsOneWidget);
  });

  testWidgets(
      'pending weather does not hold the graph back and reads as loading, not unavailable',
      (WidgetTester tester) async {
    await host(tester, ready);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsNothing);
    expect(find.text('Cloud forecast loading'), findsOneWidget);
    expect(find.text('Cloud forecast unavailable'), findsNothing);
  });

  testWidgets('the NOW marker reads the injected observer clock (WR-06)',
      (WidgetTester tester) async {
    final DateTime clock = data.objectCurve[data.objectCurve.length ~/ 2].time;
    await host(tester, ready, clock: clock);
    final VisibilityGraphPainter painter = tester
        .widget<CustomPaint>(find.byWidgetPredicate((Widget w) =>
            w is CustomPaint && w.painter is VisibilityGraphPainter))
        .painter! as VisibilityGraphPainter;
    expect(painter.currentTime, clock);
  });

  testWidgets('a pending graph is loading inside the frame, with no points',
      (WidgetTester tester) async {
    await host(
        tester, (_) => Completer<CurrentInput<VisibilityGraphData>>().future);
    expect(find.text('Calculating visibility'), findsOneWidget);
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind,
        AstrStatusKind.loading);
    expect(find.byType(AstrGraphAxis), findsNothing);
    expect(
        tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
  });

  testWidgets('a failed graph is an error with Retry, inside the frame',
      (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, recoverableFailure,
            availability: Availability.unavailable));
    final AstrStatus status =
        tester.widget<AstrStatus>(find.byType(AstrStatus));
    expect(status.kind, AstrStatusKind.error);
    expect(find.text('Visibility unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(
        find.text(
            'The graph could not be calculated for this place and night.'),
        findsOneWidget);
    expect(find.text('down'), findsNothing,
        reason: 'raw exception text never reaches the screen');
    expect(
        tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
  });

  testWidgets(
      'while Retry runs the graph is its Loading variant, then the recovered graph replaces the error',
      (WidgetTester tester) async {
    Completer<CurrentInput<VisibilityGraphData>>? second;
    await host(tester, (ObserverInputKey? key) {
      final Completer<CurrentInput<VisibilityGraphData>>? gate = second;
      if (gate != null) return gate.future;
      return CurrentInput<VisibilityGraphData>.failed(key, recoverableFailure,
          availability: Availability.unavailable);
    });
    expect(find.text('Visibility unavailable'), findsOneWidget);
    second = Completer<CurrentInput<VisibilityGraphData>>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Calculating visibility'), findsOneWidget,
        reason: 'the Loading variant');
    expect(find.text('Visibility unavailable'), findsNothing);
    expect(find.byType(AstrBusyAction), findsNothing,
        reason: 'nothing to press twice');
    second.complete(ready(ProviderScope.containerOf(
            tester.element(find.byType(VisibilityGraphWidget)))
        .read(visibilityGraphInputKeyProvider('test'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Visibility unavailable'), findsNothing);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
  });

  testWidgets('no night is a quiet empty state with no Retry',
      (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, const NoObservingNight(),
            availability: Availability.confirmedAbsence));
    final AstrStatus status =
        tester.widget<AstrStatus>(find.byType(AstrStatus));
    expect(status.kind, AstrStatusKind.empty);
    expect(find.text('No night on this date'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets(
      'an object with no sky position is stated plainly, without Retry or a support claim',
      (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, const ObjectInputUnsupported('Blank'),
            availability: Availability.missingCoverage));
    expect(find.text('Visibility not calculated'), findsOneWidget);
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind,
        AstrStatusKind.unavailable);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('an empty curve is an empty state', (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.ready(
            key,
            const VisibilityGraphData(
                objectCurve: <GraphPoint>[],
                moonCurve: <GraphPoint>[],
                optimalWindows: <TimeRange>[]),
            availability: Availability.available));
    expect(find.text('No visibility data for this night'), findsOneWidget);
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind,
        AstrStatusKind.empty);
  });

  testWidgets('long status text reflows at 200% without overflow',
      (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, recoverableFailure,
            availability: Availability.unavailable),
        scaler: const TextScaler.linear(2));
    expect(tester.takeException(), isNull);
    expect(find.text('Visibility unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('scrubbing shows token tooltip and release hides it',
      (WidgetTester tester) async {
    await host(tester, ready);
    final TestGesture drag = await tester
        .startGesture(tester.getCenter(find.byType(AstrGraphFrame)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(AstrGraphTooltip), findsOneWidget);
    expect(find.text('Alt: 42.3°'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    await drag.up();
    await tester.pump();
    expect(find.byType(AstrGraphTooltip), findsNothing);
  });
}
