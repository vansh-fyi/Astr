import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/horizon_events.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/light_time.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
import '../../catalog/domain/entities/graph_point.dart';
import '../domain/entities/celestial_body.dart';
import '../domain/entities/observing_night.dart';
import '../domain/services/i_observing_ephemeris.dart';

/// Observing operations on the bundled JPL DE442s kernel and Astr's validated
/// chain (docs/astronomy-replacement.md): IAU 2006/2000B Earth orientation,
/// topocentric light time and aberration, standard event altitudes.
///
/// Policies: UT1 = UTC; height 0 m on WGS84 because the interface carries no
/// ellipsoidal height (for the Moon from a 3 km site, under 2 arcsec); Mars to
/// Pluto use their system barycentres (offset measured or estimated at most
/// 0.11 arcsec from Earth; docs/data/barycentre-offset-bound.json).
class JplObservingEphemeris implements IObservingEphemeris {
  JplObservingEphemeris({Future<SpkType2> Function()? loadKernel})
      : _loadKernel = loadKernel ?? (() => BundledKernel.load(rootBundle));

  final Future<SpkType2> Function() _loadKernel;
  Future<SpkType2>? _kernel;

  static const double _wgs84Radius = 6378.137;
  static const double _wgs84Flattening = 1 / 298.257223563;
  static const Duration _sample = Duration(minutes: 15);

  /// NAIF ids; Mars to Pluto are system barycentres.
  static int naifId(CelestialBody body) => switch (body) {
        CelestialBody.sun => 10,
        CelestialBody.moon => 301,
        CelestialBody.mercury => 199,
        CelestialBody.venus => 299,
        CelestialBody.mars => 4,
        CelestialBody.jupiter => 5,
        CelestialBody.saturn => 6,
        CelestialBody.uranus => 7,
        CelestialBody.neptune => 8,
        CelestialBody.pluto => 9,
      };

  @override
  Future<void> init() async {
    await (_kernel ??= _loadKernel());
  }

  Future<SpkType2> get _ready => _kernel ??= _loadKernel();

  static ObservingSite _site(double lat, double long) => ObservingSite(
        latitudeDegrees: lat,
        longitudeDegrees: long,
        ellipsoidHeightMetres: 0,
        equatorialRadiusKm: _wgs84Radius,
        flattening: _wgs84Flattening,
      );

  static TopocentricFrame _frame(SpkType2 kernel, DateTime instant, double lat, double long) {
    final DateTime utc = instant.toUtc();
    return TopocentricFrame(
      kernel: kernel,
      utc: utc,
      utcTaiOffset: LeapSeconds.at(utc).offset,
      ut1MinusUtcSeconds: 0,
      site: _site(lat, long),
    );
  }

  static double _eventAltitude(int target, HorizontalPosition p) => switch (target) {
        10 => sunEventAltitudeDegrees,
        301 => moonEventAltitudeDegrees(p.distanceKm),
        _ => pointEventAltitudeDegrees,
      };

  static tz.Location _zone(double lat, double long) => tz.getLocation(tzmap.latLngToTimezoneString(lat, long));

  List<GraphPoint> _samples(DateTime start, Duration duration, double Function(DateTime) value) {
    final List<GraphPoint> points = <GraphPoint>[];
    for (Duration t = Duration.zero; t <= duration; t += _sample) {
      final DateTime at = start.add(t);
      points.add(GraphPoint(time: at, value: value(at)));
    }
    return points;
  }

