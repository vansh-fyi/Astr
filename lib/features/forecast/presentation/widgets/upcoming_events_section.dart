import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../../../core/design/astr_event.dart';
import '../../../../core/design/astr_widgets.dart' show AstrBusyAction;
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../events/index.dart';

/// Forecast's Upcoming events (CONTEXT D-17, UX-01): the events of the seven observing nights after Home's
/// selected night, grouped by observing date in date order, each date with the date column. It computes
/// nothing and maps nothing of its own: it reads [upcomingEventsStateProvider] (the same night-keyed family
/// Home's Events of today reads) and draws every row through [eventRowContent] and [eventRowWidget], so a
/// row, its glyph, its map control and its words are exactly Home's.
///
/// The four outcomes stay apart, per date: a date that was computed with no event is not drawn (and when all
/// seven are that, the one caption of an empty period); a date outside coverage is its own group with the
/// pill Date not supported and never hides the others; a source failure is the failure pill with a Retry for
/// that date only when it can recover; a date with no darkness keeps its informational rows under one pill.
/// An outage is never worded as an empty period. A date or place that is still being answered shows the
/// whole section loading, in the same frame the selection changes, so another selection's rows are never
/// drawn under this one.
class UpcomingEventsSection extends ConsumerWidget {
  const UpcomingEventsSection({super.key});

  /// The section title.
  static const String title = 'Upcoming events';

  /// A valid empty period (the owner's OPEN-9 answer).
  static const String emptyCaption = 'No events in these seven nights';

  /// A date with no darkness (the owner's OPEN-9 answer).
  static const String noNightCaption = 'The sky does not get dark enough';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final UpcomingEvents upcoming = ref.watch(upcomingEventsStateProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final DateTime now = ref.watch(observerClockProvider)();

    if (observer == null || upcoming.dates.isEmpty || upcoming.hasPending) {
      return const AstrEventList(title: title, state: AstrEventListState.loading);
    }
    final bool anyNoNight = upcoming.dates.any((UpcomingDate d) => d.value?.noNight ?? false);
    if (upcoming.isEmptyPeriod && !anyNoNight) {
      return const AstrEventList(title: title, state: AstrEventListState.empty, caption: emptyCaption);
    }

    final List<AstrEventGroup> groups = <AstrEventGroup>[];
    for (final UpcomingDate date in upcoming.dates) {
      final EventNight? night = date.value;
      final DateTime day = date.frameDate;
      final String full = DateFormat('EEEE d MMMM').format(day);
      AstrEventGroup dated({
        List<Widget> rows = const <Widget>[],
        String? note,
        bool unsupported = false,
      }) =>
          AstrEventGroup(
            label: full,
            weekday: DateFormat('EEE').format(day),
            day: day.day.toString(),
            month: DateFormat('MMM').format(day),
            rows: rows,
            note: note,
            unsupported: unsupported,
          );

      if (night == null || night.state == EventNightState.sourceFailure) {
        // The night could not be built, or the source failed: the failure pill for this date, with its own
        // Retry only when asking again can help.
        final bool canRetry = night != null ? night.canRetry : date.night.retryable;
        groups.add(dated(
          note: AstrEventList.failureWords,
          rows: <Widget>[
            if (canRetry)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: AstrBusyAction(
                  label: 'Retry, $full',
                  icon: TablerIcons.rotate,
                  onPressed: () => retryEventsOfNight(ref, day),
                ),
              ),
          ],
        ));
        continue;
      }
      if (night.state == EventNightState.dateUnsupported) {
        groups.add(dated(unsupported: true));
        continue;
      }
      if (night.rows.isEmpty && !night.noNight) continue; // a valid empty date draws nothing of its own
      groups.add(dated(
        note: night.noNight ? noNightCaption : null,
        rows: <Widget>[
          for (final EvaluatedEvent row in night.rows) eventRowWidget(context, eventRowContent(row, observer, now)),
        ],
      ));
    }
    return AstrEventList(
      title: title,
      state: AstrEventListState.events,
      groups: groups,
    );
  }
}
