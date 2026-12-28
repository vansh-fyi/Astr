import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_event.dart';
import '../../../../core/providers/observer_input_provider.dart' show CurrentInput;
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/night_window_provider.dart' show selectedNightFrameProvider;
import '../../domain/entities/event_night.dart';
import '../providers/events_provider.dart';
import 'event_row_model.dart';

/// Home's Events of today (CONTEXT D-14, UX-02): the events of the selected observing night in time order,
/// in the shared [AstrEventList] and [AstrEventRow]. It computes nothing: it reads
/// [eventsOfTodayStateProvider], which is keyed by place and night, and puts each state into the words the
/// list already owns. A new place or night is loading in the same frame, so the previous rows are never
/// drawn under it. No count, no see-all, no cap and no outer card.
///
/// The four outcomes stay apart: a valid empty period is one caption, a source failure is the failure pill
/// with Retry only when it can recover, an unsupported date is its own pill, and a night with no darkness
/// keeps its informational rows under the one no-night pill.
class EventsOfToday extends ConsumerWidget {
  const EventsOfToday({super.key});

  /// The section title.
  static const String title = 'Events of today';

  /// A valid empty period (the owner's OPEN-9 answer).
  static const String emptyCaption = 'No events tonight';

  /// A night with no darkness: Home's existing words.
  static const String noNightCaption = 'The sky does not get dark enough tonight';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CurrentInput<EventNight> state = ref.watch(eventsOfTodayStateProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final DateTime now = ref.watch(observerClockProvider)();
    final EventNight? night = state.isLoading ? null : state.value;

    if (observer == null || state.isLoading) {
      return const AstrEventList(title: title, state: AstrEventListState.loading);
    }
    void retry() {
      final DateTime? frame = ref.read(selectedNightFrameProvider);
      if (frame != null) retryEventsOfNight(ref, frame);
    }

    if (night == null) {
      // The night could not be built at all: a failure, with Retry only when asking again can help.
      return AstrEventList(
          title: title,
          state: AstrEventListState.failure,
          onRetry: state.retryable ? retry : null);
    }
    switch (night.state) {
      case EventNightState.dateUnsupported:
        return const AstrEventList(title: title, state: AstrEventListState.unsupported);
      case EventNightState.sourceFailure:
        return AstrEventList(
            title: title,
            state: AstrEventListState.failure,
            onRetry: night.canRetry ? retry : null);
      case EventNightState.computed:
        break;
    }
    final List<AstrEventGroup> groups = <AstrEventGroup>[
      if (night.rows.isNotEmpty)
        AstrEventGroup(rows: <Widget>[
          for (final EvaluatedEvent row in night.rows) _rowOf(eventRowContent(row, observer, now)),
        ]),
    ];
    if (night.noNight) {
      return AstrEventList(
          title: title, state: AstrEventListState.noNight, groups: groups, caption: noNightCaption);
    }
    if (night.rows.isEmpty) {
      return const AstrEventList(title: title, state: AstrEventListState.empty, caption: emptyCaption);
    }
    return AstrEventList(title: title, state: AstrEventListState.events, groups: groups);
  }

  Widget _rowOf(EventRowContent content) => AstrEventRow(
        name: content.name,
        glyph: content.glyph,
        time: content.time,
        visibility: content.visibility,
      );
}
