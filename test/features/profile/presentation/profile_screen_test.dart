// Phase 19 acceptance (plan 19-27, D-09, UX-02) of Settings. The screen has two applicable states, data and error;
// loading, stale or offline, empty and polar are recorded as not applicable in
// .planning/ui-reviews/phase-19/astr-19-27-evidence.md (nothing on Settings is fetched, listed or keyed to a night,
// and its one failure path is the app version lookup).
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/features/profile/presentation/profile_screen.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Error comes first on purpose: PackageInfo.fromPlatform caches its first successful answer for the whole file
  // and has no reset, so the failing lookup must run before any test installs mock values. The precondition below
  // fails loudly if that order is ever broken, so the test can never pass without a real failure.
  testWidgets('error: a failed version lookup reads the plain app name, with no invented text, and does not throw',
      (WidgetTester tester) async {
    const MethodChannel channel = MethodChannel('dev.fluttercommunity.plus/package_info');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel, (MethodCall call) async => throw PlatformException(code: 'unavailable'));
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await expectLater(PackageInfo.fromPlatform(), throwsA(isA<PlatformException>()),
        reason: 'the lookup must really fail here (the platform refuses, no mock values yet)');
    final SettingsSpy spy = SettingsSpy();
    await tester.pumpWidget(ProviderScope(overrides: <Override>[
      settingsNotifierProvider.overrideWith(() => spy),
    ], child: const MaterialApp(home: ProfileScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Astr'), findsOneWidget);
    expect(find.textContaining('Astr v'), findsNothing);
    expect(find.textContaining('unavailable'), findsNothing);
    expect(find.textContaining('Unknown'), findsNothing);
    // The rest of the screen is the same as in the data state.
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Red Mode'), findsWidgets);
    expect(find.text('Locations'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Accreditation'), findsOneWidget);
  });

  void mockVersion() => PackageInfo.setMockInitialValues(
      appName: 'Astr', packageName: 'app.astr', version: '1', buildNumber: '2', buildSignature: '');

  Future<SettingsSpy> pumpSettings(WidgetTester tester, {bool redMode = false, GoRouter? router}) async {
    mockVersion();
    final SettingsSpy spy = SettingsSpy(initial: redMode);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[settingsNotifierProvider.overrideWith(() => spy)],
        child: router == null
            ? const MaterialApp(home: ProfileScreen())
            : MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    return spy;
  }

  testWidgets('Settings toggles Red Mode once and exposes legal rows without donation', (WidgetTester tester) async {
    final SettingsSpy spy = await pumpSettings(tester);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Accreditation'), findsOneWidget);
    expect(find.text('Support Astr'), findsNothing);
    expect(find.text('Astr v1 (2)'), findsOneWidget);
    await tester.tap(find.byType(AstrGlassToggle));
    await tester.pumpAndSettle();
    expect(spy.toggles, 1);
    expect(tester.widget<AstrGlassToggle>(find.byType(AstrGlassToggle)).value, isTrue);
  });

  testWidgets('data: the Red Mode row, the Locations row, the three link rows and the version line are all there',
      (WidgetTester tester) async {
    await pumpSettings(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Red Mode'), findsWidgets);
    expect(find.text('Preserve night vision'), findsOneWidget);
    expect(find.byType(AstrGlassToggle), findsOneWidget);
    expect(find.text('Locations'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.text('Accreditation'), findsOneWidget);
    expect(find.text('Astr v1 (2)'), findsOneWidget);
    // The five rows say what they are and nothing more: no status line, no pill, no extra sentence.
    expect(find.byType(AstrGlassToggle), findsOneWidget);
    expect(find.textContaining('Loading'), findsNothing);
    expect(find.textContaining('unavailable'), findsNothing);
  });

  testWidgets('the toggle reflects the provider and a tap changes both the provider and the screen',
      (WidgetTester tester) async {
    final SettingsSpy spy = await pumpSettings(tester, redMode: true);
    expect(tester.widget<AstrGlassToggle>(find.byType(AstrGlassToggle)).value, isTrue);
    await tester.tap(find.byType(AstrGlassToggle));
    await tester.pumpAndSettle();
    expect(spy.toggles, 1);
    expect(spy.state, isFalse);
    expect(tester.widget<AstrGlassToggle>(find.byType(AstrGlassToggle)).value, isFalse);
    await tester.tap(find.byType(AstrGlassToggle));
    await tester.pumpAndSettle();
    expect(spy.toggles, 2);
    expect(tester.widget<AstrGlassToggle>(find.byType(AstrGlassToggle)).value, isTrue);
  });

  testWidgets('the Locations row pushes /settings/locations', (WidgetTester tester) async {
    final GoRouter router = GoRouter(routes: <RouteBase>[
      GoRoute(path: '/', builder: (_, __) => const ProfileScreen()),
      GoRoute(path: '/settings/locations', builder: (_, __) => const Scaffold(body: Text('locations route'))),
    ]);
    await pumpSettings(tester, router: router);
    await tester.tap(find.text('Locations'));
    await tester.pumpAndSettle();
    expect(find.text('locations route'), findsOneWidget);
  });

  testWidgets('each link row opens its own address and nothing else', (WidgetTester tester) async {
    final List<String> opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'), (MethodCall call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map<Object?, Object?>)['url']! as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), null));
    await pumpSettings(tester);
    await tester.tap(find.text('Privacy Policy'));
    await tester.pump();
    await tester.tap(find.text('Terms of Service'));
    await tester.pump();
    await tester.tap(find.text('Accreditation'));
    await tester.pump();
    expect(opened, <String>[
      'https://astr.vansh.fyi/privacy',
      'https://astr.vansh.fyi/terms',
      'https://astr.vansh.fyi/accreditation',
    ]);
  });

  testWidgets('at 320 wide and 200 percent text the rows reflow without overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    mockVersion();
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[settingsNotifierProvider.overrideWith(SettingsSpy.new)],
        child: MaterialApp(
            builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
            home: const ProfileScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Preserve night vision'), findsOneWidget);
    expect(find.text('Astr v1 (2)'), findsOneWidget);
  });
}

class SettingsSpy extends SettingsNotifier {
  SettingsSpy({this.initial = false});
  final bool initial;
  int toggles = 0;
  @override
  bool build() => initial;
  @override
  void toggleRedMode() {
    toggles++;
    state = !state;
  }
}
