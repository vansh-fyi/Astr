import 'dart:math' as math;

import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../../core/engine/ephemeris/small_body_propagation.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../domain/identity/capability.dart';
import '../../domain/services/i_catalogue_observing.dart';

/// The conic classes that are qualified separately
/// (docs/small-body-qualification.md). Eccentricity from 0.95 to 1.05 is near
/// parabolic, above that hyperbolic.
enum SmallBodyClass { asteroid, comet, nearParabolic, hyperbolic }

typedef _Rejection = ({CatalogueUnsupportedCause cause, CapabilityAbsenceReason? reason, String detail});

/// The orbit that passed every gate, or the one reason it did not.
typedef _Qualified = ({
  HeliocentricTarget? target,
  _Rejection? rejection,
  AstronomyFailureKind? failure,
  bool recoverable,
  Object? cause,
});

/// Comet and asteroid operations over two-body motion, refused wherever that
/// motion was not measured to be good enough. A refused request has no
/// position and no rise or set.
final class SmallBodyObserving {
  SmallBodyObserving({
    required IHeliocentricObservingEphemeris ephemeris,
    Future<SpkType2> Function()? loadKernel,
  })  : _ephemeris = ephemeris,
        _loadKernel = loadKernel ?? BundledKernel.shared;

  final IHeliocentricObservingEphemeris _ephemeris;
  final Future<SpkType2> Function() _loadKernel;

  /// The only solution provider and element schema the model accepts.
  static const String source = 'jpl-sbdb';
  static const int schemaVersion = 1;

  /// The product's direction bar (D-02).
  static const double directionErrorDegrees = 0.5;

  /// Days either side of the element epoch that each class covers. Measured;
  /// see the qualification record before changing one.
  static const Map<SmallBodyClass, int> windowDays = <SmallBodyClass, int>{
    SmallBodyClass.asteroid: 365,
    SmallBodyClass.comet: 365,
    SmallBodyClass.nearParabolic: 365,
    SmallBodyClass.hyperbolic: 365,
  };

  /// The step of a visibility trajectory (D-12, D-14), a proposal: fine enough that a rise or set is
  /// located within a few minutes, and bounded so that one night is at most a few hundred sightings.
  static const Duration trajectoryStep = Duration(minutes: 5);

  /// The longest interval one trajectory covers, a proposal that bounds the work to
  /// `trajectoryMaximum / trajectoryStep + 1` sightings: more than the 24-hour frame of any night.
  static const Duration trajectoryMaximum = Duration(hours: 36);

  static const int _maximumConditionCode = 5;
  static const int _minimumArcDays = 30;
  static const double _minimumPerihelionAu = 0.1;
  static const double _earthApproachAu = 0.1;
  static const double _jupiterApproachAu = 1;
  static const double _maximumHgPhaseDegrees = 120;
  static final DateTime _j2000 = DateTime.utc(2000, 1, 1, 12);

  static SmallBodyClass classOf(SmallBodyOrbitInput orbit) {
    final double e = orbit.elements.eccentricity;
    if (e > 1.05) return SmallBodyClass.hyperbolic;
    if (e >= 0.95) return SmallBodyClass.nearParabolic;
    return orbit.kind == SmallBodyKind.comet ? SmallBodyClass.comet : SmallBodyClass.asteroid;
  }

  Future<CatalogueObservation<CelestialPosition>> position(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput orbit, {
    required String name,
    required Provenance identity,
  }) =>
      _sighted(request, orbit, identity, (AstronomyHeliocentricSighting seen, AstronomyProvenance provenance) {
        return CatalogueObservationComputed<CelestialPosition>(
          request,
          CelestialPosition(
            name: name,
            time: request.instant,
            altitude: seen.altitudeDegrees,
            azimuth: seen.azimuthDegrees,
            distance: seen.rangeKm / kilometresPerAu,
            // Unknown here: a brightness is only ever given as an estimate.
            magnitude: double.nan,
            provenance: provenance,
          ),
          identity: identity,
          astronomy: provenance,
        );
      });

