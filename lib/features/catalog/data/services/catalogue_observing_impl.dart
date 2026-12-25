import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/services/i_catalogue_observing.dart';
import '../legacy/legacy_id_table.dart';
import '../owned_cache/catalogue_owned_cache.dart';
import '../owned_cache/catalogue_recents_store.dart';
import '../repositories/orbit_solution_repository.dart';
import 'satellite_observing.dart';
import 'small_body_observing.dart';

/// [ICatalogueObserving] over the existing planetary operations, the comet and
/// asteroid adapter and the artificial satellite adapter.
///
/// Only an identity the ID ledger binds to a named `CelestialBody` (the Sun,
/// the Moon, the planets and Pluto) reaches the planetary engine, so a moon of
/// another planet can never be computed as its parent. Every other object is
/// looked up: a small body goes to [SmallBodyObserving] and an artificial
/// satellite to [SatelliteObserving], each with its own orbit solution, and
/// the rest answer with a typed unsupported outcome.
final class CatalogueObservingImpl implements ICatalogueObserving {
  CatalogueObservingImpl({
    required ICatalogLookup lookup,
    required IQualifiedObservingEphemeris events,
    required IQualifiedAstroEngine positions,
    SmallBodyObserving? smallBodies,
    SatelliteObserving? satellites,
    LegacyIdTable? table,
  })  : _lookup = lookup,
        _events = events,
        _positions = positions,
        _smallBodies = smallBodies,
        _satellites = satellites,
        _table = table ?? LegacyIdTable.genesis;

  final ICatalogLookup _lookup;
  final IQualifiedObservingEphemeris _events;
  final IQualifiedAstroEngine _positions;
  final SmallBodyObserving? _smallBodies;
  final SatelliteObserving? _satellites;
  final LegacyIdTable _table;

  static const Provenance _ledgerIdentity = Provenance(provider: 'astr-id-ledger', schemaVersion: 1);

  static const String _magnitudeModel = 'Planetary visual magnitude fits, about 0.1 mag';

  CelestialBody? _bodyFor(ObjectId id) => CelestialBody.values.asNameMap()[_table.seedSlugFor(id)];

  @override
  Future<CatalogueObservation<CelestialPosition>> position(CatalogueObservationRequest request) =>
      _dispatch(request, smallBody: (SmallBodyObserving model, SmallBodyOrbitInput orbit, CatalogResolved found) {
        return model.position(request, orbit, name: found.object.displayName, identity: found.provenance);
      }, satellite: (SatelliteObserving model, SatelliteOrbitInput orbit, CatalogResolved found) {
        return model.position(request, orbit, name: found.object.displayName, identity: found.provenance);
      }, (CelestialBody body) async {
        final Either<Failure, CelestialPosition> result =
            await _positions.getPositionForSite(body: body, time: request.instant, site: request.site);
        return result.fold(
          (Failure failure) => CatalogueObservationNotComputed<CelestialPosition>(request, _outcomeFor(failure)),
          (CelestialPosition value) => CatalogueObservationComputed<CelestialPosition>(request, value,
              identity: _ledgerIdentity, astronomy: value.provenance),
        );
      });

