import 'package:flutter/material.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../core/design/astr_glass.dart';
import '../../core/design/astr_graph.dart';
import '../../core/design/astr_layout.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../catalog/presentation/widgets/iss_tracking_section.dart';
import 'sky_path.dart';

class SkyPathPanel extends StatelessWidget {
  const SkyPathPanel({
    super.key,
    required this.target,
    required this.preview,
    required this.time,
    required this.failed,
    required this.onShift,
    required this.onScrub,
    required this.onNow,
    required this.onClose,
  });

  final SkyPathTarget target;
  final SkyPathPreview? preview;
  final IssLocalTime? time;
  final bool failed;
  final ValueChanged<int> onShift;
  final ValueChanged<int> onScrub;

  /// Back to the live moment (the old Now): the preview stays open and follows the clock again.
  final VoidCallback onNow;

  /// Closes the preview.
  final VoidCallback onClose;

  Widget _tile(String label, IconData icon, VoidCallback onPressed, {AstrTone tone = AstrTone.deepSpace}) => AstrHitTarget(
        onPressed: onPressed,
        child: AstrGlassTile(
          size: AstrTileSize.sm,
          tone: tone,
          label: label,
          icon: icon,
          onPressed: onPressed,
        ),
      );

  Widget _step(int shift) => _tile(shift < 0 ? 'Previous night' : 'Next night',
      shift < 0 ? TablerIcons.chevronLeft : TablerIcons.chevronRight, () => onShift(shift));

  @override
  Widget build(BuildContext context) {
    final SkyPathPreview? view = preview;
    final IssLocalTime? local = time;
    String describe(int index) {
      final SkyPathSample p = view!.path.samples[index];
      return '${local!.date(p.utc)} · ${local.clock(p.utc)} · '
          '${IssWords.degrees(p.altitude)} ${IssWords.compass(p.azimuth)}'
          '${p.altitude < 0 ? ' · Below horizon' : ''}';
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
      child: AstrGlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f5,
          children: <Widget>[
            Row(children: <Widget>[
              _tile('Back to live', TablerIcons.refresh, onNow, tone: AstrTone.spaceGrey),
              Expanded(
                  child: view != null && local != null
                      ? Column(children: <Widget>[
                          Text('${target.name} · Preview',
                              style: AstrText.labelMd, textAlign: TextAlign.center),
                          Text(describe(view.index),
                              style: AstrText.labelSm, textAlign: TextAlign.center),
                        ])
                      : Text(
                          failed
                              ? 'Path unavailable for this night'
                              : 'Calculating the path of ${target.name}…',
                          textAlign: TextAlign.center,
                          style: AstrText.labelMd)),
              _tile('Close preview', TablerIcons.x, onClose, tone: AstrTone.spaceGrey),
            ]),
            if (view != null && local != null) ...<Widget>[
              AstrPassGraph(
                wholeSky: true,
                altitudes: view.path.altitudes,
                nowIndex: view.nowIndex,
                index: view.index,
                labelForIndex: describe,
                onChanged: onScrub,
              ),
              Row(children: <Widget>[
                _step(-1),
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.only(bottom: AstrSpace.f8),
                        child: AstrGraphAxis(labels: <String>[
                          local.date(view.path.samples.first.utc),
                          'Noon to noon',
                          local.date(view.path.samples.last.utc),
                        ]))),
                _step(1),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
