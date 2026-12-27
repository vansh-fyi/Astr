import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/geodetic_site.dart';
import '../../../../core/engine/ephemeris/sgp4_propagator.dart';
import '../../../../core/engine/ephemeris/small_body_propagation.dart' show kilometresPerAu;
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;

/// The orbit regimes whose element age is measured separately
/// (docs/satellite-qualification.md).
enum SatelliteOrbitClass { nearEarth, deepSpace, synchronousResonance, halfDayResonance }

/// Where a satellite is from a site: geometric, no refraction or light time.
typedef SatelliteLook = ({double altitude, double azimuth, double rangeKm});
typedef SatelliteGroundPoint = ({double latitude, double longitude, double heightKm});

/// What ended a track: the end asked for, the longest search, the element-age
/// limit, or the end of the verified UTC and Earth rotation data.
enum SatelliteHorizon { requested, searchCap, elementAge, timeCoverage }

/// The checked geometry of one interval: its passes, the site, and where the
/// satellite is at any instant inside it. Positions are in km on Earth-fixed
/// axes (UT1 = UTC, no polar motion), the axes the look is taken in.
final class SatelliteTrack {
  const SatelliteTrack({
    required this.fromUtc,
    required this.untilUtc,
    required this.horizon,
    required this.passes,
    required this.observerKm,
    required this.positionKm,
    required this.look,
  });

  final DateTime fromUtc;
  final DateTime untilUtc;
  final SatelliteHorizon horizon;
  final List<GeometricPass> passes;
  final List<double> observerKm;
  final List<double> Function(DateTime utc) positionKm;
  final SatelliteLook Function(DateTime utc) look;
}

typedef _Geometry = ({
  List<double> observerKm,
  List<double> Function(DateTime) positionKm,
  SatelliteLook Function(DateTime) look,
});

typedef _Prepared = ({_Geometry geometry, Duration elementAge});

/// A request that cannot be answered, carried out of the checks.
final class _Refused implements Exception {
  const _Refused.unsupported(this.cause, this.detail, [this.reason]) : outcome = null;
  const _Refused.notComputed(this.outcome)
      : cause = null,
        detail = null,
        reason = null;

  final CatalogueUnsupportedCause? cause;
  final String? detail;
  final CapabilityAbsenceReason? reason;
  final AstronomyOutcome<Never>? outcome;
}

/// Position and geometric passes of artificial satellites from their SGP4
/// element sets. It classifies no illumination, darkness or visibility.
///
/// An element set is only good for a limited time, and that limit is not yet
/// measured for any orbit class, so no class has one. The single exception is
/// the International Space Station's provisional limit
/// ([provisionalElementAge]), enabled by the owner's decision of 2026-12-25 and
/// not qualified. The independent [provisionalPosition] allowance supplies points
/// for Sky Map and satellite details.
final class SatelliteObserving {
  SatelliteObserving({JplOperationCoverage coverage = const JplOperationCoverage()})
      : _coverage = coverage,
        _elementAge = qualifiedElementAge,
        _provisional = provisionalElementAge;

  /// Computes inside [elementAge] limits that are not qualified. It exists to
  /// check the calculation against references; no product code may use it. It
  /// carries no provisional limit, so the waiver is never part of a test setup
  /// by accident.
  @visibleForTesting
  SatelliteObserving.withElementAge(
    Map<SatelliteOrbitClass, Duration> elementAge, {
    JplOperationCoverage coverage = const JplOperationCoverage(),
  })  : _coverage = coverage,
        _elementAge = elementAge,
        _provisional = const <String, Duration>{};

  final JplOperationCoverage _coverage;
  final Map<SatelliteOrbitClass, Duration> _elementAge;
  final Map<String, Duration> _provisional;

  /// The only solution provider and element schema the model accepts.
  static const String source = 'celestrak-gp';
  static const int schemaVersion = 1;

  /// Measured element-age limit of each class, either side of the epoch. A
  /// class that is absent has none.
  static const Map<SatelliteOrbitClass, Duration> qualifiedElementAge = <SatelliteOrbitClass, Duration>{};

  /// The one provisional element-age limit, by Astr object ID, either side of
  /// the element epoch and inclusive. It is the International Space Station's,
  /// for a near-Earth set whose solution ID begins with its NORAD number.
  ///
  /// PROVISIONAL, by the owner's decision of 2026-12-25 ("option 2, turn it on
  /// now with a 1 day limit"). It is not qualified and not a class window: the
  /// evidence is anecdotal and not independent, and the preregistered rule of
  /// docs/iss-orbit-qualification.md section 8 is still pending. If that
  /// evidence fails, this limit must be narrowed or removed (section 9 of that
  /// document).
  static const Map<String, Duration> provisionalElementAge = <String, Duration>{
    kIssObjectId: Duration(days: 1),
  };

