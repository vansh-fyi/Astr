// The Forecast day row (website/content/components/forecast-day-row.mdx). One
// observing night of the Forecast list: the weekday or Today with the date, the
// cloud value (or --:--), and at the end the night's sky state
// over the five bars it fills, with at most one short pill. Built from the List
// row, the Rating bars and the info Pill only;
// nothing here draws a surface, a colour, a size or a font of its own.
import 'package:flutter/widgets.dart';

import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// One night of the Forecast list (`AppForecastDayRow`).
///
/// The caller supplies every word, from the same model and the same words as
/// Home's sky hero: this row draws no state, cloud value or pill it was
/// not given, and it computes, rounds and compares nothing. The arrangement is
/// the owner's decision OPEN-2, amended on 2026-12-31 to bring the bars back:
///
/// * the [title] (the weekday, or Today) and the [date] in one line, such as
///   "Today, 31 Dec", and under it the [cloud] value (`--:--` when there is
///   none), at step -1;
/// * at the end, a column capped at [AstrSpace.f144]: the sky [state], under it
///   the five [AstrRatingBars] with [bars] of them lit, and, only when a [note]
///   is given, the one quiet info pill that says why a value is missing. The
///   words name what the bars show, so the count is never the only sign. A
///   night with no [bars] draws none, never an empty set.
///
/// A night with weather coverage is pressable: give [onPressed]. A night
/// without coverage gives none, so it is a static row at full strength (not a
/// dimmed disabled row), never a button, and it can never select a night. A
/// [loading] row shows the title, the date and the spinner and is static too:
/// no state, cloud value or pill is drawn until one is given.
///
/// The row shows every line of its title and subtitle, so at large text it
/// grows and nothing clips; the pill wraps inside the capped column. [selected]
/// is the list row's selected mark (tone edge and wash, reported to assistive
/// technology) and adds no words.
class AstrForecastDayRow extends StatelessWidget {
  const AstrForecastDayRow({
    super.key,
    required this.title,
    required this.date,
    this.state,
    this.bars,
    this.cloud,
    this.note,
    this.loading = false,
    this.selected = false,
    this.onPressed,
  })  : assert(
            !loading ||
                (state == null &&
                    bars == null &&
                    cloud == null &&
                    note == null),
            'a loading row draws no state, bars, cloud value or pill until it is given'),
        assert(bars == null || (state != null && bars >= 0 && bars <= 5),
            "the bars, 0 to 5, follow the night's state"),
        assert(loading || cloud != null || note != null,
            'a row with no cloud value reads --:-- and says why in its one pill');

  /// The weekday, or Today.
  final String title;

  /// The date, already formatted, such as "29 Dec".
  final String date;

  /// The night's sky state, in the words of Home's sky hero. Null for a night
  /// with no state to give.
  final String? state;

  /// How many of the five bars the night's state fills, 0 to 5. Null draws no
  /// bars: a night whose state is not a whole answer.
  final int? bars;

  /// The cloud value, such as "Cloud 32%". Null reads `--:--`.
  final String? cloud;

  /// The one short statement that says why a value is missing or why the night
  /// is limited, drawn as a quiet info pill under the state and its bars. Null draws
  /// no pill.
  final String? note;

  /// The row is waiting for its values: the title, the date and the spinner.
  final bool loading;

  /// The list row's selected mark.
  final bool selected;

  /// Called when the row is pressed. Null makes a static row; a loading row is
  /// always static.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AstrListRow(
      title: '$title, $date',
      titleMaxLines: null,
      text: AstrRowText.medium,
      // The state reads on the title's line, its bars on the cloud line.
      trailingAtTop: !loading,
      subtitle: loading ? null : cloud ?? '--:--',
      spokenSubtitle: loading || cloud != null ? null : 'Unavailable',
      subtitleMaxLines: null,
      selected: selected,
      onPressed: loading ? null : onPressed,
      trailing: loading
          ? const AstrSpinner()
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AstrSpace.f144),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  if (state != null) Text(state!, textAlign: TextAlign.end, style: AstrText.heading),
                  if (bars != null) SizedBox(width: AstrSpace.f89 + AstrSpace.f34, child: AstrRatingBars(lit: bars!)),
                  if (note != null) AstrPill(note!, quiet: true, info: true),
                ],
              ),
            ),
    );
  }
}
