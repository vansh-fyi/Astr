// Air quality for the selected place and hour as a keyed CurrentInput (AIR-02, D-05, D-08a). The
// cache is a real CachedAirQualityRepository over a temp Hive box and a mock source; nothing here
// touches a network. The weather providers are never read, and a pending or failing source never
// holds anything else.
import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_air_quality_service.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_air_quality_repository.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_air_quality_source.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class SourceMock extends Mock implements IAirQualitySource {}

class WeatherRepoMock extends Mock implements IWeatherRepository {}

class FixedContext extends AstrContextNotifier {
  FixedContext(this.context);
  final AstrContext context;
  @override
  Future<AstrContext> build() async => context;
  void select(AstrContext next) => state = AsyncData<AstrContext>(next);
}

/// A datasource double that returns the parsed-response shape without a Dio call.
class ScriptedService extends OpenMeteoAirQualityService {
  ScriptedService(this.hours) : super(Dio());
  final List<DateTime> hours;
  @override
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) async => <String, dynamic>{
        'grid': <String, dynamic>{'latitude': location.latitude, 'longitude': location.longitude, 'elevation': 5.0},
        'time': hours.map((DateTime t) => t.toIso8601String()).toList(),
        'usAqi': hours.map((DateTime _) => 33).toList(),
        'aod550': hours.map((DateTime _) => 0.2).toList(),
      };
}

