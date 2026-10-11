// The theme is built from the Astr roles (docs/next-steps.md A4). The ground
// is ink, space grey nine hundred fifty, the near-black the design system
// defines for filled surfaces (Appendix A replaces the old pure #000000).
import 'package:astr/app/theme/app_theme.dart';
import 'package:astr/core/design/astr_roles.dart';
import 'package:astr/core/design/astr_type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ThemeData theme = AppTheme.darkTheme;

  test('dark ground, surface and text come from the roles', () {
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AstrRoles.ink);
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
}
