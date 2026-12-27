// The Sky Map's own controls (website/content/components/sky-map-header.mdx,
// sky-path-panel.mdx and sky-compass.mdx). The map itself is drawn on a canvas
// (see sky-map.mdx); everything that sits over it is built here from the Glass
// tile, the Glass card, the Pass graph and the graph axis. Nothing in this file
// draws a colour, a size or a type step of its own, and nothing in it knows what
// a sky, a satellite or an observer is: the screen gives it words and handlers.
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_glass.dart';
import 'astr_graph.dart';
import 'astr_layout.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';

/// The header over the map: Back, the night picker, the title with the place or
/// time line under it, and the two layer tiles, all small tiles in one row.
///
/// The title is the screen's name and the line under it says where and when the
/// map looks: the place at the live moment, the date and time of a chosen
/// moment, or the range of a chosen night. A long press (and the custom action
/// it is also given for assistive technology) opens the map's credits. A tile
/// whose handler is null is not drawn, so a header with no location or no
/// catalogue shows only Back and the title.
class AstrSkyMapHeader extends StatelessWidget {
  const AstrSkyMapHeader({
    super.key,
    required this.onBack,
    this.title = 'Sky Map',
    this.line,
    this.lineMaxLines = 1,
    this.onNight,
    this.nightFilled = false,
    this.onSatellites,
    this.satellitesOn = false,
    this.onConstellations,
    this.constellationsOn = false,
    this.onCredits,
  });

  final String title;

  /// The place, the chosen moment or the chosen night's range. Null draws none.
  final String? line;

  /// One for a place, two for a moment or a night that needs the room.
  final int lineMaxLines;
  final VoidCallback onBack;

  /// Opens the night picker. Null hides the tile.
  final VoidCallback? onNight;

  /// The calendar glyph is filled while the map shows a future sky.
  final bool nightFilled;

  /// Shows or hides the satellite layer. Null hides the tile.
  final VoidCallback? onSatellites;
  final bool satellitesOn;

  /// Shows or hides the constellation art. Null hides the tile.
  final VoidCallback? onConstellations;
  final bool constellationsOn;

  /// Opens the credits on a long press of the title.
  final VoidCallback? onCredits;

