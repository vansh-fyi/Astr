import 'package:flutter/material.dart';

import '../design/astr_colors.dart';

/// Red Mode: multiplies the whole app by oxygen airglow five hundred so the
/// screen keeps the observer's night vision. Every hue collapses to one under
/// it, which is why the interface never carries meaning by hue alone.
class RedModeOverlay extends StatelessWidget {
  const RedModeOverlay({
    super.key,
    required this.child,
    required this.enabled,
  });

  /// The app.
  final Widget child;

  /// Whether Red Mode is on (Settings).
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;

    return ColorFiltered(
      colorFilter: ColorFilter.mode(AstrColors.oxygenAirglow[500]!, BlendMode.multiply),
      child: child,
    );
  }
}
