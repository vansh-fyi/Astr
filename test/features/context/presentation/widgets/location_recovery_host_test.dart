// The place-recovery dialog (UAT G-10-7): LocationRecoveryHost opens the shared
// AstrDialog when the observer needs a place, as a required decision with Try
// again above Choose location. Covers the order and size of the actions, that
// the barrier, Escape and back do nothing, Try again, the picker and the return
// rule, the route-current gate, and the single-dialog queue with the GPS-off
// reminder.
//
// Each statement is one event in a timeline, so cascades would hide the order.
// ignore_for_file: cascade_invocations
import 'dart:async';

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/error/failure.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy;

/// Never resolves; records the explicit attempts the dialog asks for and holds
/// each one open until the test releases it.
class AttemptSpy extends AstrContextNotifier {
  final List<LocationAttemptOrigin> attempts = <LocationAttemptOrigin>[];
  Completer<void> gate = Completer<void>();
  @override
  Future<AstrContext> build() => Completer<AstrContext>().future;
  @override
  Future<void> refreshLocation(
      {LocationAttemptOrigin origin = LocationAttemptOrigin.automatic}) {
    attempts.add(origin);
    return gate.future;
  }
}

class NoLastLocation implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

class MemoryGpsStore implements GpsReminderStore {
  Object? value;
  @override
  Future<GpsReminderSuppression?> read() async =>
      GpsReminderSuppression.fromStored(value);
  @override
  Future<void> write(GpsReminderSuppression next) async {
    value = next.toStored();
  }
}

final StateProvider<ObserverAcquisitionState> acquisition =
    StateProvider<ObserverAcquisitionState>((Ref ref) => resolved);

const ObserverAcquisitionState resolved = ObserverAcquisitionState(
    phase: ObserverAcquisitionPhase.resolved,
    attemptOrigin: LocationAttemptOrigin.automatic,
    generation: 1);

ObserverAcquisitionState needsPlace(Failure? failure, {int generation = 2}) =>
    ObserverAcquisitionState(
        phase: ObserverAcquisitionPhase.fallbackChoiceRequired,
        attemptOrigin: LocationAttemptOrigin.automatic,
        generation: generation,
        failure: failure);

const ObserverAcquisitionState acquiring = ObserverAcquisitionState(
    phase: ObserverAcquisitionPhase.acquiring,
    attemptOrigin: LocationAttemptOrigin.explicitCurrent,
    generation: 3);

