// The event row and the events section (website/content/components/event-row.mdx
// and event-list.mdx). One astronomical event is a static card row: a round
// event-type mark, the name in full, then exactly one line. The events section
// is the row in a list under the Section header, with its states and, for the
// seven upcoming nights, one date column per date group. Built from the List
// row, the Icon tile, the hit target, the Section header, the Spinner, the info
// Pill and the busy Retry; nothing here draws a surface, a colour, a size or a
// font of its own, and the row itself is never a button.
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_glass.dart';
import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_screen.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// One event of the sky, in the shared row of Home's Events of today and
/// Forecast's Upcoming events.
///
/// The row is static: no hover, no press, not a button. Left to right it holds
/// the decorative round [glyph] mark at the small tile's 34 (the event type, told apart by the shape of
/// the glyph and by [name], never by hue), the [name] wrapping in full, then
/// exactly one line:
///
/// * an informational event gives [time] only, such as an equinox: the event
///   time and no tag. A null [time] shows the name alone, never a guessed time;
/// * a rateable event gives [visibility] only: the tag in its words, toned by the
///   caller from the one Objects word-to-tone mapping, then the local viewing
///   window and an optional note ("Clouds not included"). A state with no verdict
///   yet is a quiet [AstrRowVisibility] ("Checking visibility").
///
/// The caller words and times everything, in the observer's local time and
/// 24-hour form (such as 22:15), and decides whether an event is informational
/// or rateable from its type rule; this row computes, compares and rounds
/// nothing, and it does not choose the glyph (the set of event-type glyphs is the
/// screen's).
///
/// A non-null [onShowOnMap] adds the one control, the trailing map button: a
/// small [AstrGlassTile] drawn at 34 inside an [AstrHitTarget] with its 55 hit
/// area, named "[mapLabel], [name]" ("Show on Sky Map, Equinox"). An event with
/// no associated object, or a list that offers no map (Forecast's Upcoming
/// events), passes null and draws no button and no placeholder: the tag of a
/// rateable event then takes that place at the end of the row, and its window and
/// note are the row's one line.
///
/// The button keeps its own semantics node (a container), so the row is never
/// merged into a button: a screen reader hears the row's words once, then one
/// named control.
class AstrEventRow extends StatelessWidget {
  const AstrEventRow({
    super.key,
    required this.name,
    required this.glyph,
    this.time,
    this.visibility,
    this.onShowOnMap,
    this.mapLabel = 'Show on Sky Map',
  }) : assert(time == null || visibility == null,
            'an event row says each thing once: time for an informational event, visibility for a rateable one');

  /// The event name. It wraps in full and is never cut.
  final String name;

  /// The event-type glyph of the leading mark.
  final IconData glyph;

  /// The event time of an informational event, in 24-hour form; null for none.
  final String? time;

  /// The tag, window and note of a rateable event; null for an informational one.
  final AstrRowVisibility? visibility;

  /// Called by the map button. Null draws no button.
  final VoidCallback? onShowOnMap;

  /// The map button's accessible name before the event name.
  final String mapLabel;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onMap = onShowOnMap;
    final AstrRowVisibility? tag = onMap == null ? visibility : null;
    final String? line = tag == null
        ? time
        : (tag.window ?? tag.note) == null
            ? null
            : <String>[if (tag.window != null) tag.window!, if (tag.note != null) tag.note!].join(' · ');
    return AstrListRow(
      title: name,
      titleMaxLines: null,
      text: AstrRowText.medium,
      subtitle: line,
      // The tag and its line are heard once, together.
      spokenSubtitle: tag != null && line != null ? tag.heard : null,
      subtitleMaxLines: null,
      visibility: onMap == null ? null : visibility,
      leadingSize: AstrSpace.f34,
      leading: AstrGlassTile(
        icon: glyph,
        label: name,
        size: AstrTileSize.sm,
        round: true,
        decorative: true,
      ),
      trailing: onMap == null
          ? tag == null
              ? null
              : Semantics(
                  label: line == null ? tag.heard : null,
                  excludeSemantics: true,
                  child: AstrPill(tag.label, quiet: tag.quiet, info: tag.quiet, tone: tag.tone),
                )
          : Semantics(
              container: true,
              child: AstrHitTarget(
                onPressed: onMap,
                child: AstrGlassTile(
                  icon: TablerIcons.map,
                  label: '$mapLabel, $name',
                  size: AstrTileSize.sm,
                  onPressed: onMap,
                ),
              ),
            ),
    );
  }
}

