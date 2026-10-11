// The deprecated AppColors/AppSpacing/AppTypography bridge must resolve to the
// Astr roles and scale (docs/next-steps.md A4, Appendix A), never to old values.
import 'package:astr/core/design/app_colors.dart';
import 'package:astr/core/design/app_spacing.dart';
import 'package:astr/core/design/app_typography.dart';
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('colour aliases resolve to roles', () {
    expect(AppColors.surface, AstrColors.spaceGrey[950]);
    expect(AppColors.oledBlack, AstrRoles.ink);
    expect(AppColors.accent, AstrColors.deepSpace[200]);
    expect(AppColors.accentSecondary, AppColors.accent);
    expect(AppColors.textPrimary, AstrColors.spaceGrey[50]);
    expect(AppColors.textMuted, AstrColors.spaceGrey[300]);
    expect(AppColors.textSubdued, AstrColors.spaceGrey[400]);
    expect(AppColors.surfaceGlass, AstrRoles.fill);
    expect(AppColors.borderPrimary, AstrRoles.hairStrong);
    expect(AppColors.cloudTrack, AstrRoles.track);
    expect(AppColors.glowShadow, AstrRoles.glow);
  });

  test('spacing aliases are on the Fibonacci scale', () {
    expect(AppSpacing.md, AstrSpace.f13);
    expect(AppSpacing.kCardRadius, AstrRadius.f21);
    expect(AppSpacing.kInnerRadius, AstrRadius.f13);
    expect(AppSpacing.kMiniCardWidth, AstrSpace.f144);
    expect(AppSpacing.kMiniCardHeight, AstrSpace.f144 + AstrSpace.f21);
    expect(AppSpacing.kSunMoonCellHeight, AstrSize.control);
  });

  test('type aliases use one type step with Satoshi labels and Inter body', () {
    expect(AppTypography.display.fontSize, AstrType.s6);
    expect(AppTypography.display.fontWeight, FontWeight.w700);
    expect(AppTypography.title.fontSize, AstrType.s2);
    expect(AppTypography.labelMd.fontSize, AstrType.sNeg1);
    expect(AppTypography.labelMd.fontFamily, 'Satoshi');
    expect(AppTypography.labelSm.fontSize, AstrType.sNeg2);
    expect(AppTypography.body.fontFamily, 'Inter');
    expect(AppTypography.body.height, AstrType.leading[2]);
  });
}
