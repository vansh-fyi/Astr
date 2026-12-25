// The one geometry input adapter of the Objects visibility (D-12, D-14, D-15;
// docs/planets-sky.mdx, "Sky samples for visibility" and "Altitude curves").
// It asks the qualified observing service for an object's altitude over one
// selected night and hands back typed samples with the basis they stand on, or
// the typed reason there are none. It scores nothing and owns no clock.
import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/fixed_sky_astrometry.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../repositories/orbit_solution_repository.dart';
import 'small_body_observing.dart';

/// Which qualified operation produced a trajectory. The scorer reads it as evidence: a stored direction,
/// a catalogue record with measured motion, a JPL solar-system body and a validity-bound orbit are
/// different claims.
enum CatalogueTrajectoryMethod {
  /// [IQualifiedObservingEphemeris.fixedTrajectory]: a stored J2000 direction.
  fixedTrajectory,

  /// [IFixedSkyObservingEphemeris.fixedSkyTrajectory]: a record with an epoch and proper motion.
  fixedSkyTrajectory,

  /// [IQualifiedObservingEphemeris.altitudeTrajectory]: a supported JPL solar-system body.
  altitudeTrajectory,

  /// [SmallBodyObserving.altitudeTrajectory]: a comet or asteroid inside one orbit solution's validity.
  smallBodySampling,
}

/// The orbit solution a small-body trajectory stands on, kept so a reader can see what it was computed
/// from and where that stops (D-14).
final class CatalogueOrbitBasis extends Equatable {
  const CatalogueOrbitBasis({
    required this.source,
    required this.schemaVersion,
    required this.solutionId,
    required this.epoch,
    required this.fetchedAt,
    required this.validFrom,
    required this.validUntil,
    required this.familyScope,
  });

  /// The provider and element schema the model accepts (`jpl-sbdb`, 1).
  final String source;
  final int schemaVersion;

  /// The provider's own identifier of the solution.
  final String solutionId;
  final DateTime epoch;
  final DateTime fetchedAt;

  /// The solution's validity as one interval: the days either side of its epoch that its class covers,
  /// cut by the limits the source states ([SmallBodyObserving.validityOf]).
  final DateTime validFrom;
  final DateTime validUntil;

  /// The conic class whose window set the validity.
  final SmallBodyClass familyScope;

  @override
  List<Object?> get props =>
      <Object?>[source, schemaVersion, solutionId, epoch, fetchedAt, validFrom, validUntil, familyScope];
}

/// An object's altitude over the selected night, as the qualified service returned it, with the site, the
/// height authority and the interval it was asked for. Samples are read exactly: this type interpolates
/// nothing and extends nothing.
final class CatalogueTrajectory extends Equatable {
  CatalogueTrajectory({
    required this.objectId,
    required this.method,
    required this.site,
    required this.height,
    required this.startUtc,
    required this.endUtc,
    required this.step,
    required Iterable<AstronomyAltitudeSample> samples,
    this.astronomy,
    this.orbit,
  }) : samples = List<AstronomyAltitudeSample>.unmodifiable(samples);

  final ObjectId objectId;
  final CatalogueTrajectoryMethod method;

  /// The observer the trajectory was computed for.
  final AstronomyObserverSite site;

  /// The effective WGS84 height and its source for [site] ([JplOperationCoverage.effectiveHeight]), null
  /// when the site has none the engine accepts.
  final AstronomyHeight? height;

  /// The interval asked for, UTC: the selected night. The first sample is at [startUtc] and the last
  /// exactly at [endUtc].
  final DateTime startUtc;
  final DateTime endUtc;

  /// The spacing of the samples: 15 minutes for an engine curve, five for a small body. Every sample is
  /// one [step] after the previous one, except that the last may follow it more closely.
  final Duration step;

  final List<AstronomyAltitudeSample> samples;

  /// The engine's scientific inputs for the computation.
  final AstronomyProvenance? astronomy;

  /// The orbit solution, for a small body; null for every other method.
  final CatalogueOrbitBasis? orbit;

