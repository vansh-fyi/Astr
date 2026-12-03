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
import '../../../catalog/domain/entities/graph_point.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import 'sky_verdict_provider.dart';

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

/// The observing night's identity: the place and the observing frame.
final Provider<ObserverInputKey?> observingNightInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'observing-night-v1', instant: observingFrameDate(observer));
});

/// The observing night (sunset to sunrise, or no night) for the current key.
final FutureProvider<CurrentInput<ObservingNight>> observingNightResultProvider =
    FutureProvider<CurrentInput<ObservingNight>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(observingNightInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<ObservingNight>.pending(null);
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  try {
    final ObservingNight night = await ephemeris.getObservingNight(
        instant: observer.selectedDate, lat: observer.location.latitude, long: observer.location.longitude);
    return CurrentInput<ObservingNight>.ready(key, night, availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<ObservingNight>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<ObservingNight>> observingNightStateProvider = Provider<CurrentInput<ObservingNight>>(
    (Ref ref) => settledForKey(ref.watch(observingNightResultProvider), ref.watch(observingNightInputKeyProvider)));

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

/// Night facts for the observing-night key. The hours fall on the place's
/// local hour marks, as the weather hours the verdict samples do.
final FutureProvider<CurrentInput<NightFacts>> nightFactsResultProvider =
    FutureProvider<CurrentInput<NightFacts>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(observingNightInputKeyProvider);
  final CurrentInput<ObservingNight> night = await ref.watch(observingNightResultProvider.future);
  if (key == null || night.key != key) return CurrentInput<NightFacts>.pending(key);
  final ObservingNight? value = night.value;
  if (value == null) {
    return CurrentInput<NightFacts>.failed(key, night.error, availability: Availability.unavailable);
  }
  if (value is! NightInterval) {
    return CurrentInput<NightFacts>.ready(key, const NightFacts.noNight(), availability: Availability.available);
  }
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  try {
    final List<DateTime> hours = nightHours(value, null, phaseMinutes: localHourPhase(key, value.start));
    if (hours.isEmpty) {
      return CurrentInput<NightFacts>.ready(key, const NightFacts.noNight(), availability: Availability.available);
    }
    final Duration span = Duration(hours: hours.length - 1);
    final DateTime firstMid = hours.first.add(const Duration(minutes: 30));
    // Trajectories are sampled every 15 minutes; every fourth point is an hour.
    List<double> hourly(List<GraphPoint> points) =>
        <double>[for (int i = 0; i < hours.length; i++) points[(i * 4).clamp(0, points.length - 1)].value];
    Future<List<double>> altitudes(CelestialBody body) async => hourly(await ephemeris.calculateAltitudeTrajectory(
        body: body, startTime: firstMid, lat: key.latitude, long: key.longitude, duration: span));
    final List<double> sun = await altitudes(CelestialBody.sun);
    final List<double> moon = await altitudes(CelestialBody.moon);
    final List<bool> dark = <bool>[for (final double a in sun) a <= AstrSkyModel.sunAltitudeDark];
    final (int moonUp, int _) = AstrSkyModel.moonHours(dark, moon);
    return CurrentInput<NightFacts>.ready(
        key, NightFacts(darkHours: dark.where((bool d) => d).length, moonUpHours: moonUp),
        availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<NightFacts>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<NightFacts>> nightFactsStateProvider = Provider<CurrentInput<NightFacts>>(
    (Ref ref) => settledForKey(ref.watch(nightFactsResultProvider), ref.watch(observingNightInputKeyProvider)));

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

/// The Moon over the observing night: its altitude curve from sunset to
/// sunrise, for the Prime View. The same ephemeris calls as the visibility
/// graph; it never waits for weather or the zone. The Conditions graph draws
/// its own typed curve and rise markers ([nightPlotMoonResultProvider],
/// [nightPlotMoonRisesResultProvider]), so a rise that cannot be certified
/// never removes this curve.
class NightMoon {
  const NightMoon({required this.curve});

  /// No night: nothing to plot.
  const NightMoon.noNight() : curve = const <GraphPoint>[];

  final List<GraphPoint> curve;
}

/// The night's Moon curve for the observing-night key. A failed calculation is
/// a failure, never a Moon below the horizon.
final FutureProvider<CurrentInput<NightMoon>> nightMoonResultProvider =
    FutureProvider<CurrentInput<NightMoon>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(observingNightInputKeyProvider);
  final CurrentInput<ObservingNight> night = await ref.watch(observingNightResultProvider.future);
  if (key == null || night.key != key) return CurrentInput<NightMoon>.pending(key);
  final ObservingNight? value = night.value;
  if (value == null) return CurrentInput<NightMoon>.failed(key, night.error, availability: Availability.unavailable);
  if (value is! NightInterval) {
    return CurrentInput<NightMoon>.ready(key, const NightMoon.noNight(), availability: Availability.available);
  }
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  try {
    final List<GraphPoint> curve = await ephemeris.calculateAltitudeTrajectory(
        body: CelestialBody.moon,
        startTime: value.start,
        lat: key.latitude,
        long: key.longitude,
        duration: value.end.difference(value.start));
    return CurrentInput<NightMoon>.ready(key, NightMoon(curve: curve), availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<NightMoon>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<NightMoon>> nightMoonStateProvider = Provider<CurrentInput<NightMoon>>(
    (Ref ref) => settledForKey(ref.watch(nightMoonResultProvider), ref.watch(observingNightInputKeyProvider)));

/// The Conditions graph's identity: the place, its IANA zone, the effective
/// WGS84 height and its source, and the observing frame. A minute tick is not
/// a new key; another night, place, zone or height is, and is pending in the
/// same frame.
final Provider<ObserverInputKey?> nightPlotInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  return ObserverInputKey.fromAstronomySite(site,
      model: 'night-plot-v1',
      effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
      instant: observingFrameDate(observer),
      identity: site.timeZoneId);
});

/// How available a typed outcome is: computed, outside the supported dates,
/// or not available (a height requirement or a failure).
Availability _availabilityOf<T>(AstronomyOutcome<T> outcome) => switch (outcome) {
      AstronomyComputed<T>() => Availability.available,
      AstronomyDateUnsupported<T>() => Availability.missingCoverage,
      _ => Availability.unavailable,
    };

/// The Conditions graph's required plot (D-03, D-10, D-13): the typed observing
/// night on the shared site, from the qualified observing boundary. Its axes
/// span this night, so a night that does not occur (polar day), a date outside
/// the supported range, a verified-height requirement and a failure each keep
/// their own outcome for the graph's local status. An exception that escapes
/// the boundary is a calculation failure without Retry.
final FutureProvider<CurrentInput<AstronomyOutcome<ObservingNight>>> nightPlotResultProvider =
    FutureProvider<CurrentInput<AstronomyOutcome<ObservingNight>>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || observer == null || site == null) {
    return const CurrentInput<AstronomyOutcome<ObservingNight>>.pending(null);
  }
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  AstronomyOutcome<ObservingNight> night;
  try {
    night = await ephemeris.observingNightAtSite(instant: observer.selectedDate, site: site);
  } on Object catch (error) {
    night = AstronomyFailure<ObservingNight>(AstronomyFailureKind.calculation, recoverable: false, cause: error);
  }
  return CurrentInput<AstronomyOutcome<ObservingNight>>.ready(key, night, availability: _availabilityOf(night));
});

/// The settled night for the current key; a late reply for a superseded key
/// is never shown under the new one.
final Provider<CurrentInput<AstronomyOutcome<ObservingNight>>> nightPlotStateProvider =
    Provider<CurrentInput<AstronomyOutcome<ObservingNight>>>(
        (Ref ref) => settledForKey(ref.watch(nightPlotResultProvider), ref.watch(nightPlotInputKeyProvider)));

/// The night interval of a settled night outcome, or null for no night, a
/// pending night or a night that was not calculated.
NightInterval? nightPlotInterval(CurrentInput<AstronomyOutcome<ObservingNight>> night) => switch (night.value) {
      AstronomyComputed<ObservingNight>(:final NightInterval value) => value,
      _ => null,
    };

/// The Moon's geometric altitude over the night (D-07), a whole-night claim on
/// the same site: computed, or why not (D-13). It is a layer of the night plot,
/// keyed like it, so it never waits for the rise markers or the weather, and
/// its absence leaves the axes, the cloud and the certified markers in place.
/// Null for a night that has no interval to plot.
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
  return CurrentInput<AstronomyOutcome<AstronomyTrajectory>>.ready(key, curve, availability: _availabilityOf(curve));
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
  bool settled(AstronomyOutcome<DailyAstronomyEvents> o) =>
      o is AstronomyComputed<DailyAstronomyEvents> && o.value.rise is! AstronomyEventIndeterminate;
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
