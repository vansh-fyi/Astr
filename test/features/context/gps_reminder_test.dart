// D-04/D-05/D-06 GPS-off reminder policy: the durable Ignore store, the
// controller's clock/foreground/modal gates and its link to the shared
// acquisition's attempt origin. Time is a controlled clock and timers are
// fakes; nothing sleeps. See docs/runtime-contracts.md (GPS-off reminder).
//
// Each statement is one event in a timeline, so cascades would hide the order.
// ignore_for_file: cascade_invocations
import 'dart:async';

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/context/data/gps_reminder_store.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/context/presentation/providers/gps_reminder_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:get_storage/get_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

class LocationMock extends Mock implements ILocationService {}

class GeocoderMock extends Mock implements IGeocodingRepository {}

class StorageMock extends Mock implements GetStorage {}

class MemoryLastLocation implements LastLocationStore {
  @override
  LastLocation? read() => null;
  @override
  Future<void> write(LastLocation value) async {}
}

/// A persistent backing that outlives any one store or controller, as the
/// device's storage outlives an app restart.
class Disk {
  Object? value;
}

class MemoryGpsStore implements GpsReminderStore {
  MemoryGpsStore(this.disk);
  final Disk disk;
  bool failWrites = false;
  bool failReads = false;
  int writes = 0;

  @override
  Future<GpsReminderSuppression?> read() async {
    if (failReads) throw Exception('storage unavailable');
    return GpsReminderSuppression.fromStored(disk.value);
  }

  @override
  Future<void> write(GpsReminderSuppression value) async {
    writes++;
    if (failWrites) throw Exception('disk full');
    disk.value = value.toStored();
  }
}

class FakeTimer implements Timer {
  FakeTimer(this.at, this.callback);
  final DateTime at;
  final void Function() callback;
  bool active = true;
  @override
  void cancel() => active = false;
  @override
  bool get isActive => active;
  @override
  int get tick => 0;
}

class FakePresenter implements GpsReminderPresenter {
  bool available = true;
  int shown = 0;
  bool failNext = false;
  final List<AstrDialogResult> results = <AstrDialogResult>[];
  Completer<AstrDialogResult>? open;

  @override
  bool get canPresent => available;

  @override
  Future<AstrDialogResult> present() {
    shown++;
    if (failNext) {
      failNext = false;
      throw StateError('Dialog presenter unavailable');
    }
    if (results.isNotEmpty) {
      return Future<AstrDialogResult>.value(results.removeAt(0));
    }
    open = Completer<AstrDialogResult>();
    return open!.future;
  }

  void answer(AstrDialogResult result) => open!.complete(result);
}

ObserverAcquisitionState failed(Failure failure) => ObserverAcquisitionState(
    phase: ObserverAcquisitionPhase.fallbackChoiceRequired,
    attemptOrigin: LocationAttemptOrigin.automatic,
    generation: 1,
    failure: failure);

final ObserverAcquisitionState servicesOff =
    failed(const LocationServicesDisabledFailure());

