// The visibility of one event on one observing night (Phase 19 plan 14; CONTEXT "Evaluate visibility",
// docs/celestial-events.md "Visibility evaluation").
//
// The pure rules in domain/logic/event_visibility_rules.dart do the rating; this file only gathers what
// they read, for exactly one place and night, and bounds the work:
//
//  * [eventVisibilityFamily] is the keyed, scientific result. Its key is the observing night's (place, zone,
//    effective height, frame date) under the model 'event-visibility-1' with the event's id as identity, so
//    one night's or place's ratings can never show under another (T-19-20). It reads the night
//    ([nightPlotResultFamily]) and the hourly sky ([skySamplesResultFamily]) of the SAME frame date, asks
//    the qualified ephemeris for each target's altitude over exactly the clipped interval, and runs the
//    rule. A superseded build (a new place, date or event) returns pending and never publishes.
//  * [eventVisibilityStateFamily] is what screens read: the settled result for the current key, projected
//    at the reference instant. Only that projection moves with the clock; nothing is asked again.
//
// Work is bounded by [EventVisibilityGate]: at most four evaluations run at once, one in-flight evaluation
// is shared by every reader of the same key, and the settled results are a small least-recently-used cache.
import 'dart:async';
import 'dart:collection';

import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart' show Either;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/ephemeris/bundled_kernel.dart';
import '../../../../core/engine/ephemeris/topocentric.dart' show ObservingSite;
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../catalog/domain/services/catalogue_visibility.dart';
import '../../../catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityScience, catalogueSkyHoursOf, skyFingerprint;
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/domain/entities/hourly_forecast.dart';
import '../../../dashboard/domain/entities/weather_forecast.dart';
import '../../../dashboard/domain/logic/sky_verdict.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart';
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart';
import '../../../dashboard/presentation/providers/weather_provider.dart';
import '../../data/solar_eclipse_local.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_target.dart';
import '../../domain/entities/event_type.dart';
import '../../domain/entities/event_visibility.dart';
import '../../domain/logic/event_visibility_rules.dart';

/// The scientific key's model string.
const String eventVisibilityModel = 'event-visibility-1';

/// What is asked: the event, for the observing night of `frameDate` (the UTC midnight of the civil date
/// the night begins on). Two readers asking the same thing share one evaluation. The event itself is part
/// of the ask, not only its id, so a recomputed event with the same id is a new evaluation.
typedef EventVisibilityRequest = ({DateTime frameDate, CelestialEvent event});

// --- Bounded work ---------------------------------------------------------------------------

final class _Waiter {
  _Waiter(this.wanted) : completer = Completer<EventVisibility?>();
  final bool Function() wanted;
  final Completer<EventVisibility?> completer;
}

final class _Job {
  _Job(this.key, this.compute);
  final Object key;
  final Future<EventVisibility> Function() compute;
  final List<_Waiter> waiters = <_Waiter>[];
  bool get wanted => waiters.any((_Waiter w) => w.wanted());
}

/// Runs the evaluations of the events a screen lists within fixed limits (T-19-20, Pitfall 7): at most
/// [maxActive] at once, one shared in-flight evaluation per key, a bounded least-recently-used cache of
/// settled results (the oldest is dropped first), and no evaluation for work nobody still wants.
final class EventVisibilityGate {
  EventVisibilityGate({this.maxActive = 4, this.capacity = 128});

  final int maxActive;
  final int capacity;

  final LinkedHashMap<Object, EventVisibility> _settled =
      LinkedHashMap<Object, EventVisibility>();
  final Map<Object, _Job> _jobs = <Object, _Job>{};
  final List<_Job> _queue = <_Job>[];
  int _active = 0;
  int _started = 0;
  int _peak = 0;

  /// Evaluations running now.
  int get active => _active;

  /// Evaluations waiting for a place.
  int get queued => _queue.length;

  /// How many evaluations have started, ever: a shared or cached key does not count twice.
  int get started => _started;

  /// The most evaluations that ever ran at once.
  int get peakActive => _peak;

