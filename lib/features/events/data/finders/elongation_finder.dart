import 'dart:math' as math;

import 'package:fpdart/fpdart.dart';

import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../../core/error/failure.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';
import '../scan_refine.dart';

/// Greatest elongations of Mercury and Venus, eastern and western (D-02).
///
/// A greatest elongation is a local maximum of the angle between the planet
/// and the Sun as seen from the Earth's centre. Both directions are geocentric
/// and light-time corrected (`SolarSystemGeometry`, no annual aberration), the
/// convention of the comparison reference (CSPICE `gfsep` on the same kernel
/// with a light-time-only correction). The planet is east of the Sun, an
/// evening object, when its ecliptic longitude minus the Sun's is positive,
/// and west of it, a morning object, when it is negative.
///
/// The scan steps daily on a grid anchored to the Unix epoch. A sample that is
/// larger than both neighbours brackets a maximum between its neighbours, and
/// `refineExtremum` takes it to 0.5 seconds. The maximum is flat, so a time is
/// only as sharp as the quantity allows: the declared comparison limit is 120
/// seconds, not the refinement. Mercury and Venus use their planet centres
/// (NAIF 199 and 299). Reference: docs/celestial-events.md.
class GreatestElongationFinder implements EventFinder {
  const GreatestElongationFinder();

  /// The scan step.
  static const Duration scanStep = Duration(days: 1);

  /// The inner bodies of [CelestialBody] with the NAIF target of each.
  static const List<(CelestialBody, int)> bodies = <(CelestialBody, int)>[
    (CelestialBody.mercury, 199),
    (CelestialBody.venus, 299),
  ];

  @override
  Set<EventType> get types => const <EventType>{EventType.greatestElongation};

  @override
  EventKind get kind => EventKind.instantWindow;

  @override
  Duration get windowMargin => kInstantWindowHalfWidth;

  /// The planet's ecliptic longitude of date minus the Sun's at [utc], wrapped
  /// to (-180, 180]. Positive is east of the Sun.
  static double signedLongitudeDegrees(SpkType2 kernel, DateTime utc, int naifTarget) {
    final double planet = SolarSystemGeometry.atUtc(kernel, utc, naifTarget).eclipticLongitude;
    final double sun = SolarSystemGeometry.atUtc(kernel, utc, 10).eclipticLongitude;
    return wrapDegrees(planet - sun);
  }

  /// The angle between the planet and the Sun at [utc], in degrees.
  static double separationDegrees(SpkType2 kernel, DateTime utc, int naifTarget) {
    final SolarSystemGeometry planet = SolarSystemGeometry.atUtc(kernel, utc, naifTarget);
    final SolarSystemGeometry sun = SolarSystemGeometry.atUtc(kernel, utc, 10);
    return _separation(planet, sun);
  }

  static double _separation(SolarSystemGeometry a, SolarSystemGeometry b) {
    const double toRadians = math.pi / 180;
    final double lat1 = a.eclipticLatitude * toRadians;
    final double lat2 = b.eclipticLatitude * toRadians;
    final double dLon = (a.eclipticLongitude - b.eclipticLongitude) * toRadians;
    final double cosine = math.sin(lat1) * math.sin(lat2) + math.cos(lat1) * math.cos(lat2) * math.cos(dLon);
    return math.acos(cosine.clamp(-1.0, 1.0)) / toRadians;
  }

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final int stepUs = scanStep.inMicroseconds;
    final int first = _floorDiv(startUtc.toUtc().microsecondsSinceEpoch, stepUs);
    final int last = -_floorDiv(-endUtc.toUtc().microsecondsSinceEpoch, stepUs);
    final List<CelestialEvent> events = <CelestialEvent>[];
    if (last < first) return events;

    for (final (CelestialBody body, int naif) in bodies) {
      DateTime at(int index) => DateTime.fromMicrosecondsSinceEpoch(index * stepUs, isUtc: true);
      double separation(DateTime utc) => separationDegrees(kernel, utc, naif);

      // A maximum refined inside [startUtc, endUtc) has its largest sample at an
      // index from first - 1 to last, so the samples run one step past that.
      final Map<int, double> samples = <int, double>{};
      double sampled(int index) => samples.putIfAbsent(index, () => separation(at(index)));
      int sinceYield = 0;
      for (int index = first - 1; index <= last; index++) {
        final double here = sampled(index);
        if (here > sampled(index - 1) && here >= sampled(index + 1)) {
          final Extremum maximum = _orThrow(refineExtremum(
            quantity: separation,
            from: at(index - 1),
            to: at(index + 1),
          ));
          if (!maximum.time.isBefore(startUtc) && maximum.time.isBefore(endUtc)) {
            final bool eastern = signedLongitudeDegrees(kernel, maximum.time, naif) > 0;
            final String side = eastern ? 'eastern' : 'western';
            events.add(CelestialEvent.instantWindow(
              id: 'elongation-${body.name}-$side-${eventIdInstant(maximum.time)}',
              type: EventType.greatestElongation,
              name: '${body.displayName} at greatest $side elongation',
              occurrenceUtc: maximum.time,
              targets: <EventTarget>[BodyEventTarget(body)],
            ));
          }
        }
        samples.remove(index - 2);
        if (++sinceYield >= defaultSliceSteps) {
          sinceYield = 0;
          // Let the event loop run between slices.
          await Future<void>.delayed(Duration.zero);
        }
      }
    }
    events.sort((CelestialEvent a, CelestialEvent b) => a.occurrenceUtc.compareTo(b.occurrenceUtc));
    return events;
  }

  static int _floorDiv(int a, int b) {
    final int q = a ~/ b;
    return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
  }

  static T _orThrow<T>(Either<ScanFailure, T> result) => result.fold(
        (ScanFailure failure) => throw EventFinderException(CalculationFailure(failure.message)),
        (T value) => value,
      );
}
