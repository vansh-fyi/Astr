// The startup route composes the shared AstrStartup from real startup state
// (S1, D-12-D-14): the active stage's copy, or no message; the shared error
// status with Retry only for a critical failure; and nothing timed, so the
// screen never completes or changes its message on its own.
import 'dart:io';

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(home: child);

void main() {
  for (final StartupStage stage in StartupStage.values) {
    testWidgets('${stage.name} shows "${stage.label}" and no loader',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(SplashScreen(state: StartupState(stage: stage))));
      final AstrStartup startup = tester.widget(find.byType(AstrStartup));
      expect(startup.status, stage.label);
      expect(startup.failure, isNull);
      expect(startup.logo, const AssetImage('assets/icons/astr/astr-mark.png'));
      expect(find.byType(AstrSpinner), findsNothing, reason: 'the startup shows no loader and no star');
      expect(find.text(stage.label), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('the copy is the Copywriting Contract wording', (WidgetTester tester) async {
    expect(StartupStage.preparing.label, 'Preparing Astr');
    expect(StartupStage.loadingSkyData.label, 'Loading sky data');
    expect(StartupStage.findingLocation.label, 'Finding your location');
    expect(kStartupFailureMessage, 'Astr couldn’t start. Try again.');
  });

  testWidgets('with no running stage only the brand shows, with no message and no loader',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(const SplashScreen(state: StartupState())));
    final AstrStartup startup = tester.widget(find.byType(AstrStartup));
    expect(startup.status, isNull);
    expect(find.byType(AstrSpinner), findsNothing);
    expect(find.text('Astr'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget, reason: 'only the wordmark');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a critical failure shows the shared error status and Retry',
      (WidgetTester tester) async {
    int retries = 0;
    await tester.pumpWidget(_host(SplashScreen(
        state: const StartupState(stage: StartupStage.preparing, failed: true),
        onRetry: () => retries++)));
    final AstrStatus status = tester.widget(find.byType(AstrStatus));
    expect(status.kind, AstrStatusKind.error);
    expect(status.title, kStartupFailureMessage);
    expect(find.text('Preparing Astr'), findsNothing);
    expect(find.byType(AstrSpinner), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  testWidgets('ready and onFinished reach the shared startup composition',
      (WidgetTester tester) async {
    int finished = 0;
    await tester.pumpWidget(_host(SplashScreen(
        state: const StartupState(usable: true),
        ready: true,
        onFinished: () => finished++)));
    final AstrStartup startup = tester.widget(find.byType(AstrStartup));
    expect(startup.ready, isTrue);
    expect(startup.onFinished, isNotNull);

    // Not before the introduction (f55 + f21 + f89 + f55) and the exit fade
    // (f55) have run: 1752 ms and then 408 ms, 2160 ms at the earliest.
    final Duration introduction = AstrTime.f55 + AstrTime.f21 + AstrTime.f89 + AstrTime.f55;
    await tester.pump(introduction - const Duration(milliseconds: 1));
    expect(finished, 0, reason: 'the introduction has not ended');
    await tester.pump(const Duration(milliseconds: 2)); // the exit starts
    await tester.pump(AstrTime.f55 ~/ 2);
    expect(finished, 0, reason: 'half way through the exit fade');
    await tester.pump(AstrTime.f55);
    expect(finished, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(finished, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('without ready or onFinished (the bootstrap host) it plays and holds',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(const SplashScreen(state: StartupState())));
    final AstrStartup startup = tester.widget(find.byType(AstrStartup));
    expect(startup.ready, isFalse);
    expect(startup.onFinished, isNull);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(AstrStartup), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failure never finishes, even when ready',
      (WidgetTester tester) async {
    int finished = 0;
    await tester.pumpWidget(_host(SplashScreen(
        state: const StartupState(failed: true),
        ready: true,
        onFinished: () => finished++)));
    await tester.pump(const Duration(seconds: 5));
    expect(finished, 0);
    expect(find.text(kStartupFailureMessage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failure without a recovery offers no futile Retry',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(const SplashScreen(state: StartupState(failed: true))));
    expect(find.text(kStartupFailureMessage), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('nothing timed: the message never changes on its own',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(
        const SplashScreen(state: StartupState(stage: StartupStage.findingLocation))));
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Finding your location'), findsOneWidget);
    expect(find.byType(AstrStartup), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The active startup path: native launch screen, then the bootstrap host or
  // the startup route, then the app. None of it may load or gate on a Lottie.
  test('no file on the active startup path uses a Lottie or a loop gate', () {
    for (final String path in <String>[
      'lib/main.dart',
      'lib/my_app.dart',
      'lib/app/bootstrap.dart',
      'lib/app/router/app_router.dart',
      'lib/features/splash/presentation/splash_screen.dart',
      'lib/features/splash/presentation/providers/initialization_provider.dart',
      'lib/features/splash/presentation/providers/startup_intro_provider.dart',
      'lib/features/dashboard/presentation/home_screen.dart',
    ]) {
      final String source = File(path).readAsStringSync();
      expect(source.toLowerCase(), isNot(contains('lottie')), reason: path);
      expect(source, isNot(contains('_maxLoops')), reason: path);
      expect(source, isNot(contains('onInitializationComplete')), reason: path);
    }
  });

  // G-10-1: the rejected animation must not return through the package, the
  // asset directory or the files themselves.
  test('no Lottie package, asset entry or asset directory remains', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    expect(pubspec, isNot(contains('lottie')), reason: 'pubspec.yaml');
    expect(Directory('assets/lottie').existsSync(), isFalse);
  });
}
