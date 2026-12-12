// The real bootstrap boundary (D-12-D-15, S1 error): time zones, localization
// and storage are required, so a failure there replaces the busy startup with
// the shared actionable Retry, and Retry reruns only the required work that
// has not finished. Orientation, display tuning and the retirement of old
// background sync are optional: a failure or a hang there is recorded and
// never keeps startup busy. The recovery surface is drawn without storage or
// localization, and nothing timed decides readiness.
// ignore_for_file: cascade_invocations
import 'dart:async';
import 'dart:io';

import 'package:astr/app/bootstrap.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// Records every run of a named step, in order.
class _Ledger {
  final List<String> runs = <String>[];

  BootstrapTask task(String name, [FutureOr<void> Function()? body]) =>
      BootstrapTask(name, () {
        runs.add(name);
        return body?.call();
      });

  int count(String name) => runs.where((String run) => run == name).length;
}

Widget _app(BuildContext context) =>
    const Directionality(textDirection: TextDirection.ltr, child: Text('APP'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('AppBootstrap', () {
    test('a failed optional Hive space-weather open still completes required storage', () async {
      final Directory directory = await Directory.systemTemp.createTemp('astr-bootstrap-');
      const MethodChannel pathProvider = MethodChannel('plugins.flutter.io/path_provider');
      final TestDefaultBinaryMessenger messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(pathProvider, (_) async => directory.path);
      addTearDown(() async {
        messenger.setMockMethodCallHandler(pathProvider, null);
        await Hive.close();
        await directory.delete(recursive: true);
      });
      Hive.init(directory.path);
      await Hive.openBox<String>('spaceWeatherCache');

      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[const BootstrapTask('storage', initHive)],
      );
      addTearDown(bootstrap.dispose);
      await bootstrap.start();

      expect(bootstrap.state.phase, BootstrapPhase.ready);
      expect(Hive.isBoxOpen('zoneCache'), isTrue);
      expect(spaceWeatherCacheBox, isNull);
    });

    test('runs the required work in order and is ready when it finishes',
        () async {
      final _Ledger ledger = _Ledger();
      final AppBootstrap bootstrap = AppBootstrap(required: <BootstrapTask>[
        ledger.task('timezones'),
        ledger.task('localization'),
        ledger.task('storage'),
      ]);
      expect(bootstrap.state.phase, BootstrapPhase.idle);
      await bootstrap.start();
      expect(ledger.runs, <String>['timezones', 'localization', 'storage']);
      expect(bootstrap.state.phase, BootstrapPhase.ready);
      expect(bootstrap.state.error, isNull);
    });

    test('an optional failure is recorded and never blocks readiness',
        () async {
      final _Ledger ledger = _Ledger();
      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[ledger.task('storage')],
        optional: <BootstrapTask>[
          ledger.task('orientation', () => throw StateError('no orientation')),
        ],
      );
      await bootstrap.start();
      await Future<void>.delayed(Duration.zero);
      expect(bootstrap.state.phase, BootstrapPhase.ready);
      expect(bootstrap.state.optionalFailures.keys, <String>['orientation']);
    });

    test('an optional step that never finishes does not keep startup busy',
        () async {
      final Completer<void> never = Completer<void>();
      final _Ledger ledger = _Ledger();
      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[ledger.task('storage')],
        optional: <BootstrapTask>[
          ledger.task('background sync', () => never.future)
        ],
      );
      await bootstrap.start();
      expect(bootstrap.state.phase, BootstrapPhase.ready);
      expect(ledger.count('background sync'), 1);
    });

    test('a required failure stops at that step and names it', () async {
      final _Ledger ledger = _Ledger();
      final AppBootstrap bootstrap = AppBootstrap(required: <BootstrapTask>[
        ledger.task('timezones'),
        ledger.task('localization', () => throw StateError('no strings')),
        ledger.task('storage'),
      ]);
      await bootstrap.start();
      expect(bootstrap.state.phase, BootstrapPhase.failed);
      expect(bootstrap.state.failedTask, 'localization');
      expect(bootstrap.state.error, isA<StateError>());
      expect(ledger.count('storage'), 0);
    });

    test('retry reruns only unfinished required work, never optional work',
        () async {
      final _Ledger ledger = _Ledger();
      int storageAttempts = 0;
      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[
          ledger.task('timezones'),
          ledger.task('localization'),
          ledger.task('storage', () {
            if (++storageAttempts == 1) throw StateError('box locked');
          }),
        ],
        optional: <BootstrapTask>[ledger.task('orientation')],
      );
      await bootstrap.start();
      expect(bootstrap.state.phase, BootstrapPhase.failed);
      await bootstrap.retry();
      expect(bootstrap.state.phase, BootstrapPhase.ready);
      expect(ledger.count('timezones'), 1);
      expect(ledger.count('localization'), 1);
      expect(ledger.count('storage'), 2);
      expect(ledger.count('orientation'), 1);
    });

    test('start runs once and retry does nothing unless startup failed',
        () async {
      final _Ledger ledger = _Ledger();
      final AppBootstrap bootstrap =
          AppBootstrap(required: <BootstrapTask>[ledger.task('storage')]);
      await Future.wait(<Future<void>>[bootstrap.start(), bootstrap.start()]);
      await bootstrap.retry();
      expect(ledger.count('storage'), 1);
      expect(bootstrap.state.phase, BootstrapPhase.ready);
    });
  });

  group('BootstrapHost', () {
    testWidgets(
        'an injected storage failure replaces the busy state with the shared Retry',
        (WidgetTester tester) async {
      final Completer<void> storage = Completer<void>();
      final AppBootstrap bootstrap = AppBootstrap(required: <BootstrapTask>[
        BootstrapTask('storage', () => storage.future),
      ]);
      unawaited(bootstrap.start());
      // No storage, localization or app theme above the host.
      await tester
          .pumpWidget(BootstrapHost(bootstrap: bootstrap, app: _app));
      await tester.pump();

      expect(find.byType(AstrStartup), findsOneWidget);
      expect(find.text(StartupStage.preparing.label), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNothing, reason: 'the startup shows no loader');
      expect(find.text('APP'), findsNothing);

      storage.completeError(StateError('box locked'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(AstrSpinner), findsNothing);
      expect(find.text(StartupStage.preparing.label), findsNothing);
      final AstrStatus status = tester.widget(find.byType(AstrStatus));
      expect(status.kind, AstrStatusKind.error);
      expect(status.title, kStartupFailureMessage);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('APP'), findsNothing);
    });

    testWidgets(
        'Retry shows the busy state again, runs only required work, then opens the app',
        (WidgetTester tester) async {
      final _Ledger ledger = _Ledger();
      Completer<void> storage = Completer<void>();
      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[
          ledger.task('localization'),
          ledger.task('storage', () => storage.future),
        ],
        optional: <BootstrapTask>[ledger.task('orientation')],
      );
      unawaited(bootstrap.start());
      await tester
          .pumpWidget(BootstrapHost(bootstrap: bootstrap, app: _app));
      storage.completeError(StateError('box locked'));
      await tester.pump();
      await tester.pump();
      expect(find.text(kStartupFailureMessage), findsOneWidget);

      storage = Completer<void>();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.text(kStartupFailureMessage), findsNothing);
      expect(find.text(StartupStage.preparing.label), findsOneWidget);
      expect(find.byType(AstrSpinner), findsNothing, reason: 'the startup shows no loader');

      storage.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('APP'), findsOneWidget);
      expect(find.byType(AstrStartup), findsNothing);
      expect(ledger.count('localization'), 1);
      expect(ledger.count('storage'), 2);
      expect(ledger.count('orientation'), 1);
    });

    testWidgets('a localization failure is just as recoverable',
        (WidgetTester tester) async {
      int attempts = 0;
      final AppBootstrap bootstrap = AppBootstrap(required: <BootstrapTask>[
        BootstrapTask('localization', () {
          if (++attempts == 1) throw StateError('no strings');
        }),
      ]);
      await bootstrap.start();
      await tester
          .pumpWidget(BootstrapHost(bootstrap: bootstrap, app: _app));
      expect(find.text(kStartupFailureMessage), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(find.text('APP'), findsOneWidget);
    });

    testWidgets(
        'a bootstrap that is already ready opens the app with no startup frame',
        (WidgetTester tester) async {
      final AppBootstrap bootstrap = AppBootstrap(required: <BootstrapTask>[
        BootstrapTask('storage', () {}),
      ]);
      await bootstrap.start();
      await tester
          .pumpWidget(BootstrapHost(bootstrap: bootstrap, app: _app));
      expect(find.text('APP'), findsOneWidget);
      expect(find.byType(AstrStartup), findsNothing);
    });

    testWidgets('an optional failure after readiness keeps the same app',
        (WidgetTester tester) async {
      final Completer<void> orientation = Completer<void>();
      int builds = 0;
      final AppBootstrap bootstrap = AppBootstrap(
        required: <BootstrapTask>[BootstrapTask('storage', () {})],
        optional: <BootstrapTask>[
          BootstrapTask('orientation', () => orientation.future)
        ],
      );
      await bootstrap.start();
      await tester.pumpWidget(BootstrapHost(
          bootstrap: bootstrap,
          app: (BuildContext context) {
            builds++;
            return _app(context);
          }));
      orientation.completeError(StateError('unsupported'));
      await tester.pump();
      expect(bootstrap.state.optionalFailures.keys, <String>['orientation']);
      expect(find.text('APP'), findsOneWidget);
      expect(builds, 1);
    });
  });
}
