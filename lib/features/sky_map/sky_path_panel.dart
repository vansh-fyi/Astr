import 'package:flutter/material.dart';

import '../../core/design/astr_sky_map.dart';
import '../catalog/presentation/widgets/iss_tracking_section.dart';
import 'sky_path.dart';

/// The Sky Map's preview panel: gives the design system's [AstrSkyPathPanel] the words and samples of one path.
/// The panel itself (layout, tiles, graph) is documented at website/content/components/sky-path-panel.mdx.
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

  /// Back to the live moment (the preview stays open).
  final VoidCallback onNow;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final SkyPathPreview? view = preview;
    final IssLocalTime? local = time;
    if (view == null || local == null) {
      return AstrSkyPathPanel(
        message: failed
            ? 'Path unavailable for this night'
            : 'Calculating the path of ${target.name}…',
        onNow: onNow,
        onClose: onClose,
      );
    }
    String describe(int index) {
      final SkyPathSample p = view.path.samples[index];
      return '${local.date(p.utc)} · ${local.clock(p.utc)} · '
          '${IssWords.degrees(p.altitude)} ${IssWords.compass(p.azimuth)}'
          '${p.altitude < 0 ? ' · Below horizon' : ''}';
    }

    return AstrSkyPathPanel(
      title: '${target.name} · Preview',
      moment: describe(view.index),
      altitudes: view.path.altitudes,
      index: view.index,
      nowIndex: view.nowIndex,
      labelForIndex: describe,
      onChanged: onScrub,
      axisLabels: <String>[
        local.date(view.path.samples.first.utc),
        'Noon to noon',
        local.date(view.path.samples.last.utc),
      ],
      onNow: onNow,
      onClose: onClose,
      onPreviousNight: () => onShift(-1),
      onNextNight: () => onShift(1),
    );
  }
}
