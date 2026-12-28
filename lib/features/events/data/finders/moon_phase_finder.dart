import '../../../../core/engine/ephemeris/ephemeris_time.dart';
import '../../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';

/// New Moon, first quarter, Full Moon and last quarter.
///
/// A phase is the instant the Moon's apparent ecliptic longitude of date minus
/// the Sun's reaches 0, 90, 180 or 270 degrees. Apparent means geocentric,
/// light-time corrected and with annual aberration, read from
/// `SolarSystemGeometry` (`aberrated: true`).
///
/// This is `JplAstroEngine.getMoonPhaseInfo`'s elongation plus aberration:
/// the screen's phase angle stays geometric, which is right for how much of
/// the Moon is lit, but a phase's time must use the apparent longitudes. The
/// two bodies are displaced by -20.5 and +20.5 arcsec in longitude at Full
/// Moon, 41 arcsec, which is 80 to 130 seconds of time; leaving it out misses
/// USNO's Full Moon times by more than the declared 90 s tolerance.
///
/// Owner decision OQ-4A (19-OWNER-DECISIONS.md): a Moon phase is informational,
/// its time only, with no viewing window and no rating.
///
/// The scan steps every 6 hours (the elongation moves 3 to 4 degrees per step
/// and never reverses, so no crossing is missed or doubled) and refines to
/// 0.5 seconds. Reference: docs/celestial-events.md.
class MoonPhaseFinder implements EventFinder {
  const MoonPhaseFinder();

  /// The scan step.
  static const Duration scanStep = Duration(hours: 6);

  /// Elongation targets in degrees and the name and id slug of each phase.
  static const List<(double, String, String)> phases = <(double, String, String)>[
    (0, 'New Moon', 'new'),
    (90, 'First Quarter', 'first-quarter'),
    (180, 'Full Moon', 'full'),
    (270, 'Last Quarter', 'last-quarter'),
  ];

  @override
  Set<EventType> get types => const <EventType>{EventType.moonPhase};

  @override
  EventKind get kind => EventKind.informational;

  @override
  Duration get windowMargin => Duration.zero;

  /// Moon minus Sun ecliptic longitude of date at [utc], in [0, 360).
  static double elongationDegrees(SpkType2 kernel, DateTime utc) {
    final DateTime instant = utc.toUtc();
    final double tdb = EphemerisTime.utcToTdbSeconds(instant, LeapSeconds.at(instant).offset);
    final double ttDays = SolarSystemGeometry.ttDaysOf(instant);
    final SolarSystemGeometry moon = SolarSystemGeometry.at(kernel, tdb, 301, ttDays, aberrated: true);
    final SolarSystemGeometry sun = SolarSystemGeometry.at(kernel, tdb, 10, ttDays, aberrated: true);
    double elongation = (moon.eclipticLongitude - sun.eclipticLongitude) % 360;
    if (elongation < 0) elongation += 360;
    return elongation;
  }

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final List<(int, DateTime)> crossings = await findCrossings(
      quantity: (DateTime utc) => elongationDegrees(kernel, utc),
      fromUtc: startUtc,
      toUtc: endUtc,
      step: scanStep,
      targets: <double>[for (final (double, String, String) phase in phases) phase.$1],
    );
    return <CelestialEvent>[
      for (final (int index, DateTime time) in crossings)
        CelestialEvent.informational(
          id: 'moon-phase-${phases[index].$3}-${eventIdInstant(time)}',
          type: EventType.moonPhase,
          name: phases[index].$2,
          occurrenceUtc: time,
          targets: const <EventTarget>[BodyEventTarget(CelestialBody.moon)],
        ),
    ];
  }
}
