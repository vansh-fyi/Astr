import 'dart:math' as math;

import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';
import '../scan_refine.dart';

/// Conjunctions of the Moon with a planet and of two planets (D-02), under the
/// convention the owner chose (decision OQ-5, `19-OWNER-DECISIONS.md`): the
/// instant two bodies have the same ecliptic longitude, seen from the Earth's
/// centre.
///
/// Both directions are geocentric and light-time corrected, read from
/// `SolarSystemGeometry` without annual aberration, the convention of the
/// comparison reference (CSPICE on the same kernel with a light-time-only
/// correction). A difference of longitudes does not depend on the equinox.
///
/// The bodies are the Moon and Mercury to Neptune (Pluto is not in the list).
/// A pair is listed only when the angular separation at the event is within
/// the qualifying limit: [moonSeparationLimitDegrees] for the Moon with a
/// planet and [planetSeparationLimitDegrees] for two planets. Both limits are
/// the labelled proposals the owner accepted; two bodies can share a
/// longitude and still be several degrees apart in latitude.
///
/// The convention is geocentric, so an event time can differ from the view at
/// a site by hours, most for the Moon, whose parallax is up to about 1 degree.
/// The event is an instant with a viewing window; the evaluation per site
/// intersects the windows of both targets (`evaluateEventVisibility`), so a
/// pair is only rated on the part of the night in which both are up.
///
/// A Moon pair is scanned every 3 hours (the Moon moves about 0.5 degrees an
/// hour against a planet) and a planet pair every day (the fastest relative
/// motion is Mercury against Venus, below 4 degrees a day). Each crossing is
/// refined to 0.5 seconds. Reference: docs/celestial-events.md.
class ConjunctionFinder implements EventFinder {
  const ConjunctionFinder({this.evaluationProbe});

  /// The scan step of a pair that includes the Moon.
  static const Duration moonScanStep = Duration(hours: 3);

  /// The scan step of a pair of planets.
  static const Duration planetScanStep = Duration(days: 1);

  /// The largest separation at the event that qualifies for the Moon with a
  /// planet, in degrees.
  static const double moonSeparationLimitDegrees = 5;

  /// The largest separation at the event that qualifies for two planets, in
  /// degrees.
  static const double planetSeparationLimitDegrees = 3;

  /// The bodies of the convention in the order a pair is named in (the first of
  /// a pair is the one earlier in this list, so the Moon is always first), with
  /// the NAIF target of each. Pluto is not in the list.
  static const List<(CelestialBody, int)> bodies = <(CelestialBody, int)>[
    (CelestialBody.moon, 301),
    (CelestialBody.mercury, 199),
    (CelestialBody.venus, 299),
    (CelestialBody.mars, 4),
    (CelestialBody.jupiter, 5),
    (CelestialBody.saturn, 6),
    (CelestialBody.uranus, 7),
    (CelestialBody.neptune, 8),
  ];

  /// Called once for every evaluation of a pair's longitude difference, so a
  /// test can bound the work a span costs. Null in the app.
  final void Function()? evaluationProbe;

  @override
  Set<EventType> get types => const <EventType>{EventType.conjunction};

  @override
  EventKind get kind => EventKind.instantWindow;

  @override
  Duration get windowMargin => kInstantWindowHalfWidth;

  /// The first body's ecliptic longitude of date minus the second's at [utc],
  /// wrapped to (-180, 180]. It is zero at a conjunction.
  static double longitudeDifferenceDegrees(
      SpkType2 kernel, DateTime utc, int firstNaif, int secondNaif) {
    final double first =
        SolarSystemGeometry.atUtc(kernel, utc, firstNaif).eclipticLongitude;
    final double second =
        SolarSystemGeometry.atUtc(kernel, utc, secondNaif).eclipticLongitude;
    return wrapDegrees(first - second);
  }

  /// The angle between the two bodies at [utc], in degrees.
  static double separationDegrees(
      SpkType2 kernel, DateTime utc, int firstNaif, int secondNaif) {
    const double toRadians = math.pi / 180;
    final SolarSystemGeometry a = SolarSystemGeometry.atUtc(kernel, utc, firstNaif);
    final SolarSystemGeometry b = SolarSystemGeometry.atUtc(kernel, utc, secondNaif);
    final double lat1 = a.eclipticLatitude * toRadians;
    final double lat2 = b.eclipticLatitude * toRadians;
    final double dLon = (a.eclipticLongitude - b.eclipticLongitude) * toRadians;
    final double cosine = math.sin(lat1) * math.sin(lat2) +
        math.cos(lat1) * math.cos(lat2) * math.cos(dLon);
    return math.acos(cosine.clamp(-1.0, 1.0)) / toRadians;
  }

  /// The event of [first] and [second] at [time]: an instant with a viewing
  /// window looking at both bodies, the first body first. This is the only
  /// place a conjunction event is built, so a test that builds one from a
  /// reference instant gets the same shape the finder returns.
  static CelestialEvent eventFor({
    required CelestialBody first,
    required CelestialBody second,
    required DateTime time,
  }) =>
      CelestialEvent.instantWindow(
        id: 'conjunction-${first.name}-${second.name}-${eventIdInstant(time)}',
        type: EventType.conjunction,
        name: '${first.displayName} and ${second.displayName} conjunction',
        occurrenceUtc: time,
        targets: <EventTarget>[BodyEventTarget(first), BodyEventTarget(second)],
      );

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final List<CelestialEvent> events = <CelestialEvent>[];
    for (int i = 0; i < bodies.length; i++) {
      for (int j = i + 1; j < bodies.length; j++) {
        final (CelestialBody first, int firstNaif) = bodies[i];
        final (CelestialBody second, int secondNaif) = bodies[j];
        final bool moonPair = first == CelestialBody.moon;
        final double limit = moonPair ? moonSeparationLimitDegrees : planetSeparationLimitDegrees;
        final List<(int, DateTime)> crossings = await findCrossings(
          quantity: (DateTime utc) {
            evaluationProbe?.call();
            return longitudeDifferenceDegrees(kernel, utc, firstNaif, secondNaif);
          },
          fromUtc: startUtc,
          toUtc: endUtc,
          step: moonPair ? moonScanStep : planetScanStep,
          targets: const <double>[0],
        );
        for (final (int _, DateTime time) in crossings) {
          if (separationDegrees(kernel, time, firstNaif, secondNaif) > limit) continue;
          events.add(eventFor(first: first, second: second, time: time));
        }
      }
    }
    events.sort((CelestialEvent a, CelestialEvent b) {
      final int byTime = a.occurrenceUtc.compareTo(b.occurrenceUtc);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return events;
  }
}
