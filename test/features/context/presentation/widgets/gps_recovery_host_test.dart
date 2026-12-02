// S2 GPS-off dialog through the real shared AstrDialog: GpsRecoveryHost with
// the real GpsReminderController, a controlled clock and controlled
// acquisition states. Covers one modal, cause-specific eligibility, Ignore
// across restart, the ten-minute Understood reminder, dismissal, deferral
// behind another modal, focus return, the shell mount and manual navigation.
//
// Each statement is one event in a timeline, so cascades would hide the order.
// ignore_for_file: cascade_invocations
import 'dart:async';
import 'dart:io';

import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/global_loading_provider.dart';
import 'package:astr/features/context/data/gps_reminder_store.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/gps_reminder_provider.dart';
import 'package:astr/features/context/presentation/widgets/gps_recovery_host.dart';
import 'package:astr/features/context/presentation/widgets/location_recovery_host.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy;

class Disk {
  Object? value;
}

class MemoryGpsStore implements GpsReminderStore {
  MemoryGpsStore(this.disk);
  final Disk disk;
  int writes = 0;
  @override
  Future<GpsReminderSuppression?> read() async =>
      GpsReminderSuppression.fromStored(disk.value);
  @override
  Future<void> write(GpsReminderSuppression value) async {
    writes++;
    disk.value = value.toStored();
  }
}

class NoLastLocation implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

/// Never resolves: the shell shows its recovery from the acquisition state.
class PendingObserver extends AstrContextNotifier {
  @override
  Future<AstrContext> build() => Completer<AstrContext>().future;
}

final StateProvider<ObserverAcquisitionState> acquisition =
    StateProvider<ObserverAcquisitionState>((Ref ref) => resolved);

const ObserverAcquisitionState resolved = ObserverAcquisitionState(
    phase: ObserverAcquisitionPhase.resolved,
    attemptOrigin: LocationAttemptOrigin.automatic,
    generation: 1);

ObserverAcquisitionState failed(Failure failure) => ObserverAcquisitionState(
    phase: ObserverAcquisitionPhase.fallbackChoiceRequired,
    attemptOrigin: LocationAttemptOrigin.automatic,
    generation: 2,
    failure: failure);

final ObserverAcquisitionState servicesOff =
    failed(const LocationServicesDisabledFailure());

const String kTitle = 'Location services are off';
const String kBody =
    'Turn on location services in your device settings to use your current location. You can also choose a place manually.';