  /// Whether [orbitClass] has a measured element-age limit, so that anything can
  /// be computed for it. Asking costs nothing and reads no element set.
  bool hasQualifiedElementAge(SatelliteOrbitClass orbitClass) => _elementAge[orbitClass] != null;

  /// Whether anything can be computed for [objectId] in [orbitClass]: a class
  /// limit, or the provisional one. Asking costs nothing and reads no element
  /// set, so it is only the early-out for a caller deciding whether to ask for
  /// one; `_prepare` stays the boundary that enforces the limit.
  bool hasElementAgeFor(ObjectId objectId, SatelliteOrbitClass orbitClass) =>
      hasQualifiedElementAge(orbitClass) || _provisionalFor(objectId.value, orbitClass) != null;

  /// Whether the limit that applies to [objectId] in [orbitClass] is the
  /// provisional one, not a class limit.
  bool isProvisionalFor(ObjectId objectId, SatelliteOrbitClass orbitClass) =>
      !hasQualifiedElementAge(orbitClass) && _provisionalFor(objectId.value, orbitClass) != null;

  Duration? _provisionalFor(String objectId, SatelliteOrbitClass orbitClass) =>
      orbitClass == SatelliteOrbitClass.nearEarth ? _provisional[objectId] : null;

  /// The longest interval one pass request may cover.
  static const Duration maximumSearch = Duration(days: 10);

  /// The height error allowed for when no verified height is held, and the
  /// largest direction error it may cause at perigee.
  static const double assumedHeightSpanKm = 10;
  static const double heightBudgetDegrees = 0.1;

  /// Short against the time the altitude of any orbit takes to turn twice.
  static const Duration _sweep = Duration(seconds: 30);
  static const double _golden = 0.6180339887498949;
  static final DateTime _j2000 = DateTime.utc(2000, 1, 1, 12);
  static final DateTime _anyEpoch = DateTime.utc(1957);

  static SatelliteOrbitClass classOf(Sgp4Propagator propagator) => !propagator.isDeepSpace
      ? SatelliteOrbitClass.nearEarth
      : switch (propagator.resonance) {
          1 => SatelliteOrbitClass.synchronousResonance,
          2 => SatelliteOrbitClass.halfDayResonance,
          _ => SatelliteOrbitClass.deepSpace,
        };

  Future<CatalogueObservation<CelestialPosition>> position(
    CatalogueObservationRequest request,
    SatelliteOrbitInput orbit, {
    required String name,
    required Provenance identity,
  }) async {
    final DateTime at = request.instant.toUtc();
    return _answer(request, identity, () {
      final SatelliteLook look = _prepare(request, orbit, at, at).geometry.look(at);
      return CelestialPosition(
        name: name,
        time: request.instant,
        altitude: look.altitude,
        azimuth: look.azimuth,
        distance: look.rangeKm / kilometresPerAu,
        // Satellite brightness is unknown and is never filled in.
        magnitude: double.nan,
      );
    });
  }

  /// Every pass above the horizon between the request's instant and its end,
  /// in time order. An empty list means there is none.
  Future<CatalogueObservation<List<GeometricPass>>> geometricPasses(
    CatalogueObservationRequest request,
    SatelliteOrbitInput orbit, {
    required Provenance identity,
  }) async {
    final DateTime from = request.instant.toUtc();
    final DateTime? to = request.until?.toUtc();
    return _answer(request, identity, () {
      if (to == null || to.difference(from) > maximumSearch) {
        throw _Refused.notComputed(AstronomyFailure<Never>(AstronomyFailureKind.invalidInput,
            recoverable: false, cause: ArgumentError('A pass search needs an end at most ten days later')));
      }
      return _passes(_prepare(request, orbit, from, to).geometry.look, from, to);
    });
  }

