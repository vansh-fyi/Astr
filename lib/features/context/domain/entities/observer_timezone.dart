import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;
import 'package:timezone/timezone.dart' as tz;

import 'geo_location.dart';
import 'observing_night_date.dart';

tz.Location observerTimezone(GeoLocation location) => tz.getLocation(
    tzmap.latLngToTimezoneString(location.latitude, location.longitude));

tz.TZDateTime observerTime(GeoLocation location, DateTime instant) =>
    tz.TZDateTime.from(instant, observerTimezone(location));

/// The retained weather window: the 21 observing nights from today minus
/// [kObservingNightRangeDays] to today plus it, whole.
///
/// The start is the local midnight of day minus the range. The end (exclusive)
/// is the local noon of the day after the last selectable night, because an
/// observing frame runs from noon to noon: the frame of day plus the range ends
/// at the noon that opens day plus the range plus one, so the whole night of
/// the last selectable date is inside the window. Calendar boundaries, rather
/// than fixed 24-hour arithmetic, preserve DST days.
(DateTime, DateTime) weatherWindow(GeoLocation location, DateTime now) {
  final tz.TZDateTime local = observerTime(location, now);
  return (
    tz.TZDateTime(local.location, local.year, local.month,
            local.day - kObservingNightRangeDays)
        .toUtc(),
    tz.TZDateTime(local.location, local.year, local.month,
            local.day + kObservingNightRangeDays + 1, 12)
        .toUtc(),
  );
}
