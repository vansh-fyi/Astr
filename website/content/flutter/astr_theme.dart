import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'astr_colors.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_type.dart';

/// The minimal Material theme for what Material still draws (text selection,
/// the refresh indicator, route barriers). Screens never read it: no Theme.of.
///
/// Dark only. The page ground is deep space nine hundred fifty; ink and
/// filled surfaces are space grey nine hundred fifty ([AstrRoles.ink]).
abstract final class AstrTheme {
  /// The page ground, deep space nine hundred fifty.
  static final Color _ground = AstrColors.deepSpace[950]!;

  /// The app theme, built only from the roles, type steps and radii.
  static ThemeData get dark {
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
      scaffoldBackgroundColor: _ground,
      canvasColor: _ground,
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
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AstrRoles.ink.withValues(alpha: 0),
        modalBarrierColor: AstrRoles.fill,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AstrRadius.f21))),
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

  /// The system bars: a clear status bar with light icons over the sky, and a
  /// navigation bar on the page ground with light icons.
  static final SystemUiOverlayStyle overlay = SystemUiOverlayStyle(
    statusBarColor: _ground.withValues(alpha: 0),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: _ground,
    systemNavigationBarIconBrightness: Brightness.light,
  );
}
