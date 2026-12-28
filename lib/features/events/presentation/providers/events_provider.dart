// The events of an observing night (Phase 19 plan 15; CONTEXT "Events of today" and "Upcoming events",
// D-01, D-02, D-05, D-17).
//
// An observing night is a place plus a frame date, so the events of Home's selected night and of each
// Upcoming date are one family read for different frame dates, not two code paths:
//
//  * [eventSourceOutcomeFamily] asks [celestialEventSourceProvider] for the frame once per place and date.
//  * [eventsOfNightFamily] is the keyed, scientific result. Its key is the night's (place, zone, effective
//    height, frame date) under the model 'events-night-1'. It reads the key before any await, applies the
//    frame ownership rules to the source's answer and rates every candidate through
//    [eventVisibilityFamily]. A superseded build returns pending and never publishes.
//  * [eventsOfNightStateFamily] is what screens read: the settled result for the current key. A new place
//    or date is pending in the same frame, so the previous selection's rows are never shown under it.
//
// Four outcomes stay distinct (see event_night.dart): a valid empty period, a date outside coverage, a
// source failure and a frame with no night. An outage is never an empty period and an unsupported date is
// never a Retry.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart';
import '../../domain/entities/celestial_event.dart';
import '../../domain/entities/event_night.dart';
import '../../domain/entities/event_source_outcome.dart';
import '../../domain/entities/event_visibility.dart';
import '../../domain/logic/event_frames.dart';
import '../../domain/logic/event_ownership.dart';
import '../../domain/services/i_celestial_event_source.dart';
import 'event_source_provider.dart';
import 'event_visibility_provider.dart';

/// The scientific key's model string.
const String eventsOfNightModel = 'events-night-1';

/// The identity of the events of the night of a frame date: the shared night key (place, zone, effective
/// height and source, frame) under the events model. Null before there is a place.
final ProviderFamily<ObserverInputKey?, DateTime> eventsOfNightInputKeyFamily =
    Provider.family<ObserverInputKey?, DateTime>((Ref ref, DateTime frameDate) {
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (site == null) return null;
  return nightKeyFor(site, frameDate, model: eventsOfNightModel);
});

/// A rating that could not be read for [request], as a failed input rather than an uncaught error.
Future<CurrentInput<EventVisibility>> _evaluationOf(
  Ref ref,
  EventVisibilityRequest request,
) async {
  final Future<CurrentInput<EventVisibility>> pending =
      ref.watch(eventVisibilityFamily(request).future);
  try {
    return await pending;
  } on Object catch (error) {
    return CurrentInput<EventVisibility>.failed(
        ref.read(eventVisibilityInputKeyFamily(request)), error,
        availability: Availability.unavailable);
  }
}

/// Whether an overlap candidate is listed in a frame: only when its clipped opportunity there is rated or
/// Too cloudy. A Not visible secondary, one with no night, one that ended, one not scored and one that
/// could not be read are dropped.
bool _listedAsOverlap(EventVisibility visibility) =>
    visibility.status == EventVisibilityStatus.rated ||
    visibility.status == EventVisibilityStatus.tooCloudy;

/// What the source answered for the frame of `frameDate`, tagged with the night key read before the call.
/// It is its own provider so that a change in the ratings (the sky settling, a forecast refresh) re-reads the
/// ratings and never scans the sky for events again; only a new place or date, or Retry, asks the source.
final FutureProviderFamily<CurrentInput<EventSourceOutcome>, DateTime> eventSourceOutcomeFamily =
    FutureProvider.family<CurrentInput<EventSourceOutcome>, DateTime>((Ref ref, DateTime frameDate) async {
  final ObserverInputKey? key = ref.watch(eventsOfNightInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || site == null) return CurrentInput<EventSourceOutcome>.pending(key);
  final ICelestialEventSource source = ref.watch(celestialEventSourceProvider);
  EventSourceOutcome outcome;
  try {
    final EventFrame frame = eventFrameFor(tz.getLocation(site.timeZoneId), frameDate);
    outcome = await source.eventsBetween(startUtc: frame.startUtc, endUtc: frame.endUtc);
  } on Object catch (error) {
    // A source (or a zone) that throws instead of answering is a failure, not an empty period.
    outcome = EventsFailure(
      AstroCalculationFailure('Could not calculate the events.', AstronomyFailureKind.calculation,
          recoverable: false, cause: error),
      recoverable: false,
    );
  }
  return CurrentInput<EventSourceOutcome>.ready(key, outcome);
});

