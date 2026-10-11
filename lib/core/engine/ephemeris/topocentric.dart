import 'dart:math' as math;

import 'earth_orientation.dart';
import 'ephemeris_time.dart';
import 'geodetic_site.dart';
import 'spk_type2.dart';
import 'stellar_aberration.dart';

/// An observing site on an explicit reference ellipsoid. Height is
/// ellipsoidal: weather-grid mean-sea-level height is not interchangeable.
class ObservingSite {
  const ObservingSite({
    required this.latitudeDegrees,
    required this.longitudeDegrees,
    required this.ellipsoidHeightMetres,
    required this.equatorialRadiusKm,
    required this.flattening,
  });

  final double latitudeDegrees;
  final double longitudeDegrees;
  final double ellipsoidHeightMetres;
  final double equatorialRadiusKm;
  final double flattening;
}

/// Where a body appears from a site: geometric altitude (no refraction) and
/// azimuth from north through east, after topocentric light time and stellar
/// plus diurnal aberration. No gravitational deflection or polar motion.
class HorizontalPosition {
  const HorizontalPosition({
    required this.altitudeDegrees,
    required this.azimuthDegrees,
    required this.distanceKm,
    required this.lightTimeSeconds,
  });

  final double altitudeDegrees;
  final double azimuthDegrees;
  final double distanceKm;
  final double lightTimeSeconds;
}

const double _c = 299792.458;
const double _secondsPerDay = 86400;
const double _jdJ2000 = 2451545;

/// Earth rotation rate from the ERA00 rate, radians per UT1 second.
const double _earthRotationRate = 2 * math.pi * 1.00273781191135448 / _secondsPerDay;

/// Topocentric horizontal position of [target] (an SPK body id) seen from
/// [site] at [utc]. [ut1MinusUtcSeconds] is an input: zero applies the UT1 = UTC
/// policy, bounded by |UT1 - UTC| <= 0.9 s. J2000 kernel vectors are treated as
/// GCRS (the frame bias is about 23 mas).
HorizontalPosition topocentricHorizontal({
  required SpkType2 kernel,
  required int target,
  required DateTime utc,
  required UtcTaiOffset utcTaiOffset,
  required double ut1MinusUtcSeconds,
  required ObservingSite site,
}) {
  if (!ut1MinusUtcSeconds.isFinite || ut1MinusUtcSeconds.abs() > 0.9) {
    throw ArgumentError.value(ut1MinusUtcSeconds, 'ut1MinusUtcSeconds', 'UT1 - UTC must be within 0.9 s');
  }
  final double tdb = EphemerisTime.utcToTdbSeconds(utc, utcTaiOffset);
  final double utcSeconds = utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6;
  final double tt = utcSeconds + utcTaiOffset.seconds + 32.184;
  final Matrix3 c = celestialToTerrestrial(
      _jdJ2000, (utcSeconds + ut1MinusUtcSeconds) / _secondsPerDay, _jdJ2000, tt / _secondsPerDay);

  final List<double> siteItrs = geodeticToBodyFixed(
    latitudeDegrees: site.latitudeDegrees,
    longitudeDegrees: site.longitudeDegrees,
    ellipsoidHeightMetres: site.ellipsoidHeightMetres,
    equatorialRadiusKm: site.equatorialRadiusKm,
    flattening: site.flattening,
  );
  final List<double> siteVelocityItrs = <double>[
    -_earthRotationRate * siteItrs[1],
    _earthRotationRate * siteItrs[0],
    0,
  ];
  final List<double> siteGcrs = _transposeTimes(c, siteItrs);
  final List<double> siteVelocityGcrs = _transposeTimes(c, siteVelocityItrs);

  final List<double> earth = kernel.state(399, 0, tdb);
  final List<double> observer = List<double>.generate(3, (int i) => earth[i] + siteGcrs[i]);
  final List<double> observerVelocity = List<double>.generate(3, (int i) => earth[i + 3] + siteVelocityGcrs[i]);

  // Converged one-way light time with the observer held at reception.
  double delay = 0;
  List<double>? relative;
  for (int iteration = 0; iteration < 10; iteration++) {
    final List<double> t = kernel.state(target, 0, tdb - delay);
    final List<double> r = List<double>.generate(3, (int i) => t[i] - observer[i]);
    final double next = _norm(r) / _c;
    relative = r;
    if ((next - delay).abs() <= 1e-9) {
      delay = next;
      break;
    }
    delay = next;
    if (iteration == 9) throw StateError('Light-time iteration did not converge');
  }

  final List<double> apparent =
      stellarAberration(positionKm: relative!, observerBarycentricVelocityKmPerSecond: observerVelocity);
  final List<double> local = _times(c, apparent);
  final double length = _norm(local);

  final double lat = site.latitudeDegrees * math.pi / 180;
  final double lon = site.longitudeDegrees * math.pi / 180;
  final List<double> east = <double>[-math.sin(lon), math.cos(lon), 0];
  final List<double> north = <double>[-math.sin(lat) * math.cos(lon), -math.sin(lat) * math.sin(lon), math.cos(lat)];
  final List<double> up = <double>[math.cos(lat) * math.cos(lon), math.cos(lat) * math.sin(lon), math.sin(lat)];
  double dot(List<double> a) => (a[0] * local[0] + a[1] * local[1] + a[2] * local[2]) / length;

  final double altitude = math.asin(dot(up).clamp(-1.0, 1.0)) * 180 / math.pi;
  double azimuth = math.atan2(dot(east), dot(north)) * 180 / math.pi;
  if (azimuth < 0) azimuth += 360;
  return HorizontalPosition(
    altitudeDegrees: altitude,
    azimuthDegrees: azimuth,
    distanceKm: _norm(relative),
    lightTimeSeconds: delay,
  );
}

double _norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);

List<double> _times(Matrix3 m, List<double> v) =>
    <double>[for (int i = 0; i < 3; i++) m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2]];

List<double> _transposeTimes(Matrix3 m, List<double> v) =>
    <double>[for (int i = 0; i < 3; i++) m[0][i] * v[0] + m[1][i] * v[1] + m[2][i] * v[2]];