  /// The passes from the request's instant as far as they can be trusted, with
  /// the positions behind them, for a caller that adds to each pass. The end is
  /// the earliest of the request's own end, [maximumSearch], the element-age
  /// limit and the verified UTC and Earth rotation data, and the track says
  /// which. It refuses what [geometricPasses] refuses at the instant.
  Future<CatalogueObservation<SatelliteTrack>> track(
    CatalogueObservationRequest request,
    SatelliteOrbitInput orbit, {
    required Provenance identity,
  }) async {
    final DateTime from = request.instant.toUtc();
    return _answer(request, identity, () {
      // Refuses an unusable start before anything is said about an end.
      final Duration age = _prepare(request, orbit, from, from).elementAge;
      DateTime until = from.add(maximumSearch);
      SatelliteHorizon horizon = SatelliteHorizon.searchCap;
      void endBy(DateTime end, SatelliteHorizon limit) {
        if (!end.isBefore(until)) return;
        until = end;
        horizon = limit;
      }

      endBy(orbit.epoch.toUtc().add(age), SatelliteHorizon.elementAge);
      endBy(_coverage.qualifiedTimeWindow(from, until).endUtc, SatelliteHorizon.timeCoverage);
      // Last, so an end asked for exactly at a limit still names the limit.
      final DateTime? asked = request.until?.toUtc();
      if (asked != null) endBy(asked, SatelliteHorizon.requested);
      final _Geometry geometry = _prepare(request, orbit, from, until).geometry;
      return SatelliteTrack(
        fromUtc: from,
        untilUtc: until,
        horizon: horizon,
        passes: until.isAfter(from) ? _passes(geometry.look, from, until) : const <GeometricPass>[],
        observerKm: geometry.observerKm,
        positionKm: geometry.positionKm,
        look: geometry.look,
      );
    });
  }

  CatalogueObservation<T> _answer<T>(
    CatalogueObservationRequest request,
    Provenance identity,
    T Function() compute,
  ) {
    try {
      return CatalogueObservationComputed<T>(request, compute(), identity: identity);
    } on _Refused catch (refused) {
      final CatalogueUnsupportedCause? cause = refused.cause;
      if (cause != null) {
        return CatalogueObservationUnsupported<T>(
          request,
          cause: cause,
          reason: refused.reason,
          detail: refused.detail!,
          identity: identity,
        );
      }
      return CatalogueObservationNotComputed<T>(request, _retyped<T>(refused.outcome!));
    } on Sgp4Exception catch (error) {
      return CatalogueObservationUnsupported<T>(
        request,
        cause: error.failure == Sgp4Failure.decayed
            ? CatalogueUnsupportedCause.orbitDecayed
            : CatalogueUnsupportedCause.orbitSolutionRejected,
        detail: error.failure == Sgp4Failure.decayed
            ? 'This satellite has decayed by this time.'
            : 'These orbit elements cannot be used at this time.',
        identity: identity,
      );
    }
  }

  static AstronomyOutcome<T> _retyped<T>(AstronomyOutcome<Never> outcome) => switch (outcome) {
        AstronomyDateUnsupported<Never>(:final AstronomyCoverageLimit limit) => AstronomyDateUnsupported<T>(limit),
        AstronomyVerifiedHeightRequired<Never>() => AstronomyVerifiedHeightRequired<T>(),
        AstronomyFailure<Never>(:final AstronomyFailureKind kind, :final bool recoverable, :final Object? cause) =>
          AstronomyFailure<T>(kind, recoverable: recoverable, cause: cause),
        AstronomyComputed<Never>() => throw StateError('A refusal holds no value'),
      };

  static Sgp4Propagator _propagator(SatelliteMeanElements el, DateTime epoch) => Sgp4Propagator(
        epochUtc: epoch,
        meanMotionRevolutionsPerDay: el.meanMotionRevolutionsPerDay,
        eccentricity: el.eccentricity,
        inclinationDegrees: el.inclinationDegrees,
        ascendingNodeDegrees: el.ascendingNodeDegrees,
        argumentOfPericenterDegrees: el.argumentOfPericenterDegrees,
        meanAnomalyDegrees: el.meanAnomalyDegrees,
        bstar: el.bstar,
      );

  static const Duration provisionalPositionWindow = Duration(days: 2);

