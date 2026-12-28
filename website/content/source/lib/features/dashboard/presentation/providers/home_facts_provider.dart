import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/utils/astr_sky_model.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/domain/entities/observing_night_date.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import 'night_window_provider.dart';

export 'night_window_provider.dart'
    show nightPlotInputKeyProvider, nightPlotInterval, nightPlotResultProvider, nightPlotStateProvider;

// Astronomy facts for Home's cards and open sheets, each keyed by exactly the
// inputs its calculation reads (docs/runtime-contracts.md, "Current input").
// None of them waits for weather or the zone. A key is watched and the
// observer is read once per key, so a minute tick or a display-name change
// does not recompute a fact; a same-key reload keeps the settled value
// quietly, and a new key is pending in the same frame.

/// The observer's local calendar date as the UTC midnight of that date. Never
/// throws: an unresolved time zone falls back to the UTC date, and the
/// calculation itself reports the failure.
DateTime observerCivilDate(AstrContext observer) {
  DateTime local;
  try {
    local = observer.localTime;
  } on Object {
    local = observer.selectedDate.toUtc();
  }
  return DateTime.utc(local.year, local.month, local.day);
}

/// Whether [observer]'s selected instant falls on the place's own current
/// civil date at [now]. Both dates are read in the place's IANA zone, never
/// UTC or the phone's zone. An unresolved zone is not today.
bool observerIsToday(AstrContext observer, DateTime now) {
  try {
    final DateTime selected = observer.localTime;
    final DateTime current = observerTime(observer.location, now);
    return selected.year == current.year && selected.month == current.month && selected.day == current.day;
  } on Object {
    return false;
  }
}

/// The Sun's and the Moon's typed daily events on the observer's civil date
/// (D-01 to D-03, D-10). Each body is its own operation: a certified crossing,
/// a confirmed absence, a confirmed whole-day state or an indeterminate slot,
/// or why the day was not calculated (an unsupported date, a verified height
/// requirement or a failure). One body never hides the other.
class DayEventSlots {
  const DayEventSlots({required this.sun, required this.moon});

  final AstronomyOutcome<DailyAstronomyEvents> sun;
  final AstronomyOutcome<DailyAstronomyEvents> moon;
}

/// The typed events' identity: the place, its IANA zone, the effective
/// WGS84 height and its source, and the place's local calendar date. A change
/// of any of them is a new key (docs/runtime-contracts.md, Phase 11 position
/// and Moon phase); a minute tick is not.
final Provider<ObserverInputKey?> dayEventSlotsInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  return ObserverInputKey.fromAstronomySite(site,
      model: 'day-events-v2',
      effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
      instant: observerCivilDate(observer),
      identity: site.timeZoneId);
});

/// The Sun's and Moon's typed events for the current key, from the qualified
/// observing boundary. The two bodies are calculated independently, so an
/// unsupported, indeterminate or failed body keeps its sibling. An exception
/// that escapes the boundary is a calculation failure without Retry.
final FutureProvider<CurrentInput<DayEventSlots>> dayEventSlotsResultProvider =
    FutureProvider<CurrentInput<DayEventSlots>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(dayEventSlotsInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || observer == null || site == null) return const CurrentInput<DayEventSlots>.pending(null);
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  Future<AstronomyOutcome<DailyAstronomyEvents>> events(CelestialBody body) async {
    try {
      return await ephemeris.dailyEvents(body: body, instant: observer.selectedDate, site: site);
    } on Object catch (error) {
      return AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation,
          recoverable: false, cause: error);
    }
  }

  final List<AstronomyOutcome<DailyAstronomyEvents>> bodies =
      await Future.wait(<Future<AstronomyOutcome<DailyAstronomyEvents>>>[
    events(CelestialBody.sun),
    events(CelestialBody.moon),
  ]);
  bool complete(AstronomyOutcome<DailyAstronomyEvents> o) =>
      o is AstronomyComputed<DailyAstronomyEvents> && o.value.isComplete;
  final Availability availability = bodies.every(complete)
      ? Availability.available
      : bodies.any((AstronomyOutcome<DailyAstronomyEvents> o) => o is AstronomyComputed<DailyAstronomyEvents>)
          ? Availability.partial
          : bodies.every((AstronomyOutcome<DailyAstronomyEvents> o) => o is AstronomyDateUnsupported<DailyAstronomyEvents>)
              ? Availability.missingCoverage
              : Availability.unavailable;
  return CurrentInput<DayEventSlots>.ready(key, DayEventSlots(sun: bodies[0], moon: bodies[1]),
      availability: availability);
});

