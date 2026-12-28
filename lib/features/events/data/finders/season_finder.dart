import '../../../../core/engine/ephemeris/solar_system_geometry.dart';
import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';

/// The March and September equinoxes and the June and December solstices.
///
/// Convention: the apparent true equinox of date, as USNO defines the seasons.
/// An equinox is the instant the Sun's geocentric, light-time corrected
/// ecliptic longitude of date (true equator and equinox, the true obliquity)
/// reaches 0 or 180 degrees, a solstice the instant it reaches 90 or 270.
/// Apparent means light-time corrected and with annual aberration, which moves
/// the Sun back by 20.5 arcsec, about 8 minutes of time at an equinox: the
/// Sun's position without it is the geometric one. The longitude is read from
/// `SolarSystemGeometry` for the Sun (NAIF 10) with `aberrated: true`.
///
/// Every season is an informational instant: no viewing window, no rating.
/// The scan steps daily (the Sun moves about one degree a day) and refines to
/// 0.5 seconds. Reference: docs/celestial-events.md.
class SeasonFinder implements EventFinder {
  const SeasonFinder();

  /// The scan step.
  static const Duration scanStep = Duration(days: 1);

  /// Longitude targets in degrees with the name, type and id slug of each.
  static const List<(double, String, EventType, String)> seasons = <(double, String, EventType, String)>[
    (0, 'March Equinox', EventType.equinox, 'march-equinox'),
    (90, 'June Solstice', EventType.solstice, 'june-solstice'),
    (180, 'September Equinox', EventType.equinox, 'september-equinox'),
    (270, 'December Solstice', EventType.solstice, 'december-solstice'),
  ];

  @override
  Set<EventType> get types => const <EventType>{EventType.equinox, EventType.solstice};

  @override
  EventKind get kind => EventKind.informational;

  @override
  Duration get windowMargin => Duration.zero;

  /// The Sun's apparent ecliptic longitude of date at [utc], in [0, 360).
  static double sunLongitudeDegrees(SpkType2 kernel, DateTime utc) =>
      SolarSystemGeometry.atUtc(kernel, utc, 10, aberrated: true).eclipticLongitude;

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final List<(int, DateTime)> crossings = await findCrossings(
      quantity: (DateTime utc) => sunLongitudeDegrees(kernel, utc),
      fromUtc: startUtc,
      toUtc: endUtc,
      step: scanStep,
      targets: <double>[for (final (double, String, EventType, String) season in seasons) season.$1],
    );
    return <CelestialEvent>[
      for (final (int index, DateTime time) in crossings)
        CelestialEvent.informational(
          id: 'season-${seasons[index].$4}-${eventIdInstant(time)}',
          type: seasons[index].$3,
          name: seasons[index].$2,
          occurrenceUtc: time,
          targets: const <EventTarget>[BodyEventTarget(CelestialBody.sun)],
        ),
    ];
  }
}
