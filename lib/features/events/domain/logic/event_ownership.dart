// Which observing night owns an event, and which other nights may list it.
//
// An event belongs to the frame that contains its occurrence instant, using the
// half-open interval [local noon, next local noon) that ObservingNight.frame
// builds in the place's own zone. There is no second definition of a night.
//
// A rateable event can also be listed in another frame its allowed window
// overlaps, as a secondary occurrence. A secondary frame is listed only when
// the evaluation finds an opportunity there, so the domain never decides
// visibility: it states where an event may appear and the evaluation drops the
// frames that have no opportunity.
import 'package:timezone/timezone.dart' as tz;

import '../entities/celestial_event.dart';
import '../entities/event_type.dart';
import 'event_frames.dart';

/// The event types an observing night lists only under the night that contains the occurrence (owner
/// decision OQ-4C, `19-OWNER-DECISIONS.md`: greatest-night). A lunar eclipse that straddles two nights
/// appears under its greatest-eclipse night only; its contact interval stays whole, and the night it is
/// listed under rates the part of it that falls in that night. A solar eclipse follows the same rule (plan
/// 19-34): its global penumbral span reaches up to 6.5 hours and can cross a place's noon, which is where an
/// observing frame begins, so listing it under every frame it overlaps would show one eclipse twice.
const Set<EventType> kOccurrenceNightOnlyTypes = <EventType>{EventType.lunarEclipse, EventType.solarEclipse};

/// How a frame relates to an event.
enum EventFrameRole {
  /// The frame that contains the event's occurrence instant.
  occurrence,

  /// A frame, other than the occurrence frame, that the event's allowed window
  /// overlaps.
  overlap,
}

/// One frame an event can appear in, with its role.
typedef EventFrameEntry = ({EventFrame frame, EventFrameRole role});

/// The frames [event] can appear in, in civil-date order: the occurrence frame
/// plus, for a kind with a viewing window, each other frame whose half-open
/// noon-to-noon interval overlaps the allowed window.
///
/// An informational event only ever has the occurrence frame, and so does a type in
/// [kOccurrenceNightOnlyTypes] (a lunar or solar eclipse, OQ-4C).
List<EventFrameEntry> eventFramesOf(CelestialEvent event, tz.Location zone) {
  final EventFrame occurrence = eventFrameContaining(zone, event.occurrenceUtc);
  final DateTime? start = event.allowedStartUtc;
  final DateTime? end = event.allowedEndUtc;
  if (start == null || end == null || kOccurrenceNightOnlyTypes.contains(event.type)) {
    return <EventFrameEntry>[
      (frame: occurrence, role: EventFrameRole.occurrence),
    ];
  }

  final EventFrame first = eventFrameContaining(zone, start);
  // The window is half open, so its last instant is just before [end].
  final EventFrame last =
      eventFrameContaining(zone, end.subtract(const Duration(microseconds: 1)));
  final List<EventFrameEntry> entries = <EventFrameEntry>[];
  DateTime date = first.civilDate;
  while (!date.isAfter(last.civilDate)) {
    entries.add((
      frame: eventFrameFor(zone, date),
      role: date == occurrence.civilDate
          ? EventFrameRole.occurrence
          : EventFrameRole.overlap,
    ));
    date = DateTime.utc(date.year, date.month, date.day + 1);
  }
  // The occurrence frame is always listed, even if a narrowed window excludes
  // it.
  if (!entries
      .any((EventFrameEntry e) => e.role == EventFrameRole.occurrence)) {
    entries
      ..add((frame: occurrence, role: EventFrameRole.occurrence))
      ..sort((EventFrameEntry a, EventFrameEntry b) =>
          a.frame.civilDate.compareTo(b.frame.civilDate));
  }
  return entries;
}

/// The events in [events] owned by the frame of [frameCivilDate] in [zone],
/// sorted by occurrence.
///
/// Only the year, month and day of [frameCivilDate] are read. The frame is
/// `[local noon of the date, local noon of the next date)`, so an event at
/// 11:59:59 belongs to the previous frame, one at 12:00:00 to this one, and one
/// at 01:30 after midnight to the frame that began the previous evening.
///
/// With [includeOverlap] false (the default) only events whose occurrence is in
/// the frame are returned. With it true, a rateable event whose allowed window
/// overlaps the frame is returned too; the caller's evaluation drops it when
/// the frame has no opportunity.
List<CelestialEvent> eventsOwnedBy(
  Iterable<CelestialEvent> events,
  tz.Location zone,
  DateTime frameCivilDate, {
  bool includeOverlap = false,
}) {
  final EventFrame frame = eventFrameFor(zone, frameCivilDate);
  final List<CelestialEvent> owned = events.where((CelestialEvent event) {
    if (frame.contains(event.occurrenceUtc)) return true;
    if (!includeOverlap || !event.isRateable) return false;
    return eventFramesOf(event, zone)
        .any((EventFrameEntry e) => e.frame.civilDate == frame.civilDate);
  }).toList()
    ..sort((CelestialEvent a, CelestialEvent b) =>
        a.occurrenceUtc.compareTo(b.occurrenceUtc));
  return owned;
}
