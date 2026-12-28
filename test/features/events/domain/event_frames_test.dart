// Civil-date frame arithmetic for Events of today and Upcoming events (19-04):
// real frame length across daylight-saving changes, seven consecutive civil
// dates built without Duration addition, and polar frames kept as a flag.
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:astr/features/events/domain/logic/event_frames.dart';
import 'package:astr/features/events/domain/logic/event_ownership.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('eventFrameFor', () {
    test('a frame that holds the spring change is 23 hours (London)', () {
      // Clocks go forward on 2026-03-29, so the frame that starts at noon on
      // 2026-03-28 (GMT) and ends at noon on 2026-03-29 (BST) is 23 hours.
      final EventFrame frame = eventFrameFor(
          tz.getLocation('Europe/London'), DateTime.utc(2026, 3, 28));
      expect(
          frame.endUtc.difference(frame.startUtc), const Duration(hours: 23));
    });

    test('the frame that starts on the change day is a plain 24 hours', () {
      final EventFrame frame = eventFrameFor(
          tz.getLocation('Europe/London'), DateTime.utc(2026, 3, 29));
      expect(
          frame.endUtc.difference(frame.startUtc), const Duration(hours: 24));
    });

    test('a frame that holds the autumn change is 25 hours (London)', () {
      // Clocks go back on 2026-10-25.
      final EventFrame frame = eventFrameFor(
          tz.getLocation('Europe/London'), DateTime.utc(2026, 10, 24));
      expect(
          frame.endUtc.difference(frame.startUtc), const Duration(hours: 25));
    });

    test('a frame across the October change in Sydney is 23 hours', () {
      // Clocks go forward on 2026-10-04.
      final EventFrame frame = eventFrameFor(
          tz.getLocation('Australia/Sydney'), DateTime.utc(2026, 10, 3));
      expect(
          frame.endUtc.difference(frame.startUtc), const Duration(hours: 23));
    });

    test('a frame is UTC and carries its civil date', () {
      final EventFrame frame = eventFrameFor(
          tz.getLocation('Europe/London'), DateTime.utc(2026, 6, 1, 22));
      expect(frame.civilDate, DateTime.utc(2026, 6));
      expect(frame.startUtc.isUtc, isTrue);
      expect(frame.endUtc.isUtc, isTrue);
      expect(frame.isNoNight, isFalse);
    });
  });

  group('upcomingFrameDates', () {
    test('returns seven consecutive civil UTC dates after the selected one',
        () {
      expect(upcomingFrameDates(DateTime.utc(2026, 5, 10)), <DateTime>[
        for (int d = 11; d <= 17; d++) DateTime.utc(2026, 5, d),
      ]);
    });

    test('is correct across the autumn change', () {
      expect(upcomingFrameDates(DateTime.utc(2026, 10, 22)), <DateTime>[
        DateTime.utc(2026, 10, 23),
        DateTime.utc(2026, 10, 24),
        DateTime.utc(2026, 10, 25),
        DateTime.utc(2026, 10, 26),
        DateTime.utc(2026, 10, 27),
        DateTime.utc(2026, 10, 28),
        DateTime.utc(2026, 10, 29),
      ]);
    });

    test('is correct across the end of the year', () {
      expect(upcomingFrameDates(DateTime.utc(2026, 12, 31)), <DateTime>[
        for (int d = 1; d <= 7; d++) DateTime.utc(2027, 1, d),
      ]);
    });

    test('a month boundary rolls over', () {
      expect(
          upcomingFrameDates(DateTime.utc(2026, 2, 27), count: 3), <DateTime>[
        DateTime.utc(2026, 2, 28),
        DateTime.utc(2026, 3),
        DateTime.utc(2026, 3, 2),
      ]);
    });

    test('only the civil fields of the selected date are read', () {
      expect(upcomingFrameDates(DateTime.utc(2026, 10, 24, 23), count: 1),
          <DateTime>[DateTime.utc(2026, 10, 25)]);
    });
  });

  group('polar frames', () {
    test('a no-night frame is a flagged frame and still owns a solstice', () {
      final tz.Location tromso = tz.getLocation('Europe/Oslo');
      final DateTime civil = DateTime.utc(2026, 6, 21);
      final (DateTime start, DateTime end) =
          ObservingNight.frame(tromso, civil);
      final EventFrame frame = EventFrame.fromNight(
          NoNight(civilDate: civil, frameStart: start, frameEnd: end));

      expect(frame.isNoNight, isTrue);
      expect(frame.civilDate, civil);
      expect(frame.startUtc.isAtSameMomentAs(start), isTrue);

      final CelestialEvent solstice = CelestialEvent.informational(
        id: 'solstice-2026-06',
        type: EventType.solstice,
        name: 'June solstice',
        occurrenceUtc: DateTime.utc(
            2026, 6, 21, 22), // 00:00 local on the 22nd, in this frame
      );
      expect(eventsOwnedBy(<CelestialEvent>[solstice], tromso, civil),
          <CelestialEvent>[solstice]);
      expect(solstice.kind, EventKind.informational);
    });

    test('a night frame is not flagged', () {
      final tz.Location london = tz.getLocation('Europe/London');
      final DateTime civil = DateTime.utc(2026, 1, 10);
      final (DateTime start, DateTime end) =
          ObservingNight.frame(london, civil);
      final EventFrame frame = EventFrame.fromNight(NightInterval(
        civilDate: civil,
        frameStart: start,
        frameEnd: end,
        start: start,
        end: end,
        hasSunset: true,
        hasSunrise: true,
      ));
      expect(frame.isNoNight, isFalse);
    });
  });
}
