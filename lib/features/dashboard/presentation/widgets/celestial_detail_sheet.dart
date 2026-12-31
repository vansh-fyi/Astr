import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../catalog/presentation/widgets/celestial_trivia_card.dart';
import '../../../catalog/presentation/widgets/visibility_graph_widget.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../providers/home_facts_provider.dart';
import 'conditions_card.dart';

/// An object's sheet from Home's Moon card and the Sky Map: its visibility graph, the day's
/// rise and set times of the Sun and the Moon, and its own transit and set,
/// read in the observed place's time zone, never the phone's.
///
/// The four rise and set times, under the graph with no section header, are
/// the typed daily events of the place's civil date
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
  const CelestialDetailSheet({
    super.key,
    required this.objectId,
    required this.title,
    this.subtitle,
    this.details,
    this.footer,
    this.showTrivia = true,
    this.expandTrivia = false,
  });
  final String objectId;
  final String title;
  final String? subtitle;
  final Widget? details;
  final Widget? footer;

  /// Whether the sheet ends with the Trivia card; Home's Moon sheet has none.
  final bool showTrivia;
  final bool expandTrivia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CelestialObject? object = ref.watch(objectDetailNotifierProvider(objectId)).object;
    final ObjectEventsKey? eventsKey = object == null ? null : ObjectEventsKey(object);
    final CurrentInput<ObjectEvents>? events =
        eventsKey == null ? null : ref.watch(objectEventsStateProvider(eventsKey));
    String? time(DateTime? instant) =>
        instant == null || observer == null ? null : observerClock(observer.location, instant);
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

    // The object's own TRANSIT and SET (11-05): its typed day, each readout a
    // time or `--:--`, with one pill under them and Retry beside it only when
    // a new attempt can help. While that Retry runs they are their Loading
    // variant (owner decision, 4 December 2026).
    final bool ownRetryable = events?.value?.recoverable ?? false;
    final bool ownRetrying =
        ownRetryable && eventsKey != null && ref.watch(objectEventsResultProvider(eventsKey)).isLoading;
    final ({EventCell transit, EventCell set, String? note})? own =
        events == null || events.isLoading || observer == null || ownRetrying || object == null
            ? null
            : ownTimes(events, object: object, today: today, local: time);
    return AstrSheet(
      title: title,
      subtitle: subtitle,
      onClose: () => Navigator.pop(context),
      closeIcon: TablerIcons.x,
      footer: footer,
      children: <Widget>[
        if (details case final Widget details) details,
        VisibilityGraphWidget(objectId: objectId),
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
        Column(spacing: AstrSpace.f13, children: <Widget>[
          AstrReadoutGrid(children: <AstrReadout>[
            // Each readout is a time or `--:--`; why is the one pill under
            // the grid. While a Retry runs they are their Loading variant.
            if (own == null)
              const AstrReadout(label: 'TRANSIT', state: AstrDataState.loading)
            else
              AstrReadout(label: 'TRANSIT', value: own.transit.value.time ?? '--:--'),
            if (own == null)
              const AstrReadout(label: 'SET', state: AstrDataState.loading)
            else
              AstrReadout(label: 'SET', value: own.set.value.time ?? '--:--'),
          ]),
          if (own?.note case final String note)
            Wrap(
                alignment: WrapAlignment.center,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AstrSpace.f13,
                runSpacing: AstrSpace.f13,
                children: <Widget>[
                  AstrPill(note, quiet: true, info: true),
                  if (ownRetryable && object != null)
                    AstrBusyAction(
                        label: 'Retry',
                        icon: TablerIcons.rotate,
                        onPressed: () => retryOwnTimes(ref, object)),
                ]),
        ]),
        if (showTrivia)
          CelestialTriviaCard(
            initiallyExpanded: expandTrivia,
            articleTitles: objectId == 'mercury'
                ? const <String>['Mercury (planet)']
                : <String>[title],
          ),
      ],
    );
  }

  /// The object's own TRANSIT and SET cells and their one note. TRANSIT is the
  /// complete day's highest point; SET is the first certified set. A missing
  /// time is `--:--` and the note says why: "Set unavailable today", "Jupiter
  /// doesn't set today", "Jupiter stays up all day", "Transit and set not
  /// supported for this date", "Transit and set need a verified observer
  /// height", "Transit and set unavailable today" or, for a catalogue entry
  /// with no sky position, "Transit and set need a sky position".
  static ({EventCell transit, EventCell set, String? note}) ownTimes(CurrentInput<ObjectEvents> events,
      {required CelestialObject object, required bool today, required String? Function(DateTime) local}) {
    const EventCell unavailable = EventCell.missing(EventGap.unavailable);
    String? note(EventCell transit, EventCell set, [String? fact]) =>
        ConditionsCard.eventsNote(<String, EventCell>{'Transit': transit, 'Set': set},
            facts: <String?>[fact], today: today, all: 'Transit and set');
    if (events.error is ObjectInputUnsupported) {
      return (transit: unavailable, set: unavailable, note: 'Transit and set need a sky position');
    }
    final ObjectEvents? value = events.value;
    if (value == null) return (transit: unavailable, set: unavailable, note: note(unavailable, unavailable));
    final String name = object.name;
    final bool sunOrMoon = <String>{'sun', 'moon'}.contains(name.toLowerCase());
    final String who = sunOrMoon ? 'The $name' : name;
    final BodyEvents cells =
        ConditionsCard.eventCells(value.day, body: name, subject: sunOrMoon ? null : name, today: today, local: local);
    final String? peak = value.transit == null ? null : local(value.transit!);
    final EventCell transit = peak != null
        ? EventCell(AstrTimeValue.time(peak))
        : cells.rise.gap != null
            ? EventCell.missing(cells.rise.gap!)
            : unavailable;
    final DailyAstronomyEvents? day = value.computed;
    final String? fact = day == null
        ? null
        : day.isComplete && day.wholeDayState != null
            ? cells.fact
            : day.set is AstronomyEventAbsent
                ? "$who doesn't set ${today ? 'today' : 'on this date'}"
                : null;
    return (transit: transit, set: cells.set, note: note(transit, cells.set, fact));
  }

  /// One local Retry for the object's own times: the same key's typed day
  /// runs again, and only it. A press while it reloads does nothing.
  static void retryOwnTimes(WidgetRef ref, CelestialObject object) {
    final result = objectEventsResultProvider(ObjectEventsKey(object));
    if (ref.read(result).isLoading) return;
    ref.invalidate(result);
  }
}
