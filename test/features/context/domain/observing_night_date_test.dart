// The one rule for "the night for a civil date" (CR-01): the evening of that
// date, and the noon-to-noon frame that maps a time back to it.
import 'package:astr/features/context/domain/entities/observing_night_date.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('observingNightInstant', () {
    test('is 22:00 of the civil date, whatever hour the input carries', () {
      final DateTime expected = DateTime(2026, 11, 3, 22);
      expect(observingNightInstant(DateTime(2026, 11, 3)), expected);
      expect(observingNightInstant(DateTime(2026, 11, 3, 12)), expected);
      expect(observingNightInstant(DateTime(2026, 11, 3, 23, 59)), expected);
      expect(observingNightInstant(DateTime.utc(2026, 11, 3)), expected);
    });

    test('rolls over month and year through the calendar fields', () {
      expect(observingNightInstant(DateTime(2026, 11, 31)), DateTime(2026, 12, 1, 22));
      expect(observingNightInstant(DateTime(2026, 12, 32)), DateTime(2027, 1, 1, 22));
    });
  });

  group('observingFrameOf', () {
    test('hour 11 is the night in progress, hour 12 starts the next frame', () {
      expect(observingFrameOf(DateTime(2026, 11, 3, 11, 59)), DateTime.utc(2026, 11, 2));
      expect(observingFrameOf(DateTime(2026, 11, 3, 12)), DateTime.utc(2026, 11, 3));
      expect(observingFrameOf(DateTime(2026, 11, 3, 22)), DateTime.utc(2026, 11, 3));
      expect(observingFrameOf(DateTime(2026, 11, 3, 0, 30)), DateTime.utc(2026, 11, 2));
    });

    test('crosses month and year boundaries before noon', () {
      expect(observingFrameOf(DateTime(2026, 12, 1, 1)), DateTime.utc(2026, 11, 30));
      expect(observingFrameOf(DateTime(2027, 1, 1, 6)), DateTime.utc(2026, 12, 31));
      expect(observingFrameOf(DateTime(2028, 3, 1, 6)), DateTime.utc(2028, 2, 29));
    });
  });

  group('round trip', () {
    test("the frame of a date's evening is that date, including around DST changes", () {
      final List<DateTime> dates = <DateTime>[
        DateTime(2026, 3, 29), // Europe spring forward
        DateTime(2026, 10, 25), // Europe fall back
        DateTime(2026, 3, 8), // US spring forward
        DateTime(2026, 11, 1), // US fall back
        DateTime(2026, 12, 31),
        DateTime(2028, 2, 29),
      ];
      for (final DateTime d in dates) {
        expect(observingFrameOf(observingNightInstant(d)), DateTime.utc(d.year, d.month, d.day), reason: '$d');
      }
    });

    test('consecutive dates give consecutive evenings, one calendar day apart', () {
      for (int offset = 0; offset < 400; offset++) {
        final DateTime d = DateTime(2026, 1, 1 + offset);
        final DateTime next = DateTime(2026, 1, 2 + offset);
        final DateTime a = observingNightInstant(d);
        final DateTime b = observingNightInstant(next);
        expect(DateTime(a.year, a.month, a.day + 1), DateTime(b.year, b.month, b.day), reason: '$d');
        expect(a.hour, kObservingNightHour);
        expect(b.hour, kObservingNightHour);
      }
    });
  });

  group('observingNightBounds', () {
    test('the range is ten days either side', () {
      expect(kObservingNightRangeDays, 10);
    });

    test('are today minus 10 and today plus 10 in civil dates', () {
      final ({DateTime first, DateTime last}) bounds = observingNightBounds(DateTime(2026, 12, 28));
      expect(bounds.first, DateTime(2026, 12, 18));
      expect(bounds.last, DateTime(2027, 1, 7));
    });

    test('read only the civil fields of the input', () {
      final ({DateTime first, DateTime last}) bounds = observingNightBounds(DateTime(2026, 12, 28, 23, 59, 59));
      expect(bounds.first, DateTime(2026, 12, 18));
      expect(bounds.last, DateTime(2027, 1, 7));
    });

    test('roll over month and year', () {
      final ({DateTime first, DateTime last}) bounds = observingNightBounds(DateTime(2027, 1, 3));
      expect(bounds.first, DateTime(2026, 12, 24));
      expect(bounds.last, DateTime(2027, 1, 13));
      final ({DateTime first, DateTime last}) leap = observingNightBounds(DateTime(2028, 2, 25));
      expect(leap.last, DateTime(2028, 3, 6));
    });

    test('keep civil bounds across a spring-forward day', () {
      // 2026-03-29 is the European spring-forward day: a 23-hour day.
      final ({DateTime first, DateTime last}) bounds = observingNightBounds(DateTime(2026, 3, 29));
      expect(bounds.first, DateTime(2026, 3, 19));
      expect(bounds.last, DateTime(2026, 4, 8));
      final ({DateTime first, DateTime last}) before = observingNightBounds(DateTime(2026, 3, 19));
      expect(before.last, DateTime(2026, 3, 29), reason: 'the 23-hour day is one calendar day, not 23 hours');
    });
  });

  group('clampObservingNight', () {
    final DateTime today = DateTime(2026, 12, 28);

    test('returns an in-range selection unchanged', () {
      final DateTime selected = DateTime(2026, 12, 30, 22);
      expect(identical(clampObservingNight(selected, today), selected), isTrue);
      final DateTime onFirst = DateTime(2026, 12, 18, 22);
      expect(clampObservingNight(onFirst, today), onFirst);
      final DateTime onLast = DateTime(2027, 1, 7, 22);
      expect(clampObservingNight(onLast, today), onLast);
    });

    test('moves minus 11 to the first bound and plus 11 to the last, keeping the 22:00 hour', () {
      expect(clampObservingNight(DateTime(2026, 12, 17, 22), today), DateTime(2026, 12, 18, 22));
      expect(clampObservingNight(DateTime(2027, 1, 8, 22), today), DateTime(2027, 1, 7, 22));
    });

    test('moves a far selection to the nearest bound and keeps minute and second', () {
      expect(clampObservingNight(DateTime(2026, 6, 1, 5, 7, 9), today), DateTime(2026, 12, 18, 5, 7, 9));
      expect(clampObservingNight(DateTime(2028, 6, 1, 22, 30), today), DateTime(2027, 1, 7, 22, 30));
    });
  });

  test('the Forecast samples the same hour a selected night is anchored at', () {
    expect(kForecastNightHour, kObservingNightHour);
    expect(kObservingNightHour, 22);
  });
}
