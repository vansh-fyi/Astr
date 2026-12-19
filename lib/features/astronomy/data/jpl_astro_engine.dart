import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';
import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart' as tzmap;

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/earth_orientation.dart';
import '../../../core/engine/ephemeris/ephemeris_time.dart';
import '../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/light_time.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../../core/engine/ephemeris/topocentric.dart';
import '../../../core/engine/ephemeris/visual_magnitude.dart';
import '../../../core/error/failure.dart';
import '../domain/entities/astronomy_observer_site.dart';
import '../domain/entities/astronomy_outcome.dart';
import '../domain/entities/celestial_body.dart';
import '../domain/entities/celestial_position.dart';
import '../domain/entities/moon_phase_info.dart';
import '../domain/repositories/i_astro_engine.dart';
import 'jpl_observing_ephemeris.dart';
import 'jpl_operation_coverage.dart';

/// Positions, magnitudes and the Moon's phase on the bundled DE442s kernel
/// and Astr's validated chain. Same policies as [JplObservingEphemeris].
/// Altitude is geometric (no refraction); distance is geocentric, in AU.
class JplAstroEngine implements IAstroEngine, IQualifiedAstroEngine {
  JplAstroEngine({
    Future<SpkType2> Function()? loadKernel,
    JplOperationCoverage coverage = const JplOperationCoverage(),
  })  : _loadKernel = loadKernel ?? BundledKernel.shared,
        _coverage = coverage;

  final Future<SpkType2> Function() _loadKernel;
  final JplOperationCoverage _coverage;
  Future<SpkType2>? _kernel;

  /// The same load policy as [JplObservingEphemeris]: every concurrent caller
  /// shares one load attempt, and only a recoverable failure of that same
  /// attempt is forgotten, so a Retry loads again while a malformed or
  /// unsupported kernel stays memoised and is not re-read for every position,
  /// phase or magnitude request (WR-05).
  Future<SpkType2> get _ready {
    final Future<SpkType2>? memoized = _kernel;
    if (memoized != null) return memoized;
    // Future.sync also makes synchronously thrown loader failures retryable.
    final Future<SpkType2> attempt = Future<SpkType2>.sync(_loadKernel);
    _kernel = attempt;
    attempt.then<void>((_) {}, onError: (Object error) {
      if (identical(_kernel, attempt) && _recoverableKernelError(error)) _kernel = null;
    });
    return attempt;
  }

  static bool _recoverableKernelError(Object error) => error is! FormatException && error is! UnsupportedError;

  static AstronomyObserverSite _coordinateSite(double latitude, double longitude) => AstronomyObserverSite(
        latitudeDegrees: latitude,
        longitudeDegrees: longitude,
        timeZoneId:
            latitude.abs() <= 90 && longitude.abs() <= 180 ? tzmap.latLngToTimezoneString(latitude, longitude) : 'UTC',
      );

