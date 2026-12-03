import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ionicons/ionicons.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../catalog/presentation/widgets/visibility_graph_widget.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../providers/home_facts_provider.dart';
import 'conditions_card.dart';

/// An object's sheet from Home's highlights: its visibility graph, the day's
/// rise and set times of the Sun and the Moon, and its own transit and set,
/// read in the observed place's time zone, never the phone's.
///
/// RISE AND SET are the typed daily events of the place's civil date
/// (`dayEventSlotsStateProvider`, D-01 to D-03, D-10), the same key and the
/// same words as Home's conditions card, in the shared [AstrEventTimes]: four
/// cells that show a certified time or `--:--`, so a known moonrise stays
/// beside an absent, indeterminate or unavailable moonset, and one note under
/// them that says why ("The Moon doesn't set today", "Moonrise and moonset
/// not supported for this date", "Rise and set times need a verified observer
/// height"). A pending day is four loading cells; a new place, height or date
/// is pending in its first frame, and a late reply for the previous one is
/// dropped. Only a recoverable failure offers a Retry beside the note; it
/// runs the same key's day again, and the graph and readouts stay as they are.
/// The events never wait for the graph, and the graph's markers never decide
/// them.

class CelestialDetailSheet extends ConsumerWidget {
  const CelestialDetailSheet(
      {super.key,
      required this.objectId,
      required this.title,
      required this.subtitle});
  final String objectId;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CelestialObject? object =
        ref.watch(objectDetailNotifierProvider(objectId)).object;
    final CurrentInput<ObjectEvents>? events =
        object == null ? null : ref.watch(objectEventsStateProvider(object));
    String? time(DateTime? instant) => instant == null || observer == null
        ? null
        : observerClock(observer.location, instant);
    // A pending event is loading; a failed or undetermined one is unavailable,
    // never a placeholder time.
    AstrDataState eventState(DateTime? instant) =>
        events == null || events.isLoading || observer == null
            ? AstrDataState.loading
            : events.hasError || instant == null
                ? AstrDataState.unavailable
                : AstrDataState.data;

    // The day's rise and set times: the conditions card's typed events,
    // cells and note, so the two never disagree.
    final CurrentInput<DayEventSlots> day = ref.watch(dayEventSlotsStateProvider);
    final DayEventSlots? slots = day.value;
    final bool today = observer != null && observerIsToday(observer, ref.watch(observerClockProvider)());
    final bool retryable = ConditionsCard.timesRetryable(slots);
    const BodyEvents failed =
        BodyEvents(EventCell.missing(EventGap.unavailable), EventCell.missing(EventGap.unavailable));
    BodyEvents? body(AstronomyOutcome<DailyAstronomyEvents>? outcome, String name) => outcome == null
        ? (day.isLoading ? null : failed)
        : ConditionsCard.eventCells(outcome, body: name, today: today, local: time);
    final BodyEvents? sun = body(slots?.sun, 'Sun');
    final BodyEvents? moon = body(slots?.moon, 'Moon');
    final String? offset = ref.watch(locationOffsetLabelProvider);
    return AstrSheet(
      title: title,
      subtitle: subtitle,
      onClose: () => Navigator.pop(context),
      closeIcon: Ionicons.close,
      children: <Widget>[
        VisibilityGraphWidget(objectId: objectId),
        Column(spacing: AstrSpace.f8, children: <Widget>[
          const AstrSectionHeader('RISE AND SET'),
          AstrEventTimes(
            state: sun == null || moon == null ? AstrDataState.loading : AstrDataState.data,
            sunrise: sun?.rise.value,
            sunset: sun?.set.value,
            moonrise: moon?.rise.value,
            moonset: moon?.set.value,
            note: sun == null || moon == null ? null : ConditionsCard.timesNote(sun: sun, moon: moon, today: today),
            onRetry: retryable ? () => ConditionsCard.retryTimes(ref) : null,
            retryBusy: retryable && ref.watch(dayEventSlotsResultProvider).isLoading,
          ),
        ]),
        AstrReadoutGrid(children: <AstrReadout>[
          AstrReadout(
              label: 'TRANSIT',
              value: time(events?.value?.transit) ?? '--:--',
              state: eventState(events?.value?.transit),
              detail: eventState(events?.value?.transit) ==
                      AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          AstrReadout(
              label: 'SET',
              value: time(events?.value?.set) ?? '--:--',
              state: eventState(events?.value?.set),
              detail: eventState(events?.value?.set) ==
                      AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          // The place's offset; before the place resolves it is loading,
          // never the phone's offset.
          if (offset == null)
            const AstrReadout(label: 'TIMEZONE', state: AstrDataState.loading)
          else
            AstrReadout(label: 'TIMEZONE', value: offset),
        ]),
      ],
    );
  }
}
