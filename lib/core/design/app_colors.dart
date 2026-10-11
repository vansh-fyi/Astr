import 'package:flutter/material.dart';

import 'astr_colors.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';

/// Deprecated bridge to the Astr roles (docs/next-steps.md A4, Appendix A).
/// Every old name now resolves to a design-system role so all widgets change
/// at once. Migrate each widget to [AstrRoles], [AstrText] and the Astr
/// components, then delete this file.
@Deprecated('Use AstrRoles and the Astr components')
abstract final class AppColors {
  static final Color surface = AstrRoles.ink;
  static final Color oledBlack = AstrRoles.ink;
  static final Color surfaceOverlay = AstrRoles.fill;
  static final Color surfaceGlass = AstrRoles.fill;
  static final Color accent = AstrRoles.accent;
  static final Color accentSecondary = AstrRoles.accent;
  static final Color borderPrimary = AstrRoles.hairStrong;
  static final Color borderSubtle = AstrRoles.hairStrong;
  static final Color borderSurface = AstrRoles.hairStrong;
  static final Color textPrimary = AstrRoles.text;
  static final Color textSecondary = AstrRoles.muted;
  static final Color textMuted = AstrRoles.muted;
  static final Color textSubdued = AstrColors.spaceGrey[400]!;
  static final Color zonePillFill = AstrRoles.accent.withValues(alpha: Mag.m4);
  static final Color zonePillText = AstrRoles.accentInk;
  static final Color ratingBarActive = AstrRoles.accent;
  static final Color ratingBarInactive = AstrRoles.track;
  static final Color cloudTrack = AstrRoles.track;
  static final List<BoxShadow> glowShadow = AstrRoles.glow;
}
