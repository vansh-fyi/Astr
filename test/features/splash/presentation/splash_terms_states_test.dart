// Phase 19 acceptance (plan 19-28, D-09, UX-02) of Splash and Terms: the state cells that the audit in
// .planning/ui-reviews/phase-19/astr-19-28-evidence.md found uncovered by the earlier tests. These tests pin what the
// screens say and that no state invents a sentence, a pill or a timer beyond the owner's rows.
//
//   1. Splash: names only the stage that is really running (or nothing), a critical failure shows the shared error
//      status with the existing message and Retry only when onRetry is given, an optional failure (a limitation)
//      names nothing here, and the 320 wide (OPEN-10) / 200 percent text frames show their status with no overflow.
//   2. Terms: the consent text and "I Agree", accept goes through tosNotifierProvider.accept once per tap and only
//      by that action, a failed accept shows the error toast with the owner's sentence (GAP2-3.8A), never records
//      consent and never navigates, and 320 wide / 200 percent text scrolls with no overflow.
//
// Every source is a fake: no Hive box, network, plugin or real timer is involved.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/profile/data/repositories/settings_repository.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';
import 'package:astr/features/profile/presentation/screens/tos_screen.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';

/// The OPEN-10 narrow acceptance width.
const Size narrow = Size(320, 640);

/// Draws [home] at [size] and [scale] text, in the app's own dark theme.
Future<void> _show(WidgetTester tester, Widget home,
    {Size size = const Size(390, 844), double scale = 1.0, List<Override> overrides = const <Override>[]}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: AstrTheme.dark,
      builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: home,
    ),
  ));
}

/// A saved-settings box that is never reached: the repository below overrides both methods.
class _NoBox implements Box<dynamic> {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError('the box is not used');
}

/// The consent write fails, as the settings repository reports a failed box write.
class _FailingSettings extends SettingsRepository {
  _FailingSettings() : super(_NoBox());
  int writes = 0;
  @override
  bool getTosAccepted() => false;
  @override
  Future<Either<Failure, void>> setTosAccepted(bool value) async {
    writes++;
    return const Left(CacheFailure('the write failed'));
  }
}

class _SucceedingSettings extends SettingsRepository {
  _SucceedingSettings() : super(_NoBox());
  int writes = 0;
  @override
  bool getTosAccepted() => false;
  @override
  Future<Either<Failure, void>> setTosAccepted(bool value) async {
    writes++;
    return const Right(null);
  }
}

/// The first write fails, the second is saved.
class _FlakySettings extends SettingsRepository {
  _FlakySettings() : super(_NoBox());
  int writes = 0;
  int saved = 0;
  @override
  bool getTosAccepted() => false;
  @override
  Future<Either<Failure, void>> setTosAccepted(bool value) async {
    writes++;
    if (writes == 1) return const Left(CacheFailure('the write failed'));
    saved++;
    return const Right(null);
  }
}

/// The write answers when the test says so.
class _PendingSettings extends SettingsRepository {
  _PendingSettings() : super(_NoBox());
  final Completer<Either<Failure, void>> gate = Completer<Either<Failure, void>>();
  @override
  bool getTosAccepted() => false;
  @override
  Future<Either<Failure, void>> setTosAccepted(bool value) => gate.future;
}

class _ConsentSpy extends TosNotifier {
  int accepts = 0;
  @override
  bool build() => false;
  @override
  Future<Either<Failure, void>> accept() async {
    accepts++;
    return const Right(null);
  }
}

