import 'dart:math' as math;

import 'earth_orientation.dart';
import 'ephemeris_time.dart';
import 'leap_seconds.dart';
import 'light_time.dart';
import 'spk_type2.dart';
import 'stellar_aberration.dart';
import 'visual_magnitude.dart';

/// Geocentric, light-time corrected geometry of one body at one instant, on
/// the DE442s chain: distance, phase angle and the ecliptic longitude and
/// latitude of date (true equator and equinox, rotated by the true obliquity).
///
/// Shared by `JplAstroEngine` (positions, magnitudes, the Moon's phase) and
/// the event finders, which scan these quantities for phases, seasons,
/// oppositions and elongations.
///
/// By default the longitude and latitude are the light-time corrected
/// (astrometric) direction. With `aberrated` set they are the apparent
/// direction: annual stellar aberration, from the Earth's velocity relative to
/// the solar-system barycentre, is applied first (up to 20.5 arcsec, which the
/// Sun's own motion turns into about 8 minutes of time). The distances and the
/// phase angle are never aberrated.
class SolarSystemGeometry {
  const SolarSystemGeometry({
    required this.geocentricAu,
    required this.heliocentricAu,
    required this.phaseDegrees,
    required this.eclipticLongitude,
    required this.eclipticLatitude,
    required this.ttDays,
  });

  /// Geometry of [naifTarget] for reception at [tdbSeconds] (TDB seconds past
  /// J2000). [ttDays] is the same instant in TT days past J2000, which the
  /// precession-nutation arithmetic needs; see [ttDaysOf].
  factory SolarSystemGeometry.at(SpkType2 kernel, double tdbSeconds, int naifTarget, double ttDays,
      {bool aberrated = false}) {
    final ReceptionPosition geo = lightTimeCorrectedPosition(
        kernel: kernel, target: naifTarget, observer: 399, receptionTdbSeconds: tdbSeconds);
    final double emission = tdbSeconds - geo.lightTimeSeconds;
    final List<double> body = kernel.state(naifTarget, 0, emission);
    final List<double> sun = kernel.state(10, 0, emission);
    final List<double> fromSun = <double>[body[0] - sun[0], body[1] - sun[1], body[2] - sun[2]];
    final List<double> g = geo.j2000Km;
    double norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    final double geoKm = norm(g);
    final double helioKm = norm(fromSun);
    // Phase angle: between the Earth-to-body and Sun-to-body directions.
    final double phase = naifTarget == 10
        ? 0
        : math.acos(
                ((g[0] * fromSun[0] + g[1] * fromSun[1] + g[2] * fromSun[2]) / (geoKm * helioKm)).clamp(-1.0, 1.0)) *
            180 /
            math.pi;

    // The direction the ecliptic angles are taken from: apparent when asked.
    final List<double> seen = aberrated
        ? stellarAberration(
            positionKm: g,
            observerBarycentricVelocityKmPerSecond: kernel.state(399, 0, tdbSeconds).sublist(3, 6),
          )
        : g;

    // Ecliptic of date: true equator and equinox, rotated by the true obliquity.
    final Matrix3 pn = precessionNutationMatrix(2451545, ttDays);
    final List<double> t = <double>[
      for (int i = 0; i < 3; i++) pn[i][0] * seen[0] + pn[i][1] * seen[1] + pn[i][2] * seen[2],
    ];
    final (double _, double deps) = nutation2000B(2451545, ttDays);
    final double eps = meanObliquity2006(2451545, ttDays) + deps;
    final double y = math.cos(eps) * t[1] + math.sin(eps) * t[2];
    final double z = -math.sin(eps) * t[1] + math.cos(eps) * t[2];
    double lon = math.atan2(y, t[0]) * 180 / math.pi;
    if (lon < 0) lon += 360;
    return SolarSystemGeometry(
      geocentricAu: geoKm / kmPerAu,
      heliocentricAu: helioKm / kmPerAu,
      phaseDegrees: phase,
      eclipticLongitude: lon,
      eclipticLatitude: math.asin((z / geoKm).clamp(-1.0, 1.0)) * 180 / math.pi,
      ttDays: ttDays,
    );
  }

  /// Geometry of [naifTarget] at the UTC instant [utc]; derives TDB and TT
  /// through the leap-second table, so it is only valid inside its coverage.
  factory SolarSystemGeometry.atUtc(SpkType2 kernel, DateTime utc, int naifTarget, {bool aberrated = false}) {
    final DateTime instant = utc.toUtc();
    final double tdb = EphemerisTime.utcToTdbSeconds(instant, LeapSeconds.at(instant).offset);
    return SolarSystemGeometry.at(kernel, tdb, naifTarget, ttDaysOf(instant), aberrated: aberrated);
  }

  /// TT days past J2000 of the UTC instant [utc].
  static double ttDaysOf(DateTime utc) =>
      (utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6 +
          LeapSeconds.at(utc).offset.seconds +
          32.184) /
      86400;

  /// Distance from the Earth's centre, in AU.
  final double geocentricAu;

  /// Distance from the Sun, in AU.
  final double heliocentricAu;

  /// Sun-body-Earth angle in degrees (0 for the Sun itself).
  final double phaseDegrees;

  /// Ecliptic longitude of date in degrees, in [0, 360).
  final double eclipticLongitude;

  /// Ecliptic latitude of date in degrees.
  final double eclipticLatitude;

  /// The instant in TT days past J2000.
  final double ttDays;
}
