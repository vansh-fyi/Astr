import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/presentation/widgets/hourly_forecast_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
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
    // The current hour is told by its wash, not by a word.
    expect(find.text('Now'), findsNothing);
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
  group('the night window', () {
    // A night from 18:20 to 06:40 UTC: neither end falls on an hour.
    final DateTime base = DateTime.utc(2026, 3, 10, 12);
    NightInterval night({DateTime? start, DateTime? end}) => NightInterval(
        civilDate: DateTime(2026, 3, 10),
        frameStart: base,
        frameEnd: base.add(const Duration(hours: 24)),
        start: start ?? DateTime.utc(2026, 3, 10, 18, 20),
        end: end ?? DateTime.utc(2026, 3, 11, 6, 40),
        hasSunset: true,
        hasSunrise: true);
    // One forecast per hour across the whole day, from 12:00 UTC.
    List<HourlyForecast> day() => <HourlyForecast>[
          for (int h = 0; h < 24; h++)
            HourlyForecast(
                time: base.add(Duration(hours: h)),
                cloudCover: 10,
                temperatureC: 10,
                humidity: 50,
                windSpeedKph: 5,
                seeingScore: 8,
                seeingLabel: 'Good')
        ];
    Future<List<AstrHour>> shown(WidgetTester tester, Widget list) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: list)));
      return tester.widget<AstrHourlyList>(find.byType(AstrHourlyList)).hours;
    }

    testWidgets('lists the first hour at or after the start to the last before the end', (WidgetTester tester) async {
      final List<AstrHour> hours = await shown(tester, HourlyForecastList(forecasts: day(), night: night()));
      // 19:00 to 06:00 inclusive is twelve hours; 18:00 is before the sunset
      // and 07:00 is after the sunrise.
      expect(hours.first.time, DateFormat.Hm().format(DateTime.utc(2026, 3, 10, 19)));
      expect(hours.last.time, DateFormat.Hm().format(DateTime.utc(2026, 3, 11, 6)));
      expect(hours, hasLength(12));
    });

    testWidgets('a forecast exactly at the start is listed and one exactly at the end is not',
        (WidgetTester tester) async {
      final NightInterval exact = night(start: DateTime.utc(2026, 3, 10, 18), end: DateTime.utc(2026, 3, 11, 6));
      final List<AstrHour> hours = await shown(tester, HourlyForecastList(forecasts: day(), night: exact));
      expect(hours.first.time, DateFormat.Hm().format(DateTime.utc(2026, 3, 10, 18)));
      expect(hours.last.time, DateFormat.Hm().format(DateTime.utc(2026, 3, 11, 5)));
      expect(hours, hasLength(12));
    });

    testWidgets('from and maxItems are ignored when a night is given', (WidgetTester tester) async {
      final List<AstrHour> hours = await shown(
          tester,
          HourlyForecastList(
              forecasts: day(),
              maxItems: 3,
              from: DateTime.utc(2026, 3, 11, 2),
              night: night()));
      expect(hours, hasLength(12));
      expect(hours.length, greaterThan(3));
      expect(hours.first.time, DateFormat.Hm().format(DateTime.utc(2026, 3, 10, 19)));
    });

    testWidgets('without a night the list still starts at from and takes maxItems', (WidgetTester tester) async {
      final List<AstrHour> hours = await shown(
          tester, HourlyForecastList(forecasts: day(), maxItems: 3, from: DateTime.utc(2026, 3, 10, 20)));
      expect(hours.map((AstrHour h) => h.time),
          <String>[for (final int h in <int>[20, 21, 22]) DateFormat.Hm().format(DateTime.utc(2026, 3, 10, h))]);
    });

    testWidgets('a window holding no forecast shows the empty status', (WidgetTester tester) async {
      final NightInterval beyond = night(start: DateTime.utc(2026, 3, 20, 18), end: DateTime.utc(2026, 3, 21, 6));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: HourlyForecastList(forecasts: day(), night: beyond))));
      expect(find.text('No hourly forecast for this night'), findsOneWidget);
    });
  });

  group('the cloud and seeing tints', () {
    Future<AstrHour> only(WidgetTester tester, {double cloud = 10, int seeing = 8, double? jet}) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: HourlyForecastList(forecasts: <HourlyForecast>[
        HourlyForecast(
            time: DateTime.now().add(const Duration(minutes: 5)),
            cloudCover: cloud,
            temperatureC: 10,
            humidity: 50,
            windSpeedKph: 5,
            seeingScore: seeing,
            seeingLabel: 'Label',
            jetStreamKph: jet)
      ]))));
      return tester.widget<AstrHourlyList>(find.byType(AstrHourlyList)).hours.single;
    }

    // The thresholds are the sky model's own, never literals.
    const double low = AstrSkyModel.cloudMilkyWayMax * 100;
    const double high = AstrSkyModel.cloudUsableMax * 100;

    testWidgets('cloud at or below the Milky Way limit is aurora green', (WidgetTester tester) async {
      for (final double c in <double>[0, low]) {
        final AstrHour h = await only(tester, cloud: c);
        expect(h.cloudColor, AstrTone.auroraGreen.color, reason: 'cloud $c');
      }
    });

    testWidgets('cloud above the Milky Way limit up to the usable limit is sodium airglow',
        (WidgetTester tester) async {
      for (final double c in <double>[low + 0.5, high]) {
        final AstrHour h = await only(tester, cloud: c);
        expect(h.cloudColor, AstrTone.sodiumAirglow.color, reason: 'cloud $c');
      }
    });

    testWidgets('cloud above the usable limit is oxygen airglow', (WidgetTester tester) async {
      for (final double c in <double>[high + 0.5, 100]) {
        final AstrHour h = await only(tester, cloud: c);
        expect(h.cloudColor, AstrTone.oxygenAirglow.color, reason: 'cloud $c');
      }
    });

    testWidgets('the cloud text is unchanged beside the tint', (WidgetTester tester) async {
      final AstrHour h = await only(tester, cloud: 30.4);
      expect(h.cloud, '30%');
    });

    testWidgets('jet stream up to 100 aurora green, up to 180 sodium airglow, above oxygen airglow; unknown is --',
        (WidgetTester tester) async {
      for (final MapEntry<double, AstrTone> e in <double, AstrTone>{
        100: AstrTone.auroraGreen,
        101: AstrTone.sodiumAirglow,
        180: AstrTone.sodiumAirglow,
        181: AstrTone.oxygenAirglow,
      }.entries) {
        final AstrHour h = await only(tester, jet: e.key);
        expect(h.jetStream, '${e.key.round()} km/h');
        expect(h.jetStreamColor, e.value.color, reason: '${e.key}');
      }
      final AstrHour unknown = await only(tester);
      expect(unknown.jetStream, '--');
      expect(unknown.jetStreamColor, isNull);
    });

    testWidgets('an hour too cloudy to observe has no seeing: -- with no tint, from where the cloud turns very high',
        (WidgetTester tester) async {
      const double limit = AstrSkyModel.cloudUsableMax * 100;
      final AstrHour usable = await only(tester, cloud: limit);
      expect(usable.seeing, 'Label');
      expect(usable.seeingColor, isNotNull);
      for (final double cloud in <double>[limit + 1, 100]) {
        final AstrHour h = await only(tester, cloud: cloud);
        expect(h.seeing, '--', reason: '$cloud');
        expect(h.seeingColor, isNull);
        expect(h.cloudColor, AstrTone.oxygenAirglow.color);
      }
    });

    testWidgets('seeing 10 to 7 aurora green, 6 and 5 sodium airglow, 4 to 1 oxygen airglow',
        (WidgetTester tester) async {
      final Map<int, Color> expected = <int, Color>{
        for (final int s in <int>[10, 9, 8, 7]) s: AstrTone.auroraGreen.color,
        for (final int s in <int>[6, 5]) s: AstrTone.sodiumAirglow.color,
        for (final int s in <int>[4, 3, 2, 1]) s: AstrTone.oxygenAirglow.color,
      };
      for (final MapEntry<int, Color> e in expected.entries) {
        final AstrHour h = await only(tester, seeing: e.key);
        expect(h.seeingColor, e.value, reason: 'seeing ${e.key}');
        expect(h.seeing, 'Label');
      }
    });
  });
}