void main() {
  group('Splash', () {
    testWidgets('loading with a named stage shows only that stage, never a pill, a loader or a second line',
        (WidgetTester tester) async {
      for (final StartupStage stage in StartupStage.values) {
        await _show(tester, SplashScreen(state: StartupState(stage: stage)));
        expect(find.text(stage.label), findsOneWidget);
        // The wordmark and the one stage name, nothing else.
        expect(find.byType(Text), findsNWidgets(2), reason: stage.name);
        expect(find.byType(AstrSpinner), findsNothing);
        expect(find.byType(AstrStatus), findsNothing);
        expect(find.byType(AstrPill), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('loading with no stage is the brand alone: no message, no status, no Retry',
        (WidgetTester tester) async {
      await _show(tester, const SplashScreen(state: StartupState()));
      expect(find.text('Astr'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.text('Retry'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a usable app names nothing: once usable the stage is not shown even if one is still set',
        (WidgetTester tester) async {
      const StartupState usable = StartupState(stage: StartupStage.findingLocation, usable: true);
      expect(usable.status, isNull);
      await _show(tester, const SplashScreen(state: usable));
      expect(find.text('Finding your location'), findsNothing);
      expect(find.byType(Text), findsOneWidget, reason: 'only the wordmark');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'stale or offline: an optional failure (a limitation) names nothing on Splash, it opens without it',
        (WidgetTester tester) async {
      // Splash has no stale or offline presentation, on purpose (owner row GAP2-3.8B, 2026-12-29; startup.mdx): offline
      // only changes which stage is running. The affected sections explain their own limitation, so Splash with a
      // limitation reads exactly as without one.
      const StartupState limited = StartupState(
          stage: StartupStage.findingLocation, limitations: <StartupLimitation>{StartupLimitation.skyData});
      await _show(tester, const SplashScreen(state: limited));
      expect(find.text('Finding your location'), findsOneWidget);
      expect(find.byType(Text), findsNWidgets(2), reason: 'the wordmark and the stage only');
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('error with Retry: the shared error status with the existing message, and one Retry that fires once',
        (WidgetTester tester) async {
      int retries = 0;
      await _show(tester, SplashScreen(state: const StartupState(failed: true), onRetry: () => retries++));
      final AstrStatus status = tester.widget(find.byType(AstrStatus));
      expect(status.kind, AstrStatusKind.error);
      expect(status.title, kStartupFailureMessage);
      expect(find.text('Astr couldn’t start. Try again.'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNothing, reason: 'the star is replaced');
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(retries, 1, reason: 'no timer retries on its own');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('error without Retry: the same message and no Retry, because nothing can recover it',
        (WidgetTester tester) async {
      await _show(tester, const SplashScreen(state: StartupState(stage: StartupStage.preparing, failed: true)));
      final AstrStatus status = tester.widget(find.byType(AstrStatus));
      expect(status.kind, AstrStatusKind.error);
      expect(status.title, kStartupFailureMessage);
      expect(find.text('Preparing Astr'), findsNothing, reason: 'a failure replaces the stage');
      expect(find.text('Retry'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final double scale in <double>[1.0, 2.0]) {
      testWidgets('at 320 wide and $scale x text the stage name and the failure with Retry show with no overflow',
          (WidgetTester tester) async {
        await _show(tester, const SplashScreen(state: StartupState(stage: StartupStage.findingLocation)),
            size: narrow, scale: scale);
        await tester.pump(const Duration(seconds: 3));
        expect(tester.takeException(), isNull, reason: 'loading at $scale');
        expect(find.text('Finding your location'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());

        await _show(tester, SplashScreen(state: const StartupState(failed: true), onRetry: () {}),
            size: narrow, scale: scale);
        await tester.pump(const Duration(seconds: 3));
        expect(tester.takeException(), isNull, reason: 'error at $scale');
        expect(find.text(kStartupFailureMessage), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  group('Terms', () {
    testWidgets('data: the heading, the consent text and I Agree, and nothing else to tap',
        (WidgetTester tester) async {
      await _show(tester, const ToSScreen(), overrides: <Override>[tosNotifierProvider.overrideWith(_ConsentSpy.new)]);
      expect(find.text('Terms of Service'), findsOneWidget);
      expect(find.text('Astr is not liable for accidents or injuries.\n\nStargazing locations are suggestions only; verify safety yourself.'),
          findsOneWidget);
      expect(find.text('I Agree'), findsOneWidget);
      expect(find.byType(AstrGlassButton), findsOneWidget, reason: 'I Agree is the only action');
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
    });

    testWidgets('looking at, tapping or scrolling the text never accepts; one tap on I Agree accepts once',
        (WidgetTester tester) async {
      final _ConsentSpy spy = _ConsentSpy();
      await _show(tester, const ToSScreen(), overrides: <Override>[tosNotifierProvider.overrideWith(() => spy)]);
      await tester.pump(const Duration(seconds: 1));
      expect(spy.accepts, 0, reason: 'showing the screen records nothing');
      await tester.tap(find.text('Terms of Service'));
      await tester.tap(find.textContaining('Astr is not liable'));
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -80));
      await tester.pump();
      expect(spy.accepts, 0, reason: 'the text is not an action');
      await tester.tap(find.text('I Agree'));
      expect(spy.accepts, 1);
    });

    const String kNotSaved = 'Couldn’t save your answer. Try again.';

    Future<ProviderContainer> showTerms(WidgetTester tester, SettingsRepository settings, GoRouter router) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[settingsRepositoryProvider.overrideWithValue(settings)]);
      addTearDown(container.dispose);
      // Keep the consent state alive across the tap, as the app's router does by listening to it.
      final ProviderSubscription<bool> keep = container.listen<bool>(tosNotifierProvider, (bool? _, bool __) {});
      addTearDown(keep.close);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(theme: AstrTheme.dark, routerConfig: router)));
      return container;
    }

    GoRouter termsRouter() {
      final GoRouter router = GoRouter(initialLocation: '/tos', routes: <RouteBase>[
        GoRoute(path: '/tos', builder: (BuildContext _, GoRouterState __) => const ToSScreen()),
        GoRoute(path: '/', builder: (BuildContext _, GoRouterState __) => const Text('the app')),
      ]);
      addTearDown(router.dispose);
      return router;
    }

    // Owner row GAP2-3.8A (19-OWNER-DECISIONS.md, 2026-12-29): a failed write of the answer shows the error toast with
    // the owner's sentence; consent stays not given and the person stays on Terms.
    testWidgets('error: a failed write shows the one error toast, consent stays not given, nobody is moved',
        (WidgetTester tester) async {
      final _FailingSettings settings = _FailingSettings();
      final ProviderContainer container = await showTerms(tester, settings, termsRouter());
      await tester.tap(find.text('I Agree'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(settings.writes, 1, reason: 'the write was attempted once');
      expect(container.read(tosNotifierProvider), isFalse, reason: 'a failed write does not record consent');
      expect(find.text('Terms of Service'), findsOneWidget, reason: 'still on Terms');
      expect(find.text('the app'), findsNothing);
      expect(find.text(kNotSaved), findsOneWidget, reason: 'the owner sentence, once');
      expect(find.byType(AstrToast), findsOneWidget);
      expect(tester.widget<AstrToast>(find.byType(AstrToast)).kind, AstrToastKind.error);
      expect(find.text('the write failed'), findsNothing, reason: 'the failure text is never shown');
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      // The toast goes after its time.
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.text(kNotSaved), findsNothing);
      expect(find.text('Terms of Service'), findsOneWidget);
    });

    testWidgets('a second tap that succeeds records consent once and the app goes on', (WidgetTester tester) async {
      final _FlakySettings settings = _FlakySettings();
      final ProviderContainer container = await showTerms(tester, settings, termsRouter());
      await tester.tap(find.text('I Agree'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(kNotSaved), findsOneWidget);
      expect(container.read(tosNotifierProvider), isFalse);
      await tester.tap(find.text('I Agree'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(settings.writes, 2);
      expect(settings.saved, 1, reason: 'consent is recorded once');
      expect(container.read(tosNotifierProvider), isTrue);
      expect(find.text(kNotSaved), findsNothing);
    });

    testWidgets('the screen is gone before the write answers: no error and no toast', (WidgetTester tester) async {
      final _PendingSettings settings = _PendingSettings();
      final ProviderContainer container = await showTerms(tester, settings, termsRouter());
      await tester.tap(find.text('I Agree'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      settings.gate.complete(const Left(CacheFailure('the write failed')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(tester.takeException(), isNull);
      expect(find.text(kNotSaved), findsNothing);
      expect(container.read(tosNotifierProvider), isFalse);
    });

    testWidgets('the contrast: a successful accept records consent once through the notifier',
        (WidgetTester tester) async {
      final _SucceedingSettings settings = _SucceedingSettings();
      final ProviderContainer container = ProviderContainer(
          overrides: <Override>[settingsRepositoryProvider.overrideWithValue(settings)]);
      addTearDown(container.dispose);
      final ProviderSubscription<bool> keep = container.listen<bool>(tosNotifierProvider, (bool? _, bool __) {});
      addTearDown(keep.close);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container, child: MaterialApp(theme: AstrTheme.dark, home: const ToSScreen())));
      await tester.tap(find.text('I Agree'));
      await tester.pump();
      expect(settings.writes, 1);
      expect(container.read(tosNotifierProvider), isTrue);
      expect(find.byType(AstrToast), findsNothing, reason: 'a successful write shows no toast');
    });

    for (final double scale in <double>[1.0, 2.0]) {
      testWidgets('at 320 wide and $scale x text the screen scrolls vertically and I Agree stays reachable, no overflow',
          (WidgetTester tester) async {
        final _ConsentSpy spy = _ConsentSpy();
        await _show(tester, const ToSScreen(),
            size: narrow, scale: scale, overrides: <Override>[tosNotifierProvider.overrideWith(() => spy)]);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'no overflow at $scale');
        final Finder scroll = find.byType(SingleChildScrollView);
        expect(scroll, findsOneWidget);
        expect(tester.widget<SingleChildScrollView>(scroll).scrollDirection, Axis.vertical);
        await tester.ensureVisible(find.text('I Agree'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final Rect button = tester.getRect(find.text('I Agree'));
        expect(button.left, greaterThanOrEqualTo(0));
        expect(button.right, lessThanOrEqualTo(narrow.width), reason: 'not clipped sideways');
        await tester.tap(find.text('I Agree'));
        expect(spy.accepts, 1);
      });
    }
  });

  // ---- Evidence captures (opt-in) ------------------------------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real Splash and Terms screens are drawn in the states that cannot be
  // reached live (Splash loading with a stage, error with and without Retry; Terms) at the phone width (390) and the
  // 320 narrow width, plain and under the Red Mode overlay, and written as PNG files with the real fonts so they can
  // be looked at. They are widget-rendered fixtures, not a device and not the running app.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures (plan 19-28)',
      skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
    final GlobalKey frame = GlobalKey();

    Future<void> fonts(WidgetTester tester) async {
      Future<void> load(String family, List<String> assets) async {
        final FontLoader loader = FontLoader(family);
        for (final String a in assets) {
          loader.addFont(rootBundle.load(a));
        }
        await loader.load();
      }

      await tester.runAsync(() async {
        await load('Inter', <String>['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']);
        await load('Satoshi', <String>[
          'assets/fonts/Satoshi-Bold.ttf',
          'assets/fonts/Satoshi-Medium.ttf',
          'assets/fonts/Satoshi-Regular.ttf',
          'assets/fonts/Satoshi-Light.ttf',
        ]);
        await load('packages/tabler_icons_plus/tabler-icons', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
        await load('packages/tabler_icons_plus/tabler-icons-filled', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf']);
      });
    }

    final List<({String name, Size size, bool red})> variants = <({String name, Size size, bool red})>[
      (name: 'phone', size: const Size(390, 844), red: false),
      (name: 'phone-red', size: const Size(390, 844), red: true),
      (name: 'narrow', size: const Size(320, 700), red: false),
      (name: 'narrow-red', size: const Size(320, 700), red: true),
    ];

    Future<void> capture(WidgetTester tester, String name, Widget home, {required Size size, required bool red}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: <Override>[tosNotifierProvider.overrideWith(_ConsentSpy.new)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AstrTheme.dark,
          home: RepaintBoundary(key: frame, child: RedModeOverlay(enabled: red, child: home)),
        ),
      ));
      // The brand introduction runs about two seconds; let the status settle in.
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 400));
      }
      tester.takeException();
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/astr-19-28-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    testWidgets('Splash: loading, error with Retry, error without Retry', (WidgetTester tester) async {
      await fonts(tester);
      for (final ({String name, Size size, bool red}) v in variants) {
        await capture(tester, 'splash-loading-${v.name}',
            const SplashScreen(state: StartupState(stage: StartupStage.loadingSkyData)),
            size: v.size, red: v.red);
        await capture(tester, 'splash-error-retry-${v.name}',
            SplashScreen(state: const StartupState(failed: true), onRetry: () {}),
            size: v.size, red: v.red);
        await capture(tester, 'splash-error-noretry-${v.name}', const SplashScreen(state: StartupState(failed: true)),
            size: v.size, red: v.red);
      }
    });

    testWidgets('Terms: data', (WidgetTester tester) async {
      await fonts(tester);
      for (final ({String name, Size size, bool red}) v in variants) {
        await capture(tester, 'terms-data-${v.name}', const ToSScreen(), size: v.size, red: v.red);
      }
    });
  });
}
