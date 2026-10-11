import '../../../catalog/domain/entities/graph_point.dart';
import '../entities/celestial_body.dart';
import '../entities/observing_night.dart';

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
