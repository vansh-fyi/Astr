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

  test('the Forecast samples the same hour a selected night is anchored at', () {
    expect(kForecastNightHour, kObservingNightHour);
    expect(kObservingNightHour, 22);
  });
}