/// The settled typed events for the current key: a new place, zone, height or
/// date is pending in the same frame, and a late reply for a superseded key
/// is never shown under the new one.
final Provider<CurrentInput<DayEventSlots>> dayEventSlotsStateProvider = Provider<CurrentInput<DayEventSlots>>(
    (Ref ref) => settledForKey(ref.watch(dayEventSlotsResultProvider), ref.watch(dayEventSlotsInputKeyProvider)));

/// The night's dark hours and the dark hours with the Moon up, from the Sun's
/// and Moon's altitudes alone: the same hourly samples and thresholds as the
/// sky verdict (`SkyVerdictCalculator`), so they never wait for weather or the
/// zone, and a withheld verdict does not hide them.
class NightFacts extends Equatable {
  const NightFacts({required this.darkHours, required this.moonUpHours});

  /// No night at all (polar day): no dark hours.
  const NightFacts.noNight()
      : darkHours = 0,
        moonUpHours = 0;

  /// Hours with the Sun at or below -18 degrees.
  final int darkHours;

  /// Dark hours with the Moon above the horizon.
  final int moonUpHours;

  bool get hasAstronomicalNight => darkHours > 0;

  @override
  List<Object?> get props => <Object?>[darkHours, moonUpHours];
}

/// Night facts for the shared site night (D-08, D-13). The hours fall on the
/// place's local hour marks, as the weather hours the verdict samples do, and
/// the Sun's and Moon's altitudes are whole-interval curves on the same site
/// ([IQualifiedObservingEphemeris.altitudeTrajectory]), read at each hour's
/// own sample. A night or curve that was not computed (an unsupported date, a
/// verified-height requirement or a failure) is a failure with its typed
/// reason, never zero dark hours or a Moon below the horizon.
final FutureProvider<CurrentInput<NightFacts>> nightFactsResultProvider =
    FutureProvider<CurrentInput<NightFacts>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  if (key == null || site == null || night.key != key) return CurrentInput<NightFacts>.pending(key);
  CurrentInput<NightFacts> notComputed<T>(AstronomyOutcome<T> outcome) => CurrentInput<NightFacts>.failed(
      key, astronomyFailureOf(outcome, message: 'Night unavailable'),
      availability: availabilityOf(outcome));
  final NightInterval value;
  switch (night.value) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval interval):
      value = interval;
    case AstronomyComputed<ObservingNight>():
      return CurrentInput<NightFacts>.ready(key, const NightFacts.noNight(), availability: Availability.available);
    case null:
      return CurrentInput<NightFacts>.pending(key);
    case final AstronomyOutcome<ObservingNight> other:
      return notComputed(other);
  }
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  try {
    final List<DateTime> hours = nightHours(value, null, phaseMinutes: localHourPhase(key, value.start));
    if (hours.isEmpty) {
      return CurrentInput<NightFacts>.ready(key, const NightFacts.noNight(), availability: Availability.available);
    }
    final List<DateTime> mids = <DateTime>[for (final DateTime h in hours) h.add(const Duration(minutes: 30))];
    final List<AstronomyOutcome<AstronomyTrajectory>> curves =
        await Future.wait(<Future<AstronomyOutcome<AstronomyTrajectory>>>[
      for (final CelestialBody body in <CelestialBody>[CelestialBody.sun, CelestialBody.moon])
        ephemeris.altitudeTrajectory(body: body, start: mids.first, end: mids.last, site: site),
    ]);
    final List<List<double>> altitudes = <List<double>>[];
    for (final AstronomyOutcome<AstronomyTrajectory> curve in curves) {
      if (curve is! AstronomyComputed<AstronomyTrajectory>) return notComputed(curve);
      final List<double>? hourly = altitudesAt(curve.value, mids);
      if (hourly == null) {
        return CurrentInput<NightFacts>.failed(key, const CalculationFailure('Night unavailable'),
            availability: Availability.unavailable);
      }
      altitudes.add(hourly);
    }
    final List<bool> dark = <bool>[for (final double a in altitudes[0]) a <= AstrSkyModel.sunAltitudeDark];
    final (int moonUp, int _) = AstrSkyModel.moonHours(dark, altitudes[1]);
    return CurrentInput<NightFacts>.ready(
        key, NightFacts(darkHours: dark.where((bool d) => d).length, moonUpHours: moonUp),
        availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<NightFacts>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<NightFacts>> nightFactsStateProvider = Provider<CurrentInput<NightFacts>>(
    (Ref ref) => settledForKey(ref.watch(nightFactsResultProvider), ref.watch(nightPlotInputKeyProvider)));

/// The UTC minute of the place's local hour marks at [instant]: 30 for UTC+5:30.
/// Open-Meteo returns local hours, so the verdict's hours fall on these marks.
int localHourPhase(ObserverInputKey key, DateTime instant) {
  try {
    final Duration offset =
        observerTime(GeoLocation(latitude: key.latitude, longitude: key.longitude), instant).timeZoneOffset;
    return (-offset.inMinutes) % 60;
  } on Object {
    return 0;
  }
}

/// The Moon's phase: geocentric and time-dependent only, so its identity is
/// the selected UTC hour and not the place. A new place keeps the phase; a new
/// date or hour is pending at once. Within the hour it is refreshed quietly.
final Provider<ObserverInputKey?> moonPhaseInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey(
      latitude: 0, longitude: 0, model: 'moon-phase-geocentric-v1', instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// The Moon's phase for the current key. A failed ephemeris is a failure,
/// never a new moon. The typed engine failure is kept, so the card can tell a
/// date outside the qualified range (missing coverage, no Retry) from a
/// failure that a new attempt can fix. The phase is geocentric: it never needs
/// the observer's height, and the place's typed Moon events never withhold it.
final FutureProvider<CurrentInput<MoonPhaseInfo>> moonPhaseResultProvider =
    FutureProvider<CurrentInput<MoonPhaseInfo>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(moonPhaseInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<MoonPhaseInfo>.pending(null);
  final IAstroEngine engine = ref.watch(astroEngineProvider);
  try {
    final Either<Failure, MoonPhaseInfo> result = await engine.getMoonPhaseInfo(time: observer.selectedDate);
    return result.fold(
      (Failure failure) => CurrentInput<MoonPhaseInfo>.failed(key, failure,
          availability:
              failure is AstroDateUnsupportedFailure ? Availability.missingCoverage : Availability.unavailable),
      (MoonPhaseInfo info) => CurrentInput<MoonPhaseInfo>.ready(key, info, availability: Availability.available),
    );
  } on Object catch (error) {
    return CurrentInput<MoonPhaseInfo>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<MoonPhaseInfo>> moonPhaseStateProvider = Provider<CurrentInput<MoonPhaseInfo>>(
    (Ref ref) => settledForKey(ref.watch(moonPhaseResultProvider), ref.watch(moonPhaseInputKeyProvider)));

/// The instant the Moon is read at for the night of `frameDate` when that night
/// is not the observer's selected one: its 22:00 local evening
/// ([observingNightInstant], [kObservingNightHour]) in the place's zone, the
/// same instant the observer's selection takes when that night is chosen. An
/// unresolved zone falls back to UTC, as [observingFrameDate] does, and the
/// calculation reports the failure.
DateTime nightMoonAnchor(AstronomyObserverSite site, DateTime frameDate) {
  final DateTime evening = observingNightInstant(frameDate);
  try {
    return tz.TZDateTime(tz.getLocation(site.timeZoneId), evening.year, evening.month, evening.day, evening.hour);
  } on Object {
    return DateTime.utc(evening.year, evening.month, evening.day, evening.hour);
  }
}

/// The identity of the Moon's phase for the night of `frameDate`. The selected
/// night keeps [moonPhaseInputKeyProvider]'s key (the observer's selected UTC
/// hour); every other night is keyed by its anchor ([nightMoonAnchor]) floored
/// to the UTC hour. Both use the geocentric model string, so a place does not
/// enter the key.
final ProviderFamily<ObserverInputKey?, DateTime> nightMoonPhaseInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final DateTime? selected = ref.watch(selectedNightFrameProvider);
  if (selected == null) return null;
  if (frameDate == selected) return ref.watch(moonPhaseInputKeyProvider);
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  final DateTime t = nightMoonAnchor(site, frameDate).toUtc();
  return ObserverInputKey(
      latitude: 0, longitude: 0, model: 'moon-phase-geocentric-v1', instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// The Moon's phase for the night of `frameDate` (D-21), the one rule for
/// every reader: the observer's selected night reads [moonPhaseResultProvider]
/// itself (the Moon at the selected instant, as Home does); any other night
/// reads the phase at its own 22:00 anchor ([nightMoonAnchor]). A selected
/// non-current night is already at its anchor, so the two rules agree whenever
/// a night is selected, and a night read as a non-selected row equals Home's
/// answer after the observer selects it. A failed ephemeris is a failure, never
/// a new Moon.
final FutureProviderFamily<CurrentInput<MoonPhaseInfo>, DateTime> nightMoonPhaseFamily =
    FutureProvider.family<CurrentInput<MoonPhaseInfo>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(nightMoonPhaseInputKeyFamily(frameDate));
  if (key == null) return const CurrentInput<MoonPhaseInfo>.pending(null);
  if (frameDate == ref.watch(selectedNightFrameProvider)) return ref.watch(moonPhaseResultProvider.future);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (site == null) return CurrentInput<MoonPhaseInfo>.pending(key);
  final IAstroEngine engine = ref.watch(astroEngineProvider);
  try {
    // The anchor itself, not its hour: it is the instant the selection takes.
    final Either<Failure, MoonPhaseInfo> result = await engine.getMoonPhaseInfo(time: nightMoonAnchor(site, frameDate));
    return result.fold(
      (Failure failure) => CurrentInput<MoonPhaseInfo>.failed(key, failure,
          availability: failure is AstroDateUnsupportedFailure ? Availability.missingCoverage : Availability.unavailable),
      (MoonPhaseInfo info) => CurrentInput<MoonPhaseInfo>.ready(key, info, availability: Availability.available),
    );
  } on Object catch (error) {
    return CurrentInput<MoonPhaseInfo>.failed(key, error, availability: Availability.unavailable);
  }
});

/// The Moon's geometric altitude over the night (D-07), a whole-night claim on
/// the same site: computed, or why not (D-13). It is a layer of the night plot,
/// keyed like it, so it never waits for the rise markers or the weather, and
/// its absence leaves the axes, the cloud and the certified markers in place.
/// The Prime View reads the same curve (11-11), so a rise that cannot be
/// certified never removes it. Null for a night that has no interval to plot.
final FutureProvider<CurrentInput<AstronomyOutcome<AstronomyTrajectory>>> nightPlotMoonResultProvider =
    FutureProvider<CurrentInput<AstronomyOutcome<AstronomyTrajectory>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  if (key == null || site == null || night.key != key) {
    return CurrentInput<AstronomyOutcome<AstronomyTrajectory>>.pending(key);
  }
  final NightInterval? interval = nightPlotInterval(night);
  if (interval == null) return CurrentInput<AstronomyOutcome<AstronomyTrajectory>>.ready(key, null);
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  AstronomyOutcome<AstronomyTrajectory> curve;
  try {
    curve = await ephemeris.altitudeTrajectory(
        body: CelestialBody.moon, start: interval.start, end: interval.end, site: site);
  } on Object catch (error) {
    curve = AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
  }
  return CurrentInput<AstronomyOutcome<AstronomyTrajectory>>.ready(key, curve, availability: availabilityOf(curve));
});

final Provider<CurrentInput<AstronomyOutcome<AstronomyTrajectory>>> nightPlotMoonStateProvider =
    Provider<CurrentInput<AstronomyOutcome<AstronomyTrajectory>>>(
        (Ref ref) => settledForKey(ref.watch(nightPlotMoonResultProvider), ref.watch(nightPlotInputKeyProvider)));

/// The Moon's certified rises inside the night, and the night's local dates
/// whose rise could not be settled.
class NightRises {
  const NightRises(this.times, {this.unsettled = const <DateTime>[]});

  /// Certified rises inside the night, in time order.
  final List<DateTime> times;

  /// The night's local civil dates (UTC midnight of each date) whose typed
  /// Moon day left the rise unknown: unsupported, height-limited, failed or
  /// indeterminate. A confirmed absence is settled.
  final List<DateTime> unsettled;
}

/// The Moon's certified rises inside the night, in time order (D-04, D-07).
/// The night spans the place's local civil dates of its start and end, so
/// each date's typed Moon day is asked for, and only the certified rise
/// crossings that fall inside the night are kept. A date that is unsupported,
/// needs a verified height, failed or left the rise indeterminate adds no
/// marker and removes none that another date certified; it is listed in
/// [NightRises.unsettled], so the graph can say so for a date the rise and set
/// cells do not show. A standard rise is a crossing of the Moon's event
/// altitude, below 0° geometric, so a marker can sit where the geometric curve
/// is still on the baseline.
final FutureProvider<CurrentInput<NightRises>> nightPlotMoonRisesResultProvider =
    FutureProvider<CurrentInput<NightRises>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  if (key == null || site == null || night.key != key) return CurrentInput<NightRises>.pending(key);
  final NightInterval? interval = nightPlotInterval(night);
  if (interval == null) return CurrentInput<NightRises>.ready(key, const NightRises(<DateTime>[]));
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  DateTime localDate(DateTime instant) {
    try {
      final tz.TZDateTime t = tz.TZDateTime.from(instant, tz.getLocation(site.timeZoneId));
      return DateTime.utc(t.year, t.month, t.day);
    } on Object {
      // An unresolved zone: the boundary reports it on the first date.
      final DateTime t = instant.toUtc();
      return DateTime.utc(t.year, t.month, t.day);
    }
  }

  final List<(DateTime, DateTime)> dates = <(DateTime, DateTime)>[(interval.start, localDate(interval.start))];
  if (localDate(interval.end) != dates.first.$2) dates.add((interval.end, localDate(interval.end)));
  Future<AstronomyOutcome<DailyAstronomyEvents>> day(DateTime instant) async {
    try {
      return await ephemeris.dailyEvents(body: CelestialBody.moon, instant: instant, site: site);
    } on Object catch (error) {
      return AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
    }
  }

  final List<AstronomyOutcome<DailyAstronomyEvents>> days = await Future.wait(
      <Future<AstronomyOutcome<DailyAstronomyEvents>>>[for (final (DateTime, DateTime) d in dates) day(d.$1)]);
  bool inside(DateTime t) => !t.isBefore(interval.start) && !t.isAfter(interval.end);
  final List<DateTime> rises = <DateTime>[
    for (final AstronomyOutcome<DailyAstronomyEvents> o in days)
      if (o
          case AstronomyComputed<DailyAstronomyEvents>(
            value: DailyAstronomyEvents(rise: final AstronomyEventCrossings slot)
          ))
        for (final AstronomyCrossing c in slot.crossings)
          if (inside(c.utc)) c.utc,
  ]..sort();
  // A day with a day-level limitation left part of it unresolved, so it may
  // still hold an uncertified rise inside the night: it is settled only when
  // it already gave a certified rise inside the night (WR-03).
  bool settled(AstronomyOutcome<DailyAstronomyEvents> o) => switch (o) {
        AstronomyComputed<DailyAstronomyEvents>(:final DailyAstronomyEvents value) => switch (value.rise) {
            AstronomyEventIndeterminate() => false,
            AstronomyEventCrossings(:final List<AstronomyCrossing> crossings) =>
              value.isComplete || crossings.any((AstronomyCrossing c) => inside(c.utc)),
            AstronomyEventAbsent() => value.isComplete,
          },
        _ => false,
      };
  final List<DateTime> unsettled = <DateTime>[
    for (int i = 0; i < days.length; i++)
      if (!settled(days[i])) dates[i].$2,
  ];
  return CurrentInput<NightRises>.ready(
      key, NightRises(List<DateTime>.unmodifiable(rises), unsettled: List<DateTime>.unmodifiable(unsettled)),
      availability: unsettled.isEmpty ? Availability.available : Availability.partial);
});

final Provider<CurrentInput<NightRises>> nightPlotMoonRisesStateProvider = Provider<CurrentInput<NightRises>>(
    (Ref ref) => settledForKey(ref.watch(nightPlotMoonRisesResultProvider), ref.watch(nightPlotInputKeyProvider)));
