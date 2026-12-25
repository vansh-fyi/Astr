// The typed observing contract of the catalogue (docs/catalogue-spec.md,
// section 9). Identity decides which model, if any, may compute an object. No
// outcome ever carries a substitute target.
import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../identity/capability.dart';
import '../identity/catalog_lookup.dart';
import '../identity/object_id.dart';

/// The time scale an orbit epoch is stated in.
enum OrbitTimeScale { utc, tdb }

/// A dated orbit solution for one object. The elements of each family are added
/// by the plan that adds its propagator. A variant is never mapped to a
/// `CelestialBody`.
sealed class OrbitInput extends Equatable {
  const OrbitInput({
    required this.objectId,
    required this.source,
    required this.solutionId,
    required this.schemaVersion,
    required this.epoch,
    required this.fetchedAt,
  });

  /// The object this solution belongs to.
  final ObjectId objectId;

  /// The provider, such as `jpl-sbdb`.
  final String source;

  /// The provider's own identifier of the solution.
  final String solutionId;

  final int schemaVersion;

  /// The epoch of the elements, read in [epochScale].
  final DateTime epoch;

  /// When the solution was fetched, in UTC.
  final DateTime fetchedAt;

  OrbitTimeScale get epochScale;

  @override
  List<Object?> get props => <Object?>[objectId, source, solutionId, schemaVersion, epoch, fetchedAt];
}

/// What kind of small body a solution describes.
enum SmallBodyKind { asteroid, comet }

/// Heliocentric conic elements in the ecliptic and equinox of J2000, as JPL
/// states them. They hold for every eccentricity, a parabola included.
final class ConicElements extends Equatable {
  const ConicElements({
    required this.perihelionDistanceAu,
    required this.eccentricity,
    required this.inclinationDegrees,
    required this.ascendingNodeDegrees,
    required this.argumentOfPerihelionDegrees,
    required this.perihelionTimeJdTdb,
  });

  final double perihelionDistanceAu;
  final double eccentricity;
  final double inclinationDegrees;
  final double ascendingNodeDegrees;
  final double argumentOfPerihelionDegrees;

  /// The time of perihelion, as a TDB Julian date.
  final double perihelionTimeJdTdb;

  @override
  List<Object?> get props => <Object?>[
        perihelionDistanceAu,
        eccentricity,
        inclinationDegrees,
        ascendingNodeDegrees,
        argumentOfPerihelionDegrees,
        perihelionTimeJdTdb,
      ];
}

/// The brightness parameters a source states. Nothing here is ever assumed.
sealed class SmallBodyPhotometry extends Equatable {
  const SmallBodyPhotometry();
}

/// The IAU H, G system of an asteroid.
final class AsteroidPhotometry extends SmallBodyPhotometry {
  const AsteroidPhotometry({required this.absoluteMagnitude, required this.slope});

  /// H.
  final double absoluteMagnitude;

  /// G.
  final double slope;

  @override
  List<Object?> get props => <Object?>[absoluteMagnitude, slope];
}

/// A comet's total magnitude law, M1 and K1.
final class CometPhotometry extends SmallBodyPhotometry {
  const CometPhotometry({required this.totalMagnitude, required this.slope});

  /// M1.
  final double totalMagnitude;

  /// K1, the coefficient of the logarithm of the distance to the Sun.
  final double slope;

  @override
  List<Object?> get props => <Object?>[totalMagnitude, slope];
}

/// A comet or asteroid solution.
final class SmallBodyOrbitInput extends OrbitInput {
  const SmallBodyOrbitInput({
    required super.objectId,
    required super.source,
    required super.solutionId,
    required super.schemaVersion,
    required super.epoch,
    required super.fetchedAt,
    required this.kind,
    required this.elements,
    this.conditionCode,
    this.dataArcDays,
    this.photometry,
    this.notValidBefore,
    this.notValidAfter,
  });

  final SmallBodyKind kind;

  /// The elements at [epoch].
  final ConicElements elements;

  /// The source's orbit condition code, 0 (best) to 9, when it states one.
  final int? conditionCode;

  /// Days between the first and last observation used, when stated.
  final int? dataArcDays;

  final SmallBodyPhotometry? photometry;

  /// The source's own limits on the solution, UTC, when it states them.
  final DateTime? notValidBefore;
  final DateTime? notValidAfter;

