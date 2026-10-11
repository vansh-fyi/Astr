import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;
import 'package:timezone/timezone.dart' as tz;

import 'geo_location.dart';

tz.Location observerTimezone(GeoLocation location) => tz.getLocation(
    tzmap.latLngToTimezoneString(location.latitude, location.longitude));

tz.TZDateTime observerTime(GeoLocation location, DateTime instant) =>
    tz.TZDateTime.from(instant, observerTimezone(location));

/// Calendar boundaries, rather than fixed 24-hour arithmetic, preserve DST days.
(DateTime, DateTime) weatherWindow(GeoLocation location, DateTime now) {
  final tz.TZDateTime local = observerTime(location, now);
  return (
    tz.TZDateTime(local.location, local.year, local.month, local.day - 2)
        .toUtc(),
    tz.TZDateTime(local.location, local.year, local.month, local.day + 3)
        .toUtc(),
  );
}