  Future<CatalogueObservation<DailyAstronomyEvents>> dailyEvents(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput orbit, {
    required Provenance identity,
  }) async {
    final (DateTime from, DateTime to) = _civilDay(request);
    final _Qualified qualified = await _qualify(orbit, from, to);
    if (qualified.target == null) return _refused<DailyAstronomyEvents>(request, qualified, identity);
    final AstronomyOutcome<DailyAstronomyEvents> outcome = await _ephemeris.heliocentricDailyEvents(
      target: qualified.target!,
      instant: request.instant,
      site: request.site,
      directionErrorDegrees: directionErrorDegrees,
    );
    return outcome is AstronomyComputed<DailyAstronomyEvents>
        ? CatalogueObservationComputed<DailyAstronomyEvents>(request, outcome.value,
            identity: identity, astronomy: outcome.provenance)
        : CatalogueObservationNotComputed<DailyAstronomyEvents>(request, outcome);
  }

  /// The solution's own limits as one interval, and the class whose window set them: the days either
  /// side of the element epoch that the class covers (see [windowDays]) cut by the source's stated
  /// limits. A request is qualified only inside it, so a caller can show or check what a trajectory
  /// stands on. The interval is empty (start after end) when the stated limits leave no date.
  static ({DateTime start, DateTime end, SmallBodyClass scope}) validityOf(SmallBodyOrbitInput orbit) {
    final SmallBodyClass scope = classOf(orbit);
    final Duration reach = Duration(days: windowDays[scope] ?? 0);
    DateTime start = orbit.epoch.toUtc().subtract(reach);
    DateTime end = orbit.epoch.toUtc().add(reach);
    final DateTime? notBefore = orbit.notValidBefore;
    final DateTime? notAfter = orbit.notValidAfter;
    if (notBefore != null && notBefore.isAfter(start)) start = notBefore.toUtc();
    if (notAfter != null && notAfter.isBefore(end)) end = notAfter.toUtc();
    return (start: start, end: end, scope: scope);
  }