  @override
  OrbitTimeScale get epochScale => OrbitTimeScale.tdb;

  @override
  List<Object?> get props => <Object?>[
        ...super.props,
        kind,
        elements,
        conditionCode,
        dataArcDays,
        photometry,
        notValidBefore,
        notValidAfter,
      ];
}

/// SGP4 mean elements of an artificial satellite, as the public element sets
/// state them (TEME, WGS72). They mean nothing to another propagator.
final class SatelliteMeanElements extends Equatable {
  const SatelliteMeanElements({
    required this.meanMotionRevolutionsPerDay,
    required this.eccentricity,
    required this.inclinationDegrees,
    required this.ascendingNodeDegrees,
    required this.argumentOfPericenterDegrees,
    required this.meanAnomalyDegrees,
    required this.bstar,
  });

  final double meanMotionRevolutionsPerDay;
  final double eccentricity;
  final double inclinationDegrees;
  final double ascendingNodeDegrees;
  final double argumentOfPericenterDegrees;
  final double meanAnomalyDegrees;

  /// The SGP4 drag term, per Earth radius.
  final double bstar;

  @override
  List<Object?> get props => <Object?>[
        meanMotionRevolutionsPerDay,
        eccentricity,
        inclinationDegrees,
        ascendingNodeDegrees,
        argumentOfPericenterDegrees,
        meanAnomalyDegrees,
        bstar,
      ];
}

/// An artificial satellite's element set.
final class SatelliteOrbitInput extends OrbitInput {
  const SatelliteOrbitInput({
    required super.objectId,
    required super.source,
    required super.solutionId,
    required super.schemaVersion,
    required super.epoch,
    required super.fetchedAt,
    required this.elements,
  });

  /// The elements at [epoch].
  final SatelliteMeanElements elements;

  @override
  OrbitTimeScale get epochScale => OrbitTimeScale.utc;

  @override
  List<Object?> get props => <Object?>[...super.props, elements];
}

/// What is asked: one object, one observer and an instant or an interval.
final class CatalogueObservationRequest extends Equatable {
  /// Throws an [ArgumentError] when [orbit] belongs to another object or
  /// [until] is not after [instant].
  CatalogueObservationRequest({
    required this.objectId,
    required this.site,
    required this.instant,
    this.until,
    this.orbit,
  }) {
    if (orbit != null && orbit!.objectId != objectId) {
      throw ArgumentError.value(orbit!.objectId, 'orbit', 'The solution belongs to another object');
    }
    if (until != null && !until!.isAfter(instant)) {
      throw ArgumentError.value(until, 'until', 'The interval must end after it starts');
    }
  }

  final ObjectId objectId;
  final AstronomyObserverSite site;

  /// The instant asked about, or the start of the interval.
  final DateTime instant;

  /// The end of the interval, for passes.
  final DateTime? until;

  /// The orbit solution to propagate, for the orbit families.
  final OrbitInput? orbit;

  @override
  List<Object?> get props => <Object?>[objectId, site, instant, until, orbit];
}

/// One geometric pass above the horizon, as far as it lies inside the asked
/// interval. It says nothing about visibility.
final class GeometricPass extends Equatable {
  const GeometricPass({
    required this.riseUtc,
    required this.riseAzimuthDegrees,
    required this.peakUtc,
    required this.peakAltitudeDegrees,
    required this.peakAzimuthDegrees,
    required this.setUtc,
    required this.setAzimuthDegrees,
  });

  /// Null when the object was already above the horizon at the start.
  final DateTime? riseUtc;
  final double? riseAzimuthDegrees;

  /// The highest point inside the interval.
  final DateTime peakUtc;
  final double peakAltitudeDegrees;
  final double peakAzimuthDegrees;

  /// Null when the object is still above the horizon at the end.
  final DateTime? setUtc;
  final double? setAzimuthDegrees;

  @override
  List<Object?> get props => <Object?>[
        riseUtc,
        riseAzimuthDegrees,
        peakUtc,
        peakAltitudeDegrees,
        peakAzimuthDegrees,
        setUtc,
        setAzimuthDegrees,
      ];
}

/// A brightness from a model, always an estimate.
final class EstimatedMagnitude extends Equatable {
  const EstimatedMagnitude({required this.value, required this.model});

  final double value;
  final String model;

  @override
  List<Object?> get props => <Object?>[value, model];
}