  /// How many settled results are kept.
  int get cached => _settled.length;

  /// Whether a settled result is held for [key].
  bool holds(Object key) => _settled.containsKey(key);

  /// The result for [key]: a settled copy, the one in flight, or a new evaluation queued behind the
  /// others. Null when [wanted] turned false first: the caller is gone or its inputs moved on, and nothing
  /// is written for it.
  Future<EventVisibility?> run(
    Object key, {
    required Future<EventVisibility> Function() compute,
    required bool Function() wanted,
  }) {
    final EventVisibility? held = _settled.remove(key);
    if (held != null) {
      _settled[key] = held;
      return Future<EventVisibility?>.value(held);
    }
    final _Waiter waiter = _Waiter(wanted);
    _Job? job = _jobs[key];
    if (job == null) {
      job = _Job(key, compute);
      _jobs[key] = job;
      _queue.add(job);
    }
    job.waiters.add(waiter);
    _pump();
    return waiter.completer.future;
  }

  void _pump() {
    while (_active < maxActive && _queue.isNotEmpty) {
      final _Job job = _queue.removeAt(0);
      if (!job.wanted) {
        _jobs.remove(job.key);
        for (final _Waiter w in job.waiters) {
          if (!w.completer.isCompleted) w.completer.complete(null);
        }
        continue;
      }
      _started++;
      _active++;
      if (_active > _peak) _peak = _active;
      unawaited(_settle(job));
    }
  }

  Future<void> _settle(_Job job) async {
    EventVisibility? result;
    Object? error;
    StackTrace? trace;
    try {
      result = await job.compute();
    } on Object catch (e, s) {
      error = e;
      trace = s;
    }
    _active--;
    _jobs.remove(job.key);
    // A calculation that failed is asked again, never remembered.
    if (result != null &&
        result.cause != CatalogueVisibilityCause.calculationFailed) {
      _settled.remove(job.key);
      _settled[job.key] = result;
      while (_settled.length > capacity) {
        _settled.remove(_settled.keys.first);
      }
    }
    for (final _Waiter w in job.waiters) {
      if (w.completer.isCompleted) continue;
      if (error != null) {
        w.completer.completeError(error, trace);
      } else {
        w.completer.complete(w.wanted() ? result : null);
      }
    }
    _pump();
  }
}

/// The one gate of the app: every event row shares it, so they share work and its limit.
final Provider<EventVisibilityGate> eventVisibilityGateProvider =
    Provider<EventVisibilityGate>((Ref ref) => EventVisibilityGate());

/// What one evaluation reads, and so what its settled copy is keyed by: the place-and-night key with the
/// event id, the event itself, the sky's content (digest) and the forecast cloud over the event's window.
/// The reference instant is not part of it: a settled evaluation is re-projected at any reference.
final class _EvaluationKey extends Equatable {
  const _EvaluationKey(this.key, this.event, this.sky, this.cloudHours);

  final ObserverInputKey key;
  final CelestialEvent event;
  final String sky;
  final List<EventCloudHour> cloudHours;

  @override
  List<Object?> get props => <Object?>[key, event, sky, cloudHours];
}

// --- The local circumstances of a solar eclipse ----------------------------------------------------

/// Finds a solar eclipse's contacts at one site (plan 19-34). A function so a test can script it; the
/// app's reads the bundled kernel and runs [solarEclipseLocal] on the qualified Earth-rotation chain.
typedef SolarEclipseLocalizer = Future<SolarEclipseLocalOutcome> Function(
    CelestialEvent event, ObservingSite site);

final Provider<SolarEclipseLocalizer> solarEclipseLocalizerProvider =
    Provider<SolarEclipseLocalizer>((Ref ref) =>
        (CelestialEvent event, ObservingSite site) async => solarEclipseLocal(
              await BundledKernel.shared(),
              event,
              site,
              // The Earth-rotation end and the verified time-scale limit are JplOperationCoverage's alone.
              timeLimit: (DateTime from, DateTime to) =>
                  const JplOperationCoverage().qualifiedTimeWindow(from, to).limit,
            ));

