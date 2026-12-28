// Tests weatherWindow: the retained weather range of today plus or minus
// kObservingNightRangeDays local days (D-11), built from calendar boundaries so
// daylight-saving days survive. The expected bounds are written out as dates, not
// derived from the constant, so a change to either side is caught.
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

  test('London on 2026-12-28 is 2026-12-18 00:00 to 2027-01-08 00:00 local', () {
    final (DateTime start, DateTime end) = weatherWindow(london, DateTime.utc(2026, 12, 28, 12));
    expect(start, DateTime.utc(2026, 12, 18));
    expect(end, DateTime.utc(2027, 1, 8));
    expect(end.difference(start).inDays, 21);
    // Local midnights, not a rounded instant.
    final tz.Location zone = observerTimezone(london);
    expect(tz.TZDateTime.from(start, zone).hour, 0);
    expect(tz.TZDateTime.from(end, zone).hour, 0);
  });

  test('the window spans the 2026-10-25 London DST change on civil boundaries', () {
    final (DateTime start, DateTime end) = weatherWindow(london, DateTime.utc(2026, 10, 20, 12));
    final tz.Location zone = observerTimezone(london);
    final tz.TZDateTime localStart = tz.TZDateTime.from(start, zone);
    final tz.TZDateTime localEnd = tz.TZDateTime.from(end, zone);
    expect((localStart.year, localStart.month, localStart.day, localStart.hour), (2026, 10, 10, 0));
    expect((localEnd.year, localEnd.month, localEnd.day, localEnd.hour), (2026, 10, 31, 0));
    // 21 civil days, but the clocks went back, so one more hour of UTC difference.
    expect(end.difference(start), const Duration(days: 21, hours: 1));
    // A fixed 24-hour reading would have missed the extra hour.
    expect(start.add(const Duration(days: 21)), isNot(end));
  });

  test('the window crosses a month and a year boundary', () {
    final (DateTime marchStart, DateTime marchEnd) = weatherWindow(london, DateTime.utc(2026, 3, 5, 12));
    expect(marchStart, DateTime.utc(2026, 2, 23));
    expect(marchEnd, DateTime.utc(2026, 3, 16));
    final (DateTime janStart, DateTime janEnd) = weatherWindow(london, DateTime.utc(2026, 1, 3, 12));
    expect(janStart, DateTime.utc(2025, 12, 24));
    expect(janEnd, DateTime.utc(2026, 1, 14));
  });

  test('Kathmandu and Honolulu start at their own local midnight', () {
    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final (DateTime nStart, DateTime nEnd) = weatherWindow(kathmandu, now);
    // UTC+05:45: local midnight of 2026-12-18 is 18:15 UTC the day before.
    expect(nStart, DateTime.utc(2026, 12, 17, 18, 15));
    expect(nEnd, DateTime.utc(2027, 1, 7, 18, 15));
    final (DateTime hStart, DateTime hEnd) = weatherWindow(honolulu, now);
    // UTC-10: local midnight is 10:00 UTC the same date.
    expect(hStart, DateTime.utc(2026, 12, 18, 10));
    expect(hEnd, DateTime.utc(2027, 1, 8, 10));
  });

  test('the day before today plus the range is the last retained night, the day after is not', () {
    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final (DateTime start, DateTime end) = weatherWindow(london, now);
    // Day plus 10 evening 22:00 is inside; day minus 11 is outside.
    expect(DateTime.utc(2027, 1, 7, 22).isBefore(end), isTrue);
    expect(DateTime.utc(2026, 12, 17, 23).isBefore(start), isTrue);
    expect(DateTime.utc(2026, 12, 18).isBefore(start), isFalse);
  });
}
