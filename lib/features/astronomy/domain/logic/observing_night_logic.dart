import 'package:timezone/timezone.dart' as tz;

import '../../../../core/engine/ephemeris/horizon_events.dart';
import '../entities/observing_night.dart';

/// The observing night from a Sun-altitude curve (docs/astr_sky_synthesis.md §9):
/// sunset to the next sunrise at the standard -0.8333 degrees, framed local
/// noon to local noon. A missing sunset or sunrise is bounded by the frame and
/// flagged; a Sun that stays up all frame is [NoNight]. Never an assumed time.
ObservingNight observingNightFrom({
  required tz.Location zone,
  required DateTime civilDate,
  required double Function(DateTime utc) sunAltitude,
}) {
  final DateTime date = DateTime(civilDate.year, civilDate.month, civilDate.day);
  final (DateTime frameStart, DateTime frameEnd) = ObservingNight.frame(zone, date);
  final HorizonEvents events = findHorizonEvents(
    altitudeAt: sunAltitude,
    eventAltitude: (_) => sunEventAltitudeDegrees,
    start: frameStart.toUtc(),
    end: frameEnd.toUtc(),
  );
  final List<HorizonEvent> found = events is EventsFound ? events.events : const <HorizonEvent>[];
  final HorizonEvent? sunset = found.where((HorizonEvent e) => e.kind == HorizonEventKind.set).firstOrNull;
  final DateTime? start = sunset != null
      ? tz.TZDateTime.from(sunset.utc, zone)
      : (sunAltitude(frameStart.toUtc()) > sunEventAltitudeDegrees ? null : frameStart);
  if (start == null) return NoNight(civilDate: date, frameStart: frameStart, frameEnd: frameEnd);
  final HorizonEvent? sunrise =
      found.where((HorizonEvent e) => e.kind == HorizonEventKind.rise && e.utc.isAfter(start.toUtc())).firstOrNull;
  return NightInterval(
    civilDate: date,
    frameStart: frameStart,
    frameEnd: frameEnd,
    start: start,
    end: sunrise == null ? frameEnd : tz.TZDateTime.from(sunrise.utc, zone),
    hasSunset: sunset != null,
    hasSunrise: sunrise != null,
  );
}

/// The night containing [instant], or the coming night when [instant] is in
/// daylight: before local noon, last night if it has not ended yet.
ObservingNight observingNightAt({
  required tz.Location zone,
  required DateTime instant,
  required double Function(DateTime utc) sunAltitude,
}) {
  final tz.TZDateTime local = tz.TZDateTime.from(instant, zone);
  final DateTime today = DateTime(local.year, local.month, local.day);
  final ObservingNight tonight = observingNightFrom(zone: zone, civilDate: today, sunAltitude: sunAltitude);
  if (!instant.isBefore(tonight.frameStart)) return tonight;
  final ObservingNight lastNight = observingNightFrom(
      zone: zone, civilDate: DateTime(today.year, today.month, today.day - 1), sunAltitude: sunAltitude);
  if (lastNight case final NightInterval night when instant.isBefore(night.end)) return night;
  return tonight;
}