// --- Keys --------------------------------------------------------------------------------------

/// The identity of one event's evaluation for the night of a frame date: the shared night key (place, zone,
/// effective height and source, frame) under the event model, with the event id as identity.
final ProviderFamily<ObserverInputKey?, EventVisibilityRequest>
    eventVisibilityInputKeyFamily =
    Provider.family<ObserverInputKey?, EventVisibilityRequest>(
        (Ref ref, EventVisibilityRequest request) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  final ObserverInputKey night =
      nightKeyFor(site, request.frameDate, model: eventVisibilityModel);
  return ObserverInputKey(
    latitude: night.latitude,
    longitude: night.longitude,
    model: night.model,
    instant: night.instant,
    identity: '${night.identity}|${request.event.id}',
    astronomyHeight: night.astronomyHeight,
  );
});

// --- Weather over the event's window -----------------------------------------------------------

/// The forecast cloud hour by hour over `[start, end)`, on the forecast's own hour marks. An hour the
/// forecast does not cover (outside the retained window, not covered, invalid, or no forecast at all)
/// keeps a null fraction: the cloud is never assumed clear and never inferred.
List<EventCloudHour> eventCloudHoursFor({
  required DataEnvelope<WeatherForecast>? weather,
  required DateTime start,
  required DateTime end,
  required DateTime now,
  required (DateTime, DateTime)? supported,
}) {
  final DateTime s = start.toUtc();
  final DateTime e = end.toUtc();
  if (!e.isAfter(s)) return const <EventCloudHour>[];
  final WeatherForecast? forecast = weather?.payload;
  final int phase =
      forecast == null || forecast.hours.isEmpty ? 0 : forecast.hours.first.time.toUtc().minute;
  DateTime first = DateTime.utc(s.year, s.month, s.day, s.hour, phase);
  if (first.isAfter(s)) first = first.subtract(const Duration(hours: 1));
  final List<EventCloudHour> hours = <EventCloudHour>[];
  for (DateTime h = first; h.isBefore(e); h = h.add(const Duration(hours: 1))) {
    double? fraction;
    if (weather != null) {
      final WeatherGuidanceEligibility eligibility =
          WeatherGuidanceEligibility.evaluate(
        envelope: weather,
        instants: <DateTime>[h],
        now: now,
        supported: supported,
      );
      final HourlyForecast? covered = eligibility.usable
          ? WeatherGuidanceEligibility.hourAt(forecast, h)
          : null;
      if (covered != null) {
        fraction = covered.cloudCover.clamp(0, 100).toDouble() / 100;
      }
    }
    hours.add(EventCloudHour(start: h, cloudFraction: fraction));
  }
  return hours;
}

// --- The scientific provider --------------------------------------------------------------------

typedef _TargetGeometry = ({
  CatalogueVisibilityGeometry? geometry,
  CatalogueVisibilityCause? cause,
  CataloguePositionLimit? limit
});

Future<_TargetGeometry> _geometryOf(
  EventTarget target, {
  required IQualifiedObservingEphemeris ephemeris,
  required AstronomyObserverSite site,
  required DateTime start,
  required DateTime end,
}) async {
  AstronomyOutcome<AstronomyTrajectory> outcome;
  try {
    outcome = switch (target) {
      BodyEventTarget(:final CelestialBody body) =>
        await ephemeris.altitudeTrajectory(
            body: body, start: start, end: end, site: site),
      FixedEventTarget(:final double raDegrees, :final double decDegrees) =>
        await ephemeris.fixedTrajectory(
            ra: raDegrees, dec: decDegrees, start: start, end: end, site: site),
    };
  } on Object catch (error) {
    outcome = AstronomyFailure<AstronomyTrajectory>(
        AstronomyFailureKind.calculation,
        recoverable: false,
        cause: error);
  }
  switch (outcome) {
    case AstronomyComputed<AstronomyTrajectory>(:final AstronomyTrajectory value):
      return (
        geometry: CatalogueVisibilityGeometry(step: value.step, samples: <CatalogueGeometrySample>[
          for (final AstronomyAltitudeSample sample in value.samples)
            CatalogueGeometrySample(sample.utc, sample.altitudeDegrees),
        ]),
        cause: null,
        limit: null,
      );
    case AstronomyDateUnsupported<AstronomyTrajectory>():
      return (
        geometry: null,
        cause: CatalogueVisibilityCause.unsupportedPosition,
        limit: CataloguePositionLimit.dateNotSupported,
      );
    case AstronomyVerifiedHeightRequired<AstronomyTrajectory>():
      return (
        geometry: null,
        cause: CatalogueVisibilityCause.unsupportedPosition,
        limit: CataloguePositionLimit.needsHeight,
      );
    case AstronomyFailure<AstronomyTrajectory>():
      return (
        geometry: null,
        cause: CatalogueVisibilityCause.calculationFailed,
        limit: CataloguePositionLimit.unavailable,
      );
  }
}

