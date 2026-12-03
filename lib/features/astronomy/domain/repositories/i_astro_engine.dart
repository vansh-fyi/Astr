import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../entities/astronomy_observer_site.dart';
import '../entities/astronomy_outcome.dart';
import '../entities/celestial_body.dart';
import '../entities/celestial_position.dart';
import '../entities/moon_phase_info.dart';

abstract class IAstroEngine {
  /// Calculates the position of a celestial body for a given time and location.
  ///
  /// [latitude] and [longitude] are in degrees.
  /// [time] is the observation time (will be converted to UTC).
  Future<Either<Failure, CelestialPosition>> getPosition({
    required CelestialBody body,
    required DateTime time,
    required double latitude,
    required double longitude,
  });

  /// Calculates the position of a deep sky object (Star, Galaxy, Nebula, etc.)
  /// defined by its J2000 RA/Dec coordinates.
  ///
  /// [ra] is Right Ascension in degrees (0-360).
  /// [dec] is Declination in degrees (-90 to +90).
  /// [name] is the object name (e.g., "Sirius", "Andromeda").
  Future<Either<Failure, CelestialPosition>> getDeepSkyPosition({
    required double ra,
    required double dec,
    required String name,
    required DateTime time,
    required double latitude,
    required double longitude,
  });

  /// Calculates the moon illumination and phase.
  Future<Either<Failure, MoonPhaseInfo>> getMoonPhaseInfo({
    required DateTime time,
  });
}

/// Qualified counterpart to the coordinate-only position entry points.
abstract interface class IQualifiedAstroEngine {
  Future<Either<Failure, CelestialPosition>> getPositionForSite({
    required CelestialBody body,
    required DateTime time,
    required AstronomyObserverSite site,
  });

  Future<Either<Failure, CelestialPosition>> getDeepSkyPositionForSite({
    required double ra,
    required double dec,
    required String name,
    required DateTime time,
    required AstronomyObserverSite site,
  });
}

final class AstroDateUnsupportedFailure extends Failure {
  const AstroDateUnsupportedFailure(this.limit) : super('Date not supported.');

  final AstronomyCoverageLimit limit;
}

final class AstroVerifiedHeightRequiredFailure extends Failure {
  const AstroVerifiedHeightRequiredFailure() : super('A verified WGS84 ellipsoidal height is required.');
}

final class AstroCalculationFailure extends CalculationFailure {
  const AstroCalculationFailure(
    super.message,
    this.kind, {
    required this.recoverable,
    this.cause,
  });

  final AstronomyFailureKind kind;
  final bool recoverable;
  final Object? cause;
}
