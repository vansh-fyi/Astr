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

/// A store whose next write can be held until [gate] completes, so a later
/// write queues behind it.
class GatedStore extends MemoryStore {
  Completer<void>? gate;
  @override
  Future<void> write(LastLocation v) async {
    final Completer<void>? held = gate;
    if (held != null) {
      gate = null;
      await held.future;
    }
    await super.write(v);
  }
}

void main() {
  tz.initializeTimeZones();
  late ProviderContainer container;
  late LocationMock gps;
  late GeocoderMock geocoder;
  late GatedStore store;
  DateTime now = DateTime.utc(2026, 10, 11, 22);
  const GeoLocation a =
      GeoLocation(latitude: 28.6, longitude: 77.2, name: 'Delhi');
  const GeoLocation b =
      GeoLocation(latitude: 40.7, longitude: -74, name: 'New York');
  setUp(() {
    gps = LocationMock();
    geocoder = GeocoderMock();
    store = GatedStore();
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
    notifier.updateDate(DateTime(2026, 10, 14, 22));
    name.complete(const Right<Failure, String>('Old place'));
    await old;
    final AstrContext result = container.read(astrContextProvider).requireValue;
    expect(result.location, b);
    expect(result.selectedDate.day, 14);
    expect(result.selectedDate.hour, 22);
  });
  test('a date change keeps a pending place name, which is then published and persisted (WR-01)',
      () async {
    await container.read(astrContextProvider.future);
    final Completer<Either<Failure, String>> name =
        Completer<Either<Failure, String>>();
    const GeoLocation unnamed = GeoLocation(latitude: 1, longitude: 2);
    when(() => geocoder.getPlaceName(1, 2))
        .thenAnswer((Invocation _) => name.future);
    final AstrContextNotifier notifier =
        container.read(astrContextProvider.notifier);
    final Future<void> pending = notifier.updateLocation(unnamed);
    notifier.updateDate(DateTime(2026, 10, 14, 22));
    name.complete(const Right<Failure, String>('Named place'));
    await pending;
    await Future<void>.delayed(Duration.zero);
    final AstrContext result = container.read(astrContextProvider).requireValue;
    expect(result.location.placeName, 'Named place');
    expect(result.selectedDate.day, 14, reason: 'The new date is kept');
    expect(result.selectedDate.hour, 22);
    expect(store.value!.location.placeName, 'Named place');
    expect(store.value!.location.latitude, 1);
  });
  test('a date change keeps a last-location write queued behind a slow one (WR-01)',
      () async {
    final Completer<void> gate = Completer<void>();
    store.gate = gate;
    await container.read(astrContextProvider.future);
    await Future<void>.delayed(Duration.zero);
    // The acquisition's own write is the held one; a second place queues behind it.
    const GeoLocation c = GeoLocation(latitude: 35.7, longitude: 139.7, name: 'Tokyo');
    final AstrContextNotifier notifier =
        container.read(astrContextProvider.notifier);
    await notifier.updateLocation(c);
    notifier.updateDate(DateTime(2026, 10, 14, 22));
    expect(store.value, isNull, reason: 'The first write is still held');
    gate.complete();
    for (int i = 0; i < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(store.value!.location, c);
  });
  test('a newer place still cancels an older pending name and write (WR-01)',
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
    notifier.updateDate(DateTime(2026, 10, 14, 22));
    await notifier.updateLocation(b);
    name.complete(const Right<Failure, String>('Old place'));
    await old;
    await Future<void>.delayed(Duration.zero);
    final AstrContext result = container.read(astrContextProvider).requireValue;
    expect(result.location, b);
    expect(result.location.placeName, isNull);
    expect(store.value!.location, b);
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
    notifier.updateDate(DateTime(2026, 10, 15));
    notifier.advanceClock();
    expect(container.read(astrContextProvider).requireValue.selectedDate.day,
        15);
    await notifier.refreshLocation(
        origin: LocationAttemptOrigin.explicitCurrent);
    expect(container.read(astrContextProvider).requireValue.selectedDate.day,
        15,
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
      ..updateDate(DateTime(2026, 10, 20, 22));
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

  group('the shared selected night stays inside the observing-night bounds (D-13)', () {
    // 2026-10-11 22:00 UTC is 2026-10-12 03:30 in Delhi, so the bounds are
    // 2026-10-02 to 2026-10-22 in civil dates.
    late DateTime savedNow;
    setUp(() => savedNow = now);
    tearDown(() => now = savedNow);

    DateTime civilOf(AstrContext context) => DateTime(context.selectedDate.year,
        context.selectedDate.month, context.selectedDate.day);

    test('updateDate stores plus 10 for plus 11 and minus 10 for minus 11', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      owner.updateDate(DateTime(2026, 10, 23, 22));
      AstrContext result = container.read(astrContextProvider).requireValue;
      expect(civilOf(result), DateTime(2026, 10, 22));
      expect(result.selectedDate.hour, 22);
      expect(result.isCurrentTime, isFalse);
      owner.updateDate(DateTime(2026, 10, 1, 22));
      result = container.read(astrContextProvider).requireValue;
      expect(civilOf(result), DateTime(2026, 10, 2));
      expect(result.selectedDate.hour, 22);
      owner.updateDate(DateTime(2026, 10, 22, 22));
      expect(civilOf(container.read(astrContextProvider).requireValue),
          DateTime(2026, 10, 22),
          reason: 'The last bound itself is allowed');
    });

    test('a selection on the first bound moves to the new first bound after local midnight', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      owner.updateDate(DateTime(2026, 10, 2, 22));
      expect(civilOf(container.read(astrContextProvider).requireValue),
          DateTime(2026, 10, 2));
      // 2026-10-12 18:30 UTC is 2026-10-13 00:00 in Delhi.
      now = DateTime.utc(2026, 10, 12, 18, 30);
      owner.advanceClock();
      final AstrContext result = container.read(astrContextProvider).requireValue;
      expect(civilOf(result), DateTime(2026, 10, 3));
      expect(result.selectedDate.hour, 22);
      expect(result.isCurrentTime, isFalse);
    });

    test('advanceClock with an in-range chosen night does not republish', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      owner.updateDate(DateTime(2026, 10, 14, 22));
      int publishes = 0;
      container.listen<AsyncValue<AstrContext>>(
          astrContextProvider, (AsyncValue<AstrContext>? _, AsyncValue<AstrContext> __) => publishes++);
      now = now.add(const Duration(minutes: 1));
      owner.advanceClock();
      now = now.add(const Duration(minutes: 1));
      owner.advanceClock();
      expect(publishes, 0);
      expect(civilOf(container.read(astrContextProvider).requireValue),
          DateTime(2026, 10, 14));
    });

    test('a current-time selection is never clamped and keeps following the clock', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      now = DateTime.utc(2026, 12, 25, 22);
      owner.advanceClock();
      final AstrContext result = container.read(astrContextProvider).requireValue;
      expect(result.isCurrentTime, isTrue);
      expect(result.selectedDate.toUtc(), now);
    });

    test('a place change re-checks the selection against the new place\'s today', () async {
      const GeoLocation pagoPago =
          GeoLocation(latitude: -14.28, longitude: -170.7, name: 'Pago Pago');
      const GeoLocation kiritimati =
          GeoLocation(latitude: 1.87, longitude: -157.4, name: 'Kiritimati');
      // 10:30 UTC is 23:30 on Oct 10 in Pago Pago and 00:30 on Oct 12 in Kiritimati.
      now = DateTime.utc(2026, 10, 11, 10, 30);
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      await owner.updateLocation(pagoPago);
      expect(container.read(astrContextProvider).requireValue.timezone,
          'Pacific/Pago_Pago');
      // Pago Pago's today is Oct 10, so its first bound is Sep 30.
      owner.updateDate(DateTime(2026, 9, 30, 22));
      expect(civilOf(container.read(astrContextProvider).requireValue),
          DateTime(2026, 9, 30));
      await owner.updateLocation(kiritimati);
      final AstrContext result = container.read(astrContextProvider).requireValue;
      expect(result.timezone, 'Pacific/Kiritimati');
      expect(civilOf(result), DateTime(2026, 10, 2),
          reason: 'Kiritimati is on Oct 12, so its first bound is Oct 2');
      expect(result.isCurrentTime, isFalse);
    });
  });

  group('resetToCurrentSelection', () {
    test('resets a manual place and a manual date to current', () async {
      await container.read(astrContextProvider.future);
      final AstrContextNotifier owner =
          container.read(astrContextProvider.notifier);
      await owner.updateLocation(b);
      owner.updateDate(DateTime(2026, 10, 14, 22));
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
}