  Widget _tile(String label, IconData icon, VoidCallback onPressed,
          {bool selected = false}) =>
      AstrHitTarget(
        onPressed: onPressed,
        child: AstrGlassTile(
          icon: icon,
          label: label,
          size: AstrTileSize.sm,
          selected: selected,
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final VoidCallback? night = onNight;
    final VoidCallback? satellites = onSatellites;
    final VoidCallback? constellations = onConstellations;
    final String? place = line;
    return Row(children: <Widget>[
      _tile('Back to previous screen', TablerIcons.chevronLeft, onBack),
      if (night != null)
        _tile('Choose a night',
            nightFilled ? TablerIcons.calendarFilled : TablerIcons.calendar, night),
      Expanded(
        child: Semantics(
          customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
            if (onCredits != null)
              const CustomSemanticsAction(label: 'Sky map credits'): onCredits!,
          },
          child: GestureDetector(
            onLongPress: onCredits,
            child: Column(children: <Widget>[
              Text(title, style: AstrText.title, textAlign: TextAlign.center),
              if (place != null)
                Text(place,
                    style: AstrText.labelSm,
                    textAlign: TextAlign.center,
                    maxLines: lineMaxLines,
                    overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
      if (satellites != null)
        _tile(satellitesOn ? 'Hide satellites' : 'Show satellites',
            TablerIcons.satellite, satellites,
            selected: satellitesOn),
      if (constellations != null)
        _tile('Show constellations', TablerIcons.hierarchy, constellations,
            selected: constellationsOn),
    ]);
  }
}

/// The preview panel over the map: one object's path across a noon-to-noon
/// night, as a card that scrubs the sky.
///
/// Top row: a reload tile that returns the preview to the live moment and keeps
/// it open, the title and the moment under it, and a close tile. Under them the
/// Sky path graph, an adjustable time control over the whole plot. Bottom row:
/// the previous and next night either side of the date axis. Both top tiles are
/// space grey, as the sheets' header tiles are, so no hue competes with the map;
/// the night arrows keep the default tone.
///
/// While the path is being worked out, or when it cannot be had, the card keeps
/// its two tiles and shows [message] in place of the title, with no graph.
class AstrSkyPathPanel extends StatelessWidget {
  const AstrSkyPathPanel({
    super.key,
    required this.onNow,
    required this.onClose,
    this.title,
    this.moment,
    this.message,
    this.altitudes,
    this.index = 0,
    this.nowIndex,
    this.labelForIndex,
    this.onChanged,
    this.axisLabels = const <String>[],
    this.onPreviousNight,
    this.onNextNight,
  });

  /// "Kochab · Preview". Null with [message] set draws the message instead.
  final String? title;

  /// "27 Dec · 23:50 · 19° NNE", the selected sample in words.
  final String? moment;

  /// "Calculating the path of Kochab…" or "Path unavailable for this night".
  final String? message;

  /// The altitude of every sample, in time order. Null draws no graph.
  final List<double>? altitudes;
  final int index;

  /// The sample that is the present, when the present is inside the window.
  final int? nowIndex;
  final String Function(int)? labelForIndex;
  final ValueChanged<int>? onChanged;

  /// The three words under the graph: first date, what the window is, last date.
  final List<String> axisLabels;
  final VoidCallback onNow;
  final VoidCallback onClose;
  final VoidCallback? onPreviousNight;
  final VoidCallback? onNextNight;

  Widget _tile(String label, IconData icon, VoidCallback onPressed,
          {AstrTone tone = AstrTone.deepSpace}) =>
      AstrHitTarget(
        onPressed: onPressed,
        child: AstrGlassTile(
          size: AstrTileSize.sm,
          tone: tone,
          label: label,
          icon: icon,
          onPressed: onPressed,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final List<double>? plotted = altitudes;
    final String Function(int)? describe = labelForIndex;
    final ValueChanged<int>? change = onChanged;
    final bool graph =
        plotted != null && plotted.length > 1 && describe != null && change != null;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
      child: AstrGlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f5,
          children: <Widget>[
            Row(children: <Widget>[
              _tile('Back to live', TablerIcons.refresh, onNow,
                  tone: AstrTone.spaceGrey),
              Expanded(
                  child: graph && title != null
                      ? Column(children: <Widget>[
                          Text(title!,
                              style: AstrText.labelMd, textAlign: TextAlign.center),
                          if (moment != null)
                            Text(moment!,
                                style: AstrText.labelSm,
                                textAlign: TextAlign.center),
                        ])
                      : Text(message ?? '',
                          textAlign: TextAlign.center, style: AstrText.labelMd)),
              _tile('Close preview', TablerIcons.x, onClose,
                  tone: AstrTone.spaceGrey),
            ]),
            if (graph) ...<Widget>[
              AstrPassGraph(
                wholeSky: true,
                altitudes: plotted,
                nowIndex: nowIndex,
                index: index,
                labelForIndex: describe,
                onChanged: change,
              ),
              Row(children: <Widget>[
                if (onPreviousNight != null)
                  _tile('Previous night', TablerIcons.chevronLeft, onPreviousNight!),
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: AstrSpace.f8),
                        child: AstrGraphAxis(labels: axisLabels))),
                if (onNextNight != null)
                  _tile('Next night', TablerIcons.chevronRight, onNextNight!),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// The search action at the foot of the map: a round search tile with a ring of
/// compass marks around it that turns with the phone, so the cardinal letters
/// and the four points between them stay where the sky's directions are.
///
/// [heading] is the direction the map faces, in radians clockwise from north.
/// The tile is selected while the map follows the phone's pointing. The ring is
/// decoration: it takes no touches and is not read by a screen reader, which
/// hears only the tile's name.
class AstrSkyCompass extends StatelessWidget {
  const AstrSkyCompass({
    super.key,
    required this.heading,
    required this.onSearch,
    this.following = false,
  });

  final double heading;
  final bool following;
  final VoidCallback onSearch;

  static const List<String> _directions = <String>['N', 'E', 'S', 'W'];

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: AstrSpace.f89,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    for (int i = 0; i < 8; i++)
                      Transform.translate(
                        offset: Offset(
                              math.sin(i * math.pi / 4 - heading),
                              -math.cos(i * math.pi / 4 - heading),
                            ) *
                            AstrSpace.f34,
                        child: i.isEven
                            ? Text(_directions[i ~/ 2], style: AstrText.labelSm)
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AstrRoles.muted,
                                ),
                                child: const SizedBox.square(
                                    dimension: AstrSpace.f3),
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          AstrHitTarget(
            onPressed: onSearch,
            child: AstrGlassTile(
              icon: TablerIcons.search,
              label: 'Search sky map',
              round: true,
              size: AstrTileSize.sm,
              selected: following,
              onPressed: onSearch,
            ),
          ),
        ],
      ),
    );
  }
}