  @override
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) =>
      getPositionForSite(body: body, time: time, site: _coordinateSite(latitude, longitude));

  @override
  Future<Either<Failure, CelestialPosition>> getPositionForSite({
    required CelestialBody body,
    required DateTime time,
    required AstronomyObserverSite site,
  }) {
    final int id = JplObservingEphemeris.naifId(body);
    return _atQualifiedSite(time, site, id, (SpkType2 kernel, TopocentricFrame frame, AstronomyProvenance provenance) {
      final HorizontalPosition seen = frame.body(id);
      final _Geometry g = _geometry(kernel, frame.tdb, id, _ttDays(time.toUtc()));
      return CelestialPosition(
        body: body,
        name: body.displayName,
        time: time,
        altitude: seen.altitudeDegrees,
        azimuth: seen.azimuthDegrees,
        distance: g.geocentricAu,
        provenance: provenance,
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
      );
    });
  }

  @override
  Future<Either<Failure, CelestialPosition>> getDeepSkyPosition({
    required double ra,
    required double dec,
    required String name,
    required DateTime time,
    required double latitude,
    required double longitude,
  }) =>
      getDeepSkyPositionForSite(
        ra: ra,
        dec: dec,
        name: name,
        time: time,
        site: _coordinateSite(latitude, longitude),
      );

  @override
  Future<Either<Failure, CelestialPosition>> getDeepSkyPositionForSite({
    required double ra,
    required double dec,
    required String name,
    required DateTime time,
    required AstronomyObserverSite site,
  }) =>
      getFixedSkyPositionForSite(
        input: FixedSkyInput.stationary(raDegrees: ra, decDegrees: dec),
        name: name,
        time: time,
        site: site,
      );

  /// A catalogue record at [time], with its motion applied by the evaluator
  /// the events and curves use. The distance stays unreported (0).
  Future<Either<Failure, CelestialPosition>> getFixedSkyPositionForSite({
    required FixedSkyInput input,
    required String name,
    required DateTime time,
    required AstronomyObserverSite site,
  }) async {
    if (!input.isValid) {
      return Left<Failure, CelestialPosition>(_invalidInput('Invalid J2000 coordinates.'));
    }
    return _atQualifiedSite(time, site, null, (_, TopocentricFrame frame, AstronomyProvenance provenance) {
      final (double altitude, double azimuth) = frame.fixedSky(input);
      return CelestialPosition(
        name: name,
        time: time,
        altitude: altitude,
        azimuth: azimuth,
        distance: 0,
        magnitude: 0,
        provenance: provenance,
      );
    }, record: input);
  }

  Future<Either<Failure, CelestialPosition>> _atQualifiedSite(
    DateTime time,
    AstronomyObserverSite site,
    int? target,
    CelestialPosition Function(SpkType2, TopocentricFrame, AstronomyProvenance) calculate, {
    FixedSkyInput? record,
  }) async {
    if (!site.hasValidCoordinates) {
      return Left<Failure, CelestialPosition>(_invalidInput('Invalid observer coordinates.'));
    }
    final DateTime utc = time.toUtc();
    final AstronomyCoverageLimit? timeLimit = _coverage.topocentricTimeLimit(utc);
    if (timeLimit != null) return Left<Failure, CelestialPosition>(AstroDateUnsupportedFailure(timeLimit));
    final AstronomyHeight? height = _coverage.effectiveHeight(site);
    if (height == null) {
      return Left<Failure, CelestialPosition>(site.verifiedHeight == null
          ? const AstroVerifiedHeightRequiredFailure()
          : _invalidInput('The WGS84 height or its source is outside the qualified domain.'));
    }
    final SpkType2 kernel;
    try {
      kernel = await _ready;
    } on Object catch (error) {
      return Left<Failure, CelestialPosition>(_kernelFailure(error));
    }
    final AstronomyCoverageLimit? kernelLimit = _coverage.kernelInstantLimit(kernel, utc, target) ??
        (target == null || target == 10 ? null : _coverage.kernelInstantLimit(kernel, utc, 10));
    if (kernelLimit != null) return Left<Failure, CelestialPosition>(AstroDateUnsupportedFailure(kernelLimit));
    try {
      final TopocentricFrame frame = _coverage.topocentricFrame(kernel, utc, site, height);
      return Right<Failure, CelestialPosition>(calculate(
        kernel,
        frame,
        _coverage.topocentricProvenance(site, height, target, record: record),
      ));
    } on Object catch (error) {
      return Left<Failure, CelestialPosition>(_calculationFailure(error));
    }
  }

  /// Phase angle as the Moon's elongation in ecliptic longitude of date
  /// (0 new, 180 full) and the illuminated fraction from the Sun-Moon-Earth
  /// angle, both geocentric and light-time corrected.
  @override
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({required DateTime time}) async {
    final DateTime utc = time.toUtc();
    final AstronomyCoverageLimit? timeLimit = _coverage.geocentricTimeLimit(utc);
    if (timeLimit != null) return Left<Failure, MoonPhaseInfo>(AstroDateUnsupportedFailure(timeLimit));
    final SpkType2 kernel;
    try {
      kernel = await _ready;
    } on Object catch (error) {
      return Left<Failure, MoonPhaseInfo>(_kernelFailure(error));
    }
    final AstronomyCoverageLimit? kernelLimit =
        _coverage.kernelInstantLimit(kernel, utc, 301) ?? _coverage.kernelInstantLimit(kernel, utc, 10);
    if (kernelLimit != null) return Left<Failure, MoonPhaseInfo>(AstroDateUnsupportedFailure(kernelLimit));
    try {
      final double tdb = EphemerisTime.utcToTdbSeconds(utc, LeapSeconds.at(utc).offset);
      final double ttDays = _ttDays(utc);
      final _Geometry moon = _geometry(kernel, tdb, 301, ttDays);
      final _Geometry sun = _geometry(kernel, tdb, 10, ttDays);
      double elongation = (moon.eclipticLongitude - sun.eclipticLongitude) % 360;
      if (elongation < 0) elongation += 360;
      return Right<Failure, MoonPhaseInfo>(MoonPhaseInfo(
        phaseAngle: elongation,
        illumination: (1 + math.cos(moon.phaseDegrees * math.pi / 180)) / 2,
        provenance: const AstronomyProvenance(
          kernelSha256: BundledKernel.sha256,
          timeSource: LeapSeconds.source,
          frame: 'Geocentric ecliptic of date with reception light time',
          targetIdentity: AstronomyTargetIdentity.bodyCentre,
          targetNaifId: 301,
        ),
      ));
    } on Object catch (error) {
      return Left<Failure, MoonPhaseInfo>(_calculationFailure(error));
    }
  }

  static AstroCalculationFailure _invalidInput(String message) =>
      AstroCalculationFailure(message, AstronomyFailureKind.invalidInput, recoverable: false);

  static AstroCalculationFailure _kernelFailure(Object error) => AstroCalculationFailure(
        'Could not load the astronomy kernel.',
        AstronomyFailureKind.kernelLoad,
        recoverable: _recoverableKernelError(error),
        cause: error,
      );

  static AstroCalculationFailure _calculationFailure(Object error) => AstroCalculationFailure(
        'Could not calculate the astronomy result.',
        AstronomyFailureKind.calculation,
        recoverable: false,
        cause: error,
      );

  static double _ttDays(DateTime utc) =>
      (utc.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / 1e6 +
          LeapSeconds.at(utc).offset.seconds +
          32.184) /
      86400;

  /// Geocentric, light-time corrected geometry of [target] at reception [tdb].
  static _Geometry _geometry(SpkType2 kernel, double tdb, int target, double ttDays) {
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
        : math.acos(
                ((g[0] * fromSun[0] + g[1] * fromSun[1] + g[2] * fromSun[2]) / (geoKm * helioKm)).clamp(-1.0, 1.0)) *
            180 /
            math.pi;

    // Ecliptic of date: true equator and equinox, rotated by the true obliquity.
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
