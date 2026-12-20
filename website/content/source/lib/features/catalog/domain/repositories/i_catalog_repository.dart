import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../entities/celestial_object.dart';
import '../entities/celestial_type.dart';

/// What an exact local lookup found: the route key to open, the object's name
/// and the catalogue number that names it.
typedef ExactObjectMatch = ({String id, String name, String designation});

/// Repository interface for accessing celestial object catalog
abstract class ICatalogRepository {
  /// Returns all celestial objects of a specific type
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(
    CelestialType type,
  );

  /// Returns a celestial object by its ID.
  ///
  /// A flattened view of [getObjectData] for callers that only need the object
  /// or a message. It cannot tell a seed miss from unreadable data except by
  /// its [Failure] type; prefer [getObjectData].
  Future<Either<Failure, CelestialObject>> getObjectById(String id);

  /// An object's identity facts with what the lookup actually established.
  ///
  /// [Availability.available] carries the object. A miss in a source that does
  /// not cover the whole catalogue (the bundled seed) is
  /// [Availability.missingCoverage], never proof of absence;
  /// [Availability.confirmedAbsence] needs a complete, authoritative source.
  /// Transport failures keep their [FailureReason], unreadable data is
  /// [Availability.corrupt]. See docs/runtime-contracts.md, "Catalogue
  /// object detail".
  Future<DataEnvelope<CelestialObject>> getObjectData(String id);

  /// Returns all celestial objects in the catalog
  Future<Either<Failure, List<CelestialObject>>> getAllObjects();
}
