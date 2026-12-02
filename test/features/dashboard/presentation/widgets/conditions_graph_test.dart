import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_graph.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

void main() {
  setUpAll(tz_data.initializeTimeZones);
  const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

  test('time labels read in the observed place time zone, not the phone', () {
    // A 12:30 to 00:30 UTC night is 18:00 to 06:00 in Delhi (UTC+5:30).
    expect(
        ConditionsGraph.timeLabels(
            DateTime.utc(2025, 1, 1, 12, 30), DateTime.utc(2025, 1, 2, 0, 30),
            location: delhi),
        <String>['18:00', '21:00', '00:00', '03:00', '06:00']);
  });
  testWidgets('ConditionsGraph owns its token height and stops motion',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Center(
          child: ConditionsGraph(
              startTime: DateTime(2025), endTime: DateTime(2025, 1, 2))),
    )));
    expect(
        tester.getSize(find.byType(ConditionsGraph)).height, AstrGraph.height);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets('ConditionsGraph fills the width under loose constraints',
      (WidgetTester tester) async {
    // G-10-12: inside a centred Column the graph painted at zero width.
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Center(
          child: SizedBox(
              width: 400,
              child: Column(children: <Widget>[
                ConditionsGraph(
                    startTime: DateTime(2025), endTime: DateTime(2025, 1, 2))
              ]))),
    )));
    expect(tester.getSize(find.byType(ConditionsGraph)).width, 400);
  });
  testWidgets('ConditionsGraph renders cloud cover data',
      (WidgetTester tester) async {
    final DateTime now = DateTime.now();
    final DateTime startTime = now;
    final DateTime endTime = now.add(const Duration(hours: 12));

    final List<HourlyForecast> cloudCoverData =
        List<HourlyForecast>.generate(13, (int index) {
      return HourlyForecast(
        time: startTime.add(Duration(hours: index)),
        cloudCover: 50,
        temperatureC: 20,
        humidity: 50,
        windSpeedKph: 10,
        seeingScore: 5,
        seeingLabel: 'Good',
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 200,
            width: 400,
            child: ConditionsGraph(
              location: delhi,
              startTime: startTime,
              endTime: endTime,
              cloudCoverData: cloudCoverData,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(ConditionsGraph), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
