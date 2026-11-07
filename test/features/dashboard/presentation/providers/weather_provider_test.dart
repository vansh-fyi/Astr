// Weather for the selected hour and the guidance eligibility decision behind
// it (docs/runtime-contracts.md, "Guidance eligibility"; D-10, D-16 to D-20).
// Eligibility comes from the requested covered hour, validated values and the
// supported window, never from the refresh cadence or an invented age limit.
import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_source.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class WeatherMock extends Mock implements IWeatherRepository {}

class SourceMock extends Mock implements IWeatherSource {}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override
  Future<AstrContext> build() async => context;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

void main() {
  const GeoLocation location = GeoLocation(latitude: 0, longitude: 0);
  final DateTime selected = DateTime.utc(2026, 10, 12, 21, 30);
  final DateTime now = DateTime.utc(2026, 10, 12, 21, 40);
  HourlyForecast hour(DateTime time, double cloud,
          {double wind = 5, int humidity = 50, double temperature = 10, DateTime? fetchedAt}) =>
      HourlyForecast(time: time, cloudCover: cloud, temperatureC: temperature, humidity: humidity,
          windSpeedKph: wind, seeingScore: 3, seeingLabel: 'Fair', lastUpdated: fetchedAt);
  final HourlyForecast covered = hour(DateTime.utc(2026, 10, 12, 21), 80, fetchedAt: DateTime.utc(2026, 10, 12, 21, 30));

  ProviderContainer containerFor(WeatherMock source, {FixedContext? context}) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context ?? FixedContext(AstrContext(selectedDate: selected, location: location))),
      weatherRepositoryProvider.overrideWithValue(source),
      observerClockProvider.overrideWithValue(() => now),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<Weather> load(List<HourlyForecast> hours) {
    final WeatherMock source = WeatherMock();
    when(() => source.getHourlyForecast(location)).thenAnswer((_) async => Right(hours));
    return containerFor(source).read(weatherProvider.future);
  }

  test('selects the matching hour, never the first returned hour', () async {
    final Weather weather = await load(<HourlyForecast>[hour(DateTime.utc(2026, 10, 11), 0), covered]);
    expect(weather.cloudCover, 80);
  });

  test('missing selected time is unavailable, not a different day or clear sky', () async {
    await expectLater(load(<HourlyForecast>[hour(DateTime.utc(2026, 10, 11), 0)]), throwsA(isA<CacheFailure>()));
  });

  test('empty successful provider response is unavailable', () async {
    await expectLater(load(<HourlyForecast>[]), throwsA(isA<CacheFailure>()));
  });

  test('a non-finite cloud value for the selected hour is withheld, not reported', () async {
    await expectLater(load(<HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 21), double.nan)]),
        throwsA(isA<CacheFailure>()));
  });

  test('a legacy hourly repository keeps its hours, not an unsupported request', () async {
    final WeatherMock source = WeatherMock();
    when(() => source.getHourlyForecast(location)).thenAnswer((_) async => Right(<HourlyForecast>[covered]));
    final DataEnvelope<WeatherForecast> envelope = await containerFor(source).read(weatherForecastProvider.future);
    expect(envelope.availability, Availability.available);
    expect(envelope.payload!.hours, <HourlyForecast>[covered]);
    expect(envelope.reason, isNull);
  });

  test('a legacy repository timeout keeps its reason, not unsupported coverage', () async {
    final WeatherMock source = WeatherMock();
    when(() => source.getHourlyForecast(location)).thenAnswer((_) async => const Left(TimeoutFailure('slow')));
    final DataEnvelope<WeatherForecast> envelope = await containerFor(source).read(weatherForecastProvider.future);
    expect(envelope.payload, isNull);
    expect(envelope.reason, FailureReason.timeout);
  });

  group('current input', () {
    test('a missing hour is a retryable weather limit for this key', () async {
      final WeatherMock source = WeatherMock();
      when(() => source.getHourlyForecast(location)).thenAnswer((_) async => Right(<HourlyForecast>[]));
      final ProviderContainer container = containerFor(source);
      await container.read(astrContextProvider.future);
      final CurrentInput<Weather> input = await container.read(weatherInputResultProvider.future);
      expect(input.hasValue, isFalse);
      expect(input.limits, const <InputLimit>[InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true)]);
      expect(input.retryable, isTrue);
    });

    test('recovery clears the old limitation and reason', () async {
      final WeatherMock source = WeatherMock();
      bool recovered = false;
      when(() => source.getHourlyForecast(location)).thenAnswer((_) async => recovered
          ? Right(<HourlyForecast>[covered])
          : const Left(ServerFailure('offline')));
      final ProviderContainer container = containerFor(source);
      await container.read(astrContextProvider.future);
      final CurrentInput<Weather> failed = await container.read(weatherInputResultProvider.future);
      expect(failed.limits.single.limitation, InputLimitation.retrievalFailed);
      expect(failed.reason, FailureReason.providerUnavailable);
      recovered = true;
      await container.read(weatherProvider.notifier).refresh();
      final CurrentInput<Weather> ready = await container.read(weatherInputResultProvider.future);
      expect(ready.value!.cloudCover, 80);
      expect(ready.limits, isEmpty);
      expect(ready.reason, isNull);
      expect(ready.hasError, isFalse);
    });

    test('a same-key refresh keeps the usable value quietly; another hour is pending at once', () async {
      final WeatherMock source = WeatherMock();
      Completer<Either<Failure, List<HourlyForecast>>>? slow;
      when(() => source.getHourlyForecast(location)).thenAnswer(
          (_) => slow?.future ?? Future<Either<Failure, List<HourlyForecast>>>.value(Right(<HourlyForecast>[covered])));
      final FixedContext context = FixedContext(AstrContext(selectedDate: selected, location: location));
      final ProviderContainer container = containerFor(source, context: context);
      container.listen(weatherInputStateProvider, (_, __) {});
      await container.read(astrContextProvider.future);
      await container.read(weatherInputResultProvider.future);
      expect(container.read(weatherInputStateProvider).value!.cloudCover, 80);

      slow = Completer<Either<Failure, List<HourlyForecast>>>();
      unawaited(container.read(weatherProvider.notifier).refresh());
      await Future<void>.delayed(Duration.zero);
      final CurrentInput<Weather> during = container.read(weatherInputStateProvider);
      expect(during.isLoading, isFalse);
      expect(during.value!.cloudCover, 80);

      context.select(AstrContext(selectedDate: selected.add(const Duration(hours: 1)), location: location));
      final CurrentInput<Weather> other = container.read(weatherInputStateProvider);
      expect(other.isLoading, isTrue);
      expect(other.value, isNull);
      slow.complete(Right(<HourlyForecast>[covered]));
    });
  });

  group('WeatherGuidanceEligibility', () {
    final DateTime t = selected;
    final (DateTime, DateTime) window = (DateTime.utc(2026, 10, 10), DateTime.utc(2026, 10, 15));
    const Provenance provenance = Provenance(provider: 'open-meteo', schemaVersion: 1);
    DataEnvelope<WeatherForecast> withHours(Availability availability, List<HourlyForecast> hours, {FailureReason? reason}) =>
        DataEnvelope<WeatherForecast>(
            availability: availability,
            payload: WeatherForecast(hours: hours, grid: const WeatherGrid(latitude: 0, longitude: 0)),
            provenance: provenance,
            reason: reason);
    WeatherGuidanceEligibility decide(DataEnvelope<WeatherForecast> envelope, {(DateTime, DateTime)? supported}) =>
        WeatherGuidanceEligibility.evaluate(envelope: envelope, instants: <DateTime>[t], now: now, supported: supported ?? window);

    // (case, envelope, usable, limitation, retryable)
    final List<(String, DataEnvelope<WeatherForecast>, bool, InputLimitation?, bool)> table =
        <(String, DataEnvelope<WeatherForecast>, bool, InputLimitation?, bool)>[
      ('available covered hour', withHours(Availability.available, <HourlyForecast>[covered]), true, null, false),
      ('partial forecast covering the hour', withHours(Availability.partial, <HourlyForecast>[covered]), true, null, false),
      ('stale covered hour', withHours(Availability.stale, <HourlyForecast>[covered]), true, null, false),
      ('failed refresh that kept the covered hour',
          withHours(Availability.stale, <HourlyForecast>[covered], reason: FailureReason.offline), true, null, false),
      ('backing-off refresh that kept the covered hour',
          withHours(Availability.partial, <HourlyForecast>[covered], reason: FailureReason.providerUnavailable), true, null, false),
      ('validated hour that could not be persisted',
          withHours(Availability.available, <HourlyForecast>[covered], reason: FailureReason.persistenceFailure), true, null, false),
      ('partial forecast without the hour',
          withHours(Availability.partial, <HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 10), 0)]), false, InputLimitation.notCovered, true),
      ('missing coverage', const DataEnvelope<WeatherForecast>(availability: Availability.missingCoverage), false,
          InputLimitation.unsupported, false),
      ('confirmed absence', const DataEnvelope<WeatherForecast>(availability: Availability.confirmedAbsence), false,
          InputLimitation.unsupported, false),
      ('unsupported request', const DataEnvelope<WeatherForecast>.failed(FailureReason.unsupportedRequest), false,
          InputLimitation.unsupported, false),
      ('corrupt cache', const DataEnvelope<WeatherForecast>(availability: Availability.corrupt), false,
          InputLimitation.corrupt, true),
      for (final FailureReason reason in <FailureReason>[
        FailureReason.offline,
        FailureReason.timeout,
        FailureReason.rateLimited,
        FailureReason.providerUnavailable,
        FailureReason.malformedResponse,
        FailureReason.persistenceFailure,
      ])
        ('failed without data: ${reason.name}', DataEnvelope<WeatherForecast>.failed(reason), false,
            InputLimitation.retrievalFailed, true),
      ('denied', const DataEnvelope<WeatherForecast>.failed(FailureReason.denied), false, InputLimitation.retrievalFailed, false),
      ('non-finite cloud', withHours(Availability.available, <HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 21), double.nan)]),
          false, InputLimitation.invalidValues, true),
      ('cloud above 100 %', withHours(Availability.available, <HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 21), 140)]),
          false, InputLimitation.invalidValues, true),
      ('negative wind', withHours(Availability.available, <HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 21), 10, wind: -3)]),
          false, InputLimitation.invalidValues, true),
      ('infinite temperature',
          withHours(Availability.available, <HourlyForecast>[hour(DateTime.utc(2026, 10, 12, 21), 10, temperature: double.infinity)]),
          false, InputLimitation.invalidValues, true),
    ];
    for (final (String name, DataEnvelope<WeatherForecast> envelope, bool usable, InputLimitation? why, bool retryable) in table) {
      test(name, () {
        final WeatherGuidanceEligibility decision = decide(envelope);
        expect(decision.usable, usable, reason: name);
        expect(decision.reasons, why == null ? isEmpty : <InputLimitation>[why]);
        expect(decision.retryable, retryable);
        expect(decision.limit?.limitation, why);
      });
    }

    test('a time outside the supported window is unsupported even with data, and not retryable', () {
      final WeatherGuidanceEligibility decision = decide(withHours(Availability.available, <HourlyForecast>[covered]),
          supported: (DateTime.utc(2026, 10, 13), DateTime.utc(2026, 10, 18)));
      expect(decision.usable, isFalse);
      expect(decision.reasons, <InputLimitation>[InputLimitation.unsupported]);
      expect(decision.retryable, isFalse);
    });

    test('elapsed age alone withholds nothing: no age limit is established', () {
      final HourlyForecast old = hour(DateTime.utc(2026, 10, 12, 21), 20, fetchedAt: DateTime.utc(2026, 10, 9));
      final WeatherGuidanceEligibility decision = decide(withHours(Availability.stale, <HourlyForecast>[old]));
      expect(decision.usable, isTrue);
      expect(decision.refreshDue, isTrue);
      expect(WeatherGuidanceEligibility.agePolicy, WeatherAgePolicy.unresolved);
    });

    test('a recent fetch is not due; provenance, availability and reason are preserved', () {
      final WeatherGuidanceEligibility decision =
          decide(withHours(Availability.available, <HourlyForecast>[covered], reason: FailureReason.persistenceFailure));
      expect(decision.refreshDue, isFalse);
      expect(decision.provenance, provenance);
      expect(decision.availability, Availability.available);
      expect(decision.reason, FailureReason.persistenceFailure);
    });

    test('every requested hour must be covered', () {
      final WeatherGuidanceEligibility decision = WeatherGuidanceEligibility.evaluate(
          envelope: withHours(Availability.partial, <HourlyForecast>[covered]),
          instants: <DateTime>[t, t.add(const Duration(hours: 1))],
          now: now,
          supported: window);
      expect(decision.usable, isFalse);
      expect(decision.reasons, <InputLimitation>[InputLimitation.notCovered]);
    });
  });

  // G-10-2: the user's Retry is explicit, so it skips a wait only a lost
  // connection caused, but never a provider-side backoff.
  group('Retry through the cache repository', () {
    late Directory directory;
    late Box<WeatherCacheEntry> box;
    late SourceMock source;
    late CachedWeatherRepository repository;
    DateTime clock = now;
    setUpAll(tz_data.initializeTimeZones);
    setUp(() async {
      clock = now;
      directory = await Directory.systemTemp.createTemp('astr-weather-retry-');
      Hive.init(directory.path);
      if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
      box = await Hive.openBox<WeatherCacheEntry>('weather_retry');
      source = SourceMock();
      repository = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => clock);
      await repository.selectLocation(location);
    });
    tearDown(() async {
      repository.dispose();
      await box.close();
      await directory.delete(recursive: true);
    });

    for (final (FailureReason reason, int expectedCalls) row in <(FailureReason, int)>[
      (FailureReason.offline, 2),
      (FailureReason.timeout, 2),
      (FailureReason.rateLimited, 1),
      (FailureReason.providerUnavailable, 1),
    ]) {
      test('WeatherNotifier.refresh after ${row.$1.name} makes ${row.$2} request(s) inside the wait', () async {
        when(() => source.fetchForecast(location))
            .thenAnswer((_) async => DataEnvelope<WeatherForecast>.failed(row.$1));
        final ProviderContainer container = ProviderContainer(overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedContext(AstrContext(selectedDate: selected, location: location))),
          weatherRepositoryProvider.overrideWithValue(repository),
          observerClockProvider.overrideWithValue(() => clock),
        ]);
        addTearDown(container.dispose);
        await container.read(astrContextProvider.future);
        await repository.refreshLocation(location);
        // Still inside the first wait (3 seconds or 2 minutes).
        clock = clock.add(const Duration(seconds: 1));
        await container.read(weatherProvider.notifier).refresh();
        verify(() => source.fetchForecast(location)).called(row.$2);
      });
    }
  });
}
