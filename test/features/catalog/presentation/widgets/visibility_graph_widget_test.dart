// The visibility graph reads the keyed graph for its object and the place's
// weather hours. Astronomy never waits for weather: the graph shows without
// clouds and says why they are missing. Pending, failed, no-night and
// unsupported-object graphs are local states inside the documented frame, with
// Retry only where it can help and a busy Retry while it runs.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_widget.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;

const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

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
  }) async {
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          visibilityGraphResultProvider('test').overrideWith(
              (Ref ref) async =>
                  graph(ref.watch(visibilityGraphInputKeyProvider('test')))),
          weatherHoursStateProvider.overrideWithValue(
              weather ?? const CurrentInput<List<HourlyForecast>>.pending(null)),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: MediaQuery(
                data: MediaQueryData(
                    disableAnimations: true, textScaler: scaler),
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

  testWidgets('data uses graph chrome and CLOUD legend when the place\'s weather covers it',
      (WidgetTester tester) async {
    await host(tester, ready, weather: cloudHours);
    expect(find.byType(AstrGraphHead), findsOneWidget);
    expect(find.byType(AstrGraphFrame), findsOneWidget);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsOneWidget);
    expect(find.text('Cloud forecast unavailable'), findsNothing);
  });

  testWidgets('without weather the graph still shows and says why the cloud layer is missing',
      (WidgetTester tester) async {
    await host(tester, ready,
        weather: CurrentInput<List<HourlyForecast>>.failed(null, 'offline'));
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('OBJECT'), findsOneWidget);
    expect(find.text('MOON'), findsOneWidget);
    expect(find.text('CLOUD'), findsNothing);
    expect(find.text('Cloud forecast unavailable'), findsOneWidget);
  });

  testWidgets('pending weather does not hold the graph back and reads as loading, not unavailable',
      (WidgetTester tester) async {
    await host(tester, ready);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsNothing);
    expect(find.text('Cloud forecast loading'), findsOneWidget);
    expect(find.text('Cloud forecast unavailable'), findsNothing);
  });

  testWidgets('a pending graph is loading inside the frame, with no points',
      (WidgetTester tester) async {
    await host(tester, (_) => Completer<CurrentInput<VisibilityGraphData>>().future);
    expect(find.text('Calculating visibility'), findsOneWidget);
    expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind,
        AstrStatusKind.loading);
    expect(find.byType(AstrGraphAxis), findsNothing);
    expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
  });

  testWidgets('a failed graph is an error with Retry, inside the frame',
      (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, StateError('boom'),
            availability: Availability.unavailable));
    final AstrStatus status = tester.widget<AstrStatus>(find.byType(AstrStatus));
    expect(status.kind, AstrStatusKind.error);
    expect(find.text('Visibility unavailable'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('The graph could not be calculated for this place and night.'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing,
        reason: 'raw exception text never reaches the screen');
    expect(tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
  });

  testWidgets('while Retry runs the graph is its Loading variant, then the recovered graph replaces the error',
      (WidgetTester tester) async {
    Completer<CurrentInput<VisibilityGraphData>>? second;
    await host(tester, (ObserverInputKey? key) {
      final Completer<CurrentInput<VisibilityGraphData>>? gate = second;
      if (gate != null) return gate.future;
      return CurrentInput<VisibilityGraphData>.failed(key, StateError('down'),
          availability: Availability.unavailable);
    });
    expect(find.text('Visibility unavailable'), findsOneWidget);
    second = Completer<CurrentInput<VisibilityGraphData>>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Calculating visibility'), findsOneWidget, reason: 'the Loading variant');
    expect(find.text('Visibility unavailable'), findsNothing);
    expect(find.byType(AstrBusyAction), findsNothing, reason: 'nothing to press twice');
    second.complete(ready(
        ProviderScope.containerOf(tester.element(find.byType(VisibilityGraphWidget)))
            .read(visibilityGraphInputKeyProvider('test'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Visibility unavailable'), findsNothing);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
  });

  testWidgets('no night is a quiet empty state with no Retry', (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, const NoObservingNight(),
            availability: Availability.confirmedAbsence));
    final AstrStatus status = tester.widget<AstrStatus>(find.byType(AstrStatus));
    expect(status.kind, AstrStatusKind.empty);
    expect(find.text('No night on this date'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('an object with no sky position is stated plainly, without Retry or a support claim',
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

  testWidgets('long status text reflows at 200% without overflow', (WidgetTester tester) async {
    await host(
        tester,
        (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.failed(
            key, StateError('down'), availability: Availability.unavailable),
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
