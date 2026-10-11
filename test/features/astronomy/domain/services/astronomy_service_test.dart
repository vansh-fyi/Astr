// Tests AstronomyService.getObservingNight against a scripted Sun, so the
// night selection and polar handling run without native Swiss Ephemeris.
// See docs/astr_sky_synthesis.md §9 and docs/runtime-contracts.md.
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/astronomy_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

// London (Europe/London); the scripted events ignore coordinates.
const double tLat = 51.5;
const double tLong = -0.1;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  DateTime london(int y, int m, int d, [int h = 0, int min = 0]) =>
      tz.TZDateTime(tz.getLocation('Europe/London'), y, m, d, h, min);

  /// Sunrise 06:00 and sunset 18:00 local on every day from Oct 20 to Nov 5.
  List<(DateTime, bool)> ordinaryDays() => <(DateTime, bool)>[
        for (int d = 20; d <= 35; d++) ...<(DateTime, bool)>[
          (london(2023, 10, d, 6), true),
          (london(2023, 10, d, 18), false),
        ],
      ];

  group('getObservingNight', () {
    test('daytime shows the upcoming night', () async {
      final ScriptedSun sut = ScriptedSun(ordinaryDays());
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 10, 27, 14), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2023, 10, 27, 18));
      expect(night.end, london(2023, 10, 28, 6));
      expect(night.civilDate, DateTime(2023, 10, 27));
      expect(night.hasSunset && night.hasSunrise, isTrue);
    });

    test('pre-dawn belongs to the night that began yesterday', () async {
      final ScriptedSun sut = ScriptedSun(ordinaryDays());
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 10, 27, 4), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2023, 10, 26, 18));
      expect(night.end, london(2023, 10, 27, 6));
      expect(night.civilDate, DateTime(2023, 10, 26));
    });

    test('morning after sunrise shows the coming night', () async {
      final ScriptedSun sut = ScriptedSun(ordinaryDays());
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 10, 27, 9), lat: tLat, long: tLong);

      expect((night as NightInterval).start, london(2023, 10, 27, 18));
    });

    test('late evening stays on the current night', () async {
      final ScriptedSun sut = ScriptedSun(ordinaryDays());
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 10, 27, 22), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2023, 10, 27, 18));
      expect(night.end, london(2023, 10, 28, 6));
    });

    test('a night across the DST change keeps real instants', () async {
      // Europe/London leaves BST at 02:00 on 29 October 2023.
      final ScriptedSun sut = ScriptedSun(ordinaryDays());
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 10, 28, 20), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.end.difference(night.start), const Duration(hours: 13));
      expect(night.frameEnd.difference(night.frameStart), const Duration(hours: 25));
    });

    test('a sunset after local midnight still belongs to the evening date', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[
        (london(2023, 6, 20, 3), true),
        (london(2023, 6, 21, 0, 30), false),
        (london(2023, 6, 21, 2, 30), true),
      ]);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 6, 20, 22), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.civilDate, DateTime(2023, 6, 20));
      expect(night.start, london(2023, 6, 21, 0, 30));
      expect(night.end, london(2023, 6, 21, 2, 30));
    });

    test('polar day reports no night instead of an assumed window', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[], initiallyUp: true);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 6, 21, 23), lat: tLat, long: tLong);

      expect(night, isA<NoNight>());
      expect(night.civilDate, DateTime(2023, 6, 21));
    });

    test('polar night spans the whole frame and flags both missing events', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[]);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 12, 21, 15), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2023, 12, 21, 12));
      expect(night.end, london(2023, 12, 22, 12));
      expect(night.hasSunset, isFalse);
      expect(night.hasSunrise, isFalse);
    });

    test('a polar-night morning stays on the night that began yesterday', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[]);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 12, 22, 8), lat: tLat, long: tLong);

      expect(night.civilDate, DateTime(2023, 12, 21));
    });

    test('the last sunset before polar night ends at the frame, not an invented sunrise', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[
        (london(2023, 11, 26, 11), true),
        (london(2023, 11, 26, 13), false),
      ]);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 11, 26, 14), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2023, 11, 26, 13));
      expect(night.end, london(2023, 11, 27, 12));
      expect(night.hasSunset, isTrue);
      expect(night.hasSunrise, isFalse);
    });

    test('the first sunrise after polar night closes the frame-bounded night', () async {
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[
        (london(2024, 1, 16, 11, 30), true),
        (london(2024, 1, 16, 12, 30), false),
      ]);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2024, 1, 15, 20), lat: tLat, long: tLong);

      night as NightInterval;
      expect(night.start, london(2024, 1, 15, 12));
      expect(night.end, london(2024, 1, 16, 11, 30));
      expect(night.hasSunset, isFalse);
      expect(night.hasSunrise, isTrue);
    });

    test('events found beyond the frame are not used', () async {
      // Swiss Ephemeris searches forward; a sunset two days later is not tonight's.
      final ScriptedSun sut = ScriptedSun(<(DateTime, bool)>[
        (london(2023, 7, 23, 23), false),
        (london(2023, 7, 24, 1), true),
      ], initiallyUp: true);
      final ObservingNight night =
          await sut.getObservingNight(instant: london(2023, 7, 21, 15), lat: tLat, long: tLong);

      expect(night, isA<NoNight>());
    });
  });
}

/// AstronomyService whose Sun follows a scripted list of (instant, isSunrise) events.
class ScriptedSun extends AstronomyService {
  ScriptedSun(List<(DateTime, bool)> events, {this.initiallyUp = false})
      : events = <(DateTime, bool)>[...events]..sort(((DateTime, bool) a, (DateTime, bool) b) => a.$1.compareTo(b.$1));

  final List<(DateTime, bool)> events;
  final bool initiallyUp;

  @override
  Future<void> init() async {}

  @override
  Future<void> checkInitialized() async {}

  @override
  Future<DateTime?> nextSunEvent({
    required DateTime after,
    required bool rise,
    required double lat,
    required double long,
  }) async {
    for (final (DateTime at, bool isRise) in events) {
      if (isRise == rise && at.isAfter(after)) return at;
    }
    return null;
  }

  @override
  Future<double> sunAltitude({required DateTime at, required double lat, required double long}) async {
    bool up = initiallyUp;
    for (final (DateTime instant, bool isRise) in events) {
      if (instant.isAfter(at)) break;
      up = isRise;
    }
    return up ? 10 : -10;
  }
}
