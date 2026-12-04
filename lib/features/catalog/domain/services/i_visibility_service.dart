import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../entities/celestial_object.dart';
import '../entities/graph_point.dart';
import '../entities/visibility_graph_data.dart';

abstract interface class IVisibilityService {
  Future<AstronomyOutcome<List<GraphPoint>>> calculateVisibility({
    required CelestialObject object,
    required AstronomyObserverSite site,
    required NightInterval night,
  });

  /// The Moon's illuminated altitude over [start]..[end], with its own
  /// outcome: an unsupported, height-limited or failed layer is never an
  /// empty curve that reads as no Moon interference.
  Future<AstronomyOutcome<List<GraphPoint>>> moonCurve({
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
  });

  Future<VisibilityEventLayer> certifiedEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
    required DateTime start,
    required DateTime end,
  });
}