  @override
  Future<CatalogueObservation<DailyAstronomyEvents>> dailyEvents(CatalogueObservationRequest request) =>
      _dispatch(request, smallBody: (SmallBodyObserving model, SmallBodyOrbitInput orbit, CatalogResolved found) {
        return model.dailyEvents(request, orbit, identity: found.provenance);
      }, satellite: (_, __, CatalogResolved found) async {
        return CatalogueObservationUnsupported<DailyAstronomyEvents>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          detail: 'A satellite has passes, not daily rise and set.',
          identity: found.provenance,
        );
      }, (CelestialBody body) async {
        final AstronomyOutcome<DailyAstronomyEvents> outcome =
            await _events.dailyEvents(body: body, instant: request.instant, site: request.site);
        return outcome is AstronomyComputed<DailyAstronomyEvents>
            ? CatalogueObservationComputed<DailyAstronomyEvents>(request, outcome.value,
                identity: _ledgerIdentity, astronomy: outcome.provenance)
            : CatalogueObservationNotComputed<DailyAstronomyEvents>(request, outcome);
      });

  @override
  Future<CatalogueObservation<EstimatedMagnitude>> estimatedMagnitude(CatalogueObservationRequest request) =>
      _dispatch(
        request,
        (CelestialBody body) async {
          final Either<Failure, CelestialPosition> result =
              await _positions.getPositionForSite(body: body, time: request.instant, site: request.site);
          return result.fold(
            (Failure failure) => CatalogueObservationNotComputed<EstimatedMagnitude>(request, _outcomeFor(failure)),
            (CelestialPosition value) => CatalogueObservationComputed<EstimatedMagnitude>(
                request, EstimatedMagnitude(value: value.magnitude, model: _magnitudeModel),
                identity: _ledgerIdentity, astronomy: value.provenance),
          );
        },
        unmodelled: (Provenance identity) => CatalogueObservationUnsupported<EstimatedMagnitude>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          reason: CapabilityAbsenceReason.noPhotometry,
          detail: 'No brightness value is held for this object.',
          identity: identity,
        ),
        smallBody: (SmallBodyObserving model, SmallBodyOrbitInput orbit, CatalogResolved found) =>
            model.estimatedMagnitude(request, orbit, identity: found.provenance),
        satellite: (_, __, CatalogResolved found) async => CatalogueObservationUnsupported<EstimatedMagnitude>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          reason: CapabilityAbsenceReason.noPhotometry,
          detail: 'No brightness value is held for this satellite.',
          identity: found.provenance,
        ),
      );

  @override
  Future<CatalogueObservation<AstronomyTrajectory>> altitudeTrajectory(CatalogueObservationRequest request) {
    final DateTime? until = request.until;
    if (until == null) {
      return Future<CatalogueObservation<AstronomyTrajectory>>.value(
        CatalogueObservationUnsupported<AstronomyTrajectory>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          detail: 'A trajectory needs an end.',
          identity: _ledgerIdentity,
        ),
      );
    }
    CatalogueObservation<AstronomyTrajectory> notOffered(Provenance identity) =>
        CatalogueObservationUnsupported<AstronomyTrajectory>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          reason: CapabilityAbsenceReason.familyUnsupported,
          detail: 'A satellite is described by its passes, not by a visibility trajectory.',
          identity: identity,
        );
    return _dispatch(
      request,
      (CelestialBody body) async {
        final AstronomyOutcome<AstronomyTrajectory> outcome =
            await _events.altitudeTrajectory(body: body, start: request.instant, end: until, site: request.site);
        return outcome is AstronomyComputed<AstronomyTrajectory>
            ? CatalogueObservationComputed<AstronomyTrajectory>(request, outcome.value,
                identity: _ledgerIdentity, astronomy: outcome.provenance)
            : CatalogueObservationNotComputed<AstronomyTrajectory>(request, outcome);
      },
      smallBody: (SmallBodyObserving model, SmallBodyOrbitInput orbit, CatalogResolved found) =>
          model.altitudeTrajectory(request, orbit, identity: found.provenance),
      satellite: (_, __, CatalogResolved found) async => notOffered(found.provenance),
    );
  }

  /// Passes apply to artificial satellites only, so no planetary body has one.
  @override
  Future<CatalogueObservation<List<GeometricPass>>> geometricPasses(CatalogueObservationRequest request) async {
    CatalogueObservation<List<GeometricPass>> notOffered(Provenance identity) =>
        CatalogueObservationUnsupported<List<GeometricPass>>(
          request,
          cause: CatalogueUnsupportedCause.operationNotOffered,
          reason: CapabilityAbsenceReason.familyUnsupported,
          detail: 'Passes are computed for artificial satellites only.',
          identity: identity,
        );
    return _dispatch(
      request,
      (_) async => notOffered(_ledgerIdentity),
      unmodelled: notOffered,
      smallBody: (_, __, CatalogResolved found) async => notOffered(found.provenance),
      satellite: (SatelliteObserving model, SatelliteOrbitInput orbit, CatalogResolved found) =>
          model.geometricPasses(request, orbit, identity: found.provenance),
    );
  }

  /// Sends a named body to [planet] and answers every other object by why it
  /// has no model. [unmodelled] replaces the unsupported-kernel answer.
  Future<CatalogueObservation<T>> _dispatch<T>(
    CatalogueObservationRequest request,
    Future<CatalogueObservation<T>> Function(CelestialBody) planet, {
    CatalogueObservation<T> Function(Provenance)? unmodelled,
    Future<CatalogueObservation<T>> Function(SmallBodyObserving, SmallBodyOrbitInput, CatalogResolved)? smallBody,
    Future<CatalogueObservation<T>> Function(SatelliteObserving, SatelliteOrbitInput, CatalogResolved)? satellite,
  }) async {
    final CelestialBody? body = _bodyFor(request.objectId);
    if (body != null && request.orbit == null) return planet(body);

    final CatalogLookup found = await _lookup.resolveId(request.objectId);
    if (found is! CatalogResolved) return CatalogueObservationUnidentified<T>(request, found);
    final ObjectFamily family = found.object.family;
    final SmallBodyObserving? model = _smallBodies;
    if (family == ObjectFamily.smallBody && model != null && smallBody != null) {
      final OrbitInput? orbit = request.orbit;
      if (orbit is SmallBodyOrbitInput) return smallBody(model, orbit, found);
      return CatalogueObservationUnsupported<T>(
        request,
        cause: orbit == null
            ? CatalogueUnsupportedCause.orbitSolutionMissing
            : CatalogueUnsupportedCause.orbitSolutionRejected,
        reason: CapabilityAbsenceReason.noOrbitSolution,
        detail: 'No comet or asteroid orbit is held for this object.',
        identity: found.provenance,
      );
    }
    final SatelliteObserving? satellites = _satellites;
    if (family == ObjectFamily.artificialSatellite && satellites != null && satellite != null) {
      final OrbitInput? orbit = request.orbit;
      if (orbit is SatelliteOrbitInput) return satellite(satellites, orbit, found);
      return CatalogueObservationUnsupported<T>(
        request,
        cause: orbit == null
            ? CatalogueUnsupportedCause.orbitSolutionMissing
            : CatalogueUnsupportedCause.orbitSolutionRejected,
        reason: CapabilityAbsenceReason.noOrbitSolution,
        detail: 'No element set is held for this satellite.',
        identity: found.provenance,
      );
    }
    if (request.orbit != null ||
        family == ObjectFamily.smallBody ||
        family == ObjectFamily.artificialSatellite) {
      return CatalogueObservationUnsupported<T>(
        request,
        cause: CatalogueUnsupportedCause.orbitModelUnavailable,
        reason: CapabilityAbsenceReason.notModelledYet,
        detail: 'No orbit propagator is built for this object yet.',
        identity: found.provenance,
      );
    }
    if (family != ObjectFamily.solarSystem) {
      return CatalogueObservationUnsupported<T>(
        request,
        cause: CatalogueUnsupportedCause.operationNotOffered,
        detail: 'Fixed-sky objects are computed from their stored direction, not by this service.',
        identity: found.provenance,
      );
    }
    return unmodelled?.call(found.provenance) ??
        CatalogueObservationUnsupported<T>(
          request,
          cause: CatalogueUnsupportedCause.unsupportedKernel,
          reason: CapabilityAbsenceReason.noEphemeris,
          detail: 'No bundled kernel or model covers this body.',
          identity: found.provenance,
        );
  }

  static AstronomyOutcome<T> _outcomeFor<T>(Failure failure) => switch (failure) {
        AstroDateUnsupportedFailure(:final AstronomyCoverageLimit limit) => AstronomyDateUnsupported<T>(limit),
        AstroVerifiedHeightRequiredFailure() => AstronomyVerifiedHeightRequired<T>(),
        AstroCalculationFailure(:final AstronomyFailureKind kind, :final bool recoverable, :final Object? cause) =>
          AstronomyFailure<T>(kind, recoverable: recoverable, cause: cause),
        _ => AstronomyFailure<T>(AstronomyFailureKind.calculation, recoverable: false, cause: failure),
      };
}