/// What the events section shows (`AppEventList`). The six states are distinct
/// and never share words: an empty period, a source failure, an unsupported
/// date and a night with no darkness are never worded as one another, so an
/// outage is never presented as a quiet night.
enum AstrEventListState {
  /// The header with a spinner and no rows. A new place or night is loading in
  /// the same frame; the previous rows are never shown under the new key.
  loading,

  /// The date groups, or the one flat group of Home's Events of today.
  events,

  /// A valid empty period: the header and one caption line, no rows.
  empty,

  /// The source failed: the header and one quiet info pill, with a Retry only
  /// when the failure can recover.
  failure,

  /// The date or type is not supported: the header and one quiet info pill.
  unsupported,

  /// The sky does not get dark enough: one quiet info pill under the header,
  /// then the informational events as normal.
  noNight,
}

/// One date group of the events section (`AppEventGroup`): the [rows] of one
/// observing date, in order.
///
/// A group with a [label], the full date ("Wednesday 28 December"), is a plain
/// glass card of its own: the date as its subheader, then the rows. It is a
/// labelled region named by the date, which a screen reader hears once. A group
/// with no label is Home's flat Events of today: no card, no date, no region.
/// The caller words the date in the observer's local calendar.
///
/// [note] is the group's one quiet info pill, drawn before the rows (the
/// Forecast no-night caption). [unsupported] replaces the rows with the one
/// quiet info pill "Date not supported".
class AstrEventGroup {
  const AstrEventGroup({
    this.label,
    this.rows = const <Widget>[],
    this.note,
    this.unsupported = false,
  });

  /// The full date, drawn as the card's subheader; null for a flat group.
  final String? label;

  /// The [AstrEventRow]s of this date, in time order.
  final List<Widget> rows;

  /// The words of the group's one info pill, or null for none.
  final String? note;

  /// The date is not supported: one info pill and no rows.
  final bool unsupported;

  /// Whether this group is a date card.
  bool get dated => label != null;
}

/// The events section (`AppEventList`), shared by Home's Events of today and
/// Forecast's Upcoming events so both show the same states in the same words.
///
/// It is the large, centred [AstrSectionHeader] named [title] (its trailing slot holds an
/// [AstrSpinner] while [AstrEventListState.loading]), then one of the states
/// above under it, [AstrSpace.f8] apart:
///
/// * [AstrEventListState.events] and [AstrEventListState.noNight] draw the
///   [groups], [AstrSpace.f13] apart, their rows [AstrSpace.f8] apart. A dated
///   group is its own card with the date as its subheader.
/// * [AstrEventListState.empty] draws [caption] as one centred muted line.
/// * [AstrEventListState.failure] draws [failureWords] as one quiet info pill
///   and, only when [onRetry] is given, the small replay [AstrBusyAction]
///   beside it. Pressing it is the screen's cue to show the loading state.
/// * [AstrEventListState.unsupported] draws [unsupportedWords].
/// * [AstrEventListState.noNight] draws [caption] as one quiet info pill under
///   the header, before the groups.
///
/// The states are mutually exclusive: rows are only ever drawn by `events` and
/// `noNight`. Each night's missing weather is the row's own note (Clouds not
/// included, per row); the list adds nothing for it. A settled state is a live
/// region, so it is heard once when it appears.
///
/// The whole section, header included, sits in one plain glass card, with each
/// date a card inside it.
class AstrEventList extends StatelessWidget {
  const AstrEventList({
    super.key,
    required this.title,
    required this.state,
    this.groups = const <AstrEventGroup>[],
    this.caption,
    this.onRetry,
    this.retryLabel = 'Retry',
  })  : assert(
            (state != AstrEventListState.empty &&
                    state != AstrEventListState.noNight) ||
                caption != null,
            'the empty and noNight states need their caption');

