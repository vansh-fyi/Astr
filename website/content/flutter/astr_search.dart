// Search results (website/content/components/search-group.mdx and
// scope-line.mdx). A group holds one family's rows under a heading with at most
// one quiet info pill, and a scope line names what a search covered. Both are
// built from the Section header, the List row, the info Pill and the busy
// Retry; nothing here draws a surface, a colour or a size of its own.
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_roles.dart';
import 'astr_screen.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// What a result group's provider reported (`SearchGroupStatus`). The words of
/// a status name the service ("JPL took too long"), so the screen gives them as
/// `statusText`; only the two that name no service have words of their own.
///
/// Every state except [none] and [searching] is settled: it is announced once
/// when it appears and never again while it stays. An outage, a timeout, an
/// offline answer, a stop or a missing adapter is never worded as a miss;
/// [confirmedMiss] is the only state that says "No match", and only inside a
/// scope that was complete and not truncated.
enum AstrSearchGroupStatus {
  /// No status line: the rows stand alone.
  none,

  /// A provider has been asked and has not answered.
  searching,

  /// The provider took too long. Retry is offered.
  timedOut,

  /// There is no connection. Online results are not available.
  offline,

  /// The provider is limiting requests. No retry time is promised.
  rateLimited,

  /// The provider cannot answer a search of this kind.
  unsupported,

  /// The provider could not be reached, or its adapter is not available in
  /// this version. Retry is offered only when the screen can retry.
  unavailable,

  /// Some sources answered and some did not. The rows are kept.
  partial,

  /// The group was limited to 50 results. The rows are kept.
  truncated,

  /// A complete answer found nothing inside the stated scope.
  confirmedMiss,

  /// The provider has stopped answering. No retry time is promised.
  paused;

  /// Whether the status is announced once when it appears: every state but
  /// [none] and [searching].
  bool get settled => this != none && this != searching;

  /// Whether a status of this kind may offer Retry: a timeout, an outage and a
  /// partial answer. The screen still passes `onRetry` only when retrying can
  /// recover.
  bool get canRetry => this == timedOut || this == unavailable || this == partial;

  /// The words of the two statuses that name no service; null for the rest.
  String? get words => switch (this) {
        offline => 'Offline',
        truncated => 'Showing the first 50 · Refine your search',
        _ => null,
      };

  /// What assistive technology hears for [words]; null for the rest.
  String? get spokenWords => switch (this) {
        offline => 'Offline. Online results are not available',
        truncated => 'Results were limited to 50. Refine your search',
        _ => null,
      };
}

/// One result group (`AppSearchGroup`): a labelled region holding the [label]
/// as a section header, at most one quiet info [AstrPill] and the [rows], 8
/// apart, in one column. The pill sits directly under the heading, so a group
/// with a status and no rows is the heading and the pill, never an empty card;
/// a group with no rows and no status draws nothing.
///
/// A status that can recover ([AstrSearchGroupStatus.canRetry]) shows the small
/// replay [AstrBusyAction] beside the pill, never inside it, when [onRetry] is
/// given. Pressing it is the screen's cue to set [retryBusy]: the group then
/// shows [busyText] as its own searching state, the Retry is gone and cannot be
/// pressed twice, and the answer replaces the status quietly. There is no busy
/// look on the Retry itself.
///
/// A settled status is a live region, so it is heard once when it appears and
/// again only if its words change. The rows are not live, so local edits to
/// them are never narrated. The words come from [statusText] (required, except
/// for the two statuses that name no service) and the spoken reading from
/// [spokenStatus], which falls back to the words.
class AstrSearchGroup extends StatelessWidget {
  const AstrSearchGroup({
    super.key,
    required this.label,
    required this.rows,
    this.status = AstrSearchGroupStatus.none,
    this.statusText,
    this.spokenStatus,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.retryBusy = false,
    this.busyText = 'Searching',
  }) : assert(
            statusText != null ||
                status == AstrSearchGroupStatus.none ||
                status == AstrSearchGroupStatus.offline ||
                status == AstrSearchGroupStatus.truncated,
            'a status needs its words');

  /// The family's name, such as "Small bodies". It names the region and is the
  /// section header.
  final String label;

  /// The result rows, usually list rows, in rank order. There is no count.
  final List<Widget> rows;
  final AstrSearchGroupStatus status;

  /// The words of the pill, short and plain, such as "JPL took too long".
  final String? statusText;

  /// What assistive technology hears for a settled status, such as "JPL took
  /// too long to answer. Retry"; null to hear [statusText].
  final String? spokenStatus;

  /// Called by the Retry beside the pill. Null draws no Retry. Ignored for a
  /// status that cannot recover.
  final VoidCallback? onRetry;

  /// The Retry's accessible name, such as "Retry JPL".
  final String retryLabel;

  /// Whether a Retry is running: the group shows [busyText] and no Retry.
  final bool retryBusy;

  /// The words of the pill while [retryBusy] is true, such as "Searching JPL".
  final String busyText;

  @override
  Widget build(BuildContext context) {
    final bool busy = retryBusy && status.canRetry;
    final AstrSearchGroupStatus shown =
        busy ? AstrSearchGroupStatus.searching : status;
    if (rows.isEmpty && shown == AstrSearchGroupStatus.none) {
      return const SizedBox.shrink();
    }
    final String words = busy
        ? busyText
        : statusText ?? status.words ?? busyText;
    final String? spoken = busy ? null : spokenStatus ?? status.spokenWords;
    final bool retry = !busy && status.canRetry && onRetry != null;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: <Widget>[
          AstrSectionHeader(label, wrap: true),
          if (shown != AstrSearchGroupStatus.none)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AstrSpace.f13,
              runSpacing: AstrSpace.f8,
              children: <Widget>[
                Semantics(
                  liveRegion: shown.settled,
                  child: AstrPill(words, quiet: true, info: true, spoken: spoken),
                ),
                if (retry)
                  AstrBusyAction(
                      label: retryLabel,
                      icon: TablerIcons.rotate,
                      onPressed: onRetry!),
              ],
            ),
          ...rows,
        ],
      ),
    );
  }
}

/// The one line under the search field (`AppScopeLine`): [text] names what was
/// searched, such as "Searched Popular objects and live JPL", at the label step
/// in the muted role, wrapping. It is a scope, never a claim of completeness
/// and never a result count. When the whole search is partial, offline or
/// truncated, the optional [note] is the one quiet info [AstrPill] under the
/// line, in the same plain words as the group's.
///
/// An empty [text] draws nothing, which is the empty query. The line is not a
/// live region: the groups announce their settled results, so a scope that
/// changes as the user types is never narrated.
class AstrScopeLine extends StatelessWidget {
  const AstrScopeLine(this.text, {super.key, this.note, this.spokenNote});

  final String text;

  /// The words of the pill for a partial, offline or truncated search; null
  /// draws no pill.
  final String? note;

  /// What assistive technology hears for [note]; null to hear [note].
  final String? spokenNote;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AstrSpace.f8,
        children: <Widget>[
          Text(text,
              style: AstrText.labelMd.copyWith(color: AstrRoles.muted)),
          if (note != null)
            AstrPill(note!, quiet: true, info: true, spoken: spokenNote),
        ],
      ),
    );
  }
}
