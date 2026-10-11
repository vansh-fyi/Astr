import 'package:flutter/material.dart';

import '../../core/design/astr_layout.dart';
import '../../core/design/astr_opacity.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/design/astr_type.dart';

/// The app theme, built only from the Astr roles, type steps and radii
/// (docs/next-steps.md A4). Dark only. Material widgets that are not yet
/// replaced by Astr components inherit the system from here; screens still
/// use the components, never theme colours picked by hand.
abstract final class AppTheme {
  static ThemeData get darkTheme {
    final ColorScheme scheme = ColorScheme.dark(
      primary: AstrRoles.accent,
      onPrimary: AstrRoles.ink,
      secondary: AstrRoles.accent,
      onSecondary: AstrRoles.ink,
      surface: AstrRoles.ink,
      onSurface: AstrRoles.text,
      onSurfaceVariant: AstrRoles.muted,
      error: AstrRoles.error,
      onError: AstrRoles.ink,
      outline: AstrRoles.hairStrong,
      outlineVariant: AstrRoles.hair,
    );

    final TextTheme text = TextTheme(
      displayLarge: AstrText.display(6),
      displayMedium: AstrText.display(5),
      displaySmall: AstrText.display(4),
      headlineLarge: AstrText.display(4),
      headlineMedium: AstrText.display(3),
      headlineSmall: AstrText.display(2),
      titleLarge: AstrText.title,
      titleMedium: AstrText.heading,
      titleSmall: AstrText.labelMd,
      bodyLarge: AstrText.body,
      bodyMedium: AstrType.style(-1).copyWith(color: AstrRoles.text),
      bodySmall: AstrType.style(-2).copyWith(color: AstrRoles.muted),
      labelLarge: AstrText.labelMd,
      labelMedium: AstrText.labelSm,
      labelSmall: AstrText.micro,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AstrRoles.ink,
      canvasColor: AstrRoles.ink,
      fontFamily: 'Inter',
      textTheme: text,
      iconTheme: IconThemeData(color: AstrRoles.text, size: AstrSize.icon),
      dividerTheme: DividerThemeData(color: AstrRoles.hair, thickness: AstrSize.hairline, space: AstrSpace.f1),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: AstrRoles.accent, linearTrackColor: AstrRoles.track),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AstrRoles.accent,
        selectionColor: AstrRoles.accent.withValues(alpha: Mag.m3),
        selectionHandleColor: AstrRoles.accent,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AstrRadius.f21))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AstrRoles.ink,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AstrRadius.f21),
          side: BorderSide(color: AstrRoles.hairStrong),
        ),
      ),
    );
  }
}
