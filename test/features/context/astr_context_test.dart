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

void main() {
  tz.initializeTimeZones();
  late ProviderContainer container;
  late LocationMock gps;
  late GeocoderMock geocoder;
  late MemoryStore store;
  DateTime now = DateTime.utc(2026, 10, 11, 22);
  const GeoLocation a =
      GeoLocation(latitude: 28.6, longitude: 77.2, name: 'Delhi');
  const GeoLocation b =
      GeoLocation(latitude: 40.7, longitude: -74, name: 'New York');
  setUp(() {
    gps = LocationMock();
    geocoder = GeocoderMock();
    store = MemoryStore();
    when(() => gps.getCurrentLocation()).thenAnswer(
        (Invocation _) async => const Right<Failure, GeoLocation>(a));
    container = ProviderContainer(overrides: <Override>[
      locationServiceProvider.overrideWithValue(gps),
      geocodingRepositoryProvider.overrideWithValue(geocoder),
      lastLocationStoreProvider.overrideWithValue(store),
      observerClockProvider.overrideWithValue(() => now),
    ]);
  });
  tearDown(() => container.dispose());

  test('open uses current fix and location timezone, not persisted selection',
      () async {
    store.value = LastLocation(b, DateTime.utc(2020));
    final AstrContext result = await container.read(astrContextProvider.future);
    expect(result.location, a);
    expect(result.isCurrentLocation, isTrue);
    expect(result.selectedDate.day, 12);
    expect(result.timezone, 'Asia/Kolkata');
  });
  test(
      'denial requires an explicit fallback and never selects zero coordinates',
      () async {
    store.value = LastLocation(b, now.subtract(const Duration(days: 1)));
    when(() => gps.getCurrentLocation()).thenAnswer((Invocation _) async =>
        const Left<Failure, GeoLocation>(PermissionFailure('Denied')));
    await expectLater(container.read(astrContextProvider.future),
        throwsA(isA<LocationSelectionRequired>()));
    expect(container.read(astrContextProvider).hasValue, isFalse);
    await container.read(astrContextProvider.notifier).useLastKnownLocation();
    expect(container.read(astrContextProvider).requireValue.location, b);
    expect(container.read(astrContextProvider).requireValue.isCurrentLocation,
        isFalse);
    expect(container.read(astrContextProvider).requireValue.origin,
        SelectionOrigin.lastKnown);
  });
  test(
      'choosing last-known keeps its original recorded age, even after name resolution',
      () async {
    final DateTime recorded = now.subtract(const Duration(days: 3));
    const GeoLocation unnamed = GeoLocation(latitude: 10, longitude: 20);
    store.value = LastLocation(unnamed, recorded);
    when(() => gps.getCurrentLocation()).thenAnswer((Invocation _) async =>
        const Left<Failure, GeoLocation>(PermissionFailure('Denied')));
    when(() => geocoder.getPlaceName(10, 20)).thenAnswer(
        (Invocation _) async => const Right<Failure, String>('Somewhere'));
    await expectLater(container.read(astrContextProvider.future),
        throwsA(isA<LocationSelectionRequired>()));
    await container.read(astrContextProvider.notifier).useLastKnownLocation();
    await Future<void>.delayed(Duration.zero);
    expect(store.value!.recordedAt, recorded);
    expect(store.value!.location.placeName, 'Somewhere');
  });
  test(
      'manual choice works during initial acquisition and late fix cannot replace it',
      () async {
    final Completer<Either<Failure, GeoLocation>> fix =
        Completer<Either<Failure, GeoLocation>>();
    when(() => gps.getCurrentLocation())
        .thenAnswer((Invocation _) => fix.future);
    final Future<AstrContext> initial =
        container.read(astrContextProvider.future);
    await container.read(astrContextProvider.notifier).updateLocation(b);
    expect((await initial).location, b);
    fix.complete(const Right<Failure, GeoLocation>(a));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(astrContextProvider).requireValue.location, b);
  });
  test('old reverse geocode cannot overwrite a newer location or date',
      () async {
    await container.read(astrContextProvider.future);
    final Completer<Either<Failure, String>> name =
        Completer<Either<Failure, String>>();
    when(() => geocoder.getPlaceName(1, 2))
        .thenAnswer((Invocation _) => name.future);
    final AstrContextNotifier notifier =
        container.read(astrContextProvider.notifier);
    final Future<void> old =
        notifier.updateLocation(const GeoLocation(latitude: 1, longitude: 2));
    await notifier.updateLocation(b);
    notifier.updateDate(DateTime(2027, 3, 14, 22));
    name.complete(const Right<Failure, String>('Old place'));
    await old;
    final AstrContext result = container.read(astrContextProvider).requireValue;
    expect(result.location, b);
    expect(result.selectedDate.year, 2027);
    expect(result.selectedDate.hour, 22);
  });
  test(
      'clock advances current mode, keeps manual time during explicit location retry',
      () async {
    await container.read(astrContextProvider.future);
    final AstrContextNotifier notifier =
        container.read(astrContextProvider.notifier);
    now = now.add(const Duration(minutes: 1));
    notifier.advanceClock();
    expect(
        container.read(astrContextProvider).requireValue.selectedDate.toUtc(),
        now);
    notifier.updateDate(DateTime(2028));
    notifier.advanceClock();
    expect(container.read(astrContextProvider).requireValue.selectedDate.year,
        2028);
    await notifier.refreshLocation(
        origin: LocationAttemptOrigin.explicitCurrent);
    expect(container.read(astrContextProvider).requireValue.selectedDate.year,
        2028,
        reason:
            'Explicit location retry must preserve the selected manual date');
  });

  test('unknown last-known age stays unknown after selection', () async {
    store.value = const LastLocation(b, null);
    when(() => gps.getCurrentLocation()).thenAnswer((Invocation _) async =>
        const Left<Failure, GeoLocation>(PermissionFailure('Denied')));
    await expectLater(container.read(astrContextProvider.future),
        throwsA(isA<LocationSelectionRequired>()));
    await container.read(astrContextProvider.notifier).useLastKnownLocation();
    await Future<void>.delayed(Duration.zero);
    expect(store.value!.recordedAt, isNull,
        reason: 'Choosing a stored fix must not invent a recording time');
  });

  test(
      'failed explicit retry keeps previous identity separate from a current fix',
      () async {
    await container.read(astrContextProvider.future);
    final AstrContextNotifier owner = container
        .read(astrContextProvider.notifier)
      ..updateDate(DateTime(2028, 3, 14, 22));
    final AstrContext previous =
        container.read(astrContextProvider).requireValue;
    final Completer<Either<Failure, GeoLocation>> fix =
        Completer<Either<Failure, GeoLocation>>();
    when(() => gps.getCurrentLocation())
        .thenAnswer((Invocation _) => fix.future);
    final Future<void> request =
        owner.refreshLocation(origin: LocationAttemptOrigin.explicitCurrent);
    expect(container.read(observerAcquisitionProvider).phase,
        ObserverAcquisitionPhase.acquiring);
    expect(
        container.read(observerAcquisitionProvider).previousContext, previous);
    expect(container.read(observerAcquisitionProvider).attemptOrigin,
        LocationAttemptOrigin.explicitCurrent);
    fix.complete(const Left<Failure, GeoLocation>(TimeoutFailure('No fix')));
    await request;
    final ObserverAcquisitionState acquisition =
        container.read(observerAcquisitionProvider);
    expect(acquisition.phase, ObserverAcquisitionPhase.fallbackChoiceRequired);
    expect(acquisition.failure, isA<TimeoutFailure>());
    expect(acquisition.previousContext, previous);
    expect(container.read(astrContextProvider).valueOrNull!.origin,
        SelectionOrigin.lastKnown);
    expect(container.read(astrContextProvider).valueOrNull!.selectedDate,
        previous.selectedDate);
    expect(owner.isAcquiring, isFalse);
    await owner.updateLocation(b);
    expect(
        container.read(astrContextProvider).requireValue.selectedDate.toUtc(),
        previous.selectedDate.toUtc());
    expect(container.read(observerAcquisitionProvider).previousContext, isNull);
  });

  test('cold acquisition is automatic and no stored fix stays absent',
      () async {
    final Completer<Either<Failure, GeoLocation>> fix =
        Completer<Either<Failure, GeoLocation>>();
    when(() => gps.getCurrentLocation())
        .thenAnswer((Invocation _) => fix.future);
    final Future<AstrContext> request =
        container.read(astrContextProvider.future);
    final Future<void> failure =
        expectLater(request, throwsA(isA<LocationSelectionRequired>()));
    expect(container.read(observerAcquisitionProvider).attemptOrigin,
        LocationAttemptOrigin.automatic);
    expect(container.read(observerAcquisitionProvider).lastKnown, isNull);
    fix.complete(const Left<Failure, GeoLocation>(PermissionFailure('Denied')));
    await failure;
    expect(container.read(observerAcquisitionProvider).phase,
        ObserverAcquisitionPhase.fallbackChoiceRequired);
    expect(container.read(observerAcquisitionProvider).lastKnown, isNull);
  });

  group('resetToCurrentSelection', () {
    test('resets a manual place and a manual date to current', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      await owner.updateLocation(b);
      owner.updateDate(DateTime(2028, 3, 14, 22));
      now = now.add(const Duration(minutes: 9));
      await owner.resetToCurrentSelection();
      final AstrContext result =
          container.read(astrContextProvider).requireValue;
      expect(result.location, a);
      expect(result.origin, SelectionOrigin.currentFix);
      expect(result.isCurrentTime, isTrue);
      expect(result.selectedDate.toUtc(), now);
    });

    test('does not start a duplicate fix while one is acquiring', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      final Completer<Either<Failure, GeoLocation>> fix =
          Completer<Either<Failure, GeoLocation>>();
      when(() => gps.getCurrentLocation())
          .thenAnswer((Invocation _) => fix.future);
      final Future<void> explicit =
          owner.refreshLocation(origin: LocationAttemptOrigin.explicitCurrent);
      final Future<void> reset = owner.resetToCurrentSelection();
      fix.complete(const Right<Failure, GeoLocation>(a));
      await Future.wait(<Future<void>>[explicit, reset]);
      verify(() => gps.getCurrentLocation()).called(2);
      expect(container.read(observerAcquisitionProvider).attemptOrigin,
          LocationAttemptOrigin.explicitCurrent);
    });
  });

  group('resume policy', () {
    test('brief interruptions keep the selection', () {
      expect(
          shouldReacquireOnResume(
              pausedFor: const Duration(seconds: 29),
              acquiringAtPause: false,
              acquiringNow: false),
          isFalse);
    });
    test('threshold and longer reacquire', () {
      expect(
          shouldReacquireOnResume(
              pausedFor: kResumeReacquireThreshold,
              acquiringAtPause: false,
              acquiringNow: false),
          isTrue);
      expect(
          shouldReacquireOnResume(
              pausedFor: const Duration(hours: 8),
              acquiringAtPause: false,
              acquiringNow: false),
          isTrue);
    });
    test('a permission prompt during acquisition never triggers a reset', () {
      expect(
          shouldReacquireOnResume(
              pausedFor: const Duration(minutes: 2),
              acquiringAtPause: true,
              acquiringNow: false),
          isFalse);
      expect(
          shouldReacquireOnResume(
              pausedFor: const Duration(minutes: 2),
              acquiringAtPause: false,
              acquiringNow: true),
          isFalse);
    });
    test('no recorded pause never reacquires', () {
      expect(
          shouldReacquireOnResume(
              pausedFor: null, acquiringAtPause: false, acquiringNow: false),
          isFalse);
    });
  });
}