  /// The section title, such as "Events of today" or "Upcoming events".
  final String title;
  final AstrEventListState state;
  final List<AstrEventGroup> groups;

  /// The caption line of [AstrEventListState.empty], or the pill words of
  /// [AstrEventListState.noNight]. The screen words it, as the owner signed
  /// off, in the same words for Home and Forecast.
  final String? caption;

  /// Called by the Retry of [AstrEventListState.failure]. Null draws no Retry
  /// (the failure cannot recover).
  final VoidCallback? onRetry;

  /// The Retry's accessible name.
  final String retryLabel;

  /// The words of a source failure, the same as `HomeSkyHero.loadFailure`.
  static const String failureWords = 'Couldn’t load this information. Try again.';

  /// The words of an unsupported date, the same as the Moon card's pill.
  static const String unsupportedWords = 'Date not supported';

  Widget _pill(String words, {bool centred = false}) => Align(
        alignment: centred ? Alignment.center : AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          child: AstrPill(words, quiet: true, info: true),
        ),
      );

  Widget _rowsOf(AstrEventGroup group) {
    assert(!group.unsupported || group.rows.isEmpty, 'an unsupported date has no rows');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AstrSpace.f8,
      children: <Widget>[
        if (group.unsupported)
          _pill(unsupportedWords)
        else ...<Widget>[
          if (group.note != null) _pill(group.note!),
          ...group.rows,
        ],
      ],
    );
  }

  Widget _groupOf(AstrEventGroup group) {
    final Widget rows = _rowsOf(group);
    if (!group.dated) return rows;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: group.label,
      child: AstrGlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AstrSpace.f8,
          children: <Widget>[
            // Heard once, as the region's name.
            ExcludeSemantics(
              child: Text(group.label!, textAlign: TextAlign.center, style: AstrText.heading),
            ),
            rows,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool drawsGroups =
        state == AstrEventListState.events || state == AstrEventListState.noNight;
    // Not a constructor assert: a list's length cannot be read in a const expression.
    assert(drawsGroups || groups.isEmpty, 'only the events and noNight states draw rows');
    return AstrGlassCard(
        child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AstrSpace.f8,
      children: <Widget>[
        AstrSectionHeader(
          title,
          large: true,
          trailing: state == AstrEventListState.loading ? const AstrSpinner() : null,
        ),
        if (state != AstrEventListState.loading && state != AstrEventListState.events) switch (state) {
          AstrEventListState.loading || AstrEventListState.events => const SizedBox.shrink(),
          AstrEventListState.empty => Semantics(
              liveRegion: true,
              child: Text(caption!,
                  textAlign: TextAlign.center,
                  style: AstrText.heading.copyWith(color: AstrRoles.muted)),
            ),
          AstrEventListState.failure => Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AstrSpace.f13,
              runSpacing: AstrSpace.f8,
              children: <Widget>[
                Semantics(
                  liveRegion: true,
                  child: const AstrPill(failureWords, quiet: true, info: true),
                ),
                if (onRetry != null)
                  AstrBusyAction(label: retryLabel, icon: TablerIcons.rotate, onPressed: onRetry!),
              ],
            ),
          AstrEventListState.unsupported => _pill(unsupportedWords, centred: true),
          AstrEventListState.noNight => _pill(caption!, centred: true),
        },
        if (drawsGroups && groups.isNotEmpty)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f13,
            children: <Widget>[for (final AstrEventGroup group in groups) _groupOf(group)],
          ),
      ],
    ));
  }
}
