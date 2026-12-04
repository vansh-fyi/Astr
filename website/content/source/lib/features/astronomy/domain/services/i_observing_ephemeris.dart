import '../entities/astronomy_observer_site.dart';
import '../entities/astronomy_outcome.dart';
import '../entities/celestial_body.dart';
import '../entities/observing_night.dart';

/// The observing service: every operation takes an explicitly identified
/// observer site and returns a typed [AstronomyOutcome] with provenance.
/// Unsupported dates, a required verified height and failures each keep their
/// own outcome, so no caller can read one of them as a computed absence.
///
/// Since 11-07 this is the only observing interface. The coordinate-only
/// methods (rise/set/transit maps, raw curves, the moon value and the
/// untyped nights) and their compatibility projections are removed.
/// [IObservingEphemeris] is the same interface under its stable name.
abstract interface class IQualifiedObservingEphemeris {
  /// Starts the shared kernel load. Startup awaits it to name its stage and
  /// records a failure as a limitation; operations never depend on it.
  Future<void> init();

  /// The observer-local civil day that contains [instant].
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  /// Standard events for stored J2000 right ascension and declination in degrees.
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedDailyEvents({
    required double ra,
    required double dec,
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  Future<AstronomyOutcome<ObservingNight>> observingNightAtSite({
    required DateTime instant,
    required AstronomyObserverSite site,
  });

  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  });

  /// Geometric altitude from [start] through [end] inclusive. Every sample
  /// and both kernel endpoints must lie inside the supported interval.
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });

  /// [altitudeTrajectory] for a stored J2000 direction in degrees.
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  });
}

/// The stable public name of the one typed observing interface. Startup and
/// the migrated feature callers read the same instance through
/// `observingEphemerisProvider` and `qualifiedObservingEphemerisProvider`.
typedef IObservingEphemeris = IQualifiedObservingEphemeris;