/// Lets queued microtasks (store load, probe, dialog result) finish.
Future<void> settle() async {
  for (int i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  tz.initializeTimeZones();
  late DateTime now;
  late Disk disk;
  late MemoryGpsStore store;
  late List<FakeTimer> timers;
  late bool servicesEnabled;
  late int probes;
  late bool interrupted;
  Completer<bool>? probe;

  setUp(() {
    now = DateTime.utc(2026, 11, 2, 21);
    disk = Disk();
    store = MemoryGpsStore(disk);
    timers = <FakeTimer>[];
    servicesEnabled = false;
    probes = 0;
    interrupted = false;
    probe = null;
  });

  GpsReminderController controller({GpsReminderStore? using}) =>
      GpsReminderController(
          store: using ?? store,
          clock: () => now,
          servicesEnabled: () {
            probes++;
            return probe?.future ?? Future<bool>.value(servicesEnabled);
          },
          hasActiveInterruption: () => interrupted,
          timer: (Duration duration, void Function() callback) {
            final FakeTimer timer = FakeTimer(now.add(duration), callback);
            timers.add(timer);
            return timer;
          });

  /// Advances the clock and fires every live timer that has come due.
  Future<void> elapse(Duration duration) async {
    now = now.add(duration);
    for (final FakeTimer timer in List<FakeTimer>.of(timers)) {
      if (timer.active && !timer.at.isAfter(now)) {
        timer.active = false;
        timer.callback();
      }
    }
    await settle();
  }

  test('a failed platform check and dialog presentation retry after backoff',
      () async {
    final GpsReminderController reminder = controller();
    addTearDown(reminder.dispose);
    final FakePresenter presenter = FakePresenter()..failNext = true;
    probe = Completer<bool>();
    reminder.attach(presenter);
    reminder.acquisitionChanged(servicesOff);
    await settle();
    probe!.completeError(StateError('Platform unavailable'));
    await settle();
    expect(presenter.shown, 0);
    expect(reminder.dueAt, now.add(kGpsReminderInterval));

    probe = null;
    await elapse(kGpsReminderInterval);
    expect(presenter.shown, 1);
    expect(reminder.dueAt, now.add(kGpsReminderInterval));

    await elapse(kGpsReminderInterval);
    expect(presenter.shown, 2);
    presenter.answer(AstrDialogResult.primary);
    await settle();
  });

  group('durable suppression store', () {
    test('round-trips a versioned value under its own key', () async {
      final StorageMock storage = StorageMock();
      final Map<String, Object?> box = <String, Object?>{};
      when(() => storage.initStorage).thenAnswer((_) async => true);
      when(() => storage.read<Object?>(any<String>()))
          .thenAnswer((Invocation call) => box[call.positionalArguments[0]]);
      when(() => storage.write(any<String>(), any<Object?>()))
          .thenAnswer((Invocation call) async {
        box[call.positionalArguments[0] as String] =
            call.positionalArguments[1];
      });
      final StoredGpsReminder stored = StoredGpsReminder(storage);
      expect(await stored.read(), isNull);
      await stored.write(GpsReminderSuppression(ignored: true, changedAt: now));
      expect(box.keys, <String>[kGpsReminderStorageKey]);
      expect((box[kGpsReminderStorageKey]! as Map<String, Object?>)['version'],
          GpsReminderSuppression.version);
      final GpsReminderSuppression? read = await stored.read();
      expect(read?.ignored, isTrue);
      expect(read?.changedAt, now);
    });

    test('rejects malformed values without reinterpreting them', () {
      expect(GpsReminderSuppression.fromStored(null), isNull);
      expect(GpsReminderSuppression.fromStored('ignored'), isNull);
      expect(
          GpsReminderSuppression.fromStored(<String, Object?>{'ignored': true}),
          isNull,
          reason: 'An unversioned value is not this preference');
      expect(
          GpsReminderSuppression.fromStored(
              <String, Object?>{'version': 1, 'ignored': 'yes'}),
          isNull);
      expect(
          GpsReminderSuppression.fromStored(
              <String, Object?>{'version': 2, 'ignored': true})?.ignored,
          isTrue,
          reason: 'A later version keeps the explicit choice');
      expect(
          GpsReminderSuppression.fromStored(<String, Object?>{
            'version': 1,
            'ignored': true,
            'changedAt': 'not a time'
          })?.changedAt,
          isNull);
    });
  });

  group('D-05 eligibility', () {
    test('only disabled location services arm a reminder', () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.primary);
      final GpsReminderController sut = controller()..attach(presenter);
      for (final Failure failure in <Failure>[
        const PermissionFailure('Location access is off for Astr.'),
        const PermissionFailure('denied', permanentlyDenied: true),
        const TimeoutFailure('Couldn’t find your location.'),
        const LocationFailure('Current location is unavailable.'),
        const ServerFailure('Zone service unavailable'),
      ]) {
        sut.acquisitionChanged(failed(failure));
        await settle();
      }
      expect(presenter.shown, 0,
          reason: 'Denial, timeout and outages never show GPS-off advice');
      expect(sut.isPending, isFalse);
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(presenter.shown, 1);
    });

    test('one condition shows one dialog; repeats while open add none',
        () async {
      final FakePresenter presenter = FakePresenter();
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      sut.acquisitionChanged(servicesOff);
      await settle();
      sut.acquisitionChanged(servicesOff);
      sut.setForeground(false);
      sut.setForeground(true);
      await settle();
      expect(presenter.shown, 1);
      presenter.answer(AstrDialogResult.primary);
      await settle();
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(presenter.shown, 1,
          reason: 'A fresh failure inside the ten minutes coalesces');
    });

    test('the condition is rechecked immediately before prompting', () async {
      servicesEnabled = true;
      final FakePresenter presenter = FakePresenter();
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(probes, 1);
      expect(presenter.shown, 0, reason: 'Services came back on');
      expect(sut.isPending, isFalse);
    });

    test('Understood: none before ten minutes, one at ten if still off',
        () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.primary);
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(presenter.shown, 1);
      expect(sut.dueAt, now.add(kGpsReminderInterval));
      await elapse(const Duration(minutes: 9, seconds: 59, milliseconds: 999));
      expect(presenter.shown, 1, reason: '9:59.999 is too soon');
      await elapse(const Duration(milliseconds: 1));
      expect(presenter.shown, 2, reason: 'Exactly ten minutes is eligible');
      expect(sut.isIgnored, isFalse);
    });

    test('Understood then services on: no reminder, eligibility ends',
        () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.primary);
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      servicesEnabled = true;
      await elapse(kGpsReminderInterval);
      expect(presenter.shown, 1);
      expect(sut.isPending, isFalse);
      servicesEnabled = false;
      await elapse(const Duration(hours: 1));
      expect(presenter.shown, 1,
          reason: 'Only a new disabled-services failure arms another');
    });

    test('dismissal is neither Ignore nor an immediate re-prompt', () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.dismissed);
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(sut.isIgnored, isFalse);
      expect(store.writes, 0,
          reason: 'Dismissal changes no durable preference');
      sut.acquisitionChanged(servicesOff);
      await elapse(const Duration(minutes: 9));
      expect(presenter.shown, 1);
      await elapse(const Duration(minutes: 1));
      expect(presenter.shown, 2);
    });

    test('many overdue periods while away coalesce to one on return', () async {
      final FakePresenter presenter = FakePresenter()
        ..results.addAll(<AstrDialogResult>[
          AstrDialogResult.primary,
          AstrDialogResult.primary,
        ]);
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      sut.setForeground(false);
      await elapse(const Duration(minutes: 47));
      expect(presenter.shown, 1, reason: 'Nothing runs in the background');
      expect(timers.where((FakeTimer t) => t.active), isEmpty);
      sut.setForeground(true);
      await settle();
      expect(presenter.shown, 2, reason: 'One reminder, not four');
      await settle();
      expect(presenter.shown, 2);
    });

    test('defers behind an open interruption or modal and rechecks', () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.primary);
      final GpsReminderController sut = controller()..attach(presenter);
      interrupted = true;
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(presenter.shown, 0);
      expect(probes, 0, reason: 'No check while a picker or prompt is open');
      interrupted = false;
      presenter.available = false;
      await elapse(kGpsReminderDeferRetry);
      expect(presenter.shown, 0, reason: 'Another modal is still open');
      presenter.available = true;
      servicesEnabled = true;
      sut.presenterChanged();
      await settle();
      expect(probes, 1);
      expect(presenter.shown, 0,
          reason: 'Services turned on during the deferral');
    });

    test('a stale probe never publishes', () async {
      final FakePresenter presenter = FakePresenter();
      final GpsReminderController sut = controller()..attach(presenter);
      probe = Completer<bool>();
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(probes, 1);
      sut.setForeground(false);
      probe!.complete(false);
      await settle();
      expect(presenter.shown, 0, reason: 'The app left during the check');

      probe = Completer<bool>();
      sut.setForeground(true);
      await settle();
      sut.detach(presenter);
      probe!.complete(false);
      await settle();
      expect(presenter.shown, 0, reason: 'A disposed host never shows one');
    });

    test('the result of a dialog closed after its host left is dropped',
        () async {
      final FakePresenter presenter = FakePresenter();
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      sut.detach(presenter);
      presenter.answer(AstrDialogResult.secondary);
      await settle();
      expect(sut.isIgnored, isFalse);
      expect(store.writes, 0);
    });
  });

  group('D-06 durable Ignore', () {
    test('Ignore persists across a reconstructed controller and store',
        () async {
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.secondary);
      final GpsReminderController first = controller()..attach(presenter);
      first.acquisitionChanged(servicesOff);
      await settle();
      expect(first.isIgnored, isTrue);
      expect(first.persistenceLimited, isFalse);
      first.dispose();

      final FakePresenter later = FakePresenter();
      final GpsReminderController restarted =
          controller(using: MemoryGpsStore(disk))..attach(later);
      await restarted.ready;
      expect(restarted.isIgnored, isTrue);
      restarted.acquisitionChanged(servicesOff);
      await elapse(const Duration(hours: 3));
      restarted
        ..setForeground(false)
        ..setForeground(true);
      await settle();
      expect(later.shown, 0, reason: 'Ignore survives restart and resume');
    });

    test('an explicit attempt is the only command that clears Ignore',
        () async {
      disk.value =
          GpsReminderSuppression(ignored: true, changedAt: now).toStored();
      final FakePresenter presenter = FakePresenter();
      final GpsReminderController sut = controller()..attach(presenter);
      await sut.ready;
      sut.acquisitionChanged(servicesOff);
      sut.presenterChanged();
      await elapse(const Duration(minutes: 30));
      expect(presenter.shown, 0);
      sut.explicitCurrentAttempt();
      await settle();
      expect(sut.isIgnored, isFalse);
      expect(GpsReminderSuppression.fromStored(disk.value)?.ignored, isFalse,
          reason: 'Cleared by writing, never by deleting the key');
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(presenter.shown, 1);
    });

    test('a failed write keeps Ignore in memory without claiming durability',
        () async {
      store.failWrites = true;
      final FakePresenter presenter = FakePresenter()
        ..results.add(AstrDialogResult.secondary);
      final GpsReminderController sut = controller()..attach(presenter);
      sut.acquisitionChanged(servicesOff);
      await settle();
      expect(sut.isIgnored, isTrue);
      expect(sut.persistenceLimited, isTrue,
          reason: 'The choice holds for this session only');
      await elapse(const Duration(minutes: 20));
      expect(presenter.shown, 1);
      final GpsReminderController restarted =
          controller(using: MemoryGpsStore(disk));
      await restarted.ready;
      expect(restarted.isIgnored, isFalse,
          reason: 'Nothing was stored, so nothing is claimed after restart');
    });

    test('an unreadable store is a limitation, not a stored choice', () async {
      store.failReads = true;
      final GpsReminderController sut = controller();
      await sut.ready;
      expect(sut.isIgnored, isFalse);
      expect(sut.persistenceLimited, isTrue);
    });

    group('through the shared acquisition', () {
      late ProviderContainer container;
      late LocationMock gps;

      setUp(() {
        disk.value =
            GpsReminderSuppression(ignored: true, changedAt: now).toStored();
        gps = LocationMock();
        when(() => gps.getCurrentLocation()).thenAnswer((_) async =>
            const Left<Failure, GeoLocation>(
                LocationServicesDisabledFailure()));
        container = ProviderContainer(overrides: <Override>[
          locationServiceProvider.overrideWithValue(gps),
          geocodingRepositoryProvider.overrideWithValue(GeocoderMock()),
          lastLocationStoreProvider.overrideWithValue(MemoryLastLocation()),
          observerClockProvider.overrideWithValue(() => now),
          gpsReminderStoreProvider.overrideWithValue(store),
          locationServicesEnabledProvider
              .overrideWithValue(() async => servicesEnabled),
        ]);
      });
      tearDown(() => container.dispose());

      Future<void> attempt(LocationAttemptOrigin origin) async {
        await container
            .read(astrContextProvider.notifier)
            .refreshLocation(origin: origin)
            .catchError((Object _) {});
        await settle();
      }

      test('automatic acquisition and resets keep Ignore', () async {
        final GpsReminderController sut = container.read(gpsReminderProvider);
        await sut.ready;
        await container
            .read(astrContextProvider.future)
            .then((_) {}, onError: (Object _) {});
        await attempt(LocationAttemptOrigin.automatic);
        await container
            .read(astrContextProvider.notifier)
            .resetToCurrentSelection()
            .catchError((Object _) {});
        await settle();
        expect(sut.isIgnored, isTrue);
        expect(GpsReminderSuppression.fromStored(disk.value)?.ignored, isTrue);
        expect(store.writes, 0);
      });

      test('an explicit current-location attempt clears Ignore', () async {
        final GpsReminderController sut = container.read(gpsReminderProvider);
        await sut.ready;
        await attempt(LocationAttemptOrigin.explicitCurrent);
        expect(sut.isIgnored, isFalse);
        expect(GpsReminderSuppression.fromStored(disk.value)?.ignored, isFalse);
      });
    });
  });
}