/// The brightness of [target] at [instant] from the qualified engine's own magnitude, or unknown when
/// the target has none (a fixed direction) or the engine cannot answer.
Future<CatalogueVisibilityMagnitude> _magnitudeOf(
  EventTarget target, {
  required IQualifiedAstroEngine engine,
  required AstronomyObserverSite site,
  required DateTime instant,
}) async {
  if (target is! BodyEventTarget) {
    return const CatalogueVisibilityMagnitude.unknown();
  }
  try {
    final Either<Failure, CelestialPosition> position = await engine
        .getPositionForSite(body: target.body, time: instant, site: site);
    return position.fold(
      (Failure _) => const CatalogueVisibilityMagnitude.unknown(),
      (CelestialPosition p) => p.magnitude.isFinite
          ? CatalogueVisibilityMagnitude.visual(p.magnitude)
          : const CatalogueVisibilityMagnitude.unknown(),
    );
  } on Object {
    return const CatalogueVisibilityMagnitude.unknown();
  }
}

/// The event's rating for the night of the request's frame date, or pending while an input is still being
/// settled. A new place, height, night or event is a new evaluation in the same frame; a minute tick is not.
/// Read through [eventVisibilityStateFamily] (that is `settledForKey`), never straight from this provider.
final FutureProviderFamily<CurrentInput<EventVisibility>, EventVisibilityRequest>
    eventVisibilityFamily =
    FutureProvider.family<CurrentInput<EventVisibility>, EventVisibilityRequest>(
        (Ref ref, EventVisibilityRequest request) async {
  final DateTime frameDate = request.frameDate;
  final CelestialEvent event = request.event;
  final ObserverInputKey? key = ref.watch(eventVisibilityInputKeyFamily(request));
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyFamily(frameDate));
  final ObserverInputKey? skyKey = ref.watch(skySamplesInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  final DateTime? selectedFrame = ref.watch(selectedNightFrameProvider);
  if (key == null || nightKey == null || skyKey == null || site == null) {
    return CurrentInput<EventVisibility>.pending(key);
  }
  // Set when this build is replaced (a new place, night or event): nothing after that is published, and
  // work that has not started is not started.
  bool superseded = false;
  ref.onDispose(() => superseded = true);
  final CurrentInput<EventVisibility> pending = CurrentInput<EventVisibility>.pending(key);

  // An instant event is never rated, so it needs no night, sky or trajectory.
  if (!event.isRateable) {
    return CurrentInput<EventVisibility>.ready(
        key, EventVisibility.informational(reference: event.occurrenceUtc.toUtc()),
        availability: Availability.available);
  }

  final CurrentInput<AstronomyOutcome<ObservingNight>> night =
      await ref.watch(nightPlotResultFamily(frameDate).future);
  if (superseded || night.key != nightKey) return pending;
  final AstronomyOutcome<ObservingNight>? outcome = night.value;
  if (outcome == null) return pending;

  DateTime selectedInstant() =>
      (ref.read(astrContextProvider).valueOrNull?.selectedDate ?? frameDate)
          .toUtc();
  final bool frameIsSelected = selectedFrame == frameDate;

  EventVisibility unavailable(CatalogueVisibilityCause cause,
          {CataloguePositionLimit? limit}) =>
      EventVisibility.projected(
          CatalogueVisibilityScience.unavailable(cause,
              nightStart: frameDate.toUtc(), nightEnd: frameDate.toUtc(), limit: limit),
          eventReferenceFor(
              frameIsSelected: frameIsSelected,
              selectedInstant: selectedInstant(),
              nightStart: frameDate.toUtc()));

  // A solar eclipse is a daytime event: the night is not part of its rating, but the frame's reference
  // instant is the same one every other event of the frame reads, so the night is still read for it.
  final bool solar = event.type == EventType.solarEclipse;
  NightInterval? nightInterval;
  DateTime? polarFrameStart;
  switch (outcome) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval value):
      nightInterval = value;
    case AstronomyComputed<ObservingNight>(value: final ObservingNight none):
      // Polar day: a computed answer with no night, so a rateable event of the night has no verdict. A solar
      // eclipse needs none, so it is rated on its own window.
      if (!solar) {
        return CurrentInput<EventVisibility>.ready(
            key,
            EventVisibility.noNight(
                reference: eventReferenceFor(
                    frameIsSelected: frameIsSelected,
                    selectedInstant: selectedInstant(),
                    nightStart: none.frameStart.toUtc())),
            availability: Availability.available);
      }
      polarFrameStart = none.frameStart.toUtc();
    case AstronomyDateUnsupported<ObservingNight>():
      return CurrentInput<EventVisibility>.ready(
          key,
          unavailable(CatalogueVisibilityCause.unsupportedPosition,
              limit: CataloguePositionLimit.dateNotSupported),
          availability: Availability.missingCoverage);
    case AstronomyVerifiedHeightRequired<ObservingNight>():
      return CurrentInput<EventVisibility>.ready(
          key,
          unavailable(CatalogueVisibilityCause.unsupportedPosition,
              limit: CataloguePositionLimit.needsHeight),
          availability: Availability.unavailable);
    case AstronomyFailure<ObservingNight>():
      return CurrentInput<EventVisibility>.ready(
          key,
          unavailable(CatalogueVisibilityCause.calculationFailed,
              limit: CataloguePositionLimit.unavailable),
          availability: Availability.unavailable);
  }

  final DateTime reference = eventReferenceFor(
      frameIsSelected: frameIsSelected,
      selectedInstant: selectedInstant(),
      nightStart: nightInterval?.start.toUtc() ?? polarFrameStart!);

  if (solar) {
    return _solarEclipseVisibility(
      ref,
      key: key,
      event: event,
      site: site,
      night: nightInterval,
      reference: reference,
      isSuperseded: () => superseded,
      pending: pending,
    );
  }
  final NightInterval interval = nightInterval!;

  // An event whose window never meets the night has no opportunity: no sky or trajectory is needed.
  final EventClip? clip = clipToAllowedWindow(event, interval);
  if (clip == null) {
    return CurrentInput<EventVisibility>.ready(
        key, EventVisibility.noOpportunity(reference: reference),
        availability: Availability.available);
  }

  final CurrentInput<SkySampleSet> sky =
      await ref.watch(skySamplesResultFamily(frameDate).future);
  if (superseded || sky.key != skyKey) return pending;
  if (sky.isLoading) return pending;
  final SkySampleSet? set = sky.value;
  if (set == null) {
    final bool zone = sky.limits
        .any((InputLimit l) => l.input == GuidanceInput.lightPollution);
    return CurrentInput<EventVisibility>.ready(
        key,
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(
                zone
                    ? CatalogueVisibilityCause.unavailableZone
                    : CatalogueVisibilityCause.skyUnavailable,
                nightStart: clip.start,
                nightEnd: clip.end),
            reference),
        availability: sky.availability ?? Availability.unavailable);
  }
  // The sample set must stand on the models and place the key names, as the Objects rows require.
  const double tolerance = 1e-9;
  if (set.model != skySamplesModel ||
      set.verdictModel != skyVerdictModel ||
      (set.latitude - skyKey.latitude).abs() > tolerance ||
      (set.longitude - skyKey.longitude).abs() > tolerance) {
    return CurrentInput<EventVisibility>.ready(
        key,
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(
                CatalogueVisibilityCause.skyUnavailable,
                nightStart: clip.start,
                nightEnd: clip.end),
            reference),
        availability: Availability.unavailable);
  }

  // The forecast over the event's window, hour by hour, restricted to this frame. A forecast that cannot
  // be read leaves every hour uncovered; it is never read as cloud.
  DataEnvelope<WeatherForecast>? weather;
  try {
    weather = await ref.watch(weatherForecastProvider.future);
  } on Object {
    weather = null;
  }
  if (superseded) return pending;
  final DateTime frameStart = interval.frameStart.toUtc();
  final DateTime frameEnd = interval.frameEnd.toUtc();
  final DateTime windowStart = event.allowedStartUtc!.toUtc().isAfter(frameStart)
      ? event.allowedStartUtc!.toUtc()
      : frameStart;
  final DateTime windowEnd = event.allowedEndUtc!.toUtc().isBefore(frameEnd)
      ? event.allowedEndUtc!.toUtc()
      : frameEnd;
  final List<EventCloudHour> cloudHours = eventCloudHoursFor(
    weather: weather,
    start: windowStart,
    end: windowEnd,
    now: ref.read(observerClockProvider)(),
    supported: weather == null
        ? null
        : ref.read(weatherSupportedWindowProvider)(
            GeoLocation(latitude: site.latitudeDegrees, longitude: site.longitudeDegrees)),
  );

  final IQualifiedObservingEphemeris ephemeris =
      ref.watch(qualifiedObservingEphemerisProvider);
  final IQualifiedAstroEngine engine = ref.watch(qualifiedAstroEngineProvider);
  final EventVisibilityGate gate = ref.watch(eventVisibilityGateProvider);

  final List<CatalogueSkyHour> hours = catalogueSkyHoursOf(set);
  DateTime? oldest;
  for (final SkySample s in set.samples) {
    final DateTime? saved = s.cloud.updatedAt;
    if (s.cloud.isForecast &&
        saved != null &&
        (oldest == null || saved.isBefore(oldest))) {
      oldest = saved.toUtc();
    }
  }
  final DateTime? cloudSavedAt = oldest;
  final bool stale = sky.availability == Availability.stale;

  final EventVisibility? settled = await gate.run(
    _EvaluationKey(key, event, skyFingerprint(set), cloudHours),
    wanted: () => !superseded,
    compute: () async {
      // Each target's altitude over exactly the clipped interval; a typed outcome that is not a curve
      // names the limit, and a gap is never bridged.
      final List<CatalogueVisibilityGeometry> geometries = <CatalogueVisibilityGeometry>[];
      CatalogueVisibilityCause? geometryCause;
      CataloguePositionLimit? geometryLimit;
      for (final EventTarget target in event.targets) {
        final _TargetGeometry g = await _geometryOf(target,
            ephemeris: ephemeris, site: site, start: clip.start, end: clip.end);
        if (g.geometry == null) {
          geometryCause ??= g.cause ?? CatalogueVisibilityCause.calculationFailed;
          geometryLimit ??= g.limit;
        } else {
          geometries.add(g.geometry!);
        }
      }
      final DateTime middle = clip.start.add(Duration(
          milliseconds: clip.end.difference(clip.start).inMilliseconds ~/ 2));
      final List<CatalogueVisibilityMagnitude> magnitudes = <CatalogueVisibilityMagnitude>[
        for (final EventTarget target in event.targets)
          await _magnitudeOf(target, engine: engine, site: site, instant: middle),
      ];
      return evaluateEventVisibility(EventVisibilityInput(
        event: event,
        night: interval,
        skyHours: hours,
        geometries: geometries,
        geometryCause: geometryCause,
        geometryLimit: geometryLimit,
        magnitudes: magnitudes,
        cloudHours: cloudHours,
        cloudSavedAt: cloudSavedAt,
        reference: reference,
      ));
    },
  );
  if (superseded || settled == null) return pending;
  // Staleness changes no calculated value, only a disclosure: the settled copy is built as not stale and
  // the current flag is applied to what is read from it.
  return CurrentInput<EventVisibility>.ready(
    key,
    _projectedAt(settled, reference, stale: stale),
    availability: sky.availability,
    reason: sky.reason,
  );
});