/// Why an operation is not available for an object.
enum CatalogueUnsupportedCause {
  /// No bundled kernel or model covers this body.
  unsupportedKernel,

  /// An orbit family whose propagator is not built yet.
  orbitModelUnavailable,

  /// The operation does not apply to this object through this service.
  operationNotOffered,

  /// No orbit solution was given for an orbit-family object.
  orbitSolutionMissing,

  /// The solution's source, schema or numbers are not ones the model accepts.
  orbitSolutionRejected,

  /// The asked time is further from the orbit's epoch than the model covers.
  orbitOutsideValidity,

  /// The source rates the orbit too poorly determined.
  orbitQualityInsufficient,

  /// The orbit meets a case two-body motion cannot follow: a close approach
  /// to the Earth or Jupiter, or a passage very close to the Sun.
  orbitOutsideModel,

  /// The element set says the satellite has decayed by the asked time.
  orbitDecayed,

  /// No element-age limit is measured for this kind of orbit, so nothing from
  /// it can be offered.
  orbitAgeUnqualified,
}

/// The typed answer of one operation. [computation] is null unless it was
/// computed for the object that was asked for.
sealed class CatalogueObservation<T> {
  const CatalogueObservation(this.request);

  final CatalogueObservationRequest request;

  T? get computation => null;
}

final class CatalogueObservationComputed<T> extends CatalogueObservation<T> {
  const CatalogueObservationComputed(super.request, this.value, {required this.identity, this.astronomy});

  final T value;

  /// Where the object's identity came from.
  final Provenance identity;

  /// The planetary engine's scientific inputs, when it computed [value].
  final AstronomyProvenance? astronomy;

  @override
  T get computation => value;
}

/// The object is known and this operation is not supported for it.
final class CatalogueObservationUnsupported<T> extends CatalogueObservation<T> {
  const CatalogueObservationUnsupported(
    super.request, {
    required this.cause,
    required this.detail,
    required this.identity,
    this.reason,
  });

  final CatalogueUnsupportedCause cause;

  /// The matching declared-capability reason, when one fits.
  final CapabilityAbsenceReason? reason;

  final String detail;
  final Provenance identity;
}

/// The engine answered that it could not compute: an unsupported date, a
/// required height or a failure, carried through unchanged.
final class CatalogueObservationNotComputed<T> extends CatalogueObservation<T> {
  const CatalogueObservationNotComputed(super.request, this.outcome);

  final AstronomyOutcome<T> outcome;
}

/// The object could not be identified, so nothing was computed. [lookup] says
/// whether it was not found, ambiguous or unavailable.
final class CatalogueObservationUnidentified<T> extends CatalogueObservation<T> {
  const CatalogueObservationUnidentified(super.request, this.lookup);

  final CatalogLookup lookup;
}

/// Observing operations on a catalogue identity.
abstract interface class ICatalogueObserving {
  /// Altitude and azimuth at [CatalogueObservationRequest.instant].
  Future<CatalogueObservation<CelestialPosition>> position(CatalogueObservationRequest request);

  /// Rise and set on the observer's civil day that holds the instant.
  Future<CatalogueObservation<DailyAstronomyEvents>> dailyEvents(CatalogueObservationRequest request);

  /// Passes over the requested interval. A declared capability is not needed:
  /// the installed version 1 capability set is unchanged.
  Future<CatalogueObservation<List<GeometricPass>>> geometricPasses(CatalogueObservationRequest request);

  Future<CatalogueObservation<EstimatedMagnitude>> estimatedMagnitude(CatalogueObservationRequest request);

  /// Geometric altitude from [CatalogueObservationRequest.instant] through
  /// [CatalogueObservationRequest.until] inclusive, for the Objects visibility
  /// (D-12, D-14). A trajectory is a claim about its whole interval: both ends
  /// and every sample must lie inside the object's qualified domain (the site,
  /// height, date and kernel limits of the other operations and, for a comet or
  /// asteroid, the orbit solution's own validity), otherwise nothing is sampled
  /// and the answer says why. A request with no end is not a trajectory. The
  /// step is the answer's own: 15 minutes for a planetary body, five for a small
  /// body. A satellite has passes, not a trajectory.
  Future<CatalogueObservation<AstronomyTrajectory>> altitudeTrajectory(CatalogueObservationRequest request);
}
