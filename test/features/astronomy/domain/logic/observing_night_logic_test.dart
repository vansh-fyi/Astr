// Tests the observing-night selection (observingNightAt / observingNightFrom)
// against scripted Sun-altitude curves, so DST, a sunset after midnight, frame
// edges and polar transitions run without an ephemeris.
// See docs/astr_sky_synthesis.md §9 and docs/runtime-contracts.md.
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/logic/observing_night_logic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  tz.Location zone() => tz.getLocation('Europe/London');

  DateTime london(int y, int m, int d, [int h = 0, int min = 0]) => tz.TZDateTime(zone(), y, m, d, h, min);

  ObservingNight nightAt(double Function(DateTime) sunAltitude, DateTime instant) =>
      observingNightAt(zone: zone(), instant: instant, sunAltitude: sunAltitude);

  /// Events are bisected to 100 ms.
  void expectAt(DateTime actual, DateTime expected) =>
      expect(actual.difference(expected).inMilliseconds.abs(), lessThanOrEqualTo(100));

  /// Sunrise 06:00 and sunset 18:00 local on every day from Oct 20 to Nov 5.
  List<(DateTime, bool)> ordinaryDays() => <(DateTime, bool)>[
        for (int d = 20; d <= 35; d++) ...<(DateTime, bool)>[
          (london(2023, 10, d, 6), true),
          (london(2023, 10, d, 18), false),
        ],
      ];

  group('getObservingNight', () {
    test('daytime shows the upcoming night', () {
      final double Function(DateTime) sut = scripted(ordinaryDays());
      final ObservingNight night = nightAt(sut, london(2023, 10, 27, 14));

      night as NightInterval;
      expectAt(night.start, london(2023, 10, 27, 18));
      expectAt(night.end, london(2023, 10, 28, 6));
      expect(night.civilDate, DateTime(2023, 10, 27));
      expect(night.hasSunset && night.hasSunrise, isTrue);
    });

    test('pre-dawn belongs to the night that began yesterday', () {
      final double Function(DateTime) sut = scripted(ordinaryDays());
      final ObservingNight night = nightAt(sut, london(2023, 10, 27, 4));

      night as NightInterval;
      expectAt(night.start, london(2023, 10, 26, 18));
      expectAt(night.end, london(2023, 10, 27, 6));
      expect(night.civilDate, DateTime(2023, 10, 26));
    });

    test('pre-dawn does not evaluate the coming noon frame', () {
      final double Function(DateTime) ordinary = scripted(ordinaryDays());
      final DateTime priorFrameEnd = london(2023, 10, 27, 12);
      final ObservingNight night = nightAt((DateTime utc) {
        if (utc.isAfter(priorFrameEnd)) throw StateError('Future frame is unavailable');
        return ordinary(utc);
      }, london(2023, 10, 27, 4));

      expect(night.civilDate, DateTime(2023, 10, 26));
      expectAt((night as NightInterval).end, london(2023, 10, 27, 6));
    });

    test('morning after sunrise shows the coming night', () {
      final double Function(DateTime) sut = scripted(ordinaryDays());
      final ObservingNight night = nightAt(sut, london(2023, 10, 27, 9));

      expectAt((night as NightInterval).start, london(2023, 10, 27, 18));
    });

    test('late evening stays on the current night', () {
      final double Function(DateTime) sut = scripted(ordinaryDays());
      final ObservingNight night = nightAt(sut, london(2023, 10, 27, 22));

      night as NightInterval;
      expectAt(night.start, london(2023, 10, 27, 18));
      expectAt(night.end, london(2023, 10, 28, 6));
    });

    test('a night across the DST change keeps real instants', () {
      // Europe/London leaves BST at 02:00 on 29 October 2023.
      final double Function(DateTime) sut = scripted(ordinaryDays());
      final ObservingNight night = nightAt(sut, london(2023, 10, 28, 20));

      night as NightInterval;
      expect(night.end.difference(night.start).inSeconds, closeTo(13 * 3600, 1));
      expect(night.frameEnd.difference(night.frameStart), const Duration(hours: 25));
    });

    test('a sunset after local midnight still belongs to the evening date', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[
        (london(2023, 6, 20, 3), true),
        (london(2023, 6, 21, 0, 30), false),
        (london(2023, 6, 21, 2, 30), true),
      ]);
      final ObservingNight night = nightAt(sut, london(2023, 6, 20, 22));

      night as NightInterval;
      expect(night.civilDate, DateTime(2023, 6, 20));
      expectAt(night.start, london(2023, 6, 21, 0, 30));
      expectAt(night.end, london(2023, 6, 21, 2, 30));
    });

    test('polar day reports no night instead of an assumed window', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[], initiallyUp: true);
      final ObservingNight night = nightAt(sut, london(2023, 6, 21, 23));

      expect(night, isA<NoNight>());
      expect(night.civilDate, DateTime(2023, 6, 21));
    });

    test('polar night spans the whole frame and flags both missing events', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[]);
      final ObservingNight night = nightAt(sut, london(2023, 12, 21, 15));

      night as NightInterval;
      expectAt(night.start, london(2023, 12, 21, 12));
      expectAt(night.end, london(2023, 12, 22, 12));
      expect(night.hasSunset, isFalse);
      expect(night.hasSunrise, isFalse);
    });

    test('a polar-night morning stays on the night that began yesterday', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[]);
      final ObservingNight night = nightAt(sut, london(2023, 12, 22, 8));

      expect(night.civilDate, DateTime(2023, 12, 21));
    });

    test('the last sunset before polar night ends at the frame, not an invented sunrise', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[
        (london(2023, 11, 26, 11), true),
        (london(2023, 11, 26, 13), false),
      ]);
      final ObservingNight night = nightAt(sut, london(2023, 11, 26, 14));

      night as NightInterval;
      expectAt(night.start, london(2023, 11, 26, 13));
      expectAt(night.end, london(2023, 11, 27, 12));
      expect(night.hasSunset, isTrue);
      expect(night.hasSunrise, isFalse);
    });

    test('the first sunrise after polar night closes the frame-bounded night', () {
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[
        (london(2024, 1, 16, 11, 30), true),
        (london(2024, 1, 16, 12, 30), false),
      ]);
      final ObservingNight night = nightAt(sut, london(2024, 1, 15, 20));

      night as NightInterval;
      expectAt(night.start, london(2024, 1, 15, 12));
      expectAt(night.end, london(2024, 1, 16, 11, 30));
      expect(night.hasSunset, isFalse);
      expect(night.hasSunrise, isTrue);
    });

    test('events found beyond the frame are not used', () {
      // A sunset two days later is not tonight's.
      final double Function(DateTime) sut = scripted(<(DateTime, bool)>[
        (london(2023, 7, 23, 23), false),
        (london(2023, 7, 24, 1), true),
      ], initiallyUp: true);
      final ObservingNight night = nightAt(sut, london(2023, 7, 21, 15));

      expect(night, isA<NoNight>());
    });
  });
}

/// A Sun 10 degrees up or down, switching at scripted (instant, isSunrise) events.
double Function(DateTime) scripted(List<(DateTime, bool)> events, {bool initiallyUp = false}) {
  final List<(DateTime, bool)> sorted = <(DateTime, bool)>[...events]
    ..sort(((DateTime, bool) a, (DateTime, bool) b) => a.$1.compareTo(b.$1));
  return (DateTime at) {
    bool up = initiallyUp;
    for (final (DateTime instant, bool isRise) in sorted) {
      if (instant.isAfter(at)) break;
      up = isRise;
    }
    return up ? 10 : -10;
  };
}
