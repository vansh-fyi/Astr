import 'dart:async';

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/data/repositories/location_repository_impl.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import '../../../profile/presentation/screens/locations_states_test.dart'
    show ScriptedLocationRepository, unreadable;
import '../../../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy, place;

class FixedObserver extends AstrContextNotifier {
  FixedObserver(this._result);
  final Future<AstrContext> _result;
  int lastKnownChosen = 0;
  @override
  Future<AstrContext> build() => _result;
  @override
  Future<void> useLastKnownLocation() async {
    lastKnownChosen++;
  }
}

class EmptyLastLocationStore implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

class StoredFix implements LastLocationStore {
  StoredFix(this.value);
  final LastLocation value;
  @override
  LastLocation? read() => value;
  @override
  Future<void> write(LastLocation value) async {}
}

final DateTime tNow = DateTime.utc(2026, 11, 7, 21);

class DeviceLocationStub implements ILocationService {
  final List<Completer<Either<Failure, GeoLocation>>> attempts =
      <Completer<Either<Failure, GeoLocation>>>[];

  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() {
    final Completer<Either<Failure, GeoLocation>> attempt =
        Completer<Either<Failure, GeoLocation>>();
    attempts.add(attempt);
    return attempt.future;
  }
}

void main() {
  late FixedObserver observer;

  Future<void> open(WidgetTester tester, Future<AstrContext>? result,
      {LastLocation? last,
      ILocationService? gps,
      double width = 390,
      double height = 844,
      double textScale = 1,
      List<UserLocation>? places,
      LocationRepositoryImpl? repository}) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (result != null) observer = FixedObserver(result);
    final GoRouter router = GoRouter(routes: <RouteBase>[
      GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) => Scaffold(
              body: TextButton(
                  onPressed: () => showAstrSheet<void>(
                      context: context, builder: (_) => const LocationSheet()),
                  child: const Text('Open location')))),
      GoRoute(
          path: '/add-location',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: Text('Manual search'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          if (result != null) astrContextProvider.overrideWith(() => observer),
          if (gps != null) locationServiceProvider.overrideWithValue(gps),
          observerClockProvider.overrideWithValue(() => tNow),
          lastLocationStoreProvider.overrideWithValue(
              last == null ? EmptyLastLocationStore() : StoredFix(last)),
          // With a repository the real notifier reads it; otherwise a spy answers.
          if (repository != null)
            locationRepositoryProvider.overrideWithValue(repository)
          else
            userLocationsNotifierProvider.overrideWith(
                () => LocationsSpy(locations: places ?? <UserLocation>[place])),
        ],
        child: MaterialApp.router(
            routerConfig: router,
            builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(textScale)),
                child: child!))));
    await tester.tap(find.text('Open location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Future<AstrContext> manualAtHill() => Future<AstrContext>.value(AstrContext(
      selectedDate: DateTime(2025),
      location: const GeoLocation(latitude: 1, longitude: 2),
      origin: SelectionOrigin.manual));

  LastLocation lastKnown({String name = 'Ridge', Duration? age}) =>
      LastLocation(GeoLocation(latitude: 4, longitude: 5, name: name),
          age == null ? null : tNow.subtract(age));

  testWidgets(
      'the list marks the selected place by edge, wash and semantics, with no words; only Pinned is a pill',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final UserLocation pinned = place.copyWith(
        id: 'pinned',
        name: 'Pinned Ridge',
        latitude: 4,
        longitude: 5,
        isPinned: true);
    // The fixture is long unviewed, so staleness exists; it is just not drawn.
    expect(UserLocationsNotifier.isStale(place), isTrue);
    await open(tester, manualAtHill(), places: <UserLocation>[place, pinned]);
    expect(find.text('Hill'), findsOneWidget);
    expect(find.text('Selected'), findsNothing);
    expect(find.text('Stale'), findsNothing);
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.text('Location'), findsOneWidget, reason: 'the sheet title');

    // The selected row is told by its edge and wash and by Semantics.
    final Finder hill = find.widgetWithText(AstrListRow, 'Hill');
    final Finder ridge = find.widgetWithText(AstrListRow, 'Pinned Ridge');
    expect(tester.widget<AstrListRow>(hill).selected, isTrue);
    expect(tester.widget<AstrListRow>(ridge).selected, isFalse);
    expect(tester.getSemantics(find.text('Hill')),
        containsSemantics(isSelected: true, isButton: true));
    expect(tester.getSemantics(find.text('Pinned Ridge')),
        containsSemantics(isSelected: false, hasSelectedState: false));
    BoxDecoration cellOf(Finder row) => tester
        .widget<AnimatedContainer>(find
            .descendant(of: row, matching: find.byType(AnimatedContainer))
            .first)
        .decoration! as BoxDecoration;
    expect((cellOf(hill).border! as Border).top.color,
        isNot((cellOf(ridge).border! as Border).top.color));
    expect((cellOf(hill).gradient! as LinearGradient).colors,
        isNot((cellOf(ridge).gradient! as LinearGradient).colors));
    semantics.dispose();
  });

  testWidgets('a current fix is not a selected saved place',
      (WidgetTester tester) async {
    await open(
        tester,
        Future<AstrContext>.value(AstrContext(
            selectedDate: DateTime(2025),
            location: const GeoLocation(latitude: 1, longitude: 2))));
    final Finder current = find.widgetWithText(AstrListRow, 'Current Location');
    final Finder hill = find.widgetWithText(AstrListRow, 'Hill');
    expect(tester.getTopLeft(current).dy, lessThan(tester.getTopLeft(hill).dy));
    expect(find.descendant(of: current, matching: find.text('1.0000, 2.0000')),
        findsOneWidget);
    expect(tester.widget<AstrListRow>(current).selected, isTrue);
    expect(tester.widget<AstrListRow>(hill).selected, isFalse);
    expect(find.text('Hill'), findsOneWidget);
    expect(find.text('Selected'), findsNothing);
  });

  testWidgets(
      'a failed fix labels the current row unavailable without showing old coordinates',
      (WidgetTester tester) async {
    final Completer<AstrContext> pending = Completer<AstrContext>();
    await open(tester, pending.future, last: lastKnown(age: Duration.zero));
    expect(find.text('Finding your location…'), findsOneWidget);
    pending.completeError(LocationSelectionRequired(
        const PermissionFailure('Denied'), lastKnown(age: Duration.zero),
        previousContext: AstrContext(
            selectedDate: DateTime(2025),
            location: const GeoLocation(latitude: 9, longitude: 9, name: 'Old'),
            origin: SelectionOrigin.manual)));
    await tester.pump();
    await tester.pump();
    expect(
        find.widgetWithText(AstrListRow, 'Current Location'), findsOneWidget);
    expect(find.text('Location Unavailable'), findsOneWidget);
    for (final String gone in <String>[
      'Use device location',
      'Finding your location…',
      'Location access is off for Astr',
      'Couldn’t find your location',
      'Choose location',
      'Previous selection',
      'Last-known location',
      'Use last-known location',
      'SAVED LOCATIONS',
      'Add location manually',
    ]) {
      expect(find.text(gone), findsNothing, reason: gone);
    }
    expect(find.byType(AstrSpinner), findsNothing);
    expect(find.byType(AstrStatus), findsNothing);
    expect(find.text('Old'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Current Location retries GPS and switches from a saved place',
      (WidgetTester tester) async {
    tzdata.initializeTimeZones();
    final DeviceLocationStub gps = DeviceLocationStub();
    const GeoLocation firstFix =
        GeoLocation(latitude: 10, longitude: 20, name: 'First fix');
    const GeoLocation newFix =
        GeoLocation(latitude: 30, longitude: 40, name: 'New fix');
    await open(tester, null, gps: gps);
    gps.attempts.single.complete(const Right<Failure, GeoLocation>(firstFix));
    await tester.pump();
    final ProviderContainer container =
        ProviderScope.containerOf(tester.element(find.byType(LocationSheet)));
    await tester.tap(find.text('Hill'));
    await tester.pumpAndSettle();
    final AstrContextNotifier notifier =
        container.read(astrContextProvider.notifier);
    final DateTime manualDate = DateTime(2026, 11, 8, 21);
    notifier.updateDate(manualDate);
    final AstrContext manual = container.read(astrContextProvider).requireValue;
    expect(manual.origin, SelectionOrigin.manual);

    await tester.tap(find.text('Open location'));
    await tester.pumpAndSettle();
    final Finder current = find.text('Current Location');
    expect(find.text('10.0000, 20.0000'), findsOneWidget);
    await tester.tap(current);
    await tester.pump();
    expect(find.text('Finding your location…'), findsOneWidget);
    await tester.tap(current);
    expect(gps.attempts, hasLength(2));
    gps.attempts.last
        .complete(const Left<Failure, GeoLocation>(TimeoutFailure('No fix')));
    await tester.pumpAndSettle();
    expect(find.text('Location Unavailable'), findsOneWidget);
    expect(find.text('10.0000, 20.0000'), findsNothing);
    expect(container.read(astrContextProvider).requireValue, manual);

    await tester.tap(current);
    expect(gps.attempts, hasLength(3));
    gps.attempts.last.complete(const Right<Failure, GeoLocation>(newFix));
    await tester.pumpAndSettle();
    expect(find.byType(LocationSheet), findsNothing);
    final AstrContext selected =
        container.read(astrContextProvider).requireValue;
    expect(selected.isCurrentLocation, isTrue);
    expect(selected.location, newFix);
    expect(selected.isCurrentTime, isFalse);
    expect(selected.selectedDate.isAtSameMomentAs(manual.selectedDate), isTrue);
  });

  testWidgets(
      'a failed read of the saved places says so, and the device position row still works (finding 3.7)',
      (WidgetTester tester) async {
    tzdata.initializeTimeZones();
    final DeviceLocationStub gps = DeviceLocationStub();
    await open(tester, null,
        gps: gps,
        repository: ScriptedLocationRepository(
            const Left<Failure, List<UserLocation>>(unreadable)));
    gps.attempts.single.complete(const Right<Failure, GeoLocation>(
        GeoLocation(latitude: 10, longitude: 20, name: 'First fix')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Saved locations unavailable'), findsOneWidget);
    expect(find.text('No saved locations'), findsNothing);
    expect(find.text('Current Location'), findsOneWidget);
    expect(find.text('10.0000, 20.0000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty read of the saved places is still "No saved locations"',
      (WidgetTester tester) async {
    await open(tester, manualAtHill(),
        repository: ScriptedLocationRepository(
            const Right<Failure, List<UserLocation>>(<UserLocation>[])));
    expect(find.text('No saved locations'), findsOneWidget);
    expect(find.text('Saved locations unavailable'), findsNothing);
  });

  testWidgets('the sheet offers one action, Select Location, whether or not a fix is stored',
      (WidgetTester tester) async {
    for (final bool stored in <bool>[false, true]) {
      await open(tester, manualAtHill(),
          last: stored ? lastKnown(age: const Duration(minutes: 3)) : null);
      expect(find.widgetWithText(AstrGlassButton, 'Select Location'),
          findsOneWidget);
      // The last-known action and its caption are gone: they were never useful.
      expect(find.text('Choose last known Location'), findsNothing);
      expect(find.textContaining('Recorded'), findsNothing);
      expect(find.text('Enter location manually'), findsNothing);
    }
  });

  testWidgets('Select Location is full width, filled, and on screen without scrolling at 390 by 844',
      (WidgetTester tester) async {
    await open(tester, manualAtHill(),
        last: lastKnown(age: const Duration(hours: 5)));
    final Finder select = find.widgetWithText(AstrGlassButton, 'Select Location');
    expect(select, findsOneWidget);
    expect(tester.getSize(select).width, 390 - AstrSpace.f21 * 2,
        reason: 'full width inside the sheet footer');
    expect((select.evaluate().single.widget as AstrGlassButton).variant,
        AstrButtonVariant.filled);
    final Rect screen = Offset.zero & const Size(390, 844);
    final Rect rect = tester.getRect(select);
    expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight),
        isTrue);
  });

  testWidgets('Select Location closes the sheet and opens the add route',
      (WidgetTester tester) async {
    final Completer<AstrContext> pending = Completer<AstrContext>();
    await open(tester, pending.future);
    expect(pending.isCompleted, isFalse);
    await tester.tap(find.text('Select Location'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Manual search'), findsOneWidget);
    expect(find.byType(LocationSheet), findsNothing);
    expect(pending.isCompleted, isFalse,
        reason: 'manual entry does not wait for the device fix');
  });

  testWidgets('choosing a saved place closes the sheet',
      (WidgetTester tester) async {
    await open(tester, manualAtHill());
    await tester.tap(find.text('Hill'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LocationSheet), findsNothing);
  });

  group('recordedLocationAge', () {
    String age(Duration ago) => recordedLocationAge(tNow.subtract(ago), tNow);
    test('under a minute reads just now', () {
      expect(age(Duration.zero), 'Recorded just now');
      expect(age(const Duration(seconds: 59)), 'Recorded just now');
    });
    test('minutes, hours and days agree in number', () {
      expect(age(const Duration(minutes: 1)), 'Recorded 1 minute ago');
      expect(age(const Duration(minutes: 2)), 'Recorded 2 minutes ago');
      expect(age(const Duration(minutes: 3)), 'Recorded 3 minutes ago');
      expect(age(const Duration(hours: 1)), 'Recorded 1 hour ago');
      expect(age(const Duration(hours: 5)), 'Recorded 5 hours ago');
      expect(age(const Duration(days: 1)), 'Recorded 1 day ago');
      expect(age(const Duration(days: 3)), 'Recorded 3 days ago');
    });
    test('unknown age stays unknown and a future instant keeps its wording',
        () {
      expect(recordedLocationAge(null, tNow), 'Age unknown');
      final DateTime future = tNow.add(const Duration(minutes: 5));
      expect(recordedLocationAge(future, tNow),
          'Recorded ${future.toIso8601String()}');
    });
  });
}
