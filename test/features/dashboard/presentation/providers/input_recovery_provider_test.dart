// G-10-2: quiet foreground recovery of transport-failed weather and zone
// inputs (docs/runtime-contracts.md, "Updates and recovery", Reconnect
// recovery). Timers are fakes fired by hand and the repository clock is a
// variable, so nothing sleeps and nothing touches a network.
//
// Each statement is one event in a timeline, so cascades would hide the order.
// ignore_for_file: cascade_invocations
import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_source.dart';
import 'package:astr/features/dashboard/presentation/providers/input_recovery_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

class FakeTimer implements Timer {
  FakeTimer(this.delay, this._callback);
  final Duration delay;
  final void Function() _callback;
  bool cancelled = false;
  bool fired = false;

  @override
  bool get isActive => !cancelled && !fired;
  @override
  int get tick => fired ? 1 : 0;
  @override
  void cancel() => cancelled = true;

  void fire() {
    fired = true;
    _callback();
  }
}

/// Records every timer the controller asks for.
class FakeTimers {
  final List<FakeTimer> created = <FakeTimer>[];

  Timer create(Duration delay, void Function() callback) {
    final FakeTimer timer = FakeTimer(delay, callback);
    created.add(timer);
    return timer;
  }

  Iterable<FakeTimer> get active => created.where((FakeTimer t) => t.isActive);
  FakeTimer get next => active.single;
  List<int> get delays => created.map((FakeTimer t) => t.delay.inSeconds).toList();
}

class SourceMock extends Mock implements IWeatherSource {}

class ZoneMock extends Mock implements ILightPollutionService {}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override
  Future<AstrContext> build() async => context;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

