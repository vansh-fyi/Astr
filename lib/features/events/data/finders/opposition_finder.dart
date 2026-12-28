import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';

/// Oppositions of Mars, Jupiter, Saturn, Uranus, Neptune and Pluto (D-02).
///
/// An opposition is the instant a planet's geocentric ecliptic longitude of
/// date minus the Sun's reaches 180 degrees. Both directions are geocentric
/// and light-time corrected, read from `SolarSystemGeometry` without annual
/// aberration: the difference of two longitudes does not depend on the
/// equinox, and the comparison reference (CSPICE on the same kernel with a
/// light-time-only correction) uses the same convention. Annual aberration
/// moves the Sun and the planet in opposite senses at opposition, so a
/// published (apparent) time differs by minutes; that is why the viewing
/// window of an instant event is plus or minus 12 hours.
///
/// Mars to Pluto resolve to their system barycentres (NAIF 4 to 9), the only
/// targets in DE442s; the offset of the centre is below 0.12 arcsec, about 3
/// seconds of time at most (docs/data/barycentre-offset-bound.json).
///
/// The scan steps daily. The planet's longitude relative to the Sun never
/// reverses for an outer planet (about -0.9 to -1.4 degrees a day), so each
/// synodic period has exactly one crossing and none is missed or doubled. The
/// crossing is refined to 0.5 seconds. Reference: docs/celestial-events.md.
class OppositionFinder implements EventFinder {
  const OppositionFinder();

  /// The scan step.
  static const Duration scanStep = Duration(days: 1);

  /// The outer bodies of [CelestialBody] with the NAIF target each resolves to.
  static const List<(CelestialBody, int)> bodies = <(CelestialBody, int)>[
    (CelestialBody.mars, 4),
    (CelestialBody.jupiter, 5),
    (CelestialBody.saturn, 6),
    (CelestialBody.uranus, 7),
    (CelestialBody.neptune, 8),
    (CelestialBody.pluto, 9),
  ];

  @override
  Set<EventType> get types => const <EventType>{EventType.opposition};

  @override
  EventKind get kind => EventKind.instantWindow;

  @override
  Duration get windowMargin => kInstantWindowHalfWidth;

  /// The planet's ecliptic longitude of date minus the Sun's at [utc], in
  /// [0, 360). It is 180 at opposition and 0 at conjunction.
  static double relativeLongitudeDegrees(SpkType2 kernel, DateTime utc, int naifTarget) {
    final double planet = SolarSystemGeometry.atUtc(kernel, utc, naifTarget).eclipticLongitude;
    final double sun = SolarSystemGeometry.atUtc(kernel, utc, 10).eclipticLongitude;
    double relative = (planet - sun) % 360;
    if (relative < 0) relative += 360;
    return relative;
  }

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final List<CelestialEvent> events = <CelestialEvent>[];
    for (final (CelestialBody body, int naif) in bodies) {
      final List<(int, DateTime)> crossings = await findCrossings(
        quantity: (DateTime utc) => relativeLongitudeDegrees(kernel, utc, naif),
        fromUtc: startUtc,
        toUtc: endUtc,
        step: scanStep,
        targets: const <double>[180],
      );
      for (final (int _, DateTime time) in crossings) {
        events.add(CelestialEvent.instantWindow(
          id: 'opposition-${body.name}-${eventIdInstant(time)}',
          type: EventType.opposition,
          name: '${body.displayName} at opposition',
          occurrenceUtc: time,
          targets: <EventTarget>[BodyEventTarget(body)],
        ));
      }
    }
    events.sort((CelestialEvent a, CelestialEvent b) => a.occurrenceUtc.compareTo(b.occurrenceUtc));
    return events;
  }
}