  @override
  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    final int id = naifId(body);
    return _samples(startTime, duration, (DateTime t) => _frame(kernel, t, lat, long).body(id).altitudeDegrees);
  }

  @override
  Future<List<GraphPoint>> calculateFixedObjectTrajectory({
    required double ra,
    required double dec,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    return _samples(startTime, duration, (DateTime t) => _frame(kernel, t, lat, long).direction(ra, dec).$1);
  }

  @override
  Future<List<GraphPoint>> calculateMoonTrajectory({
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  }) async {
    final SpkType2 kernel = await _ready;
    return _samples(startTime, duration, (DateTime t) {
      final double altitude = _frame(kernel, t, lat, long).body(301).altitudeDegrees;
      return altitude > 0 ? altitude * _illumination(kernel, t) : 0;
    });
  }

  @override
  Future<double> getMoonPhase(DateTime time) async => _illumination(await _ready, time);

  /// Illuminated fraction of the Moon's disc from the Sun-Moon-Earth phase
  /// angle (geocentric, light-time corrected): (1 + cos i) / 2.
  static double _illumination(SpkType2 kernel, DateTime time) {
    final DateTime utc = time.toUtc();
    final double tdb = TopocentricFrame(
      kernel: kernel,
      utc: utc,
      utcTaiOffset: LeapSeconds.at(utc).offset,
      ut1MinusUtcSeconds: 0,
      site: _site(0, 0),
    ).tdb;
    final List<double> moon =
        lightTimeCorrectedPosition(kernel: kernel, target: 301, observer: 399, receptionTdbSeconds: tdb).j2000Km;
    final List<double> sun =
        lightTimeCorrectedPosition(kernel: kernel, target: 10, observer: 399, receptionTdbSeconds: tdb).j2000Km;
    final List<double> toEarth = <double>[-moon[0], -moon[1], -moon[2]];
    final List<double> toSun = <double>[sun[0] - moon[0], sun[1] - moon[1], sun[2] - moon[2]];
    double norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    final double cosI =
        (toEarth[0] * toSun[0] + toEarth[1] * toSun[1] + toEarth[2] * toSun[2]) / (norm(toEarth) * norm(toSun));
    return (1 + cosI.clamp(-1.0, 1.0)) / 2;
  }

  /// Rise, set and transit on the place's local civil day of [date]; null
  /// when the event does not occur that day. Typed outcomes come with the D2
  /// interface change.
  @override
  Future<Map<String, DateTime?>> calculateRiseSetTransit({
    required CelestialBody body,
    String? starName,
    required DateTime date,
    required double lat,
    required double long,
  }) async {
    final SpkType2 kernel = await _ready;
    final tz.Location zone = _zone(lat, long);
    final tz.TZDateTime local = tz.TZDateTime.from(date, zone);
    final DateTime start = tz.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    final DateTime end = tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc();
    final int id = naifId(body);
    HorizontalPosition at(DateTime t) => _frame(kernel, t, lat, long).body(id);
    final HorizonEvents events = findHorizonEvents(
      altitudeAt: (DateTime t) => at(t).altitudeDegrees,
      eventAltitude: (DateTime t) => _eventAltitude(id, at(t)),
      start: start,
      end: end,
    );
    DateTime? first(HorizonEventKind kind) => switch (events) {
          EventsFound(:final List<HorizonEvent> events) =>
            events.where((HorizonEvent e) => e.kind == kind).map((HorizonEvent e) => e.utc).firstOrNull,
          _ => null,
        };
    DateTime? toLocal(DateTime? t) => t == null ? null : tz.TZDateTime.from(t, zone);
    return <String, DateTime?>{
      'rise': toLocal(first(HorizonEventKind.rise)),
      'set': toLocal(first(HorizonEventKind.set)),
      'transit': toLocal(_transit((DateTime t) => at(t).altitudeDegrees, start, end)),
    };
  }

  /// Highest point in the window, refined by golden-section search around the
  /// highest 10-minute sample. Null when the highest point is at an edge.
  static DateTime? _transit(double Function(DateTime) altitude, DateTime start, DateTime end) {
    const Duration step = Duration(minutes: 10);
    DateTime best = start;
    double bestAlt = altitude(start);
    for (DateTime t = start.add(step); !t.isAfter(end); t = t.add(step)) {
      final double a = altitude(t);
      if (a > bestAlt) {
        best = t;
        bestAlt = a;
      }
    }
    if (best == start || !best.add(step).isBefore(end)) return null;
    double lo = best.subtract(step).microsecondsSinceEpoch.toDouble();
    double hi = best.add(step).microsecondsSinceEpoch.toDouble();
    const double ratio = 0.6180339887498949;
    DateTime time(double us) => DateTime.fromMicrosecondsSinceEpoch(us.round(), isUtc: true);
    while (hi - lo > 1e6) {
      final double m1 = hi - ratio * (hi - lo);
      final double m2 = lo + ratio * (hi - lo);
      if (altitude(time(m1)) < altitude(time(m2))) {
        lo = m1;
      } else {
        hi = m2;
      }
    }
    return time((lo + hi) / 2);
  }

  @override
  Future<ObservingNight> getObservingNight({
    required DateTime instant,
    required double lat,
    required double long,
  }) async {
    final tz.Location zone = _zone(lat, long);
    final tz.TZDateTime local = tz.TZDateTime.from(instant, zone);
    final DateTime today = DateTime(local.year, local.month, local.day);
    final ObservingNight tonight = await observingNightFor(civilDate: today, lat: lat, long: long);
    if (!instant.isBefore(tonight.frameStart)) return tonight;
    final ObservingNight lastNight = await observingNightFor(
        civilDate: DateTime(today.year, today.month, today.day - 1), lat: lat, long: long);
    if (lastNight case final NightInterval night when instant.isBefore(night.end)) return night;
    return tonight;
  }

  /// Sunset to the next sunrise, framed local noon to local noon; a missing
  /// sunset or sunrise is bounded by the frame and flagged, never assumed.
  @override
  Future<ObservingNight> observingNightFor({
    required DateTime civilDate,
    required double lat,
    required double long,
  }) async {
    final SpkType2 kernel = await _ready;
    final tz.Location zone = _zone(lat, long);
    final DateTime date = DateTime(civilDate.year, civilDate.month, civilDate.day);
    final (DateTime frameStart, DateTime frameEnd) = ObservingNight.frame(zone, date);
    double sunAltitude(DateTime t) => _frame(kernel, t, lat, long).body(10).altitudeDegrees;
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
    final HorizonEvent? sunrise = found
        .where((HorizonEvent e) => e.kind == HorizonEventKind.rise && e.utc.isAfter(start.toUtc()))
        .firstOrNull;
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
}
