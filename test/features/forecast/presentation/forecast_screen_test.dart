import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:astr/features/forecast/presentation/forecast_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('forecast names each rating alongside its bars',
      (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      forecastListProvider.overrideWith((Ref ref) async => <DailyForecast>[
            for (int i = 1; i <= 5; i++)
              DailyForecast(
                  date: DateTime(2025, 1, i),
                  cloudCoverAvg: 10,
                  moonIllumination: 0.5,
                  weatherCode: 0,
                  starRating: i)
          ]),
    ], child: const MaterialApp(home: ForecastScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    for (final String label in <String>[
      'BAD',
      'POOR',
      'FAIR',
      'GOOD',
      'EXCELLENT'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
        tester
            .widgetList<AstrRatingBars>(find.byType(AstrRatingBars))
            .map((AstrRatingBars b) => b.lit),
        <int>[1, 2, 3, 4, 5]);
  });
  testWidgets('forecast error is a named status', (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      forecastListProvider
          .overrideWith((Ref ref) async => throw Exception('offline')),
    ], child: const MaterialApp(home: ForecastScreen())));
    expect(find.text('Loading forecast'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Forecast unavailable'), findsOneWidget);
  });
}