void main() {
  late ProviderContainer container;
  late AttemptSpy spy;
  late bool servicesEnabled;

  setUp(() {
    servicesEnabled = true;
  });

  ProviderContainer build() => ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => spy),
        observerAcquisitionProvider
            .overrideWith((Ref ref) => ref.watch(acquisition)),
        observerClockProvider.overrideWithValue(() => DateTime.utc(2026, 11, 7)),
        lastLocationStoreProvider.overrideWithValue(NoLastLocation()),
        gpsReminderStoreProvider.overrideWithValue(MemoryGpsStore()),
        locationServicesEnabledProvider
            .overrideWithValue(() async => servicesEnabled),
        userLocationsNotifierProvider
            .overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
      ]);

  Future<void> pumpHost(WidgetTester tester, {bool withGps = false}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Built inside the test body, so its completers use the test's fake zone.
    spy = AttemptSpy();
    container = build();
    Widget shell(Widget child) =>
        withGps ? GpsRecoveryHost(child: child) : child;
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            home: shell(LocationRecoveryHost(
                child: Scaffold(
                    body: Builder(
                        builder: (BuildContext context) => TextButton(
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => const Scaffold(
                                        body: Text('Screen above')))),
                            child: const Text('Open screen')))))))));
    await tester.pump();
  }

  Future<void> closeHost(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
  }

  void report(ObserverAcquisitionState state) =>
      container.read(acquisition.notifier).state = state;

  Finder dialog() => find.byType(AstrDialog);
  Finder button(String label) => find.widgetWithText(AstrGlassButton, label);

  testWidgets('no condition, no dialog', (WidgetTester tester) async {
    await pumpHost(tester);
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    report(acquiring);
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'Acquiring is not a failure');
    report(resolved);
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    await closeHost(tester);
  });

  testWidgets(
      'one dialog with the failure copy, Try again above Choose location, equal and full width',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const PermissionFailure('Denied')));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    expect(find.text(locationRecoveryTitle(const PermissionFailure('Denied'))),
        findsOneWidget);
    expect(
        find.text(locationRecoveryDetail(const PermissionFailure('Denied'))),
        findsOneWidget);
    final Finder tryAgain = button('Try again');
    final Finder choose = button('Choose location');
    expect(tryAgain, findsOneWidget);
    expect(choose, findsOneWidget);
    expect((tryAgain.evaluate().single.widget as AstrGlassButton).variant,
        AstrButtonVariant.glass);
    expect((choose.evaluate().single.widget as AstrGlassButton).variant,
        AstrButtonVariant.filled);
    expect(tester.getSize(tryAgain), tester.getSize(choose));
    expect(tester.getSize(tryAgain).width,
        tester.getSize(dialog()).width - AstrSpace.f21 * 2,
        reason: 'full width of the dialog content');
    expect(tester.getBottomLeft(tryAgain).dy + AstrSpace.f8,
        tester.getTopLeft(choose).dy,
        reason: 'secondary above primary, f8 apart');
    expect(tester.getCenter(dialog()).dx, 390 / 2, reason: 'centred');

    report(needsPlace(const PermissionFailure('Denied'), generation: 9));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Never stacked');
    await closeHost(tester);
  });

  testWidgets('with no failure it asks for a place and has no body',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(null));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget);
    expect(find.text('Choose a location to see your sky.'), findsOneWidget);
    expect(find.text('Choose a place manually or try again.'), findsNothing);
    await closeHost(tester);
  });

  testWidgets('the barrier, Escape and back do nothing',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const TimeoutFailure('No fix')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(3, 3));
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'The barrier is inert');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Escape is inert');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Back is inert');
    expect(spy.attempts, isEmpty);
    await closeHost(tester);
  });

  testWidgets(
      'Try again makes one explicit attempt and the dialog returns if it fails',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const TimeoutFailure('No fix')));
    await tester.pumpAndSettle();
    await tester.tap(button('Try again'));
    await tester.pumpAndSettle();
    expect(spy.attempts, <LocationAttemptOrigin>[
      LocationAttemptOrigin.explicitCurrent
    ]);
    expect(dialog(), findsNothing, reason: 'The attempt closes the dialog');
    report(acquiring);
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'Not while the attempt runs');

    // The attempt ends in a failure again.
    report(needsPlace(const TimeoutFailure('No fix'), generation: 4));
    spy.gate.complete();
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'The dialog opens again');
    expect(spy.attempts.length, 1, reason: 'No attempt without a tap');
    await closeHost(tester);
  });

  testWidgets('Try again that succeeds leaves no dialog',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const TimeoutFailure('No fix')));
    await tester.pumpAndSettle();
    await tester.tap(button('Try again'));
    await tester.pumpAndSettle();
    report(resolved);
    spy.gate.complete();
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    await closeHost(tester);
  });

  testWidgets(
      'Choose location opens the sheet; closing it with no place brings the dialog back',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const LocationFailure('Offline')));
    await tester.pumpAndSettle();
    await tester.tap(button('Choose location'));
    await tester.pumpAndSettle();
    expect(find.byType(LocationSheet), findsOneWidget);
    expect(dialog(), findsNothing, reason: 'One modal at a time');
    expect(spy.attempts, isEmpty, reason: 'Choosing is not an attempt');
    Navigator.of(tester.element(find.byType(LocationSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(LocationSheet), findsNothing);
    expect(dialog(), findsOneWidget, reason: 'No place chosen: back it comes');
    await closeHost(tester);
  });

  testWidgets('a place chosen in the sheet means the dialog does not return',
      (WidgetTester tester) async {
    await pumpHost(tester);
    report(needsPlace(const LocationFailure('Offline')));
    await tester.pumpAndSettle();
    await tester.tap(button('Choose location'));
    await tester.pumpAndSettle();
    report(resolved);
    await tester.pump();
    Navigator.of(tester.element(find.byType(LocationSheet))).pop();
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing);
    await closeHost(tester);
  });

  testWidgets('it waits while a screen is above the shell and returns after',
      (WidgetTester tester) async {
    await pumpHost(tester);
    await tester.tap(find.text('Open screen'));
    await tester.pumpAndSettle();
    expect(find.text('Screen above'), findsOneWidget);
    report(needsPlace(const TimeoutFailure('No fix')));
    await tester.pumpAndSettle();
    expect(dialog(), findsNothing, reason: 'Not over another screen');
    Navigator.of(tester.element(find.text('Screen above'))).pop();
    await tester.pumpAndSettle();
    expect(dialog(), findsOneWidget, reason: 'Shown once the shell is current');
    await closeHost(tester);
  });

  testWidgets('it and the GPS-off reminder are never open together',
      (WidgetTester tester) async {
    servicesEnabled = false;
    await pumpHost(tester, withGps: true);
    report(needsPlace(const LocationServicesDisabledFailure()));
    final Set<String> seen = <String>{};
    for (int step = 0; step < 6; step++) {
      await tester.pumpAndSettle();
      if (dialog().evaluate().isEmpty) break;
      expect(dialog(), findsOneWidget, reason: 'Never two dialogs at once');
      if (button('Try again').evaluate().isNotEmpty) {
        seen.add('place');
        report(resolved);
        await tester.tap(button('Try again'));
        spy.gate.complete();
        spy.gate = Completer<void>();
      } else {
        seen.add('gps');
        await tester.tap(button('Understood'));
      }
    }
    await tester.pumpAndSettle();
    expect(seen, <String>{'place', 'gps'}, reason: 'Both were shown in turn');
    expect(dialog(), findsNothing);
    await closeHost(tester);
  });
}
