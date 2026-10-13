import 'package:astr/core/design/astr_list.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/widgets/hourly_forecast_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'maps current and future hours, filters old rows and limits the table',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    HourlyForecast hour(DateTime time) => HourlyForecast(
        time: time,
        cloudCover: 21.2,
        temperatureC: 15,
        humidity: 60,
        windSpeedKph: 12,
        seeingScore: 8,
        seeingLabel: 'Good');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HourlyForecastList(maxItems: 2, forecasts: <HourlyForecast>[
      hour(now.subtract(const Duration(hours: 2))),
      hour(now),
      hour(now.add(const Duration(hours: 1))),
      hour(now.add(const Duration(hours: 2)))
    ]))));
    final AstrHourlyList list = tester.widget(find.byType(AstrHourlyList));
    expect(list.hours, hasLength(2));
    expect(list.hours.where((AstrHour h) => h.now), hasLength(1));
    expect(list.hours.first.cloud, '21%');
    expect(list.hours.first.wind, '12 km/h');
    expect(find.text('Now'), findsOneWidget);
  });
  testWidgets('empty input states that data is missing',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home:
            Scaffold(body: HourlyForecastList(forecasts: <HourlyForecast>[]))));
    expect(find.text('No hourly forecast for this night'), findsOneWidget);
  });
}
