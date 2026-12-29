// Tests weatherWindow: the retained weather range that holds the 21 observing nights from
// today minus kObservingNightRangeDays to today plus it (D-11, D-19): from local midnight of
// day minus 10 to local noon of day plus 11, end excluded, because the frame of the last night
// runs noon to noon. It is built from calendar boundaries so daylight-saving days survive. The
// expected bounds are written out as dates, not derived from the constant, so a change to
// either side is caught.
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/domain/entities/observing_night_date.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.1);
  const GeoLocation kathmandu = GeoLocation(latitude: 27.7, longitude: 85.3);
  const GeoLocation honolulu = GeoLocation(latitude: 21.3, longitude: -157.9);

  test('the range is ten days, so the window is 21 civil days', () {
    expect(kObservingNightRangeDays, 10);
  });

  test('London on 2026-12-28 is 2026-12-18 00:00 to 2027-01-08 12:00 local, 516 hours', () {
    final (DateTime start, DateTime end) = weatherWindow(london, DateTime.utc(2026, 12, 28, 12));
    expect(start, DateTime.utc(2026, 12, 18));
    expect(end, DateTime.utc(2027, 1, 8, 12));
    expect(end.difference(start).inHours, 516);
    // Local midnight and local noon, not a rounded instant.
    final tz.Location zone = observerTimezone(london);
    expect(tz.TZDateTime.from(start, zone).hour, 0);
    expect(tz.TZDateTime.from(end, zone).hour, 12);
  });

  test('the window spans the 2026-10-25 London DST change on civil boundaries', () {
    final (DateTime start, DateTime end) = weatherWindow(london, DateTime.utc(2026, 10, 20, 12));
    final tz.Location zone = observerTimezone(london);
    final tz.TZDateTime localStart = tz.TZDateTime.from(start, zone);
    final tz.TZDateTime localEnd = tz.TZDateTime.from(end, zone);
    expect((localStart.year, localStart.month, localStart.day, localStart.hour), (2026, 10, 10, 0));
    expect((localEnd.year, localEnd.month, localEnd.day, localEnd.hour), (2026, 10, 31, 12));
    // 21 civil days to local noon, but the clocks went back, so one more hour of UTC difference.
    expect(end.difference(start), const Duration(days: 21, hours: 13));
    expect(end.difference(start).inHours, 517);
    // A fixed 24-hour reading would have missed the extra hour.
    expect(start.add(const Duration(days: 21, hours: 12)), isNot(end));
  });

  test('the window spans the 2026-03-29 London change to summer time and still ends at local noon', () {
    final (DateTime start, DateTime end) = weatherWindow(london, DateTime.utc(2026, 3, 20, 12));
    final tz.Location zone = observerTimezone(london);
    final tz.TZDateTime localStart = tz.TZDateTime.from(start, zone);
    final tz.TZDateTime localEnd = tz.TZDateTime.from(end, zone);
    expect((localStart.year, localStart.month, localStart.day, localStart.hour), (2026, 3, 10, 0));
    expect((localEnd.year, localEnd.month, localEnd.day, localEnd.hour), (2026, 3, 31, 12));
    // The clocks went forward, so one hour fewer of UTC difference: noon BST is 11:00 UTC.
    expect(end, DateTime.utc(2026, 3, 31, 11));
    expect(end.difference(start), const Duration(days: 21, hours: 11));
  });
  test('the window crosses a month and a year boundary', () {
    final (DateTime marchStart, DateTime marchEnd) = weatherWindow(london, DateTime.utc(2026, 3, 5, 12));
    expect(marchStart, DateTime.utc(2026, 2, 23));
    expect(marchEnd, DateTime.utc(2026, 3, 16, 12));
    final (DateTime janStart, DateTime janEnd) = weatherWindow(london, DateTime.utc(2026, 1, 3, 12));
    expect(janStart, DateTime.utc(2025, 12, 24));
    expect(janEnd, DateTime.utc(2026, 1, 14, 12));
  });

  test('Kathmandu and Honolulu start at their own local midnight and end at their own local noon', () {
    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final (DateTime nStart, DateTime nEnd) = weatherWindow(kathmandu, now);
    // UTC+05:45: local midnight of 2026-12-18 is 18:15 UTC the day before.
    expect(nStart, DateTime.utc(2026, 12, 17, 18, 15));
    // Local noon of 2027-01-08 is 06:15 UTC the same date.
    expect(nEnd, DateTime.utc(2027, 1, 8, 6, 15));
    final (DateTime hStart, DateTime hEnd) = weatherWindow(honolulu, now);
    // UTC-10: local midnight is 10:00 UTC the same date.
    expect(hStart, DateTime.utc(2026, 12, 18, 10));
    // Local noon of 2027-01-08 is 22:00 UTC the same date.
    expect(hEnd, DateTime.utc(2027, 1, 8, 22));
  });

  test('the whole night of day plus 10 is inside the window, the first hour of day plus 11 is not', () {
    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final (DateTime start, DateTime end) = weatherWindow(london, now);
    // The frame of plus 10 runs 2027-01-07 12:00 to 2027-01-08 12:00; its last hour starts at 11:00.
    expect(DateTime.utc(2027, 1, 7, 22).isBefore(end), isTrue);
    expect(DateTime.utc(2027, 1, 8, 6).isBefore(end), isTrue, reason: 'the small hours of the night');
    expect(DateTime.utc(2027, 1, 8, 11).isBefore(end), isTrue, reason: 'the last hour of the frame is kept');
    expect(DateTime.utc(2027, 1, 8, 12).isBefore(end), isFalse, reason: 'the end is excluded');
    // Day minus 11 is outside, the first hour of day minus 10 is inside.
    expect(DateTime.utc(2026, 12, 17, 23).isBefore(start), isTrue);
    expect(DateTime.utc(2026, 12, 18).isBefore(start), isFalse);
  });
}