/// The events of the night of `frameDate` (the UTC midnight of the civil date the night begins on), rated
/// for that night, or pending while an input is still being settled.
///
/// Ownership: an event belongs to the frame that contains its occurrence, so one at 01:30 after midnight is
/// listed under the night that began the evening before. A rateable event whose allowed window only
/// overlaps the frame is listed there too when its clipped opportunity is rated or Too cloudy; otherwise it
/// is dropped. Rows are in time order.
///
/// Read through [eventsOfNightStateFamily] (that is `settledForKey`), never straight from this provider.
final FutureProviderFamily<CurrentInput<EventNight>, DateTime> eventsOfNightFamily =
    FutureProvider.family<CurrentInput<EventNight>, DateTime>((Ref ref, DateTime frameDate) async {
  // The key is read before any await, so a reply belongs to the key it was asked for.
  final ObserverInputKey? key = ref.watch(eventsOfNightInputKeyFamily(frameDate));
  final ObserverInputKey? nightKey = ref.watch(nightPlotInputKeyFamily(frameDate));
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  if (key == null || nightKey == null || site == null) {
    return CurrentInput<EventNight>.pending(key);
  }
  // Set when this build is replaced (a new place or date, or Retry): nothing after that is published.
  bool superseded = false;
  ref.onDispose(() => superseded = true);
  final CurrentInput<EventNight> pending = CurrentInput<EventNight>.pending(key);

  final CurrentInput<EventSourceOutcome> answered = await ref.watch(eventSourceOutcomeFamily(frameDate).future);
  if (superseded || answered.key != key) return pending;
  final EventSourceOutcome? outcome = answered.value;
  if (outcome == null) return pending;

  final tz.Location zone;
  try {
    zone = tz.getLocation(site.timeZoneId);
  } on Object catch (error) {
    return CurrentInput<EventNight>.ready(
      key,
      EventNight.sourceFailure(
        frameDate: frameDate,
        failure: AstroCalculationFailure('Could not calculate the events.', AstronomyFailureKind.calculation,
            recoverable: false, cause: error),
        recoverable: false,
      ),
      availability: Availability.unavailable,
    );
  }
  final EventFrame frame = eventFrameFor(zone, frameDate);

  switch (outcome) {
    case EventsDateUnsupported(:final AstronomyCoverageLimit limit):
      return CurrentInput<EventNight>.ready(
        key,
        EventNight.dateUnsupported(frameDate: frameDate, limit: limit),
        availability: Availability.missingCoverage,
      );
    case EventsFailure(failure: final Failure f, :final bool recoverable):
      return CurrentInput<EventNight>.ready(
        key,
        EventNight.sourceFailure(frameDate: frameDate, failure: f, recoverable: recoverable),
        availability: Availability.unavailable,
      );
    case EventsComputed(:final List<CelestialEvent> events):
      // The night itself: only its existence matters here (a frame with no night keeps its informational
      // rows and gives a rateable row no verdict). An unsupported or failed night leaves each rateable
      // row with the typed limit its own evaluation reports, rather than failing the list.
      final CurrentInput<AstronomyOutcome<ObservingNight>> night =
          await ref.watch(nightPlotResultFamily(frameDate).future);
      if (superseded || night.key != nightKey) return pending;
      final AstronomyOutcome<ObservingNight>? nightOutcome = night.value;
      if (nightOutcome == null) return pending;
      final bool noNight = switch (nightOutcome) {
        AstronomyComputed<ObservingNight>(:final ObservingNight value) => value is NoNight,
        _ => false,
      };

      final List<CelestialEvent> candidates =
          eventsOwnedBy(events, zone, frameDate, includeOverlap: true);
      final List<EventVisibilityRequest> requests = <EventVisibilityRequest>[
        for (final CelestialEvent event in candidates) (frameDate: frameDate, event: event),
      ];
      // Every evaluation is started now and goes through the shared gate (four at a time); the results
      // are awaited one by one, so there is no unbounded fan-out here.
      final List<Future<CurrentInput<EventVisibility>>> evaluations = <Future<CurrentInput<EventVisibility>>>[
        for (final EventVisibilityRequest request in requests) _evaluationOf(ref, request),
      ];
      final List<EvaluatedEvent> rows = <EvaluatedEvent>[];
      for (int i = 0; i < requests.length; i++) {
        final CurrentInput<EventVisibility> evaluated = await evaluations[i];
        if (superseded) return pending;
        final EventVisibilityRequest request = requests[i];
        final ObserverInputKey? evaluationKey = ref.read(eventVisibilityInputKeyFamily(request));
        // An evaluation that is still being settled, or that answered for another key, makes the whole
        // night pending: no row is listed from an answer that is not current.
        if (evaluated.isLoading || evaluated.key != evaluationKey) return pending;
        final EventFrameRole role = frame.contains(request.event.occurrenceUtc)
            ? EventFrameRole.occurrence
            : EventFrameRole.overlap;
        if (role == EventFrameRole.overlap) {
          final EventVisibility? visibility = evaluated.value;
          if (visibility == null || !_listedAsOverlap(visibility)) continue;
        }
        rows.add(EvaluatedEvent(event: request.event, role: role, visibility: evaluated));
      }
      rows.sort((EvaluatedEvent a, EvaluatedEvent b) {
        final int byTime = a.event.occurrenceUtc.compareTo(b.event.occurrenceUtc);
        return byTime != 0 ? byTime : a.event.id.compareTo(b.event.id);
      });
      return CurrentInput<EventNight>.ready(
        key,
        EventNight.computed(frameDate: frameDate, rows: rows, noNight: noNight),
        availability: Availability.available,
      );
  }
});

