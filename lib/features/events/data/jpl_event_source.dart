import 'package:flutter/foundation.dart';

import '../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../core/engine/ephemeris/leap_seconds.dart';
import '../../../core/engine/ephemeris/spk_type2.dart';
import '../../astronomy/data/jpl_operation_coverage.dart';
import '../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../astronomy/domain/repositories/i_astro_engine.dart';
import '../domain/entities/celestial_event.dart';
import '../domain/entities/event_coverage.dart';
import '../domain/entities/event_kind.dart';
import '../domain/entities/event_source_outcome.dart';
import '../domain/entities/event_type.dart';
import '../domain/services/i_celestial_event_source.dart';
import 'event_finder.dart';
import 'finders/conjunction_finder.dart';
import 'finders/elongation_finder.dart';
import 'finders/lunar_eclipse_finder.dart';
import 'finders/meteor_shower_finder.dart';
import 'finders/moon_phase_finder.dart';
import 'finders/opposition_finder.dart';
import 'finders/season_finder.dart';
import 'finders/solar_eclipse_finder.dart';

/// The finders the app registers: Moon phases (`moonPhase`), the seasons
/// (`equinox`, `solstice`), oppositions (`opposition`), greatest elongations
/// (`greatestElongation`), conjunctions (`conjunction`), lunar eclipses
/// (`lunarEclipse`) and solar eclipses (`solarEclipse`, registered only with the
/// local contacts and the rule that rates it, so none is listed unrated). Meteor
/// showers (`meteorShower`) are registered only when [kMeteorShowersShipped] is
/// true, that is when a cleared table ships (D-03); until then the declared
/// coverage does not list the type. A later event plan adds its finder here and
/// the source's declared coverage grows with it: nothing else changes.
List<EventFinder> defaultEventFinders() => <EventFinder>[
      const MoonPhaseFinder(),
      const SeasonFinder(),
      const OppositionFinder(),
      const GreatestElongationFinder(),
      const ConjunctionFinder(),
      const LunarEclipseFinder(),
      const SolarEclipseFinder(),
      if (kMeteorShowersShipped) MeteorShowerFinder(),
    ];

/// Celestial events computed on device on the JPL DE442s chain (D-01), not
/// from Swiss Ephemeris and not from a feed.
///
/// Coverage is declared in code: the union of the registered finders' types,
/// from 2000-01-01 UTC to [LeapSeconds.verifiedUntil]. A span outside it is
/// [EventsDateUnsupported], never an empty list; an empty period inside it is
/// [EventsComputed] with no events; a thrown error is [EventsFailure].
///
/// A finder only reports events whose occurrence lies in the covered range, so
/// an event just outside the range whose window would reach in is not listed.
class JplEventSource implements ICelestialEventSource {
  JplEventSource({
    Future<SpkType2> Function()? loadKernel,
    List<EventFinder>? finders,
    JplOperationCoverage operationCoverage = const JplOperationCoverage(),
  })  : _loadKernel = loadKernel ?? BundledKernel.shared,
        _finders = List<EventFinder>.unmodifiable(finders ?? defaultEventFinders()),
        _operationCoverage = operationCoverage {
    coverage = EventCoverage(
      types: <EventType>{for (final EventFinder finder in _finders) ...finder.types},
      startUtc: coverageStartUtc,
      endUtc: LeapSeconds.verifiedUntil,
    );
  }

  /// First supported instant.
  static final DateTime coverageStartUtc = DateTime.utc(2000);

  final Future<SpkType2> Function() _loadKernel;
  final List<EventFinder> _finders;
  final JplOperationCoverage _operationCoverage;

  @override
  late final EventCoverage coverage;

  @override
  Future<EventSourceOutcome> eventsBetween({required DateTime startUtc, required DateTime endUtc}) async {
    final DateTime start = startUtc.toUtc();
    final DateTime end = endUtc.toUtc();
    if (!start.isBefore(end)) return EventsComputed(const <CelestialEvent>[]);
    if (coverage.check(start, end) == EventCoverageCheck.dateUnsupported) {
      // Past the end the UTC-TAI offset is unverified (a time-scale limit);
      // before the start is the range Earth rotation is qualified from.
      return EventsDateUnsupported(
          end.isAfter(coverage.endUtc) ? AstronomyCoverageLimit.utcTai : AstronomyCoverageLimit.earthRotation);
    }
    final SpkType2 kernel;
    try {
      kernel = await _loadKernel();
    } on Object catch (error) {
      return EventsFailure(
        AstroCalculationFailure('Could not load the astronomy kernel.', AstronomyFailureKind.kernelLoad,
            recoverable: _recoverableKernelError(error), cause: error),
        recoverable: _recoverableKernelError(error),
      );
    }
    // The last instant that can be asked for is a microsecond before the end.
    final DateTime lastInstant = end.subtract(const Duration(microseconds: 1));
    for (final DateTime instant in <DateTime>[start, lastInstant]) {
      final AstronomyCoverageLimit? limit = _operationCoverage.geocentricTimeLimit(instant) ??
          _operationCoverage.kernelInstantLimit(kernel, instant, 301) ??
          _operationCoverage.kernelInstantLimit(kernel, instant, 10);
      if (limit != null) return EventsDateUnsupported(limit);
    }
    try {
      final List<CelestialEvent> events = <CelestialEvent>[];
      for (final EventFinder finder in _finders) {
        // Widen by the finder's margin, kept inside the covered range.
        final DateTime scanStart = _later(start.subtract(finder.windowMargin), coverage.startUtc);
        final DateTime scanEnd = _earlier(end.add(finder.windowMargin), coverage.endUtc);
        if (!scanStart.isBefore(scanEnd)) continue;
        for (final CelestialEvent event in await finder.find(kernel, scanStart, scanEnd)) {
          if (_overlaps(event, start, end)) events.add(event);
        }
      }
      events.sort((CelestialEvent a, CelestialEvent b) {
        final int byTime = a.occurrenceUtc.compareTo(b.occurrenceUtc);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
      return EventsComputed(events);
    } on EventFinderException catch (error) {
      debugPrint('[JplEventSource] ${error.failure.message}');
      return EventsFailure(error.failure, recoverable: false);
    } on Object catch (error) {
      debugPrint('[JplEventSource] calculation failed: $error');
      return EventsFailure(
        AstroCalculationFailure('Could not calculate the events.', AstronomyFailureKind.calculation,
            recoverable: false, cause: error),
        recoverable: false,
      );
    }
  }

  /// An informational event counts when its occurrence is in the half-open
  /// span; any other kind when its allowed window overlaps it.
  static bool _overlaps(CelestialEvent event, DateTime start, DateTime end) {
    if (event.kind == EventKind.informational) {
      return !event.occurrenceUtc.isBefore(start) && event.occurrenceUtc.isBefore(end);
    }
    final DateTime? windowStart = event.allowedStartUtc;
    final DateTime? windowEnd = event.allowedEndUtc;
    if (windowStart == null || windowEnd == null) return false;
    return windowStart.isBefore(end) && windowEnd.isAfter(start);
  }

  static bool _recoverableKernelError(Object error) => error is! FormatException && error is! UnsupportedError;

  static DateTime _earlier(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
}