  /// Geometric altitude every [trajectoryStep] from [CatalogueObservationRequest.instant], with the last
  /// sample exactly at [CatalogueObservationRequest.until] (D-12, D-14). The orbit is qualified once for
  /// the whole interval at the same gate as every other operation, so an interval that leaves the
  /// solution's validity, the site's limits or the kernel's is refused whole: it is never shortened,
  /// extrapolated or partly filled, and one sample that cannot be computed fails the trajectory. No
  /// orbit is read or fetched here and each sample is one [IHeliocentricObservingEphemeris.heliocentricSighting].
  Future<CatalogueObservation<AstronomyTrajectory>> altitudeTrajectory(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput orbit, {
    required Provenance identity,
  }) async {
    final DateTime? until = request.until;
    if (until == null || until.difference(request.instant) > trajectoryMaximum) {
      return CatalogueObservationUnsupported<AstronomyTrajectory>(
        request,
        cause: CatalogueUnsupportedCause.operationNotOffered,
        detail: until == null
            ? 'A trajectory needs an end.'
            : 'A trajectory covers at most ${trajectoryMaximum.inHours} hours.',
        identity: identity,
      );
    }
    final DateTime from = request.instant.toUtc();
    final DateTime to = until.toUtc();
    final _Qualified qualified = await _qualify(orbit, from, to);
    if (qualified.target == null) return _refused<AstronomyTrajectory>(request, qualified, identity);
    final HeliocentricTarget target = qualified.target!;
    final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
    AstronomyProvenance? provenance;
    for (DateTime at = from;; at = at.add(trajectoryStep)) {
      if (!at.isBefore(to)) at = to;
      final AstronomyOutcome<AstronomyHeliocentricSighting> outcome =
          await _ephemeris.heliocentricSighting(target: target, instant: at, site: request.site);
      switch (outcome) {
        case AstronomyComputed<AstronomyHeliocentricSighting>(
            :final AstronomyHeliocentricSighting value,
            provenance: final AstronomyProvenance used,
          ):
          if (!value.altitudeDegrees.isFinite) {
            return CatalogueObservationNotComputed<AstronomyTrajectory>(
              request,
              AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation,
                  recoverable: false, cause: StateError('A sample altitude was not a finite number')),
            );
          }
          provenance ??= used;
          samples.add((utc: at, altitudeDegrees: value.altitudeDegrees));
        case AstronomyDateUnsupported<AstronomyHeliocentricSighting>(:final AstronomyCoverageLimit limit):
          return CatalogueObservationNotComputed<AstronomyTrajectory>(request, AstronomyDateUnsupported<AstronomyTrajectory>(limit));
        case AstronomyVerifiedHeightRequired<AstronomyHeliocentricSighting>():
          return CatalogueObservationNotComputed<AstronomyTrajectory>(request, const AstronomyVerifiedHeightRequired<AstronomyTrajectory>());
        case AstronomyFailure<AstronomyHeliocentricSighting>(
            :final AstronomyFailureKind kind,
            :final bool recoverable,
            :final Object? cause,
          ):
          return CatalogueObservationNotComputed<AstronomyTrajectory>(
              request, AstronomyFailure<AstronomyTrajectory>(kind, recoverable: recoverable, cause: cause));
      }
      if (!at.isBefore(to)) break;
    }
    return CatalogueObservationComputed<AstronomyTrajectory>(
      request,
      AstronomyTrajectory(startUtc: from, endUtc: to, step: trajectoryStep, samples: samples),
      identity: identity,
      astronomy: provenance,
    );
  }

  /// JPL's brightness law for the solution, at the computed distances. It is
  /// unknown when the source states no parameters for this kind of body.
  Future<CatalogueObservation<EstimatedMagnitude>> estimatedMagnitude(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput orbit, {
    required Provenance identity,
  }) =>
      _sighted(request, orbit, identity, (AstronomyHeliocentricSighting seen, AstronomyProvenance provenance) {
        final EstimatedMagnitude? estimate = _magnitude(
          orbit,
          seen.targetSunKm / kilometresPerAu,
          seen.rangeKm / kilometresPerAu,
          seen.observerSunKm / kilometresPerAu,
        );
        return estimate == null
            ? CatalogueObservationUnsupported<EstimatedMagnitude>(
                request,
                cause: CatalogueUnsupportedCause.operationNotOffered,
                reason: CapabilityAbsenceReason.noPhotometry,
                detail: 'JPL states no brightness model that covers this view.',
                identity: identity,
              )
            : CatalogueObservationComputed<EstimatedMagnitude>(request, estimate,
                identity: identity, astronomy: provenance);
      });

  static EstimatedMagnitude? _magnitude(SmallBodyOrbitInput orbit, double sunAu, double rangeAu, double observerAu) {
    final SmallBodyPhotometry? law = orbit.photometry;
    final double distances = 5 * _log10(sunAu * rangeAu);
    switch (law) {
      case AsteroidPhotometry(:final double absoluteMagnitude, :final double slope)
          when orbit.kind == SmallBodyKind.asteroid:
        final double phase = math.acos(
            ((sunAu * sunAu + rangeAu * rangeAu - observerAu * observerAu) / (2 * sunAu * rangeAu)).clamp(-1.0, 1.0));
        if (phase * 180 / math.pi > _maximumHgPhaseDegrees) return null;
        final double half = math.tan(phase / 2);
        final double phi1 = math.exp(-3.33 * math.pow(half, 0.63));
        final double phi2 = math.exp(-1.87 * math.pow(half, 1.22));
        final double value = absoluteMagnitude + distances - 2.5 * _log10((1 - slope) * phi1 + slope * phi2);
        return value.isFinite ? EstimatedMagnitude(value: value, model: 'Estimate from JPL H and G') : null;
      case CometPhotometry(:final double totalMagnitude, :final double slope) when orbit.kind == SmallBodyKind.comet:
        final double value = totalMagnitude + 5 * _log10(rangeAu) + slope * _log10(sunAu);
        return value.isFinite ? EstimatedMagnitude(value: value, model: 'Estimate from JPL M1 and K1') : null;
      case AsteroidPhotometry() || CometPhotometry() || null:
        return null;
    }
  }

  static double _log10(double value) => math.log(value) / math.ln10;

  Future<CatalogueObservation<T>> _sighted<T>(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput orbit,
    Provenance identity,
    CatalogueObservation<T> Function(AstronomyHeliocentricSighting, AstronomyProvenance) computed,
  ) async {
    final _Qualified qualified = await _qualify(orbit, request.instant, request.instant);
    if (qualified.target == null) return _refused<T>(request, qualified, identity);
    final AstronomyOutcome<AstronomyHeliocentricSighting> outcome = await _ephemeris.heliocentricSighting(
      target: qualified.target!,
      instant: request.instant,
      site: request.site,
    );
    return switch (outcome) {
      AstronomyComputed<AstronomyHeliocentricSighting>(
        :final AstronomyHeliocentricSighting value,
        :final AstronomyProvenance provenance,
      ) =>
        computed(value, provenance),
      AstronomyDateUnsupported<AstronomyHeliocentricSighting>(:final AstronomyCoverageLimit limit) =>
        CatalogueObservationNotComputed<T>(request, AstronomyDateUnsupported<T>(limit)),
      AstronomyVerifiedHeightRequired<AstronomyHeliocentricSighting>() =>
        CatalogueObservationNotComputed<T>(request, AstronomyVerifiedHeightRequired<T>()),
      AstronomyFailure<AstronomyHeliocentricSighting>(
        :final AstronomyFailureKind kind,
        :final bool recoverable,
        :final Object? cause,
      ) =>
        CatalogueObservationNotComputed<T>(request, AstronomyFailure<T>(kind, recoverable: recoverable, cause: cause)),
    };
  }

  static CatalogueObservation<T> _refused<T>(
    CatalogueObservationRequest request,
    _Qualified qualified,
    Provenance identity,
  ) {
    final _Rejection? rejection = qualified.rejection;
    if (rejection == null) {
      return CatalogueObservationNotComputed<T>(
        request,
        AstronomyFailure<T>(qualified.failure!, recoverable: qualified.recoverable, cause: qualified.cause),
      );
    }
    return CatalogueObservationUnsupported<T>(
      request,
      cause: rejection.cause,
      reason: rejection.reason,
      detail: rejection.detail,
      identity: identity,
    );
  }

  /// The observer's civil day that holds the instant, as the events use it. An
  /// unknown zone is left for the ephemeris to refuse.
  static (DateTime, DateTime) _civilDay(CatalogueObservationRequest request) {
    try {
      final tz.Location zone = tz.getLocation(request.site.timeZoneId);
      final tz.TZDateTime local = tz.TZDateTime.from(request.instant, zone);
      return (
        tz.TZDateTime(zone, local.year, local.month, local.day).toUtc(),
        tz.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc(),
      );
    } on tz.LocationNotFoundException {
      return (request.instant, request.instant);
    }
  }

  static _Qualified _no(CatalogueUnsupportedCause cause, String detail, [CapabilityAbsenceReason? reason]) => (
        target: null,
        rejection: (cause: cause, reason: reason, detail: detail),
        failure: null,
        recoverable: false,
        cause: null,
      );

  static _Qualified _failed(AstronomyFailureKind kind, Object cause, {bool recoverable = false}) =>
      (target: null, rejection: null, failure: kind, recoverable: recoverable, cause: cause);

  /// Every gate for the interval from [from] to [to], cheapest first.
  Future<_Qualified> _qualify(SmallBodyOrbitInput orbit, DateTime from, DateTime to) async {
    final ConicElements el = orbit.elements;
    final int? code = orbit.conditionCode;
    final SmallBodyPropagator propagator;
    try {
      if (orbit.source != source || orbit.schemaVersion != schemaVersion || (code != null && (code < 0 || code > 9))) {
        throw ArgumentError('Unknown solution source, schema or condition code');
      }
      propagator = SmallBodyPropagator(
        perihelionDistanceAu: el.perihelionDistanceAu,
        eccentricity: el.eccentricity,
        inclinationDegrees: el.inclinationDegrees,
        ascendingNodeDegrees: el.ascendingNodeDegrees,
        argumentOfPerihelionDegrees: el.argumentOfPerihelionDegrees,
        perihelionTdbSeconds: (el.perihelionTimeJdTdb - 2451545) * Duration.secondsPerDay,
      );
    } on Object {
      return _no(CatalogueUnsupportedCause.orbitSolutionRejected, 'This orbit solution cannot be used.',
          CapabilityAbsenceReason.noOrbitSolution);
    }
    if (el.perihelionDistanceAu < _minimumPerihelionAu) {
      return _no(CatalogueUnsupportedCause.orbitOutsideModel, 'This orbit passes too close to the Sun to predict.');
    }
    final bool wellDetermined = code != null
        ? code <= _maximumConditionCode
        : (orbit.dataArcDays != null && orbit.dataArcDays! >= _minimumArcDays);
    if (!wellDetermined) {
      return _no(CatalogueUnsupportedCause.orbitQualityInsufficient, 'The orbit is not known well enough.');
    }
    final int? days = windowDays[classOf(orbit)];
    final double epoch = _seconds(orbit.epoch);
    final double start = _seconds(from);
    final double end = _seconds(to);
    final double reach = (days ?? -1) * Duration.secondsPerDay.toDouble();
    if ((start - epoch).abs() > reach || (end - epoch).abs() > reach) {
      return _no(CatalogueUnsupportedCause.orbitOutsideValidity, 'The orbit is too far from this date.');
    }
    final DateTime? notBefore = orbit.notValidBefore;
    final DateTime? notAfter = orbit.notValidAfter;
    if ((notBefore != null && from.isBefore(notBefore)) || (notAfter != null && to.isAfter(notAfter))) {
      return _no(CatalogueUnsupportedCause.orbitOutsideValidity, 'JPL does not state this orbit for this date.');
    }
    List<double> target(double tdb) => propagator.stateAt(tdb).positionKm;
    final SpkType2 kernel;
    try {
      kernel = await _loadKernel();
    } catch (error) {
      return _failed(AstronomyFailureKind.kernelLoad, error,
          recoverable: error is! FormatException && error is! UnsupportedError);
    }
    try {
      final double low = math.min(epoch, start);
      final double high = math.max(epoch, end);
      // A day is short against the time any body stays inside these spheres.
      for (double at = low;; at += Duration.secondsPerDay) {
        final double tdb = math.min(at, high);
        final List<double> sun = kernel.state(10, 0, tdb);
        final List<double> offset = target(tdb);
        final List<double> here = List<double>.generate(3, (int i) => sun[i] + offset[i]);
        if (_within(here, kernel.state(399, 0, tdb), _earthApproachAu) ||
            _within(here, kernel.state(5, 0, tdb), _jupiterApproachAu)) {
          return _no(CatalogueUnsupportedCause.orbitOutsideModel,
              'A close approach to the Earth or Jupiter changes this orbit.');
        }
        if (tdb >= high) break;
      }
    } catch (error) {
      return _failed(AstronomyFailureKind.calculation, error);
    }
    return (target: target, rejection: null, failure: null, recoverable: false, cause: null);
  }

  /// Seconds from J2000. The minute or so between UTC and TDB does not matter
  /// against windows counted in days.
  static double _seconds(DateTime at) => at.difference(_j2000).inMicroseconds / 1e6;

  static bool _within(List<double> a, List<double> b, double au) {
    double sum = 0;
    for (int i = 0; i < 3; i++) {
      sum += (a[i] - b[i]) * (a[i] - b[i]);
    }
    return sum < au * au * kilometresPerAu * kilometresPerAu;
  }
}