Future<void> settle() async {
  for (int i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('InputRecoveryController', () {
    late FakeTimers timers;
    late int weatherCalls;
    late int zoneCalls;
    late Completer<void>? weatherGate;
    late InputRecoveryController controller;

    setUp(() {
      timers = FakeTimers();
      weatherCalls = 0;
      zoneCalls = 0;
      weatherGate = null;
      controller = InputRecoveryController(
        refreshWeather: () async {
          weatherCalls++;
          await weatherGate?.future;
        },
        retryZone: () async {
          zoneCalls++;
        },
        timer: timers.create,
      );
      addTearDown(controller.dispose);
    });

    test('a transport-failed weather input is retried at 3, 5, 8, 13, 21 then 21 seconds', () async {
      controller.update(place: 'a', weatherFailed: true);
      expect(timers.delays, <int>[3]);
      for (int i = 0; i < 6; i++) {
        timers.next.fire();
        await settle();
        expect(weatherCalls, i + 1);
        expect(zoneCalls, 0);
      }
      expect(timers.delays, <int>[3, 5, 8, 13, 21, 21, 21]);
      // Always exactly one timer outstanding.
      expect(timers.active, hasLength(1));
    });

    test('a transport-failed zone is retried through the zone retry; weather alone is not', () async {
      controller.update(place: 'a', zoneFailed: true);
      timers.next.fire();
      await settle();
      expect(zoneCalls, 1);
      expect(weatherCalls, 0);
      controller.update(place: 'a', weatherFailed: true, zoneFailed: true);
      timers.next.fire();
      await settle();
      expect(zoneCalls, 2);
      expect(weatherCalls, 1);
    });

    test('nothing failed by transport schedules nothing, and recovery cancels the timer', () async {
      controller.update(place: 'a');
      expect(timers.created, isEmpty);
      controller.update(place: 'a', weatherFailed: true);
      final FakeTimer pending = timers.next;
      controller.update(place: 'a');
      expect(pending.cancelled, isTrue);
      expect(timers.active, isEmpty);
      // A later failure starts again at the first slot.
      controller.update(place: 'a', weatherFailed: true);
      expect(timers.created.last.delay, const Duration(seconds: 3));
    });

    test('nothing is attempted in the background; returning schedules again', () async {
      controller.update(place: 'a', weatherFailed: true);
      final FakeTimer pending = timers.next;
      controller.setForeground(false);
      expect(pending.cancelled, isTrue);
      expect(timers.active, isEmpty);
      controller.update(place: 'a', weatherFailed: true, zoneFailed: true);
      controller.attemptNow();
      await settle();
      expect(weatherCalls, 0);
      expect(zoneCalls, 0);
      expect(timers.active, isEmpty);
      controller.setForeground(true);
      expect(timers.active, hasLength(1));
      expect(weatherCalls, 0);
    });

    test('a resume attempts once at once, then continues on the first slot', () async {
      controller.update(place: 'a', weatherFailed: true);
      timers.next.fire();
      await settle();
      timers.next.fire();
      await settle();
      expect(timers.delays, <int>[3, 5, 8]);
      controller.setForeground(false);
      controller.setForeground(true);
      final FakeTimer before = timers.next;
      controller.attemptNow();
      await settle();
      expect(weatherCalls, 3);
      expect(before.cancelled, isTrue);
      expect(timers.active, hasLength(1));
      expect(timers.created.last.delay, const Duration(seconds: 3));
    });

    test('a resume with nothing failed attempts nothing', () async {
      controller.update(place: 'a');
      controller.attemptNow();
      await settle();
      expect(weatherCalls, 0);
      expect(zoneCalls, 0);
    });

    test('a place change cancels the old timer and restarts the schedule', () async {
      controller.update(place: 'a', weatherFailed: true);
      timers.next.fire();
      await settle();
      final FakeTimer old = timers.next;
      expect(old.delay, const Duration(seconds: 5));
      controller.update(place: 'b', weatherFailed: true);
      expect(old.cancelled, isTrue);
      expect(timers.next.delay, const Duration(seconds: 3));
      // A place change that has not settled schedules nothing.
      controller.update(place: 'c');
      expect(timers.active, isEmpty);
    });

    test('disposal cancels the timer and later events do nothing', () async {
      controller.update(place: 'a', weatherFailed: true);
      final FakeTimer pending = timers.next;
      controller.dispose();
      expect(pending.cancelled, isTrue);
      controller.update(place: 'a', weatherFailed: true);
      controller.attemptNow();
      await settle();
      expect(weatherCalls, 0);
      expect(timers.created, hasLength(1));
    });

    test('no attempt overlaps another', () async {
      weatherGate = Completer<void>();
      controller.update(place: 'a', weatherFailed: true);
      timers.next.fire();
      await settle();
      expect(weatherCalls, 1);
      // While the attempt is in flight neither a resume, a new failure report
      // nor a timer starts a second one.
      controller.attemptNow();
      controller.update(place: 'a', weatherFailed: true, zoneFailed: true);
      await settle();
      expect(weatherCalls, 1);
      expect(zoneCalls, 0);
      expect(timers.active, isEmpty);
      weatherGate!.complete();
      await settle();
      expect(weatherCalls, 1);
      // Done: the next slot is armed with the latest failures.
      expect(timers.active, hasLength(1));
      expect(timers.next.delay, const Duration(seconds: 5));
    });

    test('an attempt that throws is contained and the schedule continues', () async {
      final InputRecoveryController failing = InputRecoveryController(
        refreshWeather: () async => throw Exception('boom'),
        retryZone: () async {},
        timer: timers.create,
      );
      addTearDown(failing.dispose);
      failing.update(place: 'a', weatherFailed: true);
      timers.next.fire();
      await settle();
      expect(timers.next.delay, const Duration(seconds: 5));
    });
  });

  group('inputRecoveryProvider', () {
    const GeoLocation place = GeoLocation(latitude: 40.7, longitude: -74);
    const GeoLocation other = GeoLocation(latitude: 28.6, longitude: 77.2);
    const LightPollution measured = LightPollution(
        visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4');
    final DateTime selected = DateTime.utc(2026, 10, 11, 21);
    late Directory directory;
    late Box<WeatherCacheEntry> box;
    late SourceMock source;
    late ZoneMock zone;
    late CachedWeatherRepository repository;
    late FakeTimers timers;
    late DateTime clock;
    late ProviderContainer container;
    int weatherRequests = 0;

    HourlyForecast hour(DateTime time) => HourlyForecast(
        time: time, cloudCover: 20, temperatureC: 10, humidity: 40, windSpeedKph: 5, seeingScore: 3,
        seeingLabel: 'Fair', weatherCode: 1);
    DataEnvelope<WeatherForecast> answer(GeoLocation p) {
      final (DateTime start, DateTime end) = weatherWindow(p, clock);
      return DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        payload: WeatherForecast(
          hours: <HourlyForecast>[
            for (DateTime t = start; t.isBefore(end); t = t.add(const Duration(hours: 1))) hour(t),
          ],
          grid: WeatherGrid(latitude: p.latitude, longitude: p.longitude, elevationM: 10),
        ),
        provenance: const Provenance(provider: 'test', schemaVersion: 1),
      );
    }

    void weatherFails(FailureReason reason) => when(() => source.fetchForecast(any())).thenAnswer((_) async {
          weatherRequests++;
          return DataEnvelope<WeatherForecast>.failed(reason);
        });
    void weatherAnswers() => when(() => source.fetchForecast(any())).thenAnswer((Invocation i) async {
          weatherRequests++;
          return answer(i.positionalArguments.first as GeoLocation);
        });
    void zoneFails(FailureReason reason) => when(() => zone.getLightPollutionData(any()))
        .thenAnswer((_) async => DataEnvelope<LightPollution>.failed(reason));
    void zoneAnswers() => when(() => zone.getLightPollutionData(any())).thenAnswer(
        (_) async => const DataEnvelope<LightPollution>(availability: Availability.available, payload: measured));

    setUpAll(() {
      tz.initializeTimeZones();
      registerFallbackValue(place);
    });
    setUp(() async {
      clock = DateTime.utc(2026, 10, 11, 21);
      weatherRequests = 0;
      directory = await Directory.systemTemp.createTemp('astr-recovery-test-');
      Hive.init(directory.path);
      if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
      box = await Hive.openBox<WeatherCacheEntry>('weather_recovery');
      source = SourceMock();
      zone = ZoneMock();
      timers = FakeTimers();
      repository = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => clock);
      await repository.selectLocation(place);
      container = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedContext(AstrContext(selectedDate: selected, location: place))),
        weatherRepositoryProvider.overrideWithValue(repository),
        lightPollutionRepositoryProvider.overrideWithValue(zone),
        observerClockProvider.overrideWithValue(() => clock),
        inputRecoveryTimerProvider.overrideWithValue(timers.create),
      ]);
    });
    tearDown(() async {
      container.dispose();
      repository.dispose();
      await box.close();
      await directory.delete(recursive: true);
    });

    /// Reads the provider, the way MyApp does, then lets the inputs settle.
    Future<InputRecoveryController> start() async {
      final InputRecoveryController c = container.read(inputRecoveryProvider);
      await container.read(astrContextProvider.future);
      await container.read(weatherForecastProvider.future);
      await settle();
      return c;
    }

    test('weather that failed offline recovers by itself when the connection returns', () async {
      weatherFails(FailureReason.offline);
      zoneAnswers();
      await start();
      expect((await container.read(weatherForecastProvider.future)).payload, isNull);
      expect(timers.active, hasLength(1));
      expect(timers.next.delay, const Duration(seconds: 3));
      // The connection returns; the first slot arrives.
      weatherAnswers();
      clock = clock.add(const Duration(seconds: 3));
      final int before = weatherRequests;
      timers.next.fire();
      await settle();
      expect(weatherRequests, before + 1);
      final DataEnvelope<WeatherForecast> recovered = await container.read(weatherForecastProvider.future);
      expect(recovered.payload!.hours, isNotEmpty);
      expect(recovered.reason, isNull);
      // The existing providers recomputed without any user action.
      expect((await container.read(weatherProvider.future)).cloudCover, 20);
      expect(timers.active, isEmpty);
    });

    test('still offline: the schedule moves on and never retries faster than the repository allows', () async {
      weatherFails(FailureReason.timeout);
      zoneAnswers();
      await start();
      final int initial = weatherRequests;
      for (final int expected in <int>[3, 5, 8]) {
        expect(timers.next.delay.inSeconds, expected);
        clock = clock.add(Duration(seconds: expected));
        timers.next.fire();
        await settle();
      }
      expect(weatherRequests, initial + 3);
      expect(timers.next.delay.inSeconds, 13);
    });

    test('a transport-failed zone is retried through the zone retry and recovers quietly', () async {
      weatherAnswers();
      zoneFails(FailureReason.offline);
      await start();
      expect(container.read(visibilityProvider).reason, FailureReason.offline);
      expect(timers.active, hasLength(1));
      zoneAnswers();
      timers.next.fire();
      await settle();
      final VisibilityState state = container.read(visibilityProvider);
      expect(state.isLoading, isFalse);
      expect(state.reason, isNull);
      expect(state.lightPollution, measured);
      expect(timers.active, isEmpty);
    });

    test('a zone timeout also uses the short schedule', () async {
      weatherAnswers();
      zoneFails(FailureReason.timeout);
      await start();
      expect(timers.next.delay, const Duration(seconds: 3));
    });

    for (final FailureReason reason in <FailureReason>[
      FailureReason.rateLimited, FailureReason.providerUnavailable, FailureReason.malformedResponse]) {
      test('${reason.name} on weather or zone is not retried by the controller', () async {
        weatherFails(reason);
        zoneFails(reason);
        await start();
        expect(timers.created, isEmpty);
      });
    }

    test('a place change cancels the old timer and restarts the schedule', () async {
      weatherFails(FailureReason.offline);
      zoneAnswers();
      await start();
      final FakeTimer old = timers.next;
      await repository.selectLocation(other);
      (container.read(astrContextProvider.notifier) as FixedContext)
          .select(AstrContext(selectedDate: selected, location: other));
      await settle();
      expect(old.cancelled, isTrue);
      // The new place is read afresh; while it fails by transport it starts at 3 seconds.
      await container.read(weatherForecastProvider.future);
      await settle();
      expect(timers.active, hasLength(1));
      expect(timers.next.delay, const Duration(seconds: 3));
    });

    test('leaving the foreground stops recovery; a resume tries once at once', () async {
      weatherFails(FailureReason.offline);
      zoneAnswers();
      final InputRecoveryController c = await start();
      final FakeTimer pending = timers.next;
      c.setForeground(false);
      expect(pending.cancelled, isTrue);
      expect(timers.active, isEmpty);
      weatherAnswers();
      clock = clock.add(const Duration(seconds: 30));
      final int before = weatherRequests;
      c.setForeground(true);
      expect(weatherRequests, before);
      c.attemptNow();
      await settle();
      expect(weatherRequests, before + 1);
      expect((await container.read(weatherForecastProvider.future)).payload, isNotNull);
      expect(timers.active, isEmpty);
    });
  });
}