void main() {
  tz_data.initializeTimeZones();
  const GeoLocation a = GeoLocation(latitude: 40.7, longitude: -74);
  const GeoLocation b = GeoLocation(latitude: 51.5, longitude: 0);
  const AirQualityGrid grid = AirQualityGrid(latitude: 40.7, longitude: -74, elevationM: 10);
  final DateTime selected = DateTime.utc(2026, 10, 11, 12, 30);
  final DateTime now = DateTime.utc(2026, 10, 11, 12, 40);
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late SourceMock source;
  late CachedAirQualityRepository repo;

  AirQualityHour hour(DateTime t, {int? aqi = 55, double? aod = 0.3}) => AirQualityHour(time: t, usAqi: aqi, aod550: aod);
  List<AirQualityHour> hoursFor(GeoLocation place, {int? aqi = 55, double? aod = 0.3, bool Function(DateTime)? keep}) {
    final (DateTime start, DateTime end) = weatherWindow(place, now);
    return <AirQualityHour>[
      for (DateTime t = start; t.isBefore(end); t = t.add(const Duration(hours: 1)))
        if (keep == null || keep(t)) hour(t, aqi: aqi, aod: aod),
    ];
  }

  DataEnvelope<AirQualityForecast> ok(List<AirQualityHour> hours) => DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(hours: hours, grid: grid),
        provenance: const Provenance(provider: 'open-meteo-air-quality', schemaVersion: 1, modelVersion: 'cams_global'),
      );
  DataEnvelope<AirQualityForecast> failed(FailureReason r) => DataEnvelope<AirQualityForecast>.failed(r);
  void answer(GeoLocation p, DataEnvelope<AirQualityForecast> Function() build) =>
      when(() => source.fetchForecast(p)).thenAnswer((_) async => build());

  ProviderContainer containerFor({FixedContext? context, List<Override> extra = const <Override>[]}) {
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      astrContextProvider.overrideWith(() => context ?? FixedContext(AstrContext(selectedDate: selected, location: a))),
      observerClockProvider.overrideWithValue(() => now),
      airQualityRepositoryProvider.overrideWithValue(repo),
      ...extra,
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<CurrentInput<AirQualityReading>> settled(ProviderContainer c) async {
    await c.read(astrContextProvider.future);
    c.listen(airQualityInputStateProvider, (_, __) {});
    // A first fetch bumps the cache revision, which reloads the result once more: wait it out.
    for (int i = 0; i < 40; i++) {
      await c.read(airQualityInputResultProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (!c.read(airQualityInputStateProvider).isLoading) break;
    }
    return c.read(airQualityInputStateProvider);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-aq-provider-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('aq_provider_test');
    source = SourceMock();
    answer(a, () => ok(hoursFor(a)));
    answer(b, () => ok(hoursFor(b)));
    repo = CachedAirQualityRepository(
        inner: source, cacheBox: box, eligibleLocations: () => <GeoLocation>[a, b], now: () => now);
    await repo.selectLocation(a);
  });
  tearDown(() async {
    repo.dispose();
    if (box.isOpen) await box.close();
    await directory.delete(recursive: true);
  });

  group('AirQualityEligibility', () {
    const Provenance provenance = Provenance(provider: 'p', schemaVersion: 1);
    final DateTime fetched = DateTime.utc(2026, 10, 11, 12);
    final DateTime hourStart = DateTime.utc(2026, 10, 11, 12);
    DataEnvelope<AirQualityForecast> withHours(List<AirQualityHour> hours,
            {Availability availability = Availability.available, FailureReason? reason, DateTime? fetchedAt}) =>
        DataEnvelope<AirQualityForecast>(
          availability: availability,
          payload: AirQualityForecast(hours: hours, grid: grid),
          provenance: Provenance(provider: provenance.provider, schemaVersion: 1, fetchedAt: fetchedAt ?? fetched),
          reason: reason,
        );
    final (DateTime, DateTime) window = (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14));
    (AirQualityReading?, AirQualityUnavailableFailure?) decide(DataEnvelope<AirQualityForecast> e,
            {DateTime? at, (DateTime, DateTime)? supported, DateTime? end}) =>
        AirQualityEligibility.evaluate(
            envelope: e, instant: at ?? selected, now: now, supported: supported ?? window, requestableEnd: end);

    test('a covered hour carries AQI and AOD, the hour start, the fetch time and not stale', () {
      final (AirQualityReading? r, AirQualityUnavailableFailure? f) = decide(withHours(<AirQualityHour>[hour(hourStart)]));
      expect(f, isNull);
      expect(r, AirQualityReading(hourStart: hourStart, usAqi: 55, aod550: 0.3, fetchedAt: fetched));
    });
    test('AQI present with AOD null is a ready reading with aod550 null', () {
      final AirQualityReading r = decide(withHours(<AirQualityHour>[hour(hourStart, aod: null)])).$1!;
      expect(r.usAqi, 55);
      expect(r.aod550, isNull);
    });
    test('AOD present with AQI null is a ready reading with usAqi null', () {
      final AirQualityReading r = decide(withHours(<AirQualityHour>[hour(hourStart, aqi: null)])).$1!;
      expect(r.usAqi, isNull);
      expect(r.aod550, 0.3);
    });
    test('both null for the hour is a recoverable failure', () {
      final (AirQualityReading? r, AirQualityUnavailableFailure? f) =
          decide(withHours(<AirQualityHour>[hour(hourStart, aqi: null, aod: null)]));
      expect(r, isNull);
      expect(f!.retryable, isTrue);
      expect(f.unsupported, isFalse);
    });
    test('an hour absent from the data is recoverable and never borrows a neighbour', () {
      final (AirQualityReading? r, AirQualityUnavailableFailure? f) = decide(withHours(<AirQualityHour>[
        hour(hourStart.subtract(const Duration(hours: 1))),
        hour(hourStart.add(const Duration(hours: 1))),
      ]));
      expect(r, isNull);
      expect(f!.retryable, isTrue);
    });
    test('an instant outside the supported window is unsupported and not retryable even with data', () {
      final (AirQualityReading? r, AirQualityUnavailableFailure? f) =
          decide(withHours(<AirQualityHour>[hour(hourStart)]), supported: (DateTime.utc(2026, 10, 13), DateTime.utc(2026, 10, 18)));
      expect(r, isNull);
      expect(f!.unsupported, isTrue);
      expect(f.retryable, isFalse);
    });
    test('an unsupported request or missing coverage is unsupported', () {
      expect(decide(failed(FailureReason.unsupportedRequest)).$2!.unsupported, isTrue);
      expect(decide(const DataEnvelope<AirQualityForecast>(availability: Availability.missingCoverage)).$2!.retryable, isFalse);
    });
    test('an outage with no data is recoverable', () {
      for (final FailureReason reason in <FailureReason>[
        FailureReason.offline,
        FailureReason.timeout,
        FailureReason.rateLimited,
        FailureReason.providerUnavailable,
        FailureReason.malformedResponse,
      ]) {
        final AirQualityUnavailableFailure f = decide(failed(reason)).$2!;
        expect(f.retryable, isTrue, reason: reason.name);
        expect(f.unsupported, isFalse, reason: reason.name);
      }
    });
    test('a stale envelope keeps the covered reading and labels it stale', () {
      final AirQualityReading r =
          decide(withHours(<AirQualityHour>[hour(hourStart)], availability: Availability.stale, reason: FailureReason.offline)).$1!;
      expect(r.stale, isTrue);
      expect(r.usAqi, 55);
    });
    test('an old fetch time is stale by the clock even if the envelope says available', () {
      final AirQualityReading r =
          decide(withHours(<AirQualityHour>[hour(hourStart)], fetchedAt: now.subtract(const Duration(hours: 12)))).$1!;
      expect(r.stale, isTrue);
    });
    test('aod550At reads the hour or null', () {
      final AirQualityForecast f = AirQualityForecast(hours: <AirQualityHour>[hour(hourStart, aod: 0.4), hour(hourStart.add(const Duration(hours: 1)), aod: null)], grid: grid);
      expect(AirQualityEligibility.aod550At(f, selected), 0.4);
      expect(AirQualityEligibility.aod550At(f, selected.add(const Duration(hours: 1))), isNull);
      expect(AirQualityEligibility.aod550At(f, selected.add(const Duration(hours: 5))), isNull);
      expect(AirQualityEligibility.aod550At(null, selected), isNull);
    });
    test('aod550At is null for an hour beyond the last stored hour, never a neighbour', () {
      // The data ends about plus 4 days (D-19); the 7th day after it must read as absent, not as the last value.
      final DateTime last = hourStart.add(const Duration(days: 4));
      final AirQualityForecast f = AirQualityForecast(
          hours: <AirQualityHour>[hour(hourStart, aod: 0.4), hour(last, aod: 0.9)], grid: grid);
      expect(AirQualityEligibility.aod550At(f, last), 0.9);
      expect(AirQualityEligibility.aod550At(f, last.add(const Duration(hours: 1))), isNull);
      expect(AirQualityEligibility.aod550At(f, last.add(const Duration(days: 3, hours: 6))), isNull);
    });

    // Plan 19-38 (finding 3.2): the request asks for today and four more days, so an hour at or after the
    // local midnight that closes them can never be returned by a Retry.
    group('the end of the requestable hours', () {
      final DateTime end = DateTime.utc(2026, 10, 14);
      final DateTime beyond = DateTime.utc(2026, 10, 14, 3);
      final DateTime inside = DateTime.utc(2026, 10, 13, 20);
      const Duration hourStep = Duration(hours: 1);
      // The weather window reaches past the end, so only the end decides here.
      final (DateTime, DateTime) wide = (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 30));
      (AirQualityReading?, AirQualityUnavailableFailure?) decideAt(DataEnvelope<AirQualityForecast> e, DateTime at,
              {DateTime? end}) =>
          decide(e, at: at, end: end, supported: wide);

      test('the request asks for five days and the end is the midnight after the fifth', () {
        expect(OpenMeteoAirQualityService.forecastDays, 5);
        expect(
            AirQualityEligibility.requestableEnd(location: b, now: DateTime.utc(2025, 1, 1, 10)), DateTime.utc(2025, 1, 6));
      });
      test('the end is a local midnight when the zone changes its clock inside the five days', () {
        // London goes to summer time on 30 March 2025: 1 April 00:00 local is 31 March 23:00 UTC.
        expect(AirQualityEligibility.requestableEnd(location: b, now: DateTime.utc(2025, 3, 27, 12)),
            DateTime.utc(2025, 3, 31, 23));
        // New York: the local date, not the UTC date, counts. 03:00 UTC on the 2nd is still the 1st there.
        expect(AirQualityEligibility.requestableEnd(location: a, now: DateTime.utc(2025, 1, 2, 3)),
            DateTime.utc(2025, 1, 6, 5));
      });
      test('a missing hour at or after the end is not retryable and is not unsupported', () {
        for (final DateTime at in <DateTime>[end, beyond]) {
          final AirQualityUnavailableFailure f =
              decideAt(withHours(<AirQualityHour>[hour(hourStart)]), at, end: end).$2!;
          expect(f.retryable, isFalse, reason: '$at');
          expect(f.unsupported, isFalse, reason: '$at: unsupported would change the words');
        }
      });
      test('a missing hour before the end is retryable, as without an end', () {
        final DataEnvelope<AirQualityForecast> held = withHours(<AirQualityHour>[hour(hourStart)]);
        expect(decideAt(held, inside, end: end).$2!.retryable, isTrue);
        expect(decideAt(held, end.subtract(hourStep), end: end).$2!.retryable, isTrue);
        expect(decideAt(held, beyond).$2!.retryable, isTrue, reason: 'no end known: as today');
      });
      test('no forecast at all: not retryable at the end, retryable before it', () {
        for (final DataEnvelope<AirQualityForecast> e in <DataEnvelope<AirQualityForecast>>[
          failed(FailureReason.offline),
          failed(FailureReason.timeout),
        ]) {
          expect(decideAt(e, beyond, end: end).$2!.retryable, isFalse);
          expect(decideAt(e, inside, end: end).$2!.retryable, isTrue);
        }
      });
      test('an hour whose two values are both null counts as missing', () {
        final DataEnvelope<AirQualityForecast> e =
            withHours(<AirQualityHour>[hour(beyond, aqi: null, aod: null), hour(inside, aqi: null, aod: null)]);
        expect(decideAt(e, beyond, end: end).$2!.retryable, isFalse);
        expect(decideAt(e, inside, end: end).$2!.retryable, isTrue);
      });
      test('an hour the cache holds is used whatever the end says', () {
        final (AirQualityReading? r, AirQualityUnavailableFailure? f) =
            decideAt(withHours(<AirQualityHour>[hour(beyond)]), beyond, end: end);
        expect(f, isNull);
        expect(r!.usAqi, 55);
      });
      test('an hour outside the weather window is unsupported, as today', () {
        final AirQualityUnavailableFailure f = decide(withHours(<AirQualityHour>[hour(hourStart)]),
                at: DateTime.utc(2026, 10, 20), end: end, supported: window)
            .$2!;
        expect(f.unsupported, isTrue);
        expect(f.retryable, isFalse);
      });
    });
  });

  group('airQualityCanRetry', () {
    test('only a recoverable failure can retry', () {
      final ObserverInputKey key = ObserverInputKey.fromContext(AstrContext(selectedDate: selected, location: a), model: 'm');
      expect(airQualityCanRetry(CurrentInput<AirQualityReading>.pending(key)), isFalse);
      expect(airQualityCanRetry(CurrentInput<AirQualityReading>.ready(key, AirQualityReading(hourStart: selected))), isFalse);
      expect(airQualityCanRetry(CurrentInput<AirQualityReading>.failed(key, const AirQualityUnavailableFailure())), isTrue);
      expect(airQualityCanRetry(CurrentInput<AirQualityReading>.failed(key, const AirQualityUnavailableFailure(unsupported: true, retryable: false))), isFalse);
      expect(airQualityCanRetry(CurrentInput<AirQualityReading>.failed(key, StateError('x'))), isTrue);
    });
  });

  group('keyed projection', () {
    test('a covered hour is a ready reading with independent values', () async {
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.hasValue, isTrue);
      expect(input.value!.usAqi, 55);
      expect(input.value!.aod550, 0.3);
      expect(input.value!.hourStart, DateTime.utc(2026, 10, 11, 12));
      expect(input.value!.fetchedAt, now);
      expect(input.value!.stale, isFalse);
      expect(input.provenance!.modelVersion, 'cams_global');
    });

    test('AQI with a null AOD is ready with aod550 null', () async {
      answer(a, () => ok(hoursFor(a, aod: null)));
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.value!.usAqi, 55);
      expect(input.value!.aod550, isNull);
    });

    test('AOD with a null AQI is ready with usAqi null', () async {
      answer(a, () => ok(hoursFor(a, aqi: null)));
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.value!.usAqi, isNull);
      expect(input.value!.aod550, 0.3);
    });

    test('an hour outside the retained window is unsupported with no Retry', () async {
      final AstrContext far = AstrContext(selectedDate: DateTime.utc(2026, 10, 23, 12), location: a);
      final CurrentInput<AirQualityReading> input = await settled(containerFor(context: FixedContext(far)));
      expect(input.hasValue, isFalse);
      final AirQualityUnavailableFailure failure = input.error! as AirQualityUnavailableFailure;
      expect(failure.unsupported, isTrue);
      expect(airQualityCanRetry(input), isFalse);
    });

    test('an hour inside the window but absent from the retained data is recoverable', () async {
      answer(a, () => ok(hoursFor(a, keep: (DateTime t) => t.isBefore(DateTime.utc(2026, 10, 10)))));
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.hasValue, isFalse);
      expect((input.error! as AirQualityUnavailableFailure).unsupported, isFalse);
      expect(airQualityCanRetry(input), isTrue);
    });

    // Plan 19-38 (finding 3.2). The place is New York and the clock 11 October 2026 12:40 UTC, so the five
    // requested days end at 16 October 00:00 local, 04:00 UTC.
    group('the end of the requestable hours', () {
      final DateTime end = DateTime.utc(2026, 10, 16, 4);
      AstrContext at(DateTime selectedDate) => AstrContext(selectedDate: selectedDate, location: a);
      final DateTime plus3 = DateTime.utc(2026, 10, 14, 12, 30);
      final DateTime plus6 = DateTime.utc(2026, 10, 17, 12, 30);
      // The provider's data stops where the request does.
      bool requested(DateTime t) => t.isBefore(end);

      test('the end is the one the request reads', () {
        expect(AirQualityEligibility.requestableEnd(location: a, now: now), end);
      });

      test('a night after the end is missing with no Retry, a night before it with Retry', () async {
        answer(a, () => ok(hoursFor(a, keep: requested)));
        final CurrentInput<AirQualityReading> late = await settled(containerFor(context: FixedContext(at(plus6))));
        expect(late.hasValue, isFalse);
        final AirQualityUnavailableFailure failure = late.error! as AirQualityUnavailableFailure;
        expect((failure.unsupported, failure.retryable), (false, false));
        expect(airQualityCanRetry(late), isFalse);
        final CurrentInput<AirQualityReading> early = await settled(containerFor(context: FixedContext(at(plus3))));
        expect(early.value!.usAqi, 55);
      });

      test('a hole before the end keeps its Retry', () async {
        answer(a, () => ok(hoursFor(a, keep: (DateTime t) => requested(t) && !t.isAtSameMomentAs(DateTime.utc(2026, 10, 14, 12)))));
        final CurrentInput<AirQualityReading> input = await settled(containerFor(context: FixedContext(at(plus3))));
        expect(input.hasValue, isFalse);
        expect(airQualityCanRetry(input), isTrue);
      });

      test('an outage with no data: Retry before the end, none after it', () async {
        answer(a, () => failed(FailureReason.offline));
        expect(airQualityCanRetry(await settled(containerFor(context: FixedContext(at(plus3))))), isTrue);
        final CurrentInput<AirQualityReading> late = await settled(containerFor(context: FixedContext(at(plus6))));
        expect(late.reason, FailureReason.offline);
        expect(airQualityCanRetry(late), isFalse);
      });

      test('an hour the cache holds after the end is a reading', () async {
        final CurrentInput<AirQualityReading> input = await settled(containerFor(context: FixedContext(at(plus6))));
        expect(input.value!.usAqi, 55);
      });

      test('an error thrown for an hour after the end is a failure with no Retry; before it, the error as today', () async {
        final Override throws = airQualityForecastProvider.overrideWith((Ref ref) async => throw StateError('boom'));
        final CurrentInput<AirQualityReading> late =
            await settled(containerFor(context: FixedContext(at(plus6)), extra: <Override>[throws]));
        final AirQualityUnavailableFailure failure = late.error! as AirQualityUnavailableFailure;
        expect((failure.unsupported, failure.retryable), (false, false));
        expect(airQualityCanRetry(late), isFalse);
        final CurrentInput<AirQualityReading> early =
            await settled(containerFor(context: FixedContext(at(plus3)), extra: <Override>[throws]));
        expect(early.error, isA<StateError>());
        expect(airQualityCanRetry(early), isTrue);
      });
    });

    test('an outage with no data is recoverable and keeps its reason', () async {
      answer(a, () => failed(FailureReason.offline));
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.hasValue, isFalse);
      expect(input.reason, FailureReason.offline);
      expect(airQualityCanRetry(input), isTrue);
    });

    test('a new place or a new hour is pending in the same frame, never the old reading', () async {
      final FixedContext context = FixedContext(AstrContext(selectedDate: selected, location: a));
      final ProviderContainer c = containerFor(context: context);
      expect((await settled(c)).value!.usAqi, 55);
      context.select(AstrContext(selectedDate: selected, location: b));
      final CurrentInput<AirQualityReading> otherPlace = c.read(airQualityInputStateProvider);
      expect(otherPlace.isLoading, isTrue);
      expect(otherPlace.value, isNull);
      context.select(AstrContext(selectedDate: selected, location: a));
      await c.read(airQualityInputResultProvider.future);
      expect(c.read(airQualityInputStateProvider).hasValue, isTrue);
      context.select(AstrContext(selectedDate: selected.add(const Duration(hours: 1)), location: a));
      final CurrentInput<AirQualityReading> otherHour = c.read(airQualityInputStateProvider);
      expect(otherHour.isLoading, isTrue);
      expect(otherHour.value, isNull);
    });

    test('a covered same-key reading stays quietly through a routine reload', () async {
      final ProviderContainer c = containerFor();
      await settled(c);
      c.invalidate(airQualityInputResultProvider);
      final CurrentInput<AirQualityReading> during = c.read(airQualityInputStateProvider);
      expect(during.isLoading, isFalse);
      expect(during.value!.usAqi, 55);
    });
  });

  group('Retry', () {
    test('the state is pending while Retry runs and ready once it settles', () async {
      answer(a, () => failed(FailureReason.offline));
      final ProviderContainer c = containerFor();
      expect((await settled(c)).hasValue, isFalse);
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<void> retry = retryAirQualityIn(c);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(airQualityInputStateProvider).isLoading, isTrue);
      pending.complete(ok(hoursFor(a)));
      await retry;
      final CurrentInput<AirQualityReading> after = c.read(airQualityInputStateProvider);
      expect(after.isLoading, isFalse);
      expect(after.value!.usAqi, 55);
    });

    test('a second Retry while one runs makes no second request', () async {
      answer(a, () => failed(FailureReason.offline));
      final ProviderContainer c = containerFor();
      await settled(c);
      clearInteractions(source);
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<void> first = retryAirQualityIn(c);
      final Future<void> second = retryAirQualityIn(c);
      pending.complete(ok(hoursFor(a)));
      await Future.wait(<Future<void>>[first, second]);
      verify(() => source.fetchForecast(a)).called(1);
    });
  });

  group('independence from weather', () {
    test('reading the air-quality state never touches the weather forecast, and a pending source holds nothing else', () async {
      int weatherReads = 0;
      final Completer<DataEnvelope<AirQualityForecast>> never = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => never.future);
      final ProviderContainer c = containerFor(extra: <Override>[
        weatherForecastProvider.overrideWith((Ref ref) {
          weatherReads++;
          return const DataEnvelope<WeatherForecast>.failed(FailureReason.offline);
        }),
      ]);
      // ignore: cascade_invocations
      c.listen(airQualityInputStateProvider, (_, __) {});
      await c.read(astrContextProvider.future);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(airQualityInputStateProvider).isLoading, isTrue);
      // A weather read still resolves while air quality is pending.
      final DataEnvelope<WeatherForecast> weather = await c.read(weatherForecastProvider.future);
      expect(weather.reason, FailureReason.offline);
      expect(weatherReads, 1);
      never.complete(failed(FailureReason.offline));
      await c.read(airQualityInputResultProvider.future);
      expect(weatherReads, 1);
    });

    test('a failing source settles as a failed input and never throws', () async {
      when(() => source.fetchForecast(a)).thenThrow(StateError('boom'));
      final CurrentInput<AirQualityReading> input = await settled(containerFor());
      expect(input.hasValue, isFalse);
      expect(input.hasError, isTrue);
    });
  });

  group('repository wiring', () {
    test('selecting a place retains it, and the weather repository supplies the rest', () async {
      final Box<WeatherCacheEntry> wired = await Hive.openBox<WeatherCacheEntry>('airQualityCache');
      addTearDown(() async {
        if (wired.isOpen) await wired.close();
      });
      final FixedContext context = FixedContext(AstrContext(selectedDate: selected, location: a));
      final ProviderContainer c = ProviderContainer(overrides: <Override>[
        astrContextProvider.overrideWith(() => context),
        observerClockProvider.overrideWithValue(() => now),
        weatherRepositoryProvider.overrideWithValue(WeatherRepoMock()),
        airQualityServiceProvider.overrideWithValue(ScriptedService(<DateTime>[DateTime.utc(2026, 10, 11, 12)])),
      ]);
      addTearDown(c.dispose);
      await c.read(astrContextProvider.future);
      final CachedAirQualityRepository wiredRepo = c.read(airQualityRepositoryProvider);
      for (int i = 0; i < 100 && wiredRepo.eligibleLocations.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(wiredRepo.eligibleLocations, <GeoLocation>[a]);
      context.select(AstrContext(selectedDate: selected, location: b));
      for (int i = 0; i < 100 && wiredRepo.eligibleLocations.first == a; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(wiredRepo.eligibleLocations, <GeoLocation>[b]);
    });
  });
}
