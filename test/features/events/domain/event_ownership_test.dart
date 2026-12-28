// Frame ownership of events (D-01, 19-04): an event belongs to the half-open
// noon-to-noon frame that contains its occurrence, in the place's own zone.
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_coverage.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_source_outcome.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:astr/features/events/domain/logic/event_ownership.dart';
import 'package:astr/features/events/domain/services/i_celestial_event_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class _FakeSource implements ICelestialEventSource {
  _FakeSource(this.outcome);

  final EventSourceOutcome outcome;

  @override
  EventCoverage get coverage => EventCoverage(
        types: <EventType>{...EventType.values},
        startUtc: DateTime.utc(2026),
        endUtc: DateTime.utc(2028),
      );

  @override
  Future<EventSourceOutcome> eventsBetween({
    required DateTime startUtc,
    required DateTime endUtc,
  }) async =>
      outcome;
}

CelestialEvent _informational(String id, DateTime utc) => CelestialEvent(
      id: id,
      type: EventType.equinox,
      kind: EventKind.informational,
      name: 'Equinox',
      occurrenceUtc: utc,
    );

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late tz.Location zone;
  setUp(() => zone = tz.getLocation('America/New_York'));

  // A local wall-clock time in the zone, as a UTC instant.
  DateTime local(int y, int m, int d, int h, [int min = 0, int s = 0]) =>
      tz.TZDateTime(zone, y, m, d, h, min, s).toUtc();

  group('eventsOwnedBy', () {
    test(
        'an event at 01:30 after midnight stays in the night that began the '
        'previous evening', () async {
      final CelestialEvent afterMidnight =
          _informational('a', local(2026, 3, 11, 1, 30));
      final EventSourceOutcome outcome =
          await _FakeSource(EventsComputed(<CelestialEvent>[afterMidnight]))
              .eventsBetween(
        startUtc: DateTime.utc(2026, 3),
        endUtc: DateTime.utc(2026, 4),
      );
      final List<CelestialEvent> events = (outcome as EventsComputed).events;

      expect(eventsOwnedBy(events, zone, DateTime.utc(2026, 3, 10)),
          <CelestialEvent>[afterMidnight]);
      expect(eventsOwnedBy(events, zone, DateTime.utc(2026, 3, 11)), isEmpty);
    });

    test(
        'the frame is half open: 11:59:59 is the previous frame, 12:00:00 '
        'the next', () {
      final CelestialEvent justBefore =
          _informational('before', local(2026, 3, 11, 11, 59, 59));
      final CelestialEvent atNoon =
          _informational('noon', local(2026, 3, 11, 12));
      final List<CelestialEvent> events = <CelestialEvent>[justBefore, atNoon];

      expect(eventsOwnedBy(events, zone, DateTime.utc(2026, 3, 10)),
          <CelestialEvent>[justBefore]);
      expect(eventsOwnedBy(events, zone, DateTime.utc(2026, 3, 11)),
          <CelestialEvent>[atNoon]);
    });

    test('owned events are sorted by occurrence', () {
      final CelestialEvent late = _informational('late', local(2026, 3, 11, 5));
      final CelestialEvent early =
          _informational('early', local(2026, 3, 10, 20));
      expect(
        eventsOwnedBy(
            <CelestialEvent>[late, early], zone, DateTime.utc(2026, 3, 10)),
        <CelestialEvent>[early, late],
      );
    });

    test('an empty period is a computed answer, not a failure', () async {
      final EventSourceOutcome outcome =
          await _FakeSource(EventsComputed(const <CelestialEvent>[]))
              .eventsBetween(
        startUtc: DateTime.utc(2026, 3),
        endUtc: DateTime.utc(2026, 4),
      );
      expect(outcome, isA<EventsComputed>());
      expect(outcome, isNot(isA<EventsFailure>()));
      expect((outcome as EventsComputed).events, isEmpty);
      expect(eventsOwnedBy(outcome.events, zone, DateTime.utc(2026, 3, 10)),
          isEmpty);
    });

    test('an unsupported date is a value distinct from an empty period',
        () async {
      final EventSourceOutcome outcome = await _FakeSource(
        const EventsDateUnsupported(AstronomyCoverageLimit.kernel),
      ).eventsBetween(
        startUtc: DateTime.utc(2040),
        endUtc: DateTime.utc(2040, 2),
      );
      expect(outcome, isA<EventsDateUnsupported>());
      expect(outcome, isNot(isA<EventsComputed>()));
    });
  });

  group('event kinds and windows', () {
    final DateTime occurrence = DateTime.utc(2026, 5, 1, 12);

    test('instantWindow spans the occurrence plus or minus 12 hours', () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: occurrence,
      );
      expect(event.kind, EventKind.instantWindow);
      expect(event.allowedStartUtc, DateTime.utc(2026, 5));
      expect(event.allowedEndUtc, DateTime.utc(2026, 5, 2));
      expect(event.isRateable, isTrue);
    });

    test('instantWindow is narrowed by a supplied start or end', () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: occurrence,
        notBeforeUtc: DateTime.utc(2026, 5, 1, 6),
        notAfterUtc: DateTime.utc(2026, 5, 1, 20),
      );
      expect(event.allowedStartUtc, DateTime.utc(2026, 5, 1, 6));
      expect(event.allowedEndUtc, DateTime.utc(2026, 5, 1, 20));
    });

    test('a bound wider than 12 hours does not widen the window', () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: occurrence,
        notBeforeUtc: DateTime.utc(2026, 4),
        notAfterUtc: DateTime.utc(2026, 6),
      );
      expect(event.allowedStartUtc, DateTime.utc(2026, 5));
      expect(event.allowedEndUtc, DateTime.utc(2026, 5, 2));
    });

    test('a bounded event window is exactly its contact interval', () {
      final CelestialEvent event = CelestialEvent.bounded(
        id: 'lunar-eclipse',
        type: EventType.lunarEclipse,
        name: 'Lunar eclipse',
        occurrenceUtc: occurrence,
        startUtc: DateTime.utc(2026, 5, 1, 10),
        endUtc: DateTime.utc(2026, 5, 1, 14),
      );
      expect(event.kind, EventKind.bounded);
      expect(event.allowedStartUtc, DateTime.utc(2026, 5, 1, 10));
      expect(event.allowedEndUtc, DateTime.utc(2026, 5, 1, 14));
    });

    test('a multi-night event window is its activity period', () {
      final CelestialEvent event = CelestialEvent.multiNight(
        id: 'quadrantids',
        type: EventType.meteorShower,
        name: 'Quadrantids',
        occurrenceUtc: occurrence,
        startUtc: DateTime.utc(2026, 4, 28),
        endUtc: DateTime.utc(2026, 5, 4),
      );
      expect(event.kind, EventKind.multiNight);
      expect(event.allowedStartUtc, DateTime.utc(2026, 4, 28));
      expect(event.allowedEndUtc, DateTime.utc(2026, 5, 4));
    });

    test('an informational event has no window and is not rateable', () {
      final CelestialEvent event = _informational('eq', occurrence);
      expect(event.allowedStartUtc, isNull);
      expect(event.allowedEndUtc, isNull);
      expect(event.isRateable, isFalse);
    });
  });

  group('eventFramesOf', () {
    test('an informational event only has the occurrence frame', () {
      final CelestialEvent event = _informational('eq', local(2026, 3, 10, 22));
      final List<EventFrameEntry> frames = eventFramesOf(event, zone);
      expect(frames, hasLength(1));
      expect(frames.single.role, EventFrameRole.occurrence);
      expect(frames.single.frame.civilDate, DateTime.utc(2026, 3, 10));
    });

    test('an instant event at 02:00 reaches back into the previous frame', () {
      // 02:00 on 2026-03-11 belongs to the frame of 2026-03-10; its window
      // from 14:00 on the 10th to 14:00 on the 11th also overlaps the frame
      // of 2026-03-11 (noon to 14:00).
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: local(2026, 3, 11, 2),
      );
      final List<EventFrameEntry> frames = eventFramesOf(event, zone);
      expect(frames.map((EventFrameEntry e) => e.frame.civilDate),
          <DateTime>[DateTime.utc(2026, 3, 10), DateTime.utc(2026, 3, 11)]);
      expect(frames.map((EventFrameEntry e) => e.role), <EventFrameRole>[
        EventFrameRole.occurrence,
        EventFrameRole.overlap,
      ]);
    });

    test(
        'an instant event whose window stays inside one frame has no '
        'overlap frame', () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: local(2026, 3, 11, 2),
        notBeforeUtc: local(2026, 3, 10, 20),
        notAfterUtc: local(2026, 3, 11, 6),
      );
      final List<EventFrameEntry> frames = eventFramesOf(event, zone);
      expect(frames, hasLength(1));
      expect(frames.single.role, EventFrameRole.occurrence);
    });

    test(
        'a multi-night event lists every frame its period overlaps in '
        'civil-date order', () {
      final CelestialEvent event = CelestialEvent.multiNight(
        id: 'shower',
        type: EventType.meteorShower,
        name: 'Shower',
        occurrenceUtc: local(2026, 3, 12, 23),
        startUtc: local(2026, 3, 10, 20),
        endUtc: local(2026, 3, 14, 5),
      );
      final List<EventFrameEntry> frames = eventFramesOf(event, zone);
      expect(frames.map((EventFrameEntry e) => e.frame.civilDate), <DateTime>[
        DateTime.utc(2026, 3, 10),
        DateTime.utc(2026, 3, 11),
        DateTime.utc(2026, 3, 12),
        DateTime.utc(2026, 3, 13),
      ]);
      expect(
          frames
              .where((EventFrameEntry e) => e.role == EventFrameRole.occurrence)
              .single
              .frame
              .civilDate,
          DateTime.utc(2026, 3, 12));
    });

    test('a window ending exactly at a frame start does not overlap it', () {
      final CelestialEvent event = CelestialEvent.bounded(
        id: 'eclipse',
        type: EventType.lunarEclipse,
        name: 'Lunar eclipse',
        occurrenceUtc: local(2026, 3, 11, 10),
        startUtc: local(2026, 3, 11, 8),
        endUtc: local(2026, 3, 11, 12),
      );
      final List<EventFrameEntry> frames = eventFramesOf(event, zone);
      expect(frames, hasLength(1));
      expect(frames.single.frame.civilDate, DateTime.utc(2026, 3, 10));
    });

    test('ownership across a daylight-saving frame uses the real interval', () {
      final tz.Location london = tz.getLocation('Europe/London');
      // 2026-03-29 10:59:59Z is 11:59:59 BST; 11:00:00Z is 12:00:00 BST.
      final CelestialEvent before =
          _informational('before', DateTime.utc(2026, 3, 29, 10, 59, 59));
      final CelestialEvent after =
          _informational('after', DateTime.utc(2026, 3, 29, 11));
      final List<CelestialEvent> events = <CelestialEvent>[before, after];
      expect(eventsOwnedBy(events, london, DateTime.utc(2026, 3, 28)),
          <CelestialEvent>[before]);
      expect(eventsOwnedBy(events, london, DateTime.utc(2026, 3, 29)),
          <CelestialEvent>[after]);
    });
  });

  group('eventsOwnedBy with includeOverlap', () {
    test('defaults to the occurrence frame only', () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: local(2026, 3, 11, 2),
      );
      expect(
          eventsOwnedBy(
              <CelestialEvent>[event], zone, DateTime.utc(2026, 3, 11)),
          isEmpty);
    });

    test('lists a rateable event in a frame its window overlaps when asked',
        () {
      final CelestialEvent event = CelestialEvent.instantWindow(
        id: 'full',
        type: EventType.moonPhase,
        name: 'Full Moon',
        occurrenceUtc: local(2026, 3, 11, 2),
      );
      expect(
        eventsOwnedBy(<CelestialEvent>[event], zone, DateTime.utc(2026, 3, 11),
            includeOverlap: true),
        <CelestialEvent>[event],
      );
      expect(
        eventsOwnedBy(<CelestialEvent>[event], zone, DateTime.utc(2026, 3, 12),
            includeOverlap: true),
        isEmpty,
      );
    });

    test('a lunar eclipse that straddles local noon is listed under its greatest-eclipse night only (OQ-4C)',
        () {
      // Greatest eclipse at 11:00 local on the 11th: the frame of the 10th. The contact interval runs on
      // past local noon, so it also overlaps the frame of the 11th.
      CelestialEvent bounded(EventType type) => CelestialEvent.bounded(
            id: 'bounded-${type.name}',
            type: type,
            name: 'Straddling',
            occurrenceUtc: local(2026, 3, 11, 11),
            startUtc: local(2026, 3, 11, 9),
            endUtc: local(2026, 3, 11, 14),
          );
      final CelestialEvent eclipse = bounded(EventType.lunarEclipse);
      // A solar eclipse (plan 19-34) follows the same owner decision.
      final CelestialEvent solar = bounded(EventType.solarEclipse);
      expect(eventFramesOf(solar, zone), hasLength(1));
      expect(eventsOwnedBy(<CelestialEvent>[solar], zone, DateTime.utc(2026, 3, 11), includeOverlap: true),
          isEmpty);
      final List<EventFrameEntry> frames = eventFramesOf(eclipse, zone);
      expect(frames, hasLength(1));
      expect(frames.single.role, EventFrameRole.occurrence);
      expect(frames.single.frame.civilDate, DateTime.utc(2026, 3, 10));
      expect(eventsOwnedBy(<CelestialEvent>[eclipse], zone, DateTime.utc(2026, 3, 10), includeOverlap: true),
          <CelestialEvent>[eclipse]);
      expect(eventsOwnedBy(<CelestialEvent>[eclipse], zone, DateTime.utc(2026, 3, 11), includeOverlap: true),
          isEmpty);
      // Any other bounded event keeps both nights, so the rule is the eclipse's alone.
      final CelestialEvent other = bounded(EventType.conjunction);
      expect(eventFramesOf(other, zone), hasLength(2));
      expect(eventsOwnedBy(<CelestialEvent>[other], zone, DateTime.utc(2026, 3, 11), includeOverlap: true),
          <CelestialEvent>[other]);
      expect(kOccurrenceNightOnlyTypes, <EventType>{EventType.lunarEclipse, EventType.solarEclipse});
    });

    test('never lists an informational event outside its occurrence frame', () {
      final CelestialEvent event = _informational('eq', local(2026, 3, 11, 2));
      expect(
        eventsOwnedBy(<CelestialEvent>[event], zone, DateTime.utc(2026, 3, 11),
            includeOverlap: true),
        isEmpty,
      );
    });
  });
}