void main() {
  late DateTime now;
  late Disk disk;
  late MemoryGpsStore store;
  late bool servicesEnabled;
  late ProviderContainer container;
  late int manualSearches;

  setUp(() {
    now = DateTime.utc(2026, 11, 2, 21);
    disk = Disk();
    store = MemoryGpsStore(disk);
    servicesEnabled = false;
    manualSearches = 0;
  });

  ProviderContainer build() => ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(PendingObserver.new),
        observerAcquisitionProvider
            .overrideWith((Ref ref) => ref.watch(acquisition)),
        observerClockProvider.overrideWithValue(() => now),
        gpsReminderStoreProvider.overrideWithValue(store),
        locationServicesEnabledProvider
            .overrideWithValue(() async => servicesEnabled),
        lastLocationStoreProvider.overrideWithValue(NoLastLocation()),
        globalLoadingProvider.overrideWithValue(false),
        userLocationsNotifierProvider
            .overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
      ]);

  Future<void> pumpHost(WidgetTester tester, {FocusNode? trigger}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    container = build();
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            home: GpsRecoveryHost(
                child: Scaffold(
                    body: Column(children: <Widget>[
          TextButton(
              focusNode: trigger,
              onPressed: () => manualSearches++,
              child: const Text('Choose location')),
          Builder(
              builder: (BuildContext context) => TextButton(
                  onPressed: () => showAstrSheet<void>(
                      context: context,
                      builder: (_) => const SizedBox(
                          height: 200, child: Text('Picker sheet'))),
                  child: const Text('Open picker'))),
        ]))))));
    await tester.pump();
  }

  Future<void> closeHost(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }

  /// Advances the controlled clock and the test's fake timers together.
  Future<void> elapse(WidgetTester tester, Duration duration) async {
    now = now.add(duration);
    await tester.pump(duration);
    await tester.pump();
  }

  void report(ObserverAcquisitionState state) =>
      container.read(acquisition.notifier).state = state;

  Finder dialog() => find.byType(AstrDialog);

  testWidgets(
      'one GPS-off dialog with the documented copy and Ignore then Understood',
      (WidgetTester tester) async {
    await pumpHost(tester);
    expect(dialog(), findsNothing, reason: 'No condition, no dialog');
    report(servicesOff);
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    expect(find.text(kTitle), findsOneWidget);
    expect(find.text(kBody), findsOneWidget);
    expect(find.text('Ignore'), findsOneWidget);
    expect(find.text('Understood'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    final Offset ignore = tester.getCenter(find.text('Ignore'));
    final Offset understood = tester.getCenter(find.text('Understood'));
    expect(ignore.dx < understood.dx || ignore.dy < understood.dy, isTrue,
        reason: 'Ignore precedes Understood in reading and focus order');
    report(failed(const LocationServicesDisabledFailure()));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Never stacked');
    await closeHost(tester);
  });

  testWidgets('denial, timeout and a zone outage never show the GPS dialog',
      (WidgetTester tester) async {
    await pumpHost(tester);
    for (final Failure failure in <Failure>[
      const PermissionFailure('Location access is off for Astr.'),
      const PermissionFailure('denied', permanentlyDenied: true),
      const TimeoutFailure('Couldn’t find your location.'),
      const LocationFailure('Current location is unavailable.'),
      const ServerFailure('Zone service unavailable'),
    ]) {
      report(failed(failure));
      await tester.pumpAndSettle();
      expect(dialog(), findsNothing, reason: '$failure is not GPS off');
      expect(find.text(kTitle), findsNothing);
    }
    await closeHost(tester);
  });

  testWidgets('Ignore survives a restart until an explicit attempt',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(servicesOff);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ignore'));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    expect(GpsReminderSuppression.fromStored(disk.value)?.ignored, isTrue);
    await closeHost(tester);

    // A cold start on the same storage.
    store = MemoryGpsStore(disk);
    await pumpHost(tester);
    report(servicesOff);
    await tester.pumpAndSettle();
    await elapse(tester, const Duration(hours: 1));
    expect(dialog(), findsNothing, reason: 'Ignore holds after restart');

    container.read(gpsReminderProvider).explicitCurrentAttempt();
    await tester.pump();
    report(resolved);
    report(failed(const LocationServicesDisabledFailure()));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'The user asked again');
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();
    await closeHost(tester);
  });

  testWidgets('Understood reminds once after ten minutes while still off',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(servicesOff);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    expect(store.writes, 0, reason: 'Understood is not a durable choice');
    await elapse(tester, const Duration(minutes: 9, seconds: 59));
    expect(dialog(), findsNothing);
    await elapse(tester, const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();

    servicesEnabled = true;
    await elapse(tester, const Duration(minutes: 10));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'Services back on: no reminder');
    await closeHost(tester);
  });

  testWidgets('backdrop and back dismiss without Ignore and wait ten minutes',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(servicesOff);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(3, 3));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'The backdrop closes the dialog');
    expect(container.read(gpsReminderProvider).isIgnored, isFalse);
    expect(store.writes, 0);
    await elapse(tester, const Duration(minutes: 5));
    expect(dialog(), findsNothing, reason: 'No immediate re-prompt');
    await elapse(tester, const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'Back is a dismissal');
    expect(container.read(gpsReminderProvider).isIgnored, isFalse);
    expect(store.writes, 0);
    await closeHost(tester);
  });

  testWidgets('a reminder due under another modal waits and rechecks',
      (WidgetTester tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    report(servicesOff);
    await tester.pumpAndSettle();
    await elapse(tester, const Duration(seconds: 5));
    expect(find.text('Picker sheet'), findsOneWidget);
    expect(dialog(), findsNothing,
        reason: 'The open picker is not interrupted');
    Navigator.of(tester.element(find.text('Picker sheet'))).pop();
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Shown once the picker closes');
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await elapse(tester, const Duration(minutes: 30));
    servicesEnabled = true;
    Navigator.of(tester.element(find.text('Picker sheet'))).pop();
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing,
        reason: 'Rechecked after the deferral: services came back on');
    await closeHost(tester);
  });

  testWidgets('focus returns to the trigger, else to the recovery region',
      (WidgetTester tester) async {
    final FocusNode trigger = FocusNode(debugLabel: 'trigger');
    addTearDown(trigger.dispose);
    await pumpHost(tester, trigger: trigger);
    trigger.requestFocus();
    await tester.pump();
    report(servicesOff);
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    expect(trigger.hasFocus, isFalse, reason: 'The modal holds focus');
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();
    expect(trigger.hasFocus, isTrue);

    trigger.unfocus();
    await tester.pump();
    await elapse(tester, const Duration(minutes: 10));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'Location recovery',
        reason: 'An automatic reminder had no trigger');

    await tester.tap(find.text('Choose location'));
    await tester.pump();
    expect(manualSearches, 1, reason: 'Manual search stays reachable');
    await closeHost(tester);
  });

  testWidgets('the shell mounts both hosts over its location recovery',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final GoRouter router =
        GoRouter(initialLocation: '/a/detail', routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
          builder: (BuildContext context, GoRouterState state,
                  StatefulNavigationShell shell) =>
              ScaffoldWithNavBar(navigationShell: shell),
          branches: <StatefulShellBranch>[
            for (final String path in <String>['/a', '/b', '/c', '/d'])
              StatefulShellBranch(routes: <RouteBase>[
                GoRoute(
                    path: path,
                    builder: (BuildContext context, GoRouterState state) =>
                        Text('Page $path'),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'detail',
                        builder: (BuildContext context, GoRouterState state) =>
                            const Text('Branch detail'),
                      ),
                    ]),
              ]),
          ]),
    ]);
    addTearDown(router.dispose);
    container = build();
    container.read(acquisition.notifier).state = servicesOff;
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    expect(find.byType(GpsRecoveryHost), findsOneWidget);
    expect(find.byType(LocationRecoveryHost), findsOneWidget);
    expect(find.text('Branch detail'), findsOneWidget);
    expect(dialog(), findsNothing, reason: 'Both hosts wait behind branch detail');
    router.pop();
    await tester.pumpAndSettle();
    // Services off is both a GPS-off reminder and a place-needed dialog; they
    // share one queue, so exactly one is open and the other follows it.
    expect(dialog(), findsOneWidget);
    if (find.text('Understood').evaluate().isNotEmpty) {
      await tester.tap(find.text('Understood'));
      await tester.pumpAndSettle();
    }
    expect(dialog(), findsOneWidget);
    expect(find.text('Choose location'), findsOneWidget,
        reason: 'The shell recovery keeps manual search');
    await tester.tap(find.text('Choose location'));
    await tester.pumpAndSettle();
    expect(find.byType(LocationSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  });

  test('no background reminder, notification or scheduled task exists', () {
    for (final String path in <String>[
      'lib/features/context/presentation/providers/gps_reminder_provider.dart',
      'lib/features/context/presentation/widgets/gps_recovery_host.dart',
      'lib/features/context/data/gps_reminder_store.dart',
    ]) {
      final String source = File(path).readAsStringSync();
      for (final String banned in <String>[
        'Workmanager',
        'workmanager',
        'registerOneOffTask',
        'registerPeriodicTask',
        'notification',
        'BGTaskScheduler',
      ]) {
        expect(source.contains(banned), isFalse, reason: '$path: $banned');
      }
    }
  });
}