/// Rates a solar eclipse for this place (plan 19-34): its contacts at the site, then the observable share of
/// the local window with the forecast cloud over it. No night and no sky hour is read, so a polar-day frame
/// and a Zone or sky failure cannot hide a daytime event. The work (the contacts, the Sun's altitude and the
/// rule) runs inside the shared gate, so it is bounded and a settled copy is kept.
Future<CurrentInput<EventVisibility>> _solarEclipseVisibility(
  Ref ref, {
  required ObserverInputKey key,
  required CelestialEvent event,
  required AstronomyObserverSite site,
  required NightInterval? night,
  required DateTime reference,
  required bool Function() isSuperseded,
  required CurrentInput<EventVisibility> pending,
}) async {
  final DateTime globalStart = event.allowedStartUtc!.toUtc();
  final DateTime globalEnd = event.allowedEndUtc!.toUtc();
  final AstronomyHeight? height = const JplOperationCoverage().effectiveHeight(site);
  if (height == null) {
    return CurrentInput<EventVisibility>.ready(
        key,
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(CatalogueVisibilityCause.unsupportedPosition,
                nightStart: globalStart,
                nightEnd: globalEnd,
                limit: CataloguePositionLimit.needsHeight),
            reference),
        availability: Availability.unavailable);
  }

  // The forecast over the whole global span, hour by hour: the local window is inside it, and a forecast
  // that cannot be read leaves every hour uncovered (never read as cloud).
  DataEnvelope<WeatherForecast>? weather;
  try {
    weather = await ref.watch(weatherForecastProvider.future);
  } on Object {
    weather = null;
  }
  if (isSuperseded()) return pending;
  final List<EventCloudHour> cloudHours = eventCloudHoursFor(
    weather: weather,
    start: globalStart,
    end: globalEnd,
    now: ref.read(observerClockProvider)(),
    supported: weather == null
        ? null
        : ref.read(weatherSupportedWindowProvider)(
            GeoLocation(latitude: site.latitudeDegrees, longitude: site.longitudeDegrees)),
  );
  final bool anyCloud = cloudHours.any((EventCloudHour h) => h.cloudFraction != null);
  final DateTime? cloudSavedAt = anyCloud ? weather?.provenance?.fetchedAt?.toUtc() : null;
  final bool stale = weather?.availability == Availability.stale;

  final SolarEclipseLocalizer localize = ref.watch(solarEclipseLocalizerProvider);
  final IQualifiedObservingEphemeris ephemeris = ref.watch(qualifiedObservingEphemerisProvider);
  final EventVisibilityGate gate = ref.watch(eventVisibilityGateProvider);

  final EventVisibility? settled = await gate.run(
    _EvaluationKey(key, event, 'solar-eclipse-local-1', cloudHours),
    wanted: () => !isSuperseded(),
    compute: () async {
      EventLocalWindow? window;
      CatalogueVisibilityCause? cause;
      CataloguePositionLimit? limit;
      try {
        switch (await localize(event, observingSiteFor(site, height))) {
          case SolarEclipseLocalFound(:final SolarEclipseLocal local):
            window = EventLocalWindow(start: local.firstContactUtc, end: local.lastContactUtc);
          case SolarEclipseLocalAbsent():
            // The shadow never touches this place: complete evidence, Not visible.
            break;
          case SolarEclipseLocalUnsupported():
            // Past the qualified Earth-rotation range: named, never guessed.
            cause = CatalogueVisibilityCause.unsupportedPosition;
            limit = CataloguePositionLimit.dateNotSupported;
        }
      } on Object {
        cause = CatalogueVisibilityCause.calculationFailed;
        limit = CataloguePositionLimit.unavailable;
      }
      final List<CatalogueVisibilityGeometry> geometries = <CatalogueVisibilityGeometry>[];
      if (window != null) {
        final _TargetGeometry g = await _geometryOf(const BodyEventTarget(CelestialBody.sun),
            ephemeris: ephemeris, site: site, start: window.start, end: window.end);
        if (g.geometry == null) {
          cause = g.cause ?? CatalogueVisibilityCause.calculationFailed;
          limit = g.limit;
        } else {
          geometries.add(g.geometry!);
        }
      }
      return evaluateEventVisibility(EventVisibilityInput(
        event: event,
        night: night,
        noNight: night == null,
        geometries: geometries,
        geometryCause: cause,
        geometryLimit: limit,
        cloudHours: cloudHours,
        localWindow: window,
        cloudSavedAt: cloudSavedAt,
        reference: reference,
      ));
    },
  );
  if (isSuperseded() || settled == null) return pending;
  final bool dateLimit = settled.science?.limit == CataloguePositionLimit.dateNotSupported;
  return CurrentInput<EventVisibility>.ready(
    key,
    _projectedAt(settled, reference, stale: stale),
    availability: dateLimit
        ? Availability.missingCoverage
        : settled.status == EventVisibilityStatus.unavailable
            ? Availability.unavailable
            : weather?.availability == Availability.stale
                ? Availability.stale
                : Availability.available,
  );
}

