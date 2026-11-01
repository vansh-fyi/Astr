// D-01/D-02 genuine-return lifecycle: the shared ObserverLifecycleController and
// the real AstrContextNotifier driven together by a controlled clock and the
// app lifecycle sequences Flutter actually emits. No wall-clock sleeps.
import 'dart:async';

import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/context/presentation/providers/observer_lifecycle_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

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
    owner().updateDate(DateTime(2028, 3, 14, 22));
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
    expect(selected().selectedDate.year, 2028);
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
}
