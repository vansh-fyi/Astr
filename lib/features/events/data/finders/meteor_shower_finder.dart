// Meteor showers at their peak (Phase 19 plan 22; owner decisions D-03-SOURCE and OQ-4B in
// `19-OWNER-DECISIONS.md`; docs/celestial-events.md, "Meteor showers").
//
// A shower's peak is stored as the Sun's ecliptic longitude, so it is a year-independent quantity. The finder
// converts each longitude to an instant in every year of the span with the same root as `SeasonFinder`: the
// Sun's apparent longitude of the date. Owner decision OQ-4B (peak night only): the viewing window of a shower
// is its peak instant plus or minus 12 hours, like any instant event, and it is listed under the night that
// holds the peak; the activity dates are kept in the table but do not widen the window.
//
// No table is cleared (D-03-SOURCE: not cleared), so `kMeteorShowersShipped` is false and the default finder
// list does not include this finder: the app offers no shower and the declared coverage does not list the
// type. The finder is tested on a synthetic table that is never bundled.
import 'package:flutter/foundation.dart';

import '../../../../core/engine/ephemeris/spk_type2.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_kind.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../event_finder.dart';
import '../meteor_shower_table.dart';
import 'season_finder.dart';

/// Whether a cleared meteor shower table ships with the app. False until plan 19-35 adds
/// `assets/events/meteor_showers.json` with a recorded source, terms and attribution; a test ties this flag to
/// the asset's existence and to `pubspec.yaml`, so the flag, the asset and the notice cannot drift apart.
const bool kMeteorShowersShipped = false;

/// The peak instant of each shower in a [MeteorShowerTable], with the peak night as its viewing window.
class MeteorShowerFinder implements EventFinder {
  /// [loadTable] defaults to the shared table read from the bundle; a test passes its own.
  MeteorShowerFinder({Future<MeteorShowerTable> Function()? loadTable}) : _loadTable = loadTable ?? MeteorShowerTable.shared;

  final Future<MeteorShowerTable> Function() _loadTable;

  /// The scan step. The Sun moves about one degree a day, so a daily step brackets every crossing once.
  static const Duration scanStep = Duration(days: 1);

  @override
  Set<EventType> get types => const <EventType>{EventType.meteorShower};

  @override
  EventKind get kind => EventKind.multiNight;

  /// The window is the peak plus or minus [kInstantWindowHalfWidth] (OQ-4B, peak night only).
  @override
  Duration get windowMargin => kInstantWindowHalfWidth;

  @override
  Future<List<CelestialEvent>> find(SpkType2 kernel, DateTime startUtc, DateTime endUtc) async {
    final MeteorShowerTable table;
    try {
      table = await _loadTable();
    } on Object catch (error) {
      // A rejected or unreadable table offers no shower. It is not an engine failure: the rest of the events
      // are unaffected, and a shipped table is parsed by a test so a bad one cannot reach a release.
      debugPrint('[MeteorShowerFinder] table not offered: $error');
      return const <CelestialEvent>[];
    }
    if (table.showers.isEmpty) return const <CelestialEvent>[];
    final List<(int, DateTime)> crossings = await findCrossings(
      quantity: (DateTime utc) => SeasonFinder.sunLongitudeDegrees(kernel, utc),
      fromUtc: startUtc,
      toUtc: endUtc,
      step: scanStep,
      targets: <double>[for (final MeteorShower shower in table.showers) shower.peakSolarLongitudeDegrees],
    );
    return <CelestialEvent>[
      for (final (int index, DateTime peak) in crossings)
        eventFor(table.showers[index], peak),
    ];
  }

  /// The event of [shower] peaking at [peakUtc]: the peak night only (OQ-4B), looking at the radiant.
  static CelestialEvent eventFor(MeteorShower shower, DateTime peakUtc) {
    final DateTime peak = peakUtc.toUtc();
    return CelestialEvent.multiNight(
      id: 'meteor-${shower.code.toLowerCase()}-${eventIdInstant(peak)}',
      type: EventType.meteorShower,
      name: shower.name,
      occurrenceUtc: peak,
      startUtc: peak.subtract(kInstantWindowHalfWidth),
      endUtc: peak.add(kInstantWindowHalfWidth),
      targets: <EventTarget>[FixedEventTarget(shower.name, shower.radiantRaDegrees, shower.radiantDecDegrees)],
      detail: shower.zenithalHourlyRate,
    );
  }
}