/// The settled events of the night of a frame date (T-19-23, D-05): a same-key reload keeps the rows
/// quietly; a new place, height or date is pending in the same frame under the new key, so another
/// selection's rows never show under this one. Each row's rating is re-read through
/// [eventVisibilityStateFamily], so a clock tick moves the words (Ended, time left) and asks for nothing.
final ProviderFamily<CurrentInput<EventNight>, DateTime> eventsOfNightStateFamily =
    Provider.family<CurrentInput<EventNight>, DateTime>((Ref ref, DateTime frameDate) {
  final CurrentInput<EventNight> settled = settledForKey(
      ref.watch(eventsOfNightFamily(frameDate)), ref.watch(eventsOfNightInputKeyFamily(frameDate)));
  final EventNight? night = settled.value;
  if (night == null || night.rows.isEmpty) return settled;
  final List<EvaluatedEvent> rows = <EvaluatedEvent>[
    for (final EvaluatedEvent row in night.rows)
      () {
        final CurrentInput<EventVisibility> current =
            ref.watch(eventVisibilityStateFamily((frameDate: frameDate, event: row.event)));
        // A rating that is momentarily pending keeps the row's own settled rating for this same key.
        return current.value == null ? row : row.withVisibility(current);
      }(),
  ];
  return CurrentInput<EventNight>.ready(
    settled.key,
    EventNight.computed(frameDate: frameDate, rows: rows, noNight: night.noNight),
    availability: settled.availability,
    reason: settled.reason,
    provenance: settled.provenance,
  );
});

/// Asks again for the events of the night of [frameDate], only after a recoverable source failure. An
/// unsupported date, a computed night (empty or not) and a night that is still pending are left alone:
/// Retry cannot help any of them.
void retryEventsOfNight(WidgetRef ref, DateTime frameDate) =>
    retryEventsOfNightIn(ProviderScope.containerOf(ref.context, listen: false), frameDate);

/// [retryEventsOfNight] on a container.
void retryEventsOfNightIn(ProviderContainer container, DateTime frameDate) {
  final CurrentInput<EventNight> state = container.read(eventsOfNightStateFamily(frameDate));
  if (state.isLoading) return;
  final EventNight? night = state.value;
  if (night != null ? !night.canRetry : state.error == null) return;
  container.invalidate(eventSourceOutcomeFamily(frameDate));
}

// --- Events of today and Upcoming events ----------------------------------------------------------------

/// Events of today: the settled member of [eventsOfNightStateFamily] for Home's selected observing night,
/// so Home reads the same family Forecast reads. Pending while there is no observer.
final Provider<CurrentInput<EventNight>> eventsOfTodayStateProvider =
    Provider<CurrentInput<EventNight>>((Ref ref) {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  if (frame == null) return const CurrentInput<EventNight>.pending(null);
  return ref.watch(eventsOfNightStateFamily(frame));
});

/// Upcoming events: the seven observing nights after Home's selected night (plus 1 to plus 7 civil dates
/// in the observer's zone), each the settled member of [eventsOfNightStateFamily], grouped by date in date
/// order. A new place, or a date with no settled member yet, is pending in the same frame.
final Provider<UpcomingEvents> upcomingEventsStateProvider = Provider<UpcomingEvents>((Ref ref) {
  final DateTime? frame = ref.watch(selectedNightFrameProvider);
  if (frame == null) return UpcomingEvents(const <UpcomingDate>[]);
  return UpcomingEvents(<UpcomingDate>[
    for (final DateTime date in upcomingFrameDates(frame))
      UpcomingDate(frameDate: date, night: ref.watch(eventsOfNightStateFamily(date))),
  ]);
});
