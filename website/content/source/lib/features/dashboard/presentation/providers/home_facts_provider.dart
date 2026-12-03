import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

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

/// Sunrise, sunset, moonrise and moonset on the observer's civil date, in the
/// place's time zone, from the coordinate-only compatibility call. A null
/// time means the calculated day has no such event; an incomplete day fails.
/// The Atmospherics sheet still reads this projection until its own Phase 11
/// plan moves it to [DayEventSlots]; the conditions card and the celestial
/// detail sheet read [DayEventSlots].
class DayEvents extends Equatable {
  const DayEvents({this.sunrise, this.sunset, this.moonrise, this.moonset});

  final DateTime? sunrise;
  final DateTime? sunset;
  final DateTime? moonrise;
  final DateTime? moonset;

  @override
  List<Object?> get props => <Object?>[sunrise, sunset, moonrise, moonset];
}

/// The horizon events' identity: the place and its local calendar date,
/// which is all `calculateRiseSetTransit` searches.
final Provider<ObserverInputKey?> dayEventsInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'day-events-v1', instant: observerCivilDate(observer));
});

/// The Sun's and Moon's events for the current key. A failed calculation is a
/// failure, never "no rise or set".
final FutureProvider<CurrentInput<DayEvents>> dayEventsResultProvider =
    FutureProvider<CurrentInput<DayEvents>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(dayEventsInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<DayEvents>.pending(null);
  final IObservingEphemeris ephemeris = ref.watch(observingEphemerisProvider);
  try {
    Future<Map<String, DateTime?>> events(CelestialBody body) => ephemeris.calculateRiseSetTransit(
        body: body,
        date: observer.selectedDate,
        lat: observer.location.latitude,
        long: observer.location.longitude);
    final Map<String, DateTime?> sun = await events(CelestialBody.sun);
    final Map<String, DateTime?> moon = await events(CelestialBody.moon);
    return CurrentInput<DayEvents>.ready(
      key,
      DayEvents(sunrise: sun['rise'], sunset: sun['set'], moonrise: moon['rise'], moonset: moon['set']),
      availability: Availability.available,
    );
  } on Object catch (error) {
    return CurrentInput<DayEvents>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<DayEvents>> dayEventsStateProvider = Provider<CurrentInput<DayEvents>>((Ref ref) =>
    settledForKey(ref.watch(dayEventsResultProvider), ref.watch(dayEventsInputKeyProvider)));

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
/// sunrise and its rise inside the night, if any. The same ephemeris calls
/// as the visibility graph; it never waits for weather or the zone.
class NightMoon {
  const NightMoon({required this.curve, this.rise});

  /// No night: nothing to plot.
  const NightMoon.noNight()
      : curve = const <GraphPoint>[],
        rise = null;

  final List<GraphPoint> curve;

  /// The moonrise between sunset and sunrise; null when the Moon does not
  /// rise during the night.
  final DateTime? rise;
}

/// The night's Moon for the observing-night key. A failed calculation is a
/// failure, never a Moon below the horizon.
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
    DateTime? rise;
    // The night spans two civil dates; the rise can fall on either.
    for (final DateTime date in <DateTime>[value.start, value.end]) {
      final DateTime? t = (await ephemeris.calculateRiseSetTransit(
          body: CelestialBody.moon, date: date, lat: key.latitude, long: key.longitude))['rise'];
      if (t != null && !t.isBefore(value.start) && !t.isAfter(value.end)) {
        rise = t;
        break;
      }
    }
    return CurrentInput<NightMoon>.ready(key, NightMoon(curve: curve, rise: rise), availability: Availability.available);
  } on Object catch (error) {
    return CurrentInput<NightMoon>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<NightMoon>> nightMoonStateProvider = Provider<CurrentInput<NightMoon>>(
    (Ref ref) => settledForKey(ref.watch(nightMoonResultProvider), ref.watch(observingNightInputKeyProvider)));
