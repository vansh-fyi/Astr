// AstrTheme (website/content/flutter/astr_theme.dart): the minimal Material
// theme, built from the Astr roles and type steps. The page ground is deep
// space nine hundred fifty, as website/AGENTS.md names it for the app.
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ThemeData theme = AstrTheme.dark;

  test('dark ground is deep space 950; surface and text come from the roles',
      () {
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AstrColors.deepSpace[950]);
    expect(theme.canvasColor, AstrColors.deepSpace[950]);
    expect(theme.colorScheme.surface, AstrRoles.ink);
    expect(theme.colorScheme.onSurface, AstrRoles.text);
    expect(theme.colorScheme.primary, AstrRoles.accent);
    expect(theme.colorScheme.onPrimary, AstrRoles.ink);
    expect(theme.colorScheme.error, AstrRoles.error);
  });

  test('text styles are type steps', () {
    expect(theme.textTheme.bodyLarge!.fontSize, AstrType.s0);
    expect(theme.textTheme.bodyLarge!.fontFamily, 'Inter');
    expect(theme.textTheme.headlineSmall!.fontSize, AstrType.s2);
    expect(theme.textTheme.headlineSmall!.fontFamily, 'Satoshi');
    expect(theme.textTheme.labelLarge!.fontFamily, 'Satoshi');
  });

  test('bottom sheets are clear over a fill barrier', () {
    expect(theme.bottomSheetTheme.backgroundColor!.a, 0);
    expect(theme.bottomSheetTheme.modalBarrierColor, AstrRoles.fill);
  });

  test('unused Material subthemes are omitted', () {
    expect(theme.dividerTheme.color, isNull);
    expect(theme.dialogTheme.backgroundColor, isNull);
    expect(theme.progressIndicatorTheme.color, isNull);
  });

  test('system overlay: clear status bar, ground navigation bar, light icons',
      () {
    final SystemUiOverlayStyle overlay = AstrTheme.overlay;
    expect(overlay.statusBarColor!.a, 0);
    expect(overlay.statusBarIconBrightness, Brightness.light);
    expect(overlay.statusBarBrightness, Brightness.dark);
    expect(overlay.systemNavigationBarColor, AstrColors.deepSpace[950]);
    expect(overlay.systemNavigationBarIconBrightness, Brightness.light);
  });
}
