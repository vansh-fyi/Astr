// The Forecast day row (website/content/components/forecast-day-row.mdx). One
// observing night of the Forecast list: the weekday or Today, the date and the
// night's sky state, one cause line, and at the end the cloud value (or --:--)
// with at most one short pill. Built from the List row and the info Pill only;
// nothing here draws a surface, a colour, a size or a font of its own.
import 'package:flutter/widgets.dart';

import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// One night of the Forecast list (`AppForecastDayRow`).
///
/// The caller supplies every word, from the same model and the same words as
/// Home's sky hero: this row draws no state, cause, cloud value or pill it was
/// not given, and it computes, rounds and compares nothing. The arrangement is
/// the owner's decision OPEN-2:
///
/// * the [title] (the weekday, or Today) and under it the subtitle, whose first
///   line is the [date] and the sky [state] joined by a middle dot, and whose
///   second line is the [cause]. A night with no state (a date that is not
///   supported) shows the date alone, and a [cause] needs a [state];
/// * at the end, a column capped at [AstrSpace.f144]: the [cloud] value in the
///   label step, or `--:--` when there is none, and, only when a [note] is
///   given, the one quiet info pill that says why. The Moon's percentage is not
///   on the row: the cause line names the Moon when the Moon is the cause.
///
/// A night with weather coverage is pressable: give [onPressed]. A night
/// without coverage gives none, so it is a static row at full strength (not a
/// dimmed disabled row), never a button, and it can never select a night. A
/// [loading] row shows the title, the date and the spinner and is static too:
/// no state, cause, cloud value or pill is drawn until one is given.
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
    this.cause,
    this.cloud,
    this.note,
    this.loading = false,
    this.selected = false,
    this.onPressed,
  })  : assert(
            !loading ||
                (state == null &&
                    cause == null &&
                    cloud == null &&
                    note == null),
            'a loading row draws no state, cause, cloud value or pill until it is given'),
        assert(cause == null || state != null,
            "a cause line follows the night's state"),
        assert(loading || cloud != null || note != null,
            'a row with no cloud value reads --:-- and says why in its one pill');

  /// The weekday, or Today.
  final String title;

  /// The date, already formatted, such as "29 Dec".
  final String date;

  /// The night's sky state, in the words of Home's sky hero. Null for a night
  /// with no state to give.
  final String? state;

  /// The one cause line, in the words of Home's sky hero. Null for none; the
  /// row invents no cause.
  final String? cause;

  /// The cloud value, such as "Cloud 32%". Null reads `--:--`.
  final String? cloud;

  /// The one short statement that says why a value is missing or why the night
  /// is limited, drawn as a quiet info pill under the cloud value. Null draws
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
    final String subtitle = loading
        ? date
        : <String>[
            if (state == null) date else '$date · $state',
            if (cause != null) cause!,
          ].join('\n');
    return AstrListRow(
      title: title,
      titleMaxLines: null,
      subtitle: subtitle,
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
                spacing: AstrSpace.f5,
                children: <Widget>[
                  Text(cloud ?? '--:--',
                      semanticsLabel: cloud ?? 'Unavailable',
                      textAlign: TextAlign.end,
                      style: AstrText.labelMd),
                  if (note != null) AstrPill(note!, quiet: true, info: true),
                ],
              ),
            ),
    );
  }
}
