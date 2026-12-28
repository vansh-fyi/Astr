// D-01/D-02 genuine-return lifecycle: the shared ObserverLifecycleController and
// the real AstrContextNotifier driven together by a controlled clock and the
// app lifecycle sequences Flutter actually emits. No wall-clock sleeps.
import 'dart:async';

import 'package:astr/app/router/night_picker_sheet.dart';
import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/global_loading_provider.dart';
import 'package:astr/core/services/device_location_service.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observing_night_date.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/context/presentation/providers/observer_lifecycle_provider.dart';
import 'package:astr/features/context/presentation/widgets/location_sheet.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

import '../profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy;

class LocationMock extends Mock implements ILocationService {}

class GeocoderMock extends Mock implements IGeocodingRepository {}

class MemoryStore implements LastLocationStore {
  LastLocation? value;
  @override
  LastLocation? read() => value;
  @override
  Future<void> write(LastLocation v) async {
    value = v;
  }
}

/// The installed Geolocator boundary, so the production location provider runs.
class FakeGeolocator extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  Completer<LocationPermission>? prompt;
  int positions = 0;
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() =>
      prompt?.future ?? Future<LocationPermission>.value(permission);
  @override
  Future<Position> getCurrentPosition(
      {LocationSettings? locationSettings}) async {
    positions++;
    return Position(
        latitude: 28.6,
        longitude: 77.2,
        timestamp: DateTime.utc(2026),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0);
  }
}

