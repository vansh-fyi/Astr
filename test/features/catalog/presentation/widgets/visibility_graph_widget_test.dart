import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_widget.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class TestGraphNotifier extends StateNotifier<VisibilityGraphState>
    implements VisibilityGraphNotifier {
  TestGraphNotifier(super.state);
  @override
  final String objectId = 'test';
  @override
  Future<void> calculateGraph() async {}
  @override
  Future<void> refresh() async {}
}

void main() {
  final DateTime start = DateTime(2026, 10, 12, 18);
  final VisibilityGraphData data =
      VisibilityGraphData(objectCurve: <GraphPoint>[
    GraphPoint(time: start, value: 10),
    GraphPoint(time: start.add(const Duration(hours: 6)), value: 42.3),
    GraphPoint(time: start.add(const Duration(hours: 12)), value: 10),
  ], moonCurve: const <GraphPoint>[], optimalWindows: const <TimeRange>[]);
  Future<void> host(WidgetTester tester, VisibilityGraphState state,
      {bool cloud = false}) async {
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          visibilityGraphProvider('test').overrideWith(
              (StateNotifierProviderRef<VisibilityGraphNotifier,
                          VisibilityGraphState>
                      ref) =>
                  TestGraphNotifier(state)),
          hourlyForecastProvider.overrideWith(
              (FutureProviderRef<List<HourlyForecast>> ref) async =>
                  <HourlyForecast>[
                    if (cloud)
                      HourlyForecast(
                          time: start,
                          cloudCover: 50,
                          temperatureC: 20,
                          humidity: 50,
                          windSpeedKph: 10,
                          seeingScore: 5,
                          seeingLabel: 'Good'),
                  ]),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child:
                    Scaffold(body: VisibilityGraphWidget(objectId: 'test'))))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('data uses graph chrome and CLOUD legend when supplied',
      (WidgetTester tester) async {
    await host(tester, VisibilityGraphState(graphData: data), cloud: true);
    expect(find.byType(AstrGraphHead), findsOneWidget);
    expect(find.byType(AstrGraphFrame), findsOneWidget);
    expect(find.byType(AstrGraphAxis), findsOneWidget);
    expect(find.text('CLOUD'), findsOneWidget);
    expect(find.text('Cloud forecast unavailable'), findsNothing);
  });
  testWidgets('without clouds the legend omits CLOUD and names the absence',
      (WidgetTester tester) async {
    await host(tester, VisibilityGraphState(graphData: data));
    expect(find.text('OBJECT'), findsOneWidget);
    expect(find.text('MOON'), findsOneWidget);
    expect(find.text('CLOUD'), findsNothing);
    expect(find.text('Cloud forecast unavailable'), findsOneWidget);
  });
  for (final (VisibilityGraphState state, AstrStatusKind kind, String title)
      in <(VisibilityGraphState, AstrStatusKind, String)>[
    (
      const VisibilityGraphState(isLoading: true),
      AstrStatusKind.loading,
      'Calculating visibility'
    ),
    (
      const VisibilityGraphState(error: 'Offline'),
      AstrStatusKind.error,
      'Visibility unavailable'
    ),
    (
      const VisibilityGraphState(),
      AstrStatusKind.empty,
      'No visibility data for this night'
    ),
  ]) {
    testWidgets('$kind stays inside the documented frame',
        (WidgetTester tester) async {
      await host(tester, state);
      expect(find.text(title), findsOneWidget);
      expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind, kind);
      expect(
          tester.getSize(find.byType(AstrGraphFrame)).height, AstrGraph.height);
    });
  }
  testWidgets('scrubbing shows token tooltip and release hides it',
      (WidgetTester tester) async {
    await host(tester, VisibilityGraphState(graphData: data));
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