/// The observing service of a device: the operations of [ICatalogueObserving],
/// and the one way to obtain the orbit solution a comet, asteroid or satellite
/// request carries.
final class CatalogueDeviceObserving implements ICatalogueObserving {
  const CatalogueDeviceObserving({required ICatalogueObserving observing, required OrbitSolutionRepository orbits})
      : _observing = observing,
        _orbits = orbits;

  final ICatalogueObserving _observing;
  final OrbitSolutionRepository _orbits;

  /// See [OrbitSolutionRepository.resolveExact].
  Future<OrbitLookup> resolveExactProviderOrbit(NamespacedAlias alias, {bool Function()? inputsCurrent}) =>
      _orbits.resolveExact(alias, inputsCurrent: inputsCurrent);

  /// See [OrbitSolutionRepository.retain].
  Future<RetainOutcome> retainOrbit(OwnershipToken ticket, OrbitSolutionFound found,
          {bool Function()? inputsCurrent}) =>
      _orbits.retain(ticket, found, inputsCurrent: inputsCurrent);

  @override
  Future<CatalogueObservation<CelestialPosition>> position(CatalogueObservationRequest request) =>
      _observing.position(request);

  @override
  Future<CatalogueObservation<DailyAstronomyEvents>> dailyEvents(CatalogueObservationRequest request) =>
      _observing.dailyEvents(request);

  @override
  Future<CatalogueObservation<List<GeometricPass>>> geometricPasses(CatalogueObservationRequest request) =>
      _observing.geometricPasses(request);

  @override
  Future<CatalogueObservation<EstimatedMagnitude>> estimatedMagnitude(CatalogueObservationRequest request) =>
      _observing.estimatedMagnitude(request);

  @override
  Future<CatalogueObservation<AstronomyTrajectory>> altitudeTrajectory(CatalogueObservationRequest request) =>
      _observing.altitudeTrajectory(request);
}
