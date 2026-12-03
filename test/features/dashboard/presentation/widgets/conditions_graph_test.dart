import 'package:astr/core/design/astr_graph.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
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

  group('certified moonrise markers (D-04, D-07)', () {
    final DateTime start = DateTime.utc(2025, 1, 1, 18);
    final DateTime end = DateTime.utc(2025, 1, 2, 6);

    test('only rises strictly inside the night are drawn, in time order', () {
      expect(
          ConditionsGraph.risesInside(<DateTime>[
            DateTime.utc(2025, 1, 2, 4, 50),
            DateTime.utc(2025, 1, 1, 17, 59),
            DateTime.utc(2025, 1, 1, 21, 30),
            DateTime.utc(2025, 1, 2, 6, 40),
            end,
          ], start, end),
          <DateTime>[DateTime.utc(2025, 1, 1, 21, 30), DateTime.utc(2025, 1, 2, 4, 50)]);
      expect(ConditionsGraph.risesInside(const <DateTime>[], start, end), isEmpty);
    });

    // The Moon's geometric altitude at its standard rise is about -0.8°: the
    // curve is still on the baseline there, and the marker keeps its time.
    final List<GraphPoint> curve = <GraphPoint>[
      for (int m = 0; m <= 720; m += 15)
        GraphPoint(
            time: start.add(Duration(minutes: m)),
            value: m < 210 ? -20 : m == 210 ? -0.8 : (m - 210) / 6),
    ];
    Future<void> pumpGraph(WidgetTester tester, List<DateTime> rises) => tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
                child: SizedBox(
                    width: 400,
                    child: ConditionsGraph(
                        location: const GeoLocation(latitude: 51.5, longitude: 0),
                        startTime: start,
                        endTime: end,
                        moonCurve: curve,
                        moonRises: rises))))));
    Finder painted() => find.descendant(of: find.byType(ConditionsGraph), matching: find.byType(CustomPaint));
    const double plotHeight = AstrGraph.height - AstrGraph.labelBand;
    const double markerY = plotHeight * AstrGraph.cloudLabelRow + AstrSpace.f5;

    testWidgets('a certified rise below 0° geometric is drawn at its own time on the label row',
        (WidgetTester tester) async {
      await pumpGraph(tester, <DateTime>[DateTime.utc(2025, 1, 1, 21, 30)]);
      // 21:30 is 3.5 of the night's 12 hours across the 400 wide plot.
      const double x = 400 * 3.5 / 12;
      expect(
          painted(),
          paints
            ..circle(x: x, y: markerY, radius: AstrSpace.f8)
            ..circle(x: x, y: markerY, radius: AstrSpace.f3));
      expect(tester.getSize(find.byType(ConditionsGraph)), const Size(400, AstrGraph.height));
    });

    testWidgets('with or without its marker, the curve, the axes and the size are the same',
        (WidgetTester tester) async {
      await pumpGraph(tester, const <DateTime>[]);
      expect(painted(), isNot(paints..circle(radius: AstrSpace.f3)));
      final Size without = tester.getSize(find.byType(ConditionsGraph));
      await pumpGraph(tester, <DateTime>[DateTime.utc(2025, 1, 1, 21, 30), DateTime.utc(2025, 1, 2, 4, 50)]);
      expect(tester.getSize(find.byType(ConditionsGraph)), without);
      // Two certified rises, two markers, each at its own time.
      expect(
          painted(),
          paints
            ..circle(x: 400 * 3.5 / 12, y: markerY, radius: AstrSpace.f8)
            ..circle(x: 400 * 3.5 / 12, y: markerY, radius: AstrSpace.f3)
            ..circle(x: 400 * (10 + 50 / 60) / 12, y: markerY, radius: AstrSpace.f8)
            ..circle(x: 400 * (10 + 50 / 60) / 12, y: markerY, radius: AstrSpace.f3));
      expect(ConditionsGraph.timeLabels(start, end, location: const GeoLocation(latitude: 51.5, longitude: 0)),
          <String>['18:00', '21:00', '00:00', '03:00', '06:00']);
    });
  });
}