/// What Flutter emits when the app goes to the background and comes back.
const List<AppLifecycleState> kLeave = <AppLifecycleState>[
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const List<AppLifecycleState> kBack = <AppLifecycleState>[
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

void main() {
  tz.initializeTimeZones();
  late ProviderContainer container;
  late LocationMock gps;
  late MemoryStore store;
  late DateTime now;
  const GeoLocation here =
      GeoLocation(latitude: 28.6, longitude: 77.2, name: 'Delhi');
  const GeoLocation manual =
      GeoLocation(latitude: 40.7, longitude: -74, name: 'New York');
  const GeoLocation other =
      GeoLocation(latitude: 51.5, longitude: 0, name: 'London');

  setUp(() {
    now = DateTime.utc(2026, 10, 11, 22);
    gps = LocationMock();
    store = MemoryStore();
    when(() => gps.getCurrentLocation()).thenAnswer(
        (Invocation _) async => const Right<Failure, GeoLocation>(here));
    container = ProviderContainer(overrides: <Override>[
      locationServiceProvider.overrideWithValue(gps),
      geocodingRepositoryProvider.overrideWithValue(GeocoderMock()),
      lastLocationStoreProvider.overrideWithValue(store),
      observerClockProvider.overrideWithValue(() => now),
    ]);
  });
  tearDown(() => container.dispose());

  AstrContext selected() => container.read(astrContextProvider).requireValue;
  AstrContextNotifier owner() => container.read(astrContextProvider.notifier);
  ObserverLifecycleController lifecycle() =>
      container.read(observerLifecycleProvider);

  /// A manual place and a manual date, both chosen explicitly.
  Future<void> chooseManualSelection() async {
    await container.read(astrContextProvider.future);
    await owner().updateLocation(manual);
    owner().updateDate(DateTime(2026, 10, 14, 22));
  }

  /// Leaves for [away] and returns; the result is the classification of the return.
  Future<ObserverReturnKind?> leaveFor(Duration away,
      {List<AppLifecycleState> leave = kLeave,
      List<AppLifecycleState> back = kBack}) async {
    leave.forEach(lifecycle().didChangeAppLifecycleState);
    now = now.add(away);
    ObserverReturnKind? result;
    for (final AppLifecycleState state in back) {
      result = lifecycle().didChangeAppLifecycleState(state) ?? result;
    }
    await Future<void>.delayed(Duration.zero);
    return result;
  }

  void expectManualSelectionKept() {
    expect(selected().location, manual);
    expect(selected().origin, SelectionOrigin.manual);
    expect(selected().isCurrentTime, isFalse);
    expect(selected().selectedDate.year, 2026);
    expect(selected().selectedDate.hour, 22);
  }

  void expectResetToCurrent() {
    expect(selected().location, here);
    expect(selected().origin, SelectionOrigin.currentFix);
    expect(selected().isCurrentTime, isTrue,
        reason: 'A genuine return resets manual time as well as place');
    expect(selected().selectedDate.toUtc(), now);
  }

  test('the genuine-return threshold is five minutes', () {
    expect(kResumeReacquireThreshold, const Duration(minutes: 5));
  });

  group('classifyObserverReturn', () {
    ObserverReturnKind classify(Duration away,
            {bool interrupted = false, bool acquiringNow = false}) =>
        classifyObserverReturn(
            awayFor: away,
            interrupted: interrupted,
            acquiringNow: acquiringNow);
    test('boundary: below is brief, equality and above are genuine', () {
      expect(
          classify(const Duration(minutes: 4, seconds: 59, milliseconds: 999)),
          ObserverReturnKind.brief);
      expect(classify(const Duration(minutes: 5)), ObserverReturnKind.genuine);
      expect(classify(const Duration(minutes: 5, milliseconds: 1)),
          ObserverReturnKind.genuine);
      expect(classify(const Duration(hours: 8)), ObserverReturnKind.genuine);
    });
    test('a clock that moved backwards is never a genuine return', () {
      expect(classify(const Duration(minutes: -30)), ObserverReturnKind.brief);
    });
    test('an interruption or an active acquisition keeps the selection', () {
      expect(classify(const Duration(hours: 1), interrupted: true),
          ObserverReturnKind.interrupted);
      expect(classify(const Duration(hours: 1), acquiringNow: true),
          ObserverReturnKind.acquisitionActive);
    });
  });

  group('D-01 genuine return boundary', () {
    test('4:59.999 away preserves the manual place and date', () async {
      await chooseManualSelection();
      final ObserverReturnKind? kind = await leaveFor(
          const Duration(minutes: 4, seconds: 59, milliseconds: 999));
      expect(kind, ObserverReturnKind.brief);
      expectManualSelectionKept();
      verify(() => gps.getCurrentLocation()).called(1);
    });

    test('exactly 5:00 away resets place and time to current', () async {
      await chooseManualSelection();
      final ObserverReturnKind? kind =
          await leaveFor(const Duration(minutes: 5));
      expect(kind, ObserverReturnKind.genuine);
      expectResetToCurrent();
      verify(() => gps.getCurrentLocation()).called(2);
    });

    test('5:00.001 away resets place and time to current', () async {
      await chooseManualSelection();
      final ObserverReturnKind? kind =
          await leaveFor(const Duration(minutes: 5, milliseconds: 1));
      expect(kind, ObserverReturnKind.genuine);
      expectResetToCurrent();
      verify(() => gps.getCurrentLocation()).called(2);
    });

    test('hidden and paused duplicates count one interval from the first',
        () async {
      await chooseManualSelection();
      lifecycle().didChangeAppLifecycleState(AppLifecycleState.hidden);
      now = now.add(const Duration(minutes: 4));
      lifecycle()
        ..didChangeAppLifecycleState(AppLifecycleState.paused)
        ..didChangeAppLifecycleState(AppLifecycleState.hidden)
        ..didChangeAppLifecycleState(AppLifecycleState.paused);
      final ObserverReturnKind? kind =
          await leaveFor(const Duration(minutes: 1));
      expect(kind, ObserverReturnKind.genuine);
      expectResetToCurrent();
      verify(() => gps.getCurrentLocation()).called(2);
    });

    test('a missing background notification never invents a return', () async {
      await chooseManualSelection();
      // An OS alert or the notification shade only reaches inactive.
      final ObserverReturnKind? kind = await leaveFor(const Duration(hours: 2),
          leave: <AppLifecycleState>[AppLifecycleState.inactive],
          back: <AppLifecycleState>[AppLifecycleState.resumed]);
      expect(kind, isNull);
      expect(lifecycle().didChangeAppLifecycleState(AppLifecycleState.resumed),
          isNull);
      await Future<void>.delayed(Duration.zero);
      expectManualSelectionKept();
      verify(() => gps.getCurrentLocation()).called(1);
    });

    test('one away interval resets at most once', () async {
      await chooseManualSelection();
      expect(await leaveFor(const Duration(minutes: 6)),
          ObserverReturnKind.genuine);
      expect(lifecycle().didChangeAppLifecycleState(AppLifecycleState.resumed),
          isNull);
      await Future<void>.delayed(Duration.zero);
      verify(() => gps.getCurrentLocation()).called(2);
    });

    test('an active acquisition is not restarted by a genuine return',
        () async {
      await chooseManualSelection();
      final Completer<Either<Failure, GeoLocation>> pending =
          Completer<Either<Failure, GeoLocation>>();
      when(() => gps.getCurrentLocation())
          .thenAnswer((Invocation _) => pending.future);
      final Future<void> explicit = owner()
          .refreshLocation(origin: LocationAttemptOrigin.explicitCurrent);
      final ObserverReturnKind? kind =
          await leaveFor(const Duration(minutes: 8));
      expect(kind, ObserverReturnKind.acquisitionActive);
      verify(() => gps.getCurrentLocation()).called(2);
      pending.complete(const Right<Failure, GeoLocation>(here));
      await explicit;
      verifyNever(() => gps.getCurrentLocation());
    });

    test('an automatic reset keeps automatic attempt origin', () async {
      await chooseManualSelection();
      final Completer<Either<Failure, GeoLocation>> pending =
          Completer<Either<Failure, GeoLocation>>();
      when(() => gps.getCurrentLocation())
          .thenAnswer((Invocation _) => pending.future);
      expect(await leaveFor(const Duration(minutes: 5)),
          ObserverReturnKind.genuine);
      expect(container.read(observerAcquisitionProvider).attemptOrigin,
          LocationAttemptOrigin.automatic,
          reason: 'An automatic reset must not look like an explicit retry');
      pending.complete(const Right<Failure, GeoLocation>(here));
      await Future<void>.delayed(Duration.zero);
      expectResetToCurrent();
    });

    test(
        'a failed reset keeps the previous place/date identified and still resets time',
        () async {
      await chooseManualSelection();
      final AstrContext previous = selected();
      when(() => gps.getCurrentLocation()).thenAnswer((Invocation _) async =>
          const Left<Failure, GeoLocation>(TimeoutFailure('No fix')));
      expect(await leaveFor(const Duration(minutes: 7)),
          ObserverReturnKind.genuine);
      final ObserverAcquisitionState acquisition =
          container.read(observerAcquisitionProvider);
      expect(
          acquisition.phase, ObserverAcquisitionPhase.fallbackChoiceRequired);
      expect(acquisition.previousContext, previous,
          reason: 'Retained content keeps its actual place and date');
      await owner().updateLocation(other);
      expect(selected().location, other);
      expect(selected().isCurrentTime, isTrue,
          reason: 'The genuine return already reset manual time');
      expect(selected().selectedDate.toUtc(), now);
    });
  });

  group('current and manual time in the foreground', () {
    test('a return advances current-time mode without new ownership', () async {
      final AstrContext first =
          await container.read(astrContextProvider.future);
      expect(
          await leaveFor(const Duration(minutes: 2)), ObserverReturnKind.brief);
      expect(selected().isCurrentTime, isTrue);
      expect(selected().selectedDate.toUtc(), now,
          reason: 'Current-time mode shows the clock as soon as Astr returns');
      expect(selected().generation, first.generation,
          reason: 'A clock tick is not a new selection');
      expect(selected().location, first.location);
      verify(() => gps.getCurrentLocation()).called(1);
    });

    test('manual time stays fixed through ticks and brief returns', () async {
      await chooseManualSelection();
      final AstrContext chosen = selected();
      for (int minute = 0; minute < 3; minute++) {
        now = now.add(const Duration(minutes: 1));
        owner().advanceClock();
      }
      expect(
          await leaveFor(const Duration(minutes: 3)), ObserverReturnKind.brief);
      expect(selected(), chosen);
    });
  });

  group('D-01/D-02 interruption leases', () {
    test(
        'a picker held beyond five minutes keeps the selection; closing it is not a fix attempt',
        () async {
      await chooseManualSelection();
      final ObserverInterruptionLease picker =
          lifecycle().beginInterruption(ObserverInterruptionKind.picker);
      expect(lifecycle().hasActiveInterruption, isTrue);
      expect(await leaveFor(const Duration(minutes: 9)),
          ObserverReturnKind.interrupted);
      expectManualSelectionKept();
      picker.release();
      await Future<void>.delayed(Duration.zero);
      expect(lifecycle().hasActiveInterruption, isFalse);
      expectManualSelectionKept();
      verify(() => gps.getCurrentLocation()).called(1);
    });

    test('a lease released while away still marks that interval', () async {
      await chooseManualSelection();
      final ObserverInterruptionLease prompt = lifecycle()
          .beginInterruption(ObserverInterruptionKind.permissionPrompt);
      kLeave.forEach(lifecycle().didChangeAppLifecycleState);
      now = now.add(const Duration(minutes: 6));
      prompt.release();
      expect(await leaveFor(Duration.zero, leave: <AppLifecycleState>[]),
          ObserverReturnKind.interrupted);
      expectManualSelectionKept();
    });

    test('a lease opened while away marks that interval', () async {
      await chooseManualSelection();
      kLeave.forEach(lifecycle().didChangeAppLifecycleState);
      lifecycle()
          .holdInterruption<void>(ObserverInterruptionKind.system, () async {})
          .ignore();
      now = now.add(const Duration(minutes: 6));
      expect(await leaveFor(Duration.zero, leave: <AppLifecycleState>[]),
          ObserverReturnKind.interrupted);
      expectManualSelectionKept();
    });

    test(
        'nested leases keep the selection until the last is released, then one true return resets once',
        () async {
      await chooseManualSelection();
      final ObserverInterruptionLease sheet =
          lifecycle().beginInterruption(ObserverInterruptionKind.picker);
      // A nested options sheet opens and closes inside the location sheet.
      lifecycle().beginInterruption(ObserverInterruptionKind.picker).release();
      expect(lifecycle().hasActiveInterruption, isTrue);
      expect(await leaveFor(const Duration(minutes: 6)),
          ObserverReturnKind.interrupted);
      expectManualSelectionKept();
      sheet
        ..release()
        ..release();
      expect(lifecycle().hasActiveInterruption, isFalse,
          reason: 'Released leases never leave a stuck exemption');
      expect(await leaveFor(const Duration(minutes: 6)),
          ObserverReturnKind.genuine);
      expectResetToCurrent();
      expect(lifecycle().didChangeAppLifecycleState(AppLifecycleState.resumed),
          isNull);
      await Future<void>.delayed(Duration.zero);
      verify(() => gps.getCurrentLocation()).called(2);
    });

    test('holdInterruption releases on success, cancellation and exceptions',
        () async {
      expect(
          await lifecycle().holdInterruption<String>(
              ObserverInterruptionKind.picker, () async => 'chosen'),
          'chosen');
      expect(lifecycle().hasActiveInterruption, isFalse);
      expect(
          await lifecycle().holdInterruption<String?>(
              ObserverInterruptionKind.picker, () async => null),
          isNull);
      expect(lifecycle().hasActiveInterruption, isFalse);
      await expectLater(
          lifecycle().holdInterruption<void>(ObserverInterruptionKind.picker,
              () async => throw StateError('picker failed')),
          throwsStateError);
      expect(lifecycle().hasActiveInterruption, isFalse);
      await expectLater(
          lifecycle().holdInterruption<void>(ObserverInterruptionKind.picker,
              () => throw StateError('picker failed synchronously')),
          throwsStateError);
      expect(lifecycle().hasActiveInterruption, isFalse);
    });

    test('disposing the owner releases every lease', () {
      final ObserverLifecycleController owner = lifecycle();
      final ObserverInterruptionLease lease =
          owner.beginInterruption(ObserverInterruptionKind.picker);
      container.dispose();
      expect(lease.isActive, isFalse);
      expect(owner.hasActiveInterruption, isFalse);
      container = ProviderContainer();
    });
  });

  group('OS permission prompt through the production location service', () {
    late GeolocatorPlatform original;
    late FakeGeolocator platform;
    late ProviderContainer app;
    setUp(() {
      original = GeolocatorPlatform.instance;
      platform = FakeGeolocator();
      GeolocatorPlatform.instance = platform;
      final GeocoderMock geocoder = GeocoderMock();
      when(() => geocoder.getPlaceName(any(), any())).thenAnswer(
          (Invocation _) async => const Left<Failure, String>(
              ServerFailure('Reverse geocoding offline')));
      app = ProviderContainer(overrides: <Override>[
        geocodingRepositoryProvider.overrideWithValue(geocoder),
        lastLocationStoreProvider.overrideWithValue(MemoryStore()),
        observerClockProvider.overrideWithValue(() => now),
      ]);
    });
    tearDown(() {
      app.dispose();
      GeolocatorPlatform.instance = original;
    });

    test('the prompt hook opens and closes one interruption lease', () {
      final ILocationService service = app.read(locationServiceProvider);
      expect(service, isA<DeviceLocationService>());
      final void Function({required bool active}) hook =
          (service as DeviceLocationService).onPermissionPromptChanged!;
      final ObserverLifecycleController owner =
          app.read(observerLifecycleProvider);
      hook(active: true);
      hook(active: true);
      expect(owner.hasActiveInterruption, isTrue);
      hook(active: false);
      expect(owner.hasActiveInterruption, isTrue);
      hook(active: false);
      hook(active: false);
      expect(owner.hasActiveInterruption, isFalse,
          reason: 'An unbalanced close cannot leave or invert an exemption');
    });

    test('a prompt held beyond five minutes preserves the manual selection',
        () async {
      await app.read(astrContextProvider.future);
      final AstrContextNotifier observer =
          app.read(astrContextProvider.notifier);
      await observer.updateLocation(manual);
      observer.updateDate(DateTime(2026, 10, 14, 22));
      platform
        ..permission = LocationPermission.denied
        ..prompt = Completer<LocationPermission>();
      final Future<void> attempt = observer.refreshLocation(
          origin: LocationAttemptOrigin.explicitCurrent);
      await Future<void>.delayed(Duration.zero);
      final ObserverLifecycleController owner =
          app.read(observerLifecycleProvider);
      expect(owner.hasActiveInterruption, isTrue);
      kLeave.forEach(owner.didChangeAppLifecycleState);
      now = now.add(const Duration(minutes: 7));
      // The prompt resolves before Flutter reports the return.
      platform.prompt!.complete(LocationPermission.whileInUse);
      await attempt;
      expect(owner.hasActiveInterruption, isFalse);
      ObserverReturnKind? kind;
      for (final AppLifecycleState state in kBack) {
        kind = owner.didChangeAppLifecycleState(state) ?? kind;
      }
      await Future<void>.delayed(Duration.zero);
      expect(kind, ObserverReturnKind.interrupted);
      final AstrContext result = app.read(astrContextProvider).requireValue;
      expect(result.isCurrentTime, isFalse,
          reason: 'The prompt return is not a genuine return');
      expect(result.selectedDate.year, 2026);
      expect(platform.positions, 2,
          reason: 'Only the open fix and the explicit attempt read a position');
    });
  });

  group('real picker entry points', () {
    Future<void> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final GoRouter router =
          GoRouter(initialLocation: '/a', routes: <RouteBase>[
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
                          Text('Page $path')),
                ]),
            ]),
      ]);
      addTearDown(router.dispose);
      container = ProviderContainer(overrides: <Override>[
        locationServiceProvider.overrideWithValue(gps),
        geocodingRepositoryProvider.overrideWithValue(GeocoderMock()),
        lastLocationStoreProvider.overrideWithValue(store),
        observerClockProvider.overrideWithValue(() => now),
        globalLoadingProvider.overrideWithValue(false),
        userLocationsNotifierProvider
            .overrideWith(() => LocationsSpy(locations: <UserLocation>[])),
      ]);
      await tester.runAsync(chooseManualSelection);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router)));
      await tester.pump();
    }

    Future<void> closeShell(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      container = ProviderContainer();
    }

    testWidgets('calendar bounds use today at the observing place',
        (WidgetTester tester) async {
      // It is already Oct 12 in UTC, but still Oct 11 in New York.
      now = DateTime.utc(2026, 10, 12, 1);
      await pumpShell(tester);
      await tester.tap(find.text('Oct 14'));
      await tester.pumpAndSettle();
      final NightPickerSheet picker =
          tester.widget<NightPickerSheet>(find.byType(NightPickerSheet));
      expect(picker.today.day, 11);
      expect(picker.first, DateTime(2026, 10));
      expect(picker.last, DateTime(2026, 10, 21));
      expect(picker.first, observingNightBounds(picker.today).first);
      expect(picker.last, observingNightBounds(picker.today).last);
      await closeShell(tester);
    });

    testWidgets(
        'the date picker held beyond five minutes keeps the manual selection',
        (WidgetTester tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('Oct 14'));
      await tester.pumpAndSettle();
      expect(find.byType(NightPickerSheet), findsOneWidget);
      kLeave.forEach(lifecycle().didChangeAppLifecycleState);
      now = now.add(const Duration(minutes: 11));
      ObserverReturnKind? kind;
      for (final AppLifecycleState state in kBack) {
        kind = lifecycle().didChangeAppLifecycleState(state) ?? kind;
      }
      await tester.pump();
      expect(kind, ObserverReturnKind.interrupted);
      expectManualSelectionKept();
      expect(lifecycle().hasActiveInterruption, isTrue);
      Navigator.of(tester.element(find.byType(NightPickerSheet))).pop();
      await tester.pumpAndSettle();
      expect(lifecycle().hasActiveInterruption, isFalse);
      expectManualSelectionKept();
      verify(() => gps.getCurrentLocation()).called(1);
      await closeShell(tester);
    });

    testWidgets('the location picker holds a lease that disposal releases',
        (WidgetTester tester) async {
      await pumpShell(tester);
      await tester.tap(find.text('New York'));
      await tester.pumpAndSettle();
      expect(find.byType(LocationSheet), findsOneWidget);
      expect(lifecycle().hasActiveInterruption, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(lifecycle().hasActiveInterruption, isFalse,
          reason: 'A torn-down picker never leaves a stuck exemption');
      container.dispose();
      container = ProviderContainer();
    });
  });
}
