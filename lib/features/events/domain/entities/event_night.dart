// The events of one observing night, and of the seven nights after the selected one (Phase 19 plan 15;
// CONTEXT "Events of today" and "Upcoming events", D-05, D-17).
//
// An observing night is a place plus a frame date. The events listed under it are a keyed answer with
// four outcomes that are never folded into each other:
//
//  * a valid empty period: [EventNightState.computed] with no rows;
//  * a date outside the source's coverage: [EventNightState.dateUnsupported], which Retry cannot help;
//  * a source failure: [EventNightState.sourceFailure], recoverable or not;
//  * a frame with no night (polar day): [EventNightState.computed] with [EventNight.noNight] set, the
//    informational rows kept and the rateable rows carrying no verdict.
import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart' show CurrentInput;
import '../../../astronomy/domain/entities/astronomy_outcome.dart' show AstronomyCoverageLimit;
import '../logic/event_ownership.dart' show EventFrameRole;
import 'celestial_event.dart';
import 'event_visibility.dart';

/// How a night's events were obtained.
enum EventNightState {
  /// The source computed the night. The list may be empty: that is a valid empty period.
  computed,

  /// The night lies outside what the source declares it covers. Retrying cannot help.
  dateUnsupported,

  /// The source failed. [EventNight.recoverable] says whether a retry can succeed.
  sourceFailure,
}

/// One event listed under a night, with its role there and its rating for that night.
final class EvaluatedEvent extends Equatable {
  const EvaluatedEvent({required this.event, required this.role, required this.visibility});

  final CelestialEvent event;

  /// [EventFrameRole.occurrence] when the event happens in this night's frame, [EventFrameRole.overlap]
  /// when only its allowed window reaches into it.
  final EventFrameRole role;

  /// The event's rating for this night, read through the keyed evaluation. An informational event carries
  /// [EventVisibilityStatus.informational]; a rateable event in a frame with no night carries
  /// [EventVisibilityStatus.noNight].
  final CurrentInput<EventVisibility> visibility;

  /// The same row with [visibility] replaced, for a re-projection at another reference instant.
  EvaluatedEvent withVisibility(CurrentInput<EventVisibility> next) =>
      EvaluatedEvent(event: event, role: role, visibility: next);

  @override
  List<Object?> get props => <Object?>[
        event,
        role,
        visibility.key,
        visibility.value,
        visibility.isLoading,
        visibility.error,
        visibility.availability,
      ];
}

/// The events of the observing night of [frameDate] (the UTC midnight of the civil date it begins on).
final class EventNight extends Equatable {
  /// The source computed the night. [rows] may be empty.
  EventNight.computed({
    required this.frameDate,
    required Iterable<EvaluatedEvent> rows,
    this.noNight = false,
  })  : state = EventNightState.computed,
        rows = List<EvaluatedEvent>.unmodifiable(rows),
        limit = null,
        failure = null,
        recoverable = false;

  /// The night is outside the source's coverage, for [limit].
  const EventNight.dateUnsupported({required this.frameDate, required AstronomyCoverageLimit this.limit})
      : state = EventNightState.dateUnsupported,
        rows = const <EvaluatedEvent>[],
        noNight = false,
        failure = null,
        recoverable = false;

  /// The source failed with [failure]; [recoverable] says whether a retry can succeed.
  const EventNight.sourceFailure({required this.frameDate, required Failure this.failure, required this.recoverable})
      : state = EventNightState.sourceFailure,
        rows = const <EvaluatedEvent>[],
        noNight = false,
        limit = null;

  final DateTime frameDate;
  final EventNightState state;

  /// The events in time order; always empty unless [state] is [EventNightState.computed].
  final List<EvaluatedEvent> rows;

  /// The Sun stays above the horizon for the whole frame: rateable rows carry no verdict.
  final bool noNight;

  /// Why the night is unsupported, when [state] is [EventNightState.dateUnsupported].
  final AstronomyCoverageLimit? limit;

  /// Why the source failed, when [state] is [EventNightState.sourceFailure].
  final Failure? failure;

  /// Whether a new attempt can succeed, when [state] is [EventNightState.sourceFailure].
  final bool recoverable;

  /// A computed night with nothing in it: a valid empty period, never a failure.
  bool get isEmptyPeriod => state == EventNightState.computed && rows.isEmpty;

  /// Retry is offered for a recoverable source failure only, never for an unsupported date.
  bool get canRetry => state == EventNightState.sourceFailure && recoverable;

  @override
  List<Object?> get props => <Object?>[frameDate, state, rows, noNight, limit, failure?.message, recoverable];
}

/// One of the upcoming dates: its frame date and the settled, keyed events of that night.
final class UpcomingDate extends Equatable {
  const UpcomingDate({required this.frameDate, required this.night});

  final DateTime frameDate;
  final CurrentInput<EventNight> night;

  /// The night's value when it is settled, otherwise null.
  EventNight? get value => night.isLoading ? null : night.value;

  /// Not yet answered for the current place and date.
  bool get isPending => night.isLoading;

  /// The source failed, or the night could not be built at all.
  bool get isFailed =>
      !night.isLoading && (night.error != null || value?.state == EventNightState.sourceFailure);

  /// The date is outside the source's coverage.
  bool get isUnsupported => value?.state == EventNightState.dateUnsupported;

  /// Computed, with nothing in it.
  bool get isEmptyPeriod => value?.isEmptyPeriod ?? false;

  @override
  List<Object?> get props => <Object?>[
        frameDate,
        night.key,
        night.isLoading,
        night.value,
        night.error,
        night.availability,
      ];
}

/// The seven civil dates after the selected night, in date order, each read from the same night-keyed
/// family as Events of today.
final class UpcomingEvents extends Equatable {
  UpcomingEvents(Iterable<UpcomingDate> dates) : dates = List<UpcomingDate>.unmodifiable(dates);

  final List<UpcomingDate> dates;

  /// Nothing is known yet: there are no dates (no observer) or every date is still pending.
  bool get allPending => dates.isEmpty || dates.every((UpcomingDate d) => d.isPending);

  /// At least one date is still pending.
  bool get hasPending => dates.any((UpcomingDate d) => d.isPending);

  /// At least one date failed at the source.
  bool get hasFailure => dates.any((UpcomingDate d) => d.isFailed);

  /// At least one date is outside the source's coverage.
  bool get hasUnsupported => dates.any((UpcomingDate d) => d.isUnsupported);

  /// Every date was computed and none holds an event. A date that is pending, failed or unsupported
  /// is not an empty period, so one such date makes the whole aggregate not empty.
  bool get isEmptyPeriod => dates.isNotEmpty && dates.every((UpcomingDate d) => d.isEmptyPeriod);

  /// The dates with at least one row, in date order.
  List<UpcomingDate> get withRows =>
      <UpcomingDate>[for (final UpcomingDate d in dates) if (d.value?.rows.isNotEmpty ?? false) d];

  @override
  List<Object?> get props => <Object?>[dates];
}
