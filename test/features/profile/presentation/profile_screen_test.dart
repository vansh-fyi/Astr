import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/features/profile/presentation/profile_screen.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  testWidgets(
      'Settings toggles Red Mode once and exposes legal rows without donation',
      (WidgetTester tester) async {
    PackageInfo.setMockInitialValues(
        appName: 'Astr',
        packageName: 'app.astr',
        version: '1',
        buildNumber: '2',
        buildSignature: '');
    final SettingsSpy spy = SettingsSpy();
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      settingsNotifierProvider.overrideWith(() => spy),
    ], child: const MaterialApp(home: ProfileScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Accreditation'), findsOneWidget);
    expect(find.text('Support Astr'), findsNothing);
    expect(find.text('Astr v1 (2)'), findsOneWidget);
    await tester.tap(find.byType(AstrGlassToggle));
    await tester.pumpAndSettle();
    expect(spy.toggles, 1);
    expect(tester.widget<AstrGlassToggle>(find.byType(AstrGlassToggle)).value,
        isTrue);
  });
}

class SettingsSpy extends SettingsNotifier {
  int toggles = 0;
  @override
  bool build() => false;
  @override
  void toggleRedMode() {
    toggles++;
    state = !state;
  }
}