  /// Whether this is the trajectory of [forSite] over exactly [start] through [end].
  bool answers({required AstronomyObserverSite forSite, required DateTime start, required DateTime end}) =>
      site == forSite && startUtc == start.toUtc() && endUtc == end.toUtc();

  /// The altitude of the sample at exactly [utc], or null: a time between samples is not read from a
  /// neighbour.
  double? altitudeAt(DateTime utc) {
    final DateTime t = utc.toUtc();
    for (final AstronomyAltitudeSample s in samples) {
      if (s.utc.isAtSameMomentAs(t)) return s.altitudeDegrees;
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[
        objectId,
        method,
        site,
        height,
        startUtc,
        endUtc,
        step,
        samples,
        orbit,
      ];
}

/// Asks for an orbit solution by one exact identifier, as [OrbitSolutionRepository.resolveExact].
typedef ExactOrbitResolver = Future<OrbitLookup> Function(NamespacedAlias alias, {bool Function()? inputsCurrent});

/// Requests qualified visibility trajectories for the four geometry sources of the catalogue and
/// validates what comes back before it is exposed (T-18-16).
///
/// The production composition reads each family through the one operation that qualifies it, and no
/// other: a stored J2000 direction through `fixedTrajectory`, a record with proper motion through
/// `fixedSkyTrajectory`, a JPL solar-system body through the typed service's `altitudeTrajectory`, and a
/// comet or asteroid through [SmallBodyObserving.altitudeTrajectory] under one orbit solution. A satellite
/// and every object with no model answer with the typed limitation the service already uses.
final class CatalogueVisibilityTrajectories {
  const CatalogueVisibilityTrajectories({
    required IQualifiedObservingEphemeris ephemeris,
    required ICatalogueObserving observing,
    IFixedSkyObservingEphemeris? fixedSky,
    ExactOrbitResolver? resolveOrbit,
  })  : _ephemeris = ephemeris,
        _observing = observing,
        _fixedSky = fixedSky,
        _resolveOrbit = resolveOrbit;

  final IQualifiedObservingEphemeris _ephemeris;
  final ICatalogueObserving _observing;
  final IFixedSkyObservingEphemeris? _fixedSky;
  final ExactOrbitResolver? _resolveOrbit;

  static const Provenance _identity = Provenance(provider: 'astr-visibility-trajectories', schemaVersion: 1);

  /// The engine's step for an altitude curve ([IQualifiedObservingEphemeris.fixedTrajectory] and the
  /// other qualified curves sample every 15 minutes).
  static const Duration engineStep = Duration(minutes: 15);

  /// A stored J2000 direction, [ra] and [dec] in degrees, over [start] through [end].
  Future<CatalogueObservation<CatalogueTrajectory>> fixedDirection({
    required ObjectId objectId,
    required double ra,
    required double dec,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
  }) async {
    final CatalogueObservationRequest request = _request(objectId, site, start, end);
    final AstronomyOutcome<AstronomyTrajectory> outcome = await _guard(
      () => _ephemeris.fixedTrajectory(ra: ra, dec: dec, start: start, end: end, site: site),
    );
    return _from(request, outcome, CatalogueTrajectoryMethod.fixedTrajectory, engineStep);
  }

  /// A catalogue record with an epoch and measured motion, over [start] through [end].
  Future<CatalogueObservation<CatalogueTrajectory>> fixedSkyRecord({
    required ObjectId objectId,
    required FixedSkyInput input,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
  }) async {
    final CatalogueObservationRequest request = _request(objectId, site, start, end);
    final IFixedSkyObservingEphemeris? fixedSky = _fixedSky;
    if (fixedSky == null) {
      return CatalogueObservationUnsupported<CatalogueTrajectory>(
        request,
        cause: CatalogueUnsupportedCause.operationNotOffered,
        reason: CapabilityAbsenceReason.notModelledYet,
        detail: 'No qualified fixed-sky service with proper motion is available.',
        identity: _identity,
      );
    }
    final AstronomyOutcome<AstronomyTrajectory> outcome = await _guard(
      () => fixedSky.fixedSkyTrajectory(input: input, start: start, end: end, site: site),
    );
    return _from(request, outcome, CatalogueTrajectoryMethod.fixedSkyTrajectory, engineStep);
  }

  /// A solar-system body, or any object the typed service answers for by identity: the named planetary
  /// bodies are computed, and a moon, a satellite or an object with no model answers with its typed
  /// limitation. [orbit] is for the orbit families that already hold their solution; a small body that
  /// still needs one goes through [smallBody].
  Future<CatalogueObservation<CatalogueTrajectory>> bodyOrService({
    required ObjectId objectId,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
    OrbitInput? orbit,
  }) async {
    if (orbit != null && orbit.objectId != objectId) {
      return _rejected(_request(objectId, site, start, end), 'The orbit solution belongs to another object.');
    }
    return _serviced(_request(objectId, site, start, end, orbit: orbit), orbit is SmallBodyOrbitInput ? orbit : null);
  }

  /// A comet or asteroid from one exact provider identifier. The orbit solution is read once for this
  /// request (never per sample, per night or per unselected result) and its provider, schema, solution
  /// ID, validity and family scope are kept on the trajectory. Returns null when the caller's
  /// [inputsCurrent] turned false while the solution was read: the answer is dropped, not written.
  Future<CatalogueObservation<CatalogueTrajectory>?> smallBody({
    required ObjectId objectId,
    required NamespacedAlias alias,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
    bool Function()? inputsCurrent,
  }) async {
    final CatalogueObservationRequest bare = _request(objectId, site, start, end);
    final ExactOrbitResolver? resolve = _resolveOrbit;
    if (resolve == null) {
      return CatalogueObservationUnsupported<CatalogueTrajectory>(
        bare,
        cause: CatalogueUnsupportedCause.orbitSolutionMissing,
        reason: CapabilityAbsenceReason.noOrbitSolution,
        detail: 'No orbit source is available for this object.',
        identity: _identity,
      );
    }
    final OrbitLookup lookup = await resolve(alias, inputsCurrent: inputsCurrent);
    switch (lookup) {
      case OrbitLookupSuperseded():
        return null;
      case OrbitIdentityUnresolved():
        return CatalogueObservationUnsupported<CatalogueTrajectory>(
          bare,
          cause: CatalogueUnsupportedCause.orbitSolutionMissing,
          reason: CapabilityAbsenceReason.noOrbitSolution,
          detail: 'The identifier does not name one object.',
          identity: _identity,
        );
      case OrbitSolutionUnavailable(:final DateTime? decayedOn):
        return CatalogueObservationUnsupported<CatalogueTrajectory>(
          bare,
          cause: decayedOn == null
              ? CatalogueUnsupportedCause.orbitSolutionMissing
              : CatalogueUnsupportedCause.orbitDecayed,
          reason: CapabilityAbsenceReason.noOrbitSolution,
          detail: 'No orbit solution is available for this object.',
          identity: _identity,
        );
      case OrbitSolutionFound(:final OrbitInput input, objectId: final ObjectId solutionObject):
        // The solution must be this object's own, and a small body's.
        if (solutionObject != objectId || input is! SmallBodyOrbitInput || input.objectId != objectId) {
          return _rejected(bare, 'The orbit solution belongs to another object or family.');
        }
        final CatalogueObservationRequest request = _request(objectId, site, start, end, orbit: input);
        return _serviced(request, input);
    }
  }

  CatalogueObservationRequest _request(
    ObjectId objectId,
    AstronomyObserverSite site,
    DateTime start,
    DateTime end, {
    OrbitInput? orbit,
  }) =>
      CatalogueObservationRequest(objectId: objectId, site: site, instant: start.toUtc(), until: end.toUtc(), orbit: orbit);

  Future<CatalogueObservation<CatalogueTrajectory>> _serviced(
    CatalogueObservationRequest request,
    SmallBodyOrbitInput? small,
  ) async {
    CatalogueObservation<AstronomyTrajectory> answer;
    try {
      answer = await _observing.altitudeTrajectory(request);
    } on Object catch (error) {
      return CatalogueObservationNotComputed<CatalogueTrajectory>(
        request,
        AstronomyFailure<CatalogueTrajectory>(AstronomyFailureKind.calculation, recoverable: false, cause: error),
      );
    }
    switch (answer) {
      case CatalogueObservationComputed<AstronomyTrajectory>(
          :final AstronomyTrajectory value,
          :final AstronomyProvenance? astronomy,
        ):
        return _checked(
          request,
          value,
          small == null ? CatalogueTrajectoryMethod.altitudeTrajectory : CatalogueTrajectoryMethod.smallBodySampling,
          value.step,
          astronomy,
          small,
        );
      case CatalogueObservationUnsupported<AstronomyTrajectory>():
        return CatalogueObservationUnsupported<CatalogueTrajectory>(
          request,
          cause: answer.cause,
          reason: answer.reason,
          detail: answer.detail,
          identity: answer.identity,
        );
      case CatalogueObservationNotComputed<AstronomyTrajectory>(:final AstronomyOutcome<AstronomyTrajectory> outcome):
        return CatalogueObservationNotComputed<CatalogueTrajectory>(request, _retyped(outcome));
      case CatalogueObservationUnidentified<AstronomyTrajectory>(:final CatalogLookup lookup):
        return CatalogueObservationUnidentified<CatalogueTrajectory>(request, lookup);
    }
  }

  CatalogueObservation<CatalogueTrajectory> _from(
    CatalogueObservationRequest request,
    AstronomyOutcome<AstronomyTrajectory> outcome,
    CatalogueTrajectoryMethod method,
    Duration step,
  ) {
    switch (outcome) {
      case AstronomyComputed<AstronomyTrajectory>(:final AstronomyTrajectory value, :final AstronomyProvenance provenance):
        return _checked(request, value, method, value.step, provenance, null, expectedStep: step);
      case AstronomyDateUnsupported<AstronomyTrajectory>() ||
            AstronomyVerifiedHeightRequired<AstronomyTrajectory>() ||
            AstronomyFailure<AstronomyTrajectory>():
        return CatalogueObservationNotComputed<CatalogueTrajectory>(request, _retyped(outcome));
    }
  }

  /// Validates a computed trajectory against what was asked before it is exposed: the interval, the
  /// spacing, the order, finite numbers, the site the engine names and, for a small body, that the whole
  /// interval lies inside the orbit solution's validity. Anything else is a calculation failure, never a
  /// partial or a wrong-night answer (T-18-16).
  CatalogueObservation<CatalogueTrajectory> _checked(
    CatalogueObservationRequest request,
    AstronomyTrajectory trajectory,
    CatalogueTrajectoryMethod method,
    Duration step,
    AstronomyProvenance? astronomy,
    SmallBodyOrbitInput? small, {
    Duration? expectedStep,
  }) {
    final String? problem = _problem(request, trajectory, astronomy, small, expectedStep);
    if (problem != null) {
      return CatalogueObservationNotComputed<CatalogueTrajectory>(
        request,
        AstronomyFailure<CatalogueTrajectory>(AstronomyFailureKind.calculation,
            recoverable: false, cause: StateError(problem)),
      );
    }
    CatalogueOrbitBasis? basis;
    if (small != null) {
      final ({DateTime start, DateTime end, SmallBodyClass scope}) validity = SmallBodyObserving.validityOf(small);
      basis = CatalogueOrbitBasis(
        source: small.source,
        schemaVersion: small.schemaVersion,
        solutionId: small.solutionId,
        epoch: small.epoch.toUtc(),
        fetchedAt: small.fetchedAt.toUtc(),
        validFrom: validity.start,
        validUntil: validity.end,
        familyScope: validity.scope,
      );
    }
    return CatalogueObservationComputed<CatalogueTrajectory>(
      request,
      CatalogueTrajectory(
        objectId: request.objectId,
        method: method,
        site: request.site,
        height: const JplOperationCoverage().effectiveHeight(request.site),
        startUtc: trajectory.startUtc,
        endUtc: trajectory.endUtc,
        step: step,
        samples: trajectory.samples,
        astronomy: astronomy,
        orbit: basis,
      ),
      identity: _identity,
      astronomy: astronomy,
    );
  }

  static String? _problem(
    CatalogueObservationRequest request,
    AstronomyTrajectory trajectory,
    AstronomyProvenance? astronomy,
    SmallBodyOrbitInput? small,
    Duration? expectedStep,
  ) {
    final DateTime start = request.instant.toUtc();
    final DateTime end = request.until!.toUtc();
    if (trajectory.startUtc != start || trajectory.endUtc != end) return 'The trajectory is not for the requested night.';
    if (astronomy?.site != null && astronomy!.site != request.site) return 'The trajectory is for another site.';
    if (expectedStep != null && trajectory.step != expectedStep) return 'The trajectory step is not the qualified one.';
    if (trajectory.step <= Duration.zero) return 'The trajectory has no step.';
    final List<AstronomyAltitudeSample> samples = trajectory.samples;
    if (samples.isEmpty || samples.first.utc != start || samples.last.utc != end) {
      return 'The trajectory does not cover the whole night.';
    }
    for (int i = 0; i < samples.length; i++) {
      final AstronomyAltitudeSample s = samples[i];
      if (!s.utc.isUtc || !s.altitudeDegrees.isFinite || s.altitudeDegrees.abs() > 90) {
        return 'A trajectory sample is not a UTC time with an altitude in range.';
      }
      if (i > 0) {
        final Duration gap = s.utc.difference(samples[i - 1].utc);
        final bool last = i == samples.length - 1;
        if (gap <= Duration.zero || gap > trajectory.step || (!last && gap != trajectory.step)) {
          return 'The trajectory samples are not evenly spaced inside the night.';
        }
      }
    }
    if (small != null) {
      final ({DateTime start, DateTime end, SmallBodyClass scope}) validity = SmallBodyObserving.validityOf(small);
      if (start.isBefore(validity.start) || end.isAfter(validity.end)) {
        return 'The night leaves the orbit solution validity.';
      }
      if (small.source != SmallBodyObserving.source || small.schemaVersion != SmallBodyObserving.schemaVersion) {
        return 'The orbit solution is not from the accepted provider and schema.';
      }
    }
    return null;
  }

  CatalogueObservation<CatalogueTrajectory> _rejected(CatalogueObservationRequest request, String detail) =>
      CatalogueObservationUnsupported<CatalogueTrajectory>(
        request,
        cause: CatalogueUnsupportedCause.orbitSolutionRejected,
        reason: CapabilityAbsenceReason.noOrbitSolution,
        detail: detail,
        identity: _identity,
      );

  /// The same typed outcome for another payload type; only a computed outcome carries a payload.
  static AstronomyOutcome<T> _retyped<T>(AstronomyOutcome<Object?> outcome) => switch (outcome) {
        AstronomyDateUnsupported<Object?>(:final AstronomyCoverageLimit limit) => AstronomyDateUnsupported<T>(limit),
        AstronomyVerifiedHeightRequired<Object?>() => AstronomyVerifiedHeightRequired<T>(),
        AstronomyFailure<Object?>(:final AstronomyFailureKind kind, :final bool recoverable, :final Object? cause) =>
          AstronomyFailure<T>(kind, recoverable: recoverable, cause: cause),
        AstronomyComputed<Object?>() => AstronomyFailure<T>(AstronomyFailureKind.calculation,
            recoverable: false, cause: StateError('A computed outcome has no typed refusal')),
      };

  static Future<AstronomyOutcome<AstronomyTrajectory>> _guard(
    Future<AstronomyOutcome<AstronomyTrajectory>> Function() call,
  ) async {
    try {
      return await call();
    } on Object catch (error) {
      return AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
    }
  }
}
