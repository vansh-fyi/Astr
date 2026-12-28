import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;
import 'package:timezone/timezone.dart' as tz;

import 'geo_location.dart';
import 'observing_night_date.dart';

tz.Location observerTimezone(GeoLocation location) => tz.getLocation(
    tzmap.latLngToTimezoneString(location.latitude, location.longitude));

tz.TZDateTime observerTime(GeoLocation location, DateTime instant) =>
    tz.TZDateTime.from(instant, observerTimezone(location));

/// The retained weather window: today plus or minus [kObservingNightRangeDays]
/// local days, so the 21 observing nights the calendar offers are all covered.
///
/// The start is the local midnight of day minus the range and the end (exclusive)
/// is the local midnight of day plus the range plus one. Calendar boundaries,
/// rather than fixed 24-hour arithmetic, preserve DST days.
(DateTime, DateTime) weatherWindow(GeoLocation location, DateTime now) {
  final tz.TZDateTime local = observerTime(location, now);
  return (
    tz.TZDateTime(local.location, local.year, local.month,
            local.day - kObservingNightRangeDays)
        .toUtc(),
    tz.TZDateTime(local.location, local.year, local.month,
            local.day + kObservingNightRangeDays + 1)
        .toUtc(),
  );
}