  /// Approximate positions for the sky map, its traces and object details.
  /// Pass predictions use the separate observing limits.
  SatelliteLook? Function(DateTime)? provisionalPosition(
      AstronomyObserverSite site, DateTime epoch, SatelliteMeanElements elements) {
    if (!site.hasValidCoordinates || epoch.isBefore(_anyEpoch)) return null;
    try {
      final Sgp4Propagator propagator = _propagator(elements, epoch);
      final _Geometry geometry = _observer(propagator, epoch, site, _height(propagator, site));
      return (DateTime instant) {
        final DateTime utc = instant.toUtc();
        final Duration offset = utc.difference(epoch);
        if (offset.abs() > provisionalPositionWindow || _coverage.topocentricTimeLimit(utc) != null) return null;
        try {
          if (propagator.meanPerigeeAltitudeKmAt(offset.inMicroseconds / Duration.microsecondsPerMinute) < 0) {
            return null;
          }
          final SatelliteLook p = geometry.look(utc);
          return p.altitude.isFinite && p.azimuth.isFinite && p.rangeKm.isFinite ? p : null;
        } on Sgp4Exception {
          return null;
        }
      };
    } on _Refused {
      return null;
    } on Sgp4Exception {
      return null;
    }
  }

  /// The WGS84 point directly beneath the same propagated orbit. This is
  /// independent of the observer and uses the approximation's time coverage.
  SatelliteGroundPoint? Function(DateTime)? provisionalGroundPoint(DateTime epoch, SatelliteMeanElements elements) {
    if (epoch.isBefore(_anyEpoch)) return null;
    try {
      final Sgp4Propagator propagator = _propagator(elements, epoch);
      return (DateTime instant) {
        final DateTime utc = instant.toUtc();
        final Duration offset = utc.difference(epoch);
        if (offset.abs() > provisionalPositionWindow || _coverage.topocentricTimeLimit(utc) != null) return null;
        try {
          if (propagator.meanPerigeeAltitudeKmAt(offset.inMicroseconds / Duration.microsecondsPerMinute) < 0) return null;
          final List<double> point = _earthFixedPosition(propagator, epoch, utc);
          if (point.any((double component) => !component.isFinite)) return null;
          const double a = 6378.137;
          const double f = 1 / 298.257223563;
          const double b = a * (1 - f);
          const double e2 = f * (2 - f);
          final double radius = math.sqrt(point[0] * point[0] + point[1] * point[1]);
          final double angle = math.atan2(point[2] * a, radius * b);
          final double sin = math.sin(angle);
          final double cos = math.cos(angle);
          final double latitude = math.atan2(point[2] + e2 * a * a / b * sin * sin * sin,
              radius - e2 * a * cos * cos * cos);
          final double sinLat = math.sin(latitude);
          final double cosLat = math.cos(latitude);
          final double height = radius * cosLat + point[2] * sinLat - a * math.sqrt(1 - e2 * sinLat * sinLat);
          if (height < 0) return null;
          return (latitude: latitude * 180 / math.pi, longitude: math.atan2(point[1], point[0]) * 180 / math.pi, heightKm: height);
        } on Sgp4Exception {
          return null;
        }
      };
    } on Sgp4Exception {
      return null;
    }
  }

  static List<double> _earthFixedPosition(Sgp4Propagator propagator, DateTime epoch, DateTime utc) {
    final List<double> teme = propagator.propagate(utc.difference(epoch).inMicroseconds / Duration.microsecondsPerMinute).positionKm;
    final double angle = greenwichMeanSiderealTime1982(2451545 + utc.difference(_j2000).inMicroseconds / Duration.microsecondsPerDay);
    final double c = math.cos(angle);
    final double s = math.sin(angle);
    return <double>[c * teme[0] + s * teme[1], -s * teme[0] + c * teme[1], teme[2]];
  }