EventVisibility _projectedAt(EventVisibility value, DateTime reference,
    {required bool stale}) {
  final CatalogueVisibilityScience? science = value.science;
  if (science == null) return value;
  return EventVisibility.projected(science.withCloudStale(stale: stale), reference);
}

// --- What a screen reads ---------------------------------------------------------------------------

/// The reference instant of the night of a frame date, or null while it is not known: the observer's
/// selected instant for the selected night, the night's start for any other (see [eventReferenceFor]).
final ProviderFamily<DateTime?, DateTime> eventReferenceFamily =
    Provider.family<DateTime?, DateTime>((Ref ref, DateTime frameDate) {
  final DateTime? selectedFrame = ref.watch(selectedNightFrameProvider);
  final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
  final AstronomyOutcome<ObservingNight>? outcome =
      ref.watch(nightPlotResultFamily(frameDate)).valueOrNull?.value;
  DateTime? nightStart;
  if (outcome case AstronomyComputed<ObservingNight>(:final ObservingNight value)) {
    nightStart = value is NightInterval ? value.start.toUtc() : value.frameStart.toUtc();
  }
  if (observer == null || nightStart == null) return null;
  return eventReferenceFor(
      frameIsSelected: selectedFrame == frameDate,
      selectedInstant: observer.selectedDate.toUtc(),
      nightStart: nightStart);
});

/// The settled rating for the request (T-19-20): a same-key reload keeps the value quietly; a new place,
/// height, night or event is pending in the same frame under the new key, so another selection's rating
/// never shows under this one. The value is projected at the current reference, so a tick moves the
/// words and asks for nothing.
final ProviderFamily<CurrentInput<EventVisibility>, EventVisibilityRequest>
    eventVisibilityStateFamily =
    Provider.family<CurrentInput<EventVisibility>, EventVisibilityRequest>(
        (Ref ref, EventVisibilityRequest request) {
  final CurrentInput<EventVisibility> settled = settledForKey(
      ref.watch(eventVisibilityFamily(request)),
      ref.watch(eventVisibilityInputKeyFamily(request)));
  final EventVisibility? value = settled.value;
  if (value == null) return settled;
  final DateTime? reference = ref.watch(eventReferenceFamily(request.frameDate));
  if (reference == null || value.reference == reference) return settled;
  return CurrentInput<EventVisibility>.ready(settled.key, value.at(reference),
      availability: settled.availability,
      reason: settled.reason,
      provenance: settled.provenance);
});
