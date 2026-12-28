// Which observing night owns an event.
//
// An event belongs to the frame that contains its occurrence instant, using the
// half-open interval [local noon, next local noon) that ObservingNight.frame
// builds in the place's own zone. There is no second definition of a night.
import 'package:timezone/timezone.dart' as tz;

import '../../../astronomy/domain/entities/observing_night.dart';
import '../entities/celestial_event.dart';

DateTime _utcOf(DateTime instant) =>
    DateTime.fromMillisecondsSinceEpoch(instant.millisecondsSinceEpoch,
        isUtc: true);

/// The events in [events] owned by the frame of [frameCivilDate] in [zone],
/// sorted by occurrence.
///
/// Only the year, month and day of [frameCivilDate] are read. The frame is
/// `[local noon of the date, local noon of the next date)`, so an event at
/// 11:59:59 belongs to the previous frame, one at 12:00:00 to this one, and one
/// at 01:30 after midnight to the frame that began the previous evening.
List<CelestialEvent> eventsOwnedBy(
  Iterable<CelestialEvent> events,
  tz.Location zone,
  DateTime frameCivilDate,
) {
  final (DateTime start, DateTime end) =
      ObservingNight.frame(zone, frameCivilDate);
  final DateTime startUtc = _utcOf(start);
  final DateTime endUtc = _utcOf(end);
  final List<CelestialEvent> owned = events
      .where((CelestialEvent event) =>
          !event.occurrenceUtc.isBefore(startUtc) &&
          event.occurrenceUtc.isBefore(endUtc))
      .toList()
    ..sort((CelestialEvent a, CelestialEvent b) =>
        a.occurrenceUtc.compareTo(b.occurrenceUtc));
  return owned;
}
