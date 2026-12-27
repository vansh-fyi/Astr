// The naked-eye guidance card (website/content/components/guidance-card.mdx).
// A verdict with its evidence on plain glass: the mark and the verdict word, one
// reason line and at most one quiet info pill. Built from the Glass card, the
// Spinner, the info Pill and the busy Retry; nothing here draws a surface, a
// colour or a size of its own, and nothing glows.
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// What the guidance card is saying (`GuidanceState`).
///
/// A verdict is never worded from geometry alone: the reason line always leads
/// with the evidence. [noWindow] and [cloudOnly] are different results and are
/// never the same words: no clear-sky window tonight is not the same as a
/// usable window that forecast clouds rule out.
enum AstrGuidanceState {
  /// The answer has not arrived: the verdict cell is `--:--` with the spinner
  /// and the pill reads "Loading guidance".
  loading,

  /// A verdict with its evidence, such as "Visible now" or "Best at 23:40".
  rated,

  /// No clear-sky window tonight: the computed geometry and sky brightness
  /// yield none, such as "Not observable tonight".
  noWindow,

  /// A usable clear-sky window that the forecast clouds rule out: "Too cloudy".
  cloudOnly,

  /// No verdict can be given (no position, no sky limit, a failed
  /// calculation): `--:--` and the one pill that says why.
  unavailable,

  /// The brightness is not known, so there is no naked-eye verdict: `--:--`,
  /// position and timing only, and the pill says brightness is unknown.
  unknownBrightness;

  /// Whether the screen gives verdict words: [rated], [noWindow], [cloudOnly].
  bool get hasVerdict => this == rated || this == noWindow || this == cloudOnly;

  /// Whether the pill may offer the one small Retry: a rated verdict that
  /// ignores missing clouds, and a calculation that can be run again.
  bool get canRetry => this == rated || this == unavailable;

  /// The words of the two states that name no cause; null for the rest.
  String? get words => switch (this) {
        loading => 'Loading guidance',
        unknownBrightness => 'Brightness unknown · No naked-eye verdict',
        _ => null,
      };

  /// The state's own mark; [rated] takes the eye or the clock from
  /// [AstrGuidanceMark], and a state with no verdict has none.
  IconData? get icon => switch (this) {
        rated => TablerIcons.eye,
        noWindow => TablerIcons.eyeOff,
        cloudOnly => TablerIcons.cloud,
        _ => null,
      };
}

/// The mark before a rated verdict: the eye for "Visible now" and "Visible at
/// 22:00", the clock for "Best at 23:40".
enum AstrGuidanceMark { eye, clock }

/// The naked-eye verdict on plain glass (`AppGuidanceCard`): the mark with the
/// verdict word at the title step, one reason line at the body step that leads
/// with the evidence, and at most one quiet info [AstrPill] under them when
/// anything is unknown. A state with no verdict draws `--:--` in the verdict
/// cell in place of the words, never a guess.
///
/// The pill is the card's only explanation. [note] gives its words; the loading
/// and unknown-brightness states have words of their own, and a rated,
/// no-window or cloud-only card with nothing unknown draws no pill. A
/// recoverable pill may show the small replay [AstrBusyAction] beside it, never
/// inside it, when [onRetry] is given. Pressing it is the screen's cue to set
/// [retryBusy]: the card keeps its verdict and reason, the pill reads
/// [busyText] and the Retry is gone, so it cannot be pressed twice.
///
/// The card is one labelled group, "Observing guidance", and is not a live
/// region. A verdict cell with no verdict is read as "No verdict".
class AstrGuidanceCard extends StatelessWidget {
  const AstrGuidanceCard({
    super.key,
    required this.state,
    this.verdict,
    this.reason,
    this.note,
    this.spokenNote,
    this.mark = AstrGuidanceMark.eye,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.retryBusy = false,
    this.busyText = 'Loading guidance',
    this.showWords = true,
  })  : assert(
            verdict != null ||
                state == AstrGuidanceState.loading ||
                state == AstrGuidanceState.unavailable ||
                state == AstrGuidanceState.unknownBrightness,
            'a rated, no-window or cloud-only card needs its verdict words'),
        assert(state != AstrGuidanceState.unavailable || note != null,
            'an unavailable card needs the words of its one pill');

  final AstrGuidanceState state;

  /// The verdict words, such as "Visible now"; required for a state with a
  /// verdict, and unused for the rest.
  final String? verdict;

  /// The reason line, leading with the evidence, such as "Magnitude 3.4
  /// against tonight's limit of about 4.5 here. At 62° in the south."
  final String? reason;

  /// The words of the one pill, such as "Cloud forecast unavailable · Clouds
  /// not included". Null uses the state's own words, if it has any.
  final String? note;

  /// What assistive technology hears for [note]; null to hear [note].
  final String? spokenNote;

  /// The mark of a [AstrGuidanceState.rated] verdict.
  final AstrGuidanceMark mark;

  /// Called by the Retry beside the pill. Null draws no Retry. Ignored for a
  /// state that cannot recover.
  final VoidCallback? onRetry;

  /// The Retry's accessible name, such as "Retry cloud forecast".
  final String retryLabel;

  /// Whether a Retry is running: the pill reads [busyText] and the Retry is
  /// gone.
  final bool retryBusy;

  /// The words of the pill while [retryBusy] is true.
  final String busyText;

  /// Whether the card draws its one pill. A screen that says the same words another way, such as a toast
  /// behind an eye mark, turns it off; the verdict, reason and Retry are unchanged.
  final bool showWords;

  @override
  Widget build(BuildContext context) {
    final bool busy = retryBusy && state.canRetry;
    final String? words = !showWords ? null : (busy ? busyText : note ?? state.words);
    final bool spinning =
        state == AstrGuidanceState.loading || (busy && !state.hasVerdict);
    final bool retry = !busy && state.canRetry && onRetry != null && words != null;
    final IconData? icon = state == AstrGuidanceState.rated &&
            mark == AstrGuidanceMark.clock
        ? TablerIcons.clock
        : state.icon;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Observing guidance',
      child: AstrGlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AstrSpace.f13,
          children: <Widget>[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AstrSpace.f8,
              runSpacing: AstrSpace.f8,
              children: <Widget>[
                if (state.hasVerdict) ...<Widget>[
                  if (icon != null)
                    ExcludeSemantics(
                        child: Icon(icon,
                            size: AstrSize.icon, color: AstrRoles.text)),
                  Text(verdict!, style: AstrText.title),
                ] else ...<Widget>[
                  if (spinning) const AstrSpinner(),
                  Text('--:--',
                      semanticsLabel: spinning ? '' : 'No verdict',
                      style: AstrText.title),
                ],
              ],
            ),
            if (reason != null && reason!.isNotEmpty)
              Text(reason!, style: AstrText.body),
            if (words != null)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AstrSpace.f13,
                runSpacing: AstrSpace.f8,
                children: <Widget>[
                  AstrPill(words,
                      quiet: true,
                      info: true,
                      spoken: busy ? null : spokenNote),
                  if (retry)
                    AstrBusyAction(
                        label: retryLabel,
                        icon: TablerIcons.rotate,
                        onPressed: onRetry!),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