  /// Every check for the interval from [from] to [to], cheapest first.
  _Prepared _prepare(CatalogueObservationRequest request, SatelliteOrbitInput orbit, DateTime from, DateTime to) {
    const _Refused rejected = _Refused.unsupported(CatalogueUnsupportedCause.orbitSolutionRejected,
        'This element set cannot be used.', CapabilityAbsenceReason.noOrbitSolution);
    if (orbit.source != source || orbit.schemaVersion != schemaVersion || orbit.epoch.isBefore(_anyEpoch)) {
      throw rejected;
    }
    final SatelliteMeanElements el = orbit.elements;
    final Sgp4Propagator propagator;
    try {
      propagator = _propagator(el, orbit.epoch);
    } on Sgp4Exception catch (error) {
      if (error.failure == Sgp4Failure.invalidElements) throw rejected;
      rethrow;
    }
    final SatelliteOrbitClass orbitClass = classOf(propagator);
    // A class limit comes first. The provisional limit needs the station's own
    // object and a solution that is for the station's NORAD number; the source
    // and schema were pinned above (celestrak-gp, schema 1, which fixes the GP
    // CSV columns and the SGP4 ephemeris type), so they are not asked again.
    final Duration? age = _elementAge[orbitClass] ??
        (orbit.solutionId.startsWith('$kIssNoradNumber@') ? _provisionalFor(orbit.objectId.value, orbitClass) : null);
    if (age == null) {
      throw const _Refused.unsupported(CatalogueUnsupportedCause.orbitAgeUnqualified,
          'How long these orbit elements stay good is not yet measured.', CapabilityAbsenceReason.notModelledYet);
    }
    if (from.difference(orbit.epoch).abs() > age || to.difference(orbit.epoch).abs() > age) {
      throw const _Refused.unsupported(
          CatalogueUnsupportedCause.orbitOutsideValidity, 'These orbit elements are too old for this date.');
    }
    final AstronomyObserverSite site = request.site;
    if (!site.hasValidCoordinates) {
      throw _Refused.notComputed(AstronomyFailure<Never>(AstronomyFailureKind.invalidInput,
          recoverable: false, cause: ArgumentError('Invalid site coordinates')));
    }
    final AstronomyCoverageLimit? limit = _coverage.topocentricTimeLimit(from) ?? _coverage.topocentricTimeLimit(to);
    if (limit != null) throw _Refused.notComputed(AstronomyDateUnsupported<Never>(limit));
    // Drag only lowers an orbit, so the two ends bound the interval. The
    // model's own decay error is not enough: it goes quiet again away from
    // perigee.
    for (final DateTime end in <DateTime>[from, to]) {
      final double minutes = end.difference(orbit.epoch).inMicroseconds / Duration.microsecondsPerMinute;
      if (propagator.meanPerigeeAltitudeKmAt(minutes) < 0) throw const Sgp4Exception(Sgp4Failure.decayed);
    }
    return (geometry: _observer(propagator, orbit.epoch, site, _height(propagator, site)), elementAge: age);
  }

  /// The site's WGS84 height in metres. A satellite is close enough that the
  /// assumed height is only allowed for high orbits.
  double _height(Sgp4Propagator propagator, AstronomyObserverSite site) {
    final AstronomyHeight? height = _coverage.effectiveHeight(site);
    if (height is VerifiedEllipsoidalHeight) return height.metres;
    if (height == null && site.verifiedHeight != null) {
      throw _Refused.notComputed(AstronomyFailure<Never>(AstronomyFailureKind.invalidInput,
          recoverable: false, cause: ArgumentError('The WGS84 height or its source is outside the qualified domain')));
    }
    final double nearest = propagator.perigeeAltitudeKm - assumedHeightSpanKm;
    if (height == null ||
        nearest <= 0 ||
        math.asin(math.min(1, assumedHeightSpanKm / nearest)) * 180 / math.pi > heightBudgetDegrees) {
      throw const _Refused.notComputed(AstronomyVerifiedHeightRequired<Never>());
    }
    return height.metres;
  }

  /// TEME to Earth fixed by Greenwich mean sidereal time with UT1 = UTC and no
  /// polar motion, then east, north and up at the WGS84 site.
  static _Geometry _observer(
    Sgp4Propagator propagator,
    DateTime epoch,
    AstronomyObserverSite site,
    double heightMetres,
  ) {
    final List<double> at = geodeticToBodyFixed(
      latitudeDegrees: site.latitudeDegrees,
      longitudeDegrees: site.longitudeDegrees,
      ellipsoidHeightMetres: heightMetres,
      equatorialRadiusKm: 6378.137,
      flattening: 1 / 298.257223563,
    );
    final double lat = site.latitudeDegrees * math.pi / 180;
    final double lon = site.longitudeDegrees * math.pi / 180;
    final double sinLat = math.sin(lat);
    final double cosLat = math.cos(lat);
    final double sinLon = math.sin(lon);
    final double cosLon = math.cos(lon);
    List<double> positionKm(DateTime utc) => _earthFixedPosition(propagator, epoch, utc);

    SatelliteLook look(DateTime utc) {
      final List<double> position = positionKm(utc);
      final double x = position[0] - at[0];
      final double y = position[1] - at[1];
      final double z = position[2] - at[2];
      final double east = -sinLon * x + cosLon * y;
      final double north = -sinLat * cosLon * x - sinLat * sinLon * y + cosLat * z;
      final double up = cosLat * cosLon * x + cosLat * sinLon * y + sinLat * z;
      final double range = math.sqrt(x * x + y * y + z * z);
      final double azimuth = math.atan2(east, north) * 180 / math.pi;
      return (
        altitude: math.asin((up / range).clamp(-1.0, 1.0)) * 180 / math.pi,
        azimuth: azimuth < 0 ? azimuth + 360 : azimuth,
        rangeKm: range,
      );
    }

    return (observerKm: at, positionKm: positionKm, look: look);
  }

