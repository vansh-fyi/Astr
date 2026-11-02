import 'package:astr/core/design/astr_list.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/widgets/hourly_forecast_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  setUpAll(tz_data.initializeTimeZones);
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
  testWidgets('hours read in the observed place time zone, from the selected time',
      (WidgetTester tester) async {
    const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
    final DateTime from = DateTime.utc(2025, 1, 1, 18, 30);
    HourlyForecast hour(int h) => HourlyForecast(
        time: from.add(Duration(hours: h)),
        cloudCover: 10,
        temperatureC: 15,
        humidity: 60,
        windSpeedKph: 5,
        seeingScore: 8,
        seeingLabel: 'Good');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: HourlyForecastList(
                location: delhi,
                from: from,
                forecasts: <HourlyForecast>[hour(-1), hour(0), hour(1)]))));
    final AstrHourlyList list = tester.widget(find.byType(AstrHourlyList));
    // 18:30 and 19:30 UTC are midnight and 01:00 in Delhi; the earlier hour
    // is before the selected time. A past night has no Now row.
    expect(list.hours.map((AstrHour h) => h.time), <String>['00:00', '01:00']);
    expect(list.hours.where((AstrHour h) => h.now), isEmpty);
    expect(observerTime(delhi, from).hour, 0);
  });
}
