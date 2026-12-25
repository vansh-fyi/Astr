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
    required this.onCenter,
    required this.onAim,
    required this.centered,
  });

  final SkyPathTarget target;
  final SkyPathPreview? preview;
  final IssLocalTime? time;
  final bool failed;
  final bool centered;
  final ValueChanged<int> onShift;
  final ValueChanged<int> onScrub;
  final VoidCallback onNow;
  final VoidCallback onCenter;
  final VoidCallback? onAim;

  Widget _step(int shift) {
    void move() => onShift(shift);
    return AstrHitTarget(
      onPressed: move,
      child: AstrGlassTile(
        size: AstrTileSize.sm,
        label: shift < 0 ? 'Previous night' : 'Next night',
        icon: shift < 0 ? TablerIcons.chevronLeft : TablerIcons.chevronRight,
        onPressed: move,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool satellite = target.orbit != null;
    final SkyPathPreview? view = preview;
    final IssLocalTime? local = time;
    String describe(int index) {
      final SkyPathSample p = view!.path.samples[index];
      return '${local!.day(p.utc)} · ${satellite ? local.preciseClock(p.utc) : local.clock(p.utc)} · '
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
            if (view != null && local != null) ...<Widget>[
              Row(children: <Widget>[
                if (!satellite) _step(-1),
                Expanded(
                    child: Column(children: <Widget>[
                  Text('${target.name} · Preview',
                      style: AstrText.labelMd, textAlign: TextAlign.center),
                  Text(describe(view.index),
                      style: AstrText.labelSm, textAlign: TextAlign.center),
                ])),
                if (!satellite) _step(1),
              ]),
              AstrPassGraph(
                wholeSky: true,
                altitudes: view.path.altitudes,
                nowIndex: view.nowIndex,
                index: view.index,
                labelForIndex: describe,
                onChanged: onScrub,
              ),
              AstrGraphAxis(labels: <String>[
                if (satellite) ...<String>[
                  local.clock(view.path.samples.first.utc),
                  'Approximate',
                  local.clock(view.path.samples.last.utc),
                ] else ...<String>[
                  local.day(view.path.samples.first.utc),
                  'Noon to noon',
                  local.day(view.path.samples.last.utc),
                ],
              ]),
            ] else
              Text(
                  failed
                      ? 'Path unavailable for this night'
                      : 'Calculating the path of ${target.name}…',
                  textAlign: TextAlign.center,
                  style: AstrText.labelMd),
            Row(spacing: AstrSpace.f8, children: <Widget>[
              if (view != null && (!centered || onAim != null))
                Expanded(
                    child: AstrGlassButton(
                  label: centered ? 'Aim phone' : 'Center',
                  variant: AstrButtonVariant.glass,
                  wrapLabel: true,
                  onPressed: centered ? onAim : onCenter,
                )),
              Expanded(
                  key: const ValueKey<String>('sky-path-now'),
                  child: AstrGlassButton(
                      label: 'Now', wrapLabel: true, onPressed: onNow)),
            ]),
          ],
        ),
      ),
    );
  }
}
