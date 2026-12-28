// Civil-date frame arithmetic for Events of today and Upcoming events.
//
// A frame is the place's noon-to-noon interval that ObservingNight.frame
// builds, so there is one definition of a night. Dates are advanced with
// civil arithmetic (DateTime.utc(year, month, day + n)), never by adding a
// Duration, so a daylight-saving change or a month or year boundary cannot
// move them.
import 'package:equatable/equatable.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../astronomy/domain/entities/observing_night.dart';

DateTime _utcOf(DateTime instant) =>
    DateTime.fromMillisecondsSinceEpoch(instant.millisecondsSinceEpoch,
        isUtc: true);

/// One observing-night frame in UTC: `[startUtc, endUtc)`, local noon to the
/// next local noon in the place's zone.
///
/// [isNoNight] flags a polar frame in which the Sun never sets. It is a flag on
/// the frame, not a missing frame: informational events still belong to it.
class EventFrame extends Equatable {
  const EventFrame({
    required this.civilDate,
    required this.startUtc,
    required this.endUtc,
    this.isNoNight = false,
  });

  /// The frame of an [ObservingNight], flagged when it is a [NoNight].
  factory EventFrame.fromNight(ObservingNight night) => EventFrame(
        civilDate: DateTime.utc(
            night.civilDate.year, night.civilDate.month, night.civilDate.day),
        startUtc: _utcOf(night.frameStart),
        endUtc: _utcOf(night.frameEnd),
        isNoNight: night is NoNight,
      );

  /// The local calendar date on which the night begins, as a UTC midnight.
  final DateTime civilDate;

  /// Local noon on [civilDate], as a UTC instant.
  final DateTime startUtc;

  /// Local noon on the following day, as a UTC instant (exclusive).
  final DateTime endUtc;

  /// The Sun stays above the horizon for the whole frame.
  final bool isNoNight;

  /// Whether [instantUtc] lies in the half-open frame.
  bool contains(DateTime instantUtc) =>
      !instantUtc.isBefore(startUtc) && instantUtc.isBefore(endUtc);

  @override
  List<Object?> get props => <Object?>[civilDate, startUtc, endUtc, isNoNight];
}

/// The frame for [civilDate] in [zone], built from [ObservingNight.frame].
///
/// Only the year, month and day of [civilDate] are read.
EventFrame eventFrameFor(tz.Location zone, DateTime civilDate,
    {bool isNoNight = false}) {
  final DateTime date =
      DateTime.utc(civilDate.year, civilDate.month, civilDate.day);
  final (DateTime start, DateTime end) = ObservingNight.frame(zone, date);
  return EventFrame(
    civilDate: date,
    startUtc: _utcOf(start),
    endUtc: _utcOf(end),
    isNoNight: isNoNight,
  );
}

/// The frame in [zone] that contains [instantUtc].
EventFrame eventFrameContaining(tz.Location zone, DateTime instantUtc) {
  final tz.TZDateTime local = tz.TZDateTime.from(instantUtc, zone);
  // A frame starts at local noon, so before 12:00 the instant belongs to the
  // frame that began the previous day. The loop only guards a zone whose
  // offset changes near noon.
  DateTime date = DateTime.utc(
      local.year, local.month, local.hour < 12 ? local.day - 1 : local.day);
  EventFrame frame = eventFrameFor(zone, date);
  while (instantUtc.isBefore(frame.startUtc)) {
    date = DateTime.utc(date.year, date.month, date.day - 1);
    frame = eventFrameFor(zone, date);
  }
  while (!instantUtc.isBefore(frame.endUtc)) {
    date = DateTime.utc(date.year, date.month, date.day + 1);
    frame = eventFrameFor(zone, date);
  }
  return frame;
}

/// The [count] consecutive civil UTC dates after [selectedFrameDate]
/// (plus 1 to plus [count]).
///
/// Built from calendar fields, never by adding a Duration, so a
/// daylight-saving change, a month boundary or the year end cannot move them.
List<DateTime> upcomingFrameDates(DateTime selectedFrameDate,
        {int count = 7}) =>
    <DateTime>[
      for (int n = 1; n <= count; n++)
        DateTime.utc(selectedFrameDate.year, selectedFrameDate.month,
            selectedFrameDate.day + n),
    ];
