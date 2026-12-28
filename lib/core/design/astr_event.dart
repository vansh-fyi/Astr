// The event row (website/content/components/event-row.mdx). One astronomical
// event as a static card row: a round event-type mark, the name in full, then
// exactly one line. Built from the List row, the Icon tile and the hit target;
// nothing here draws a surface, a colour, a size or a font of its own, and the
// row itself is never a button.
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_glass.dart';
import 'astr_list.dart';

/// One event of the sky, in the shared row of Home's Events of today and
/// Forecast's Upcoming events.
///
/// The row is static: no hover, no press, not a button. Left to right it holds
/// the decorative round [glyph] mark at the tile's default 55 (the event type, told apart by the shape of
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
/// no associated object passes null and draws no button and no placeholder.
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
    return AstrListRow(
      title: name,
      titleMaxLines: null,
      subtitle: time,
      subtitleMaxLines: null,
      visibility: visibility,
      leading: AstrGlassTile(
        icon: glyph,
        label: name,
        round: true,
        decorative: true,
      ),
      trailing: onMap == null
          ? null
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