  /// The altitude is monotonic between its turning points, so finding those
  /// first leaves at most one horizon crossing between neighbours. A pass
  /// shorter than the sweep step, or a short dip between two, is still found.
  static List<GeometricPass> _passes(SatelliteLook Function(DateTime) look, DateTime from, DateTime to) {
    final int span = to.difference(from).inMicroseconds;
    DateTime time(int offset) => from.add(Duration(microseconds: offset));
    double altitude(int offset) => look(time(offset)).altitude;

    final List<int> samples = <int>[for (int at = 0; at < span; at += _sweep.inMicroseconds) at, span];
    final List<double> values = <double>[for (final int at in samples) altitude(at)];
    // One sample beyond each end shows a turning point in the first or last step.
    samples
      ..insert(0, -_sweep.inMicroseconds)
      ..add(span + _sweep.inMicroseconds);
    values
      ..insert(0, altitude(samples.first))
      ..add(altitude(samples.last));

    final Set<int> turns = <int>{0, span};
    for (int i = 1; i < samples.length - 1; i++) {
      final bool high = values[i] > values[i - 1] && values[i] >= values[i + 1];
      final bool low = values[i] < values[i - 1] && values[i] <= values[i + 1];
      if (!high && !low) continue;
      final int left = math.max(0, samples[i - 1]);
      final int right = math.min(span, samples[i + 1]);
      if (right > left) turns.add(extremum(altitude, left, right, high ? 1 : -1));
    }
    final List<int> points = turns.toList()..sort();

    final List<GeometricPass> passes = <GeometricPass>[];
    int previous = points.first;
    final double first = altitude(previous);
    bool above = first > 0;
    int? rise;
    int best = previous;
    double bestAltitude = first;

    void close(int? set) {
      final SatelliteLook peak = look(time(best));
      passes.add(GeometricPass(
        riseUtc: rise == null ? null : time(rise),
        riseAzimuthDegrees: rise == null ? null : look(time(rise)).azimuth,
        peakUtc: time(best),
        peakAltitudeDegrees: peak.altitude,
        peakAzimuthDegrees: peak.azimuth,
        setUtc: set == null ? null : time(set),
        setAzimuthDegrees: set == null ? null : look(time(set)).azimuth,
      ));
    }

    for (final int point in points.skip(1)) {
      final double value = altitude(point);
      if (above != value > 0) {
        final int change = crossing(altitude, previous, point, aboveAtLeft: above);
        if (above) {
          close(change);
          above = false;
        } else {
          above = true;
          rise = change;
          best = change;
          bestAltitude = 0;
        }
      }
      if (above && value > bestAltitude) {
        best = point;
        bestAltitude = value;
      }
      previous = point;
    }
    if (above) close(null);
    return List<GeometricPass>.unmodifiable(passes);
  }

  /// Golden-section search for the offset between [left] and [right], in
  /// microseconds, where [value] is highest ([sense] 1) or lowest (-1), to a
  /// millisecond.
  static int extremum(double Function(int) value, int left, int right, int sense) {
    double a = left.toDouble();
    double b = right.toDouble();
    double c = b - _golden * (b - a);
    double d = a + _golden * (b - a);
    double fc = sense * value(c.round());
    double fd = sense * value(d.round());
    while (b - a > 1000) {
      if (fc > fd) {
        b = d;
        d = c;
        fd = fc;
        c = b - _golden * (b - a);
        fc = sense * value(c.round());
      } else {
        a = c;
        c = d;
        fc = fd;
        d = a + _golden * (b - a);
        fd = sense * value(d.round());
      }
    }
    return ((a + b) / 2).round();
  }

  /// Bisection of the one change of sign of [value] between the offsets [left]
  /// and [right], in microseconds, to a millisecond.
  static int crossing(double Function(int) value, int left, int right, {required bool aboveAtLeft}) {
    int a = left;
    int b = right;
    while (b - a > 1000) {
      final int middle = a + (b - a) ~/ 2;
      if ((value(middle) > 0) == aboveAtLeft) {
        a = middle;
      } else {
        b = middle;
      }
    }
    return a + (b - a) ~/ 2;
  }
}
