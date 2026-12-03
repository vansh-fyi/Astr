import '../../../catalog/domain/entities/graph_point.dart';
import '../entities/astronomy_observer_site.dart';
import '../entities/astronomy_outcome.dart';
import '../entities/celestial_body.dart';
import '../entities/observing_night.dart';

/// Qualified observing operations on an explicitly identified observer site.
abstract interface class IQualifiedObservingEphemeris {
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

/// Engine-neutral observing operations used by Home and catalogue callers.
///
/// This is the migration boundary for the current API, not the final D2
/// scientific contract. Elevation, frames, time scales, provenance and typed
/// event absence still need explicit contracts before replacement acceptance.
abstract interface class IObservingEphemeris {
  Future<void> init();

  Future<Map<String, DateTime?>> calculateRiseSetTransit({
    required CelestialBody body,
    String? starName,
    required DateTime date,
    required double lat,
    required double long,
  });

  Future<List<GraphPoint>> calculateAltitudeTrajectory({
    required CelestialBody body,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  });

  Future<List<GraphPoint>> calculateFixedObjectTrajectory({
    required double ra,
    required double dec,
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  });

  Future<List<GraphPoint>> calculateMoonTrajectory({
    required DateTime startTime,
    required double lat,
    required double long,
    Duration duration = const Duration(hours: 12),
  });

  Future<double> getMoonPhase(DateTime time);

  Future<ObservingNight> getObservingNight({
    required DateTime instant,
    required double lat,
    required double long,
  });

  Future<ObservingNight> observingNightFor({
    required DateTime civilDate,
    required double lat,
    required double long,
  });
}
