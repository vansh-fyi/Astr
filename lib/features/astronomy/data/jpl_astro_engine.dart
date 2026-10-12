import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/earth_orientation.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/light_time.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
import '../../../core/engine/ephemeris/visual_magnitude.dart';
import '../../../core/error/failure.dart';
import '../domain/entities/celestial_body.dart';
import '../domain/entities/celestial_position.dart';
import '../domain/entities/moon_phase_info.dart';
import '../domain/repositories/i_astro_engine.dart';
import 'jpl_observing_ephemeris.dart';

/// Positions, magnitudes and the Moon's phase on the bundled DE442s kernel
/// and Astr's validated chain. Same policies as [JplObservingEphemeris].
/// Altitude is geometric (no refraction); distance is geocentric, in AU.
class JplAstroEngine implements IAstroEngine {
  JplAstroEngine({Future<SpkType2> Function()? loadKernel}) : _loadKernel = loadKernel ?? BundledKernel.shared;

  final Future<SpkType2> Function() _loadKernel;

  static ObservingSite _site(double lat, double long) => ObservingSite(
      latitudeDegrees: lat, longitudeDegrees: long, ellipsoidHeightMetres: 0,
      equatorialRadiusKm: 6378.137, flattening: 1 / 298.257223563);

  static TopocentricFrame _frame(SpkType2 kernel, DateTime time, double lat, double long) {
    final DateTime utc = time.toUtc();
    return TopocentricFrame(
        kernel: kernel, utc: utc, utcTaiOffset: LeapSeconds.at(utc).offset, ut1MinusUtcSeconds: 0, site: _site(lat, long));
  }

  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async {
    try {
      final SpkType2 kernel = await _loadKernel();
      final TopocentricFrame frame = _frame(kernel, time, latitude, longitude);
      final int id = JplObservingEphemeris.naifId(body);
      final HorizontalPosition seen = frame.body(id);
      final _Geometry g = _geometry(kernel, frame.tdb, id, time);
      return Right<Failure, CelestialPosition>(CelestialPosition(
        body: body,
        name: body.displayName,
        time: time,
        altitude: seen.altitudeDegrees,
        azimuth: seen.azimuthDegrees,
        distance: g.geocentricAu,
        magnitude: visualMagnitude(
          target: id,
          phaseDegrees: g.phaseDegrees,
          heliocentricAu: g.heliocentricAu,
          geocentricAu: g.geocentricAu,
          saturnRingTiltDegrees: id == 6
              ? saturnRingTiltDegrees(
                  eclipticLongitudeDegrees: g.eclipticLongitude,
                  eclipticLatitudeDegrees: g.eclipticLatitude,
                  ttDaysSinceJ2000: g.ttDays)
              : null,
        ),
      ));
    } on Object catch (e) {
      return Left<Failure, CelestialPosition>(CalculationFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, CelestialPosition>> getDeepSkyPosition({
    required double ra,
    required double dec,
    required String name,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) async {
    try {
      final SpkType2 kernel = await _loadKernel();
      final (double altitude, double azimuth) = _frame(kernel, time, latitude, longitude).direction(ra, dec);
      return Right<Failure, CelestialPosition>(CelestialPosition(
        name: name,
        time: time,
        altitude: altitude,
        azimuth: azimuth,
        distance: 0,
        magnitude: 0,
      ));
    } on Object catch (e) {
      return Left<Failure, CelestialPosition>(CalculationFailure(e.toString()));
    }
  }

  /// Phase angle as the Moon's elongation in ecliptic longitude of date
  /// (0 new, 180 full) and the illuminated fraction from the Sun-Moon-Earth
  /// angle, both geocentric and light-time corrected.
  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async {
    try {
      final SpkType2 kernel = await _loadKernel();
      final double tdb = _frame(kernel, time, 0, 0).tdb;
      final _Geometry moon = _geometry(kernel, tdb, 301, time);
      final _Geometry sun = _geometry(kernel, tdb, 10, time);
      double elongation = (moon.eclipticLongitude - sun.eclipticLongitude) % 360;
      if (elongation < 0) elongation += 360;
      return Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(
        phaseAngle: elongation,
        illumination: (1 + math.cos(moon.phaseDegrees * math.pi / 180)) / 2,
      ));
    } on Object catch (e) {
      return Left<Failure, MoonPhaseInfo>(CalculationFailure(e.toString()));
    }
  }

  /// Geocentric, light-time corrected geometry of [target] at reception [tdb].
  static _Geometry _geometry(SpkType2 kernel, double tdb, int target, DateTime time) {
    final ReceptionPosition geo =
        lightTimeCorrectedPosition(kernel: kernel, target: target, observer: 399, receptionTdbSeconds: tdb);
    final double emission = tdb - geo.lightTimeSeconds;
    final List<double> body = kernel.state(target, 0, emission);
    final List<double> sun = kernel.state(10, 0, emission);
    final List<double> fromSun = <double>[body[0] - sun[0], body[1] - sun[1], body[2] - sun[2]];
    final List<double> g = geo.j2000Km;
    double norm(List<double> v) => math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    final double geoKm = norm(g);
    final double helioKm = norm(fromSun);
    // Phase angle: between the Earth-to-body and Sun-to-body directions.
    final double phase = target == 10
        ? 0
        : math.acos(((g[0] * fromSun[0] + g[1] * fromSun[1] + g[2] * fromSun[2]) / (geoKm * helioKm)).clamp(-1.0, 1.0)) *
            180 /
            math.pi;

    // Ecliptic of date: true equator and equinox, rotated by the true obliquity.
    final DateTime utc = time.toUtc();
    final double ttSeconds = utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6 +
        LeapSeconds.at(utc).offset.seconds +
        32.184;
    final double ttDays = ttSeconds / 86400;
    final Matrix3 pn = precessionNutationMatrix(2451545, ttDays);
    final List<double> t = <double>[
      for (int i = 0; i < 3; i++) pn[i][0] * g[0] + pn[i][1] * g[1] + pn[i][2] * g[2],
    ];
    final (double _, double deps) = nutation2000B(2451545, ttDays);
    final double eps = meanObliquity2006(2451545, ttDays) + deps;
    final double y = math.cos(eps) * t[1] + math.sin(eps) * t[2];
    final double z = -math.sin(eps) * t[1] + math.cos(eps) * t[2];
    double lon = math.atan2(y, t[0]) * 180 / math.pi;
    if (lon < 0) lon += 360;
    return _Geometry(
      geocentricAu: geoKm / kmPerAu,
      heliocentricAu: helioKm / kmPerAu,
      phaseDegrees: phase,
      eclipticLongitude: lon,
      eclipticLatitude: math.asin((z / geoKm).clamp(-1.0, 1.0)) * 180 / math.pi,
      ttDays: ttDays,
    );
  }
}

class _Geometry {
  const _Geometry({
    required this.geocentricAu,
    required this.heliocentricAu,
    required this.phaseDegrees,
    required this.eclipticLongitude,
    required this.eclipticLatitude,
    required this.ttDays,
  });

  final double geocentricAu;
  final double heliocentricAu;
  final double phaseDegrees;
  final double eclipticLongitude;
  final double eclipticLatitude;
  final double ttDays;
}
