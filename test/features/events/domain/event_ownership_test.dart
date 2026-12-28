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
}
