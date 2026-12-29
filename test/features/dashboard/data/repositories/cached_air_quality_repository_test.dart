// CachedAirQualityRepository (AIR-02, D-08, D-08a): one in-flight request per place, backoff by
// failure class, late writes discarded, the weather window as retention, staleness as a label only,
// per-field nullable hours and per-entry corruption isolation. Fake clock and a mock source only;
// nothing here touches a network.
import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_air_quality_repository.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_air_quality_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

class SourceMock extends Mock implements IAirQualitySource {}

void main() {
  tz.initializeTimeZones();
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late CachedAirQualityRepository repo;
  late SourceMock source;
  late DateTime now;
  late List<GeoLocation> extras;
  const GeoLocation a = GeoLocation(latitude: 40.7, longitude: -74);
  const GeoLocation b = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation c = GeoLocation(latitude: -33.8, longitude: 151.2);
  const AirQualityGrid grid = AirQualityGrid(latitude: 40.7, longitude: -74, elevationM: 10);
  const AirQualityGrid moved = AirQualityGrid(latitude: 40.8, longitude: -74.1, elevationM: 30);

  AirQualityHour hour(DateTime time, {int? aqi = 42, double? aod = 0.1}) =>
      AirQualityHour(time: time, usAqi: aqi, aod550: aod);

  /// Every hour of the weather window of [place], plus [extra] hours either side.
  List<AirQualityHour> hoursFor(GeoLocation place, {int? aqi = 42, double? aod = 0.1, int extra = 0}) {
    final (DateTime start, DateTime end) = weatherWindow(place, now);
    return <AirQualityHour>[
      for (DateTime t = start.subtract(Duration(hours: extra));
          t.isBefore(end.add(Duration(hours: extra)));
          t = t.add(const Duration(hours: 1)))
        hour(t, aqi: aqi, aod: aod),
    ];
  }

  DataEnvelope<AirQualityForecast> ok(List<AirQualityHour> hours, [AirQualityGrid cell = grid]) =>
      DataEnvelope<AirQualityForecast>(
        availability: Availability.available,
        payload: AirQualityForecast(hours: hours, grid: cell),
        provenance: const Provenance(provider: 'open-meteo-air-quality', schemaVersion: 1, modelVersion: 'cams_global'),
      );
  DataEnvelope<AirQualityForecast> failed(FailureReason reason) => DataEnvelope<AirQualityForecast>.failed(reason);

  CachedAirQualityRepository build() =>
      CachedAirQualityRepository(inner: source, cacheBox: box, eligibleLocations: () => extras, now: () => now);
  Iterable<dynamic> hourKeys() => box.keys.where((dynamic k) => k.toString().startsWith('aq_hours_'));

  setUp(() async {
    now = DateTime.utc(2026, 10, 11, 12);
    extras = <GeoLocation>[];
    directory = await Directory.systemTemp.createTemp('astr-aq-test-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('airQualityCache');
    source = SourceMock();
    for (final GeoLocation p in <GeoLocation>[a, b, c]) {
      when(() => source.fetchForecast(p)).thenAnswer((_) async => ok(hoursFor(p)));
    }
    repo = build();
    await repo.selectLocation(a);
  });
  tearDown(() async {
    repo.dispose();
    if (box.isOpen) await box.close();
    await directory.delete(recursive: true);
  });

  group('cadence constants', () {
    test('refresh is due after 3 h and a result is labelled stale after 12 h, both proposals', () {
      expect(CachedAirQualityRepository.refreshInterval, const Duration(hours: 3));
      expect(CachedAirQualityRepository.staleAfter, const Duration(hours: 12));
    });
  });

  group('requests', () {
    test('two concurrent refreshes of one place call the source once and share the result', () async {
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<DataEnvelope<AirQualityForecast>> first = repo.refreshLocation(a);
      final Future<DataEnvelope<AirQualityForecast>> second = repo.refreshLocation(a);
      pending.complete(ok(hoursFor(a)));
      final List<DataEnvelope<AirQualityForecast>> results =
          await Future.wait(<Future<DataEnvelope<AirQualityForecast>>>[first, second]);
      verify(() => source.fetchForecast(a)).called(1);
      expect(results.first, results.last);
      expect(results.first.payload!.hours, hasLength(516));
    });

    test('a reply after the place left the eligible set writes nothing and is expired', () async {
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<DataEnvelope<AirQualityForecast>> request = repo.refreshLocation(a);
      await repo.selectLocation(b);
      pending.complete(ok(hoursFor(a)));
      final DataEnvelope<AirQualityForecast> result = await request;
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(hourKeys(), isEmpty);
      expect(repo.cachedForecast(a), isNull);
    });

    test('a reply after prune bumped the epoch writes nothing even if the place is eligible again', () async {
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<DataEnvelope<AirQualityForecast>> request = repo.refreshLocation(a);
      await repo.selectLocation(b);
      await repo.selectLocation(a);
      pending.complete(ok(hoursFor(a)));
      final DataEnvelope<AirQualityForecast> result = await request;
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(hourKeys(), isEmpty);
    });

    test('a reply after dispose writes nothing and is expired', () async {
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      final Future<DataEnvelope<AirQualityForecast>> request = repo.refreshLocation(a);
      repo.dispose();
      pending.complete(ok(hoursFor(a)));
      final DataEnvelope<AirQualityForecast> result = await request;
      expect(result.payload, isNull);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(hourKeys(), isEmpty);
    });

    test('a place that is not eligible is never requested', () async {
      final DataEnvelope<AirQualityForecast> result = await repo.refreshLocation(b);
      verifyNever(() => source.fetchForecast(b));
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(result.message, 'Air quality is not retained for this location.');
      expect(result.payload, isNull);
    });

    test('refreshEligible refreshes the selected place and each extra once', () async {
      extras = <GeoLocation>[b, c];
      await repo.refreshEligible();
      verify(() => source.fetchForecast(a)).called(1);
      verify(() => source.fetchForecast(b)).called(1);
      verify(() => source.fetchForecast(c)).called(1);
      expect(hourKeys(), hasLength(3));
    });

    test('inside the 3 h due interval a refresh makes no request; at 3 h it does', () async {
      await repo.refreshLocation(a);
      clearInteractions(source);
      now = now.add(const Duration(hours: 2, minutes: 59, seconds: 59));
      final DataEnvelope<AirQualityForecast> inside = await repo.refreshLocation(a);
      verifyNever(() => source.fetchForecast(a));
      expect(inside.payload!.hours, hasLength(516));
      expect(inside.reason, isNull);
      now = now.add(const Duration(seconds: 1));
      await repo.refreshLocation(a);
      verify(() => source.fetchForecast(a)).called(1);
    });
  });

  group('backoff', () {
    void failWith(FailureReason reason) => when(() => source.fetchForecast(a)).thenAnswer((_) async => failed(reason));
    void advance(Duration d) => now = now.add(d);

    for (final FailureReason reason in <FailureReason>[FailureReason.offline, FailureReason.timeout]) {
      test('${reason.name} waits 3, 5, 8, 13, 21 then 21 seconds', () async {
        failWith(reason);
        for (final int seconds in <int>[3, 5, 8, 13, 21, 21]) {
          await repo.refreshForecast(a);
          verify(() => source.fetchForecast(a)).called(1);
          advance(Duration(seconds: seconds - 1));
          final DataEnvelope<AirQualityForecast> waiting = await repo.refreshForecast(a);
          verifyNever(() => source.fetchForecast(a));
          expect(waiting.reason, reason);
          expect(waiting.message, 'Air quality refresh is backing off.');
          advance(const Duration(seconds: 1));
        }
      });
    }
    for (final FailureReason reason in <FailureReason>[
      FailureReason.rateLimited,
      FailureReason.providerUnavailable,
      FailureReason.malformedResponse,
    ]) {
      test('${reason.name} waits 2, 4, 8, 16, 32 then 32 minutes', () async {
        failWith(reason);
        for (final int minutes in <int>[2, 4, 8, 16, 32, 32]) {
          await repo.refreshForecast(a);
          verify(() => source.fetchForecast(a)).called(1);
          advance(Duration(minutes: minutes) - const Duration(seconds: 1));
          await repo.refreshForecast(a);
          verifyNever(() => source.fetchForecast(a));
          advance(const Duration(seconds: 1));
        }
      });
    }

    test('an explicit refresh skips a transport wait', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      clearInteractions(source);
      await repo.refreshForecast(a);
      verifyNever(() => source.fetchForecast(a));
      await repo.refreshLocation(a, explicit: true);
      verify(() => source.fetchForecast(a)).called(1);
    });

    test('an explicit refresh never skips a provider-side backoff such as 429', () async {
      failWith(FailureReason.rateLimited);
      await repo.refreshForecast(a);
      clearInteractions(source);
      advance(const Duration(seconds: 6));
      final DataEnvelope<AirQualityForecast> result = await repo.refreshLocation(a, explicit: true);
      verifyNever(() => source.fetchForecast(a));
      expect(result.reason, FailureReason.rateLimited);
    });

    test('a change of failure class restarts the count', () async {
      failWith(FailureReason.offline);
      for (final int seconds in <int>[3, 5]) {
        await repo.refreshForecast(a);
        advance(Duration(seconds: seconds));
      }
      failWith(FailureReason.rateLimited);
      await repo.refreshForecast(a);
      clearInteractions(source);
      advance(const Duration(minutes: 2));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
    });

    test('concurrent explicit and automatic refreshes share one request', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      clearInteractions(source);
      final Completer<DataEnvelope<AirQualityForecast>> pending = Completer<DataEnvelope<AirQualityForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      advance(const Duration(seconds: 3));
      final Future<DataEnvelope<AirQualityForecast>> first = repo.refreshForecast(a);
      final Future<DataEnvelope<AirQualityForecast>> second = repo.refreshForecast(a, explicit: true);
      pending.complete(ok(hoursFor(a)));
      await Future.wait(<Future<DataEnvelope<AirQualityForecast>>>[first, second]);
      verify(() => source.fetchForecast(a)).called(1);
    });

    test('a success clears the failure count', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      advance(const Duration(seconds: 3));
      await repo.refreshForecast(a);
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(hoursFor(a)));
      advance(const Duration(seconds: 5));
      expect((await repo.refreshForecast(a)).availability, Availability.available);
      advance(const Duration(hours: 3));
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      clearInteractions(source);
      advance(const Duration(seconds: 3));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
    });

    test('a failure after retained data returns the retained hours with the failure reason', () async {
      await repo.refreshForecast(a);
      advance(const Duration(hours: 3, minutes: 1));
      failWith(FailureReason.offline);
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      expect(result.reason, FailureReason.offline);
      expect(result.payload!.hours, hasLength(516));
      expect(result.payload!.hours.first.usAqi, 42);
    });

    test('a source that throws is a provider failure, never an exception', () async {
      when(() => source.fetchForecast(a)).thenThrow(StateError('boom'));
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      expect(result.reason, FailureReason.providerUnavailable);
      expect(result.payload, isNull);
    });
  });

  group('retention', () {
    test('only the weather window is stored, however many hours the source returns', () async {
      final DataEnvelope<AirQualityForecast> result =
          await repo.refreshForecast(a);
      expect(result.payload!.hours, hasLength(516));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(hoursFor(a, extra: 48)));
      now = now.add(const Duration(hours: 3));
      final DataEnvelope<AirQualityForecast> wide = await repo.refreshForecast(a);
      final (DateTime start, DateTime end) = weatherWindow(a, now);
      expect(wide.payload!.hours.first.time.millisecondsSinceEpoch, start.millisecondsSinceEpoch);
      expect(wide.payload!.hours.last.time.millisecondsSinceEpoch,
          end.subtract(const Duration(hours: 1)).millisecondsSinceEpoch);
      expect(wide.payload!.hours.every((AirQualityHour h) => !h.time.isBefore(start) && h.time.isBefore(end)), isTrue);
    });

    test('the cache window is the weather window: local midnight of day minus 10 to local noon of day plus 11', () async {
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      final (DateTime start, DateTime end) = weatherWindow(a, now);
      final List<AirQualityHour> hours = result.payload!.hours;
      expect(hours.first.time.millisecondsSinceEpoch, start.millisecondsSinceEpoch);
      expect(hours.last.time.millisecondsSinceEpoch, end.subtract(const Duration(hours: 1)).millisecondsSinceEpoch);
      // 2026-10-11 in New York: local midnight of 2026-10-01 and local noon of 2026-10-22, 21 civil days and
      // 12 hours, so the whole night of day plus 10 is held.
      expect(start.millisecondsSinceEpoch, DateTime.utc(2026, 10, 1, 4).millisecondsSinceEpoch);
      expect(end.millisecondsSinceEpoch, DateTime.utc(2026, 10, 22, 16).millisecondsSinceEpoch);
      expect(hours, hasLength(21 * 24 + 12));
      expect(hours, hasLength(516));
    });

    test('hours beyond the data at about plus 4 days stay absent; the cache is available and no refresh loops', () async {
      // CAMS global stops about 4 days ahead: the provider's last hours are null and so are dropped
      // by the service, so the source returns nothing past the end of its data.
      final (DateTime start, _) = weatherWindow(a, now);
      final DateTime dataEnd = now.add(const Duration(days: 4));
      final List<AirQualityHour> upToFour = <AirQualityHour>[
        for (DateTime t = start; t.isBefore(dataEnd); t = t.add(const Duration(hours: 1))) hour(t),
      ];
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(upToFour));
      final DataEnvelope<AirQualityForecast> first = await repo.refreshForecast(a);
      expect(first.availability, Availability.available);
      expect(first.payload!.hours, hasLength(upToFour.length));
      // An hour past the data is absent, never borrowed from its neighbour.
      expect(CachedAirQualityRepository.hourAt(first.payload, dataEnd.add(const Duration(days: 3))), isNull);
      expect(CachedAirQualityRepository.hourAt(first.payload, dataEnd.subtract(const Duration(minutes: 30)))?.time,
          dataEnd.subtract(const Duration(hours: 1)));
      // Reads inside the due interval never re-fire a refresh because the data ends early.
      clearInteractions(source);
      now = now.add(const Duration(minutes: 30));
      final DataEnvelope<AirQualityForecast>? again = repo.cachedForecast(a);
      expect(again!.availability, Availability.available);
      await repo.refreshForecast(a);
      verifyNever(() => source.fetchForecast(a));
    });

    test('prune narrows retained hours to the window as the days pass', () async {
      await repo.refreshForecast(a);
      now = now.add(const Duration(days: 1));
      await repo.prune();
      final (DateTime start, DateTime end) = weatherWindow(a, now);
      final List<AirQualityHour> hours = repo.cachedForecast(a)!.payload!.hours;
      expect(hours.first.time.millisecondsSinceEpoch, start.millisecondsSinceEpoch);
      expect(hours.last.time.isBefore(end), isTrue);
      expect(hours, hasLength(492), reason: 'the 516 hours less the first day, which has left the window');
    });

    test('the box holds only the eligible places', () async {
      extras = <GeoLocation>[b];
      await repo.refreshEligible();
      expect(hourKeys(), hasLength(2));
      extras = <GeoLocation>[];
      await repo.prune();
      expect(hourKeys().toList(), <String>['aq_hours_${CachedWeatherRepository.locationKey(a)}']);
      expect(repo.cachedForecast(b), isNull);
      expect(repo.cachedForecast(a), isNotNull);
    });

    test('hours from a different grid cell replace the stored hours; the same cell merges', () async {
      await repo.refreshForecast(a);
      final List<AirQualityHour> initial = repo.cachedForecast(a)!.payload!.hours;
      now = now.add(const Duration(hours: 3));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<AirQualityHour>[hour(initial[1].time, aqi: 99)]));
      final DataEnvelope<AirQualityForecast> merged = await repo.refreshForecast(a);
      expect(merged.payload!.hours, hasLength(516));
      expect(merged.payload!.hours[1].usAqi, 99);
      expect(merged.payload!.hours[0].usAqi, 42);
      now = now.add(const Duration(hours: 3));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<AirQualityHour>[hour(initial[1].time, aqi: 7)], moved));
      final DataEnvelope<AirQualityForecast> replaced = await repo.refreshForecast(a);
      expect(replaced.payload!.grid, moved);
      expect(replaced.payload!.hours, hasLength(1));
      expect(replaced.payload!.hours.single.usAqi, 7);
    });
  });

  group('staleness is a label, never a withholding', () {
    final DateTime covered = DateTime.utc(2026, 10, 11, 12, 30);

    test('fresh below 12 h, stale at 12 h, and the covered hour stays readable when stale', () async {
      await repo.refreshForecast(a);
      expect(repo.cachedForecast(a)!.availability, Availability.available);
      now = now.add(const Duration(hours: 11, minutes: 59));
      expect(repo.cachedForecast(a)!.availability, Availability.available);
      now = now.add(const Duration(minutes: 1));
      final DataEnvelope<AirQualityForecast> stale = repo.cachedForecast(a)!;
      expect(stale.availability, Availability.stale);
      final AirQualityHour? h = CachedAirQualityRepository.hourAt(stale.payload, covered);
      expect(h, isNotNull);
      expect(h!.usAqi, 42);
      expect(stale.provenance!.fetchedAt, DateTime.utc(2026, 10, 11, 12));
    });

    test('a fetch time in the future cannot prove freshness', () async {
      await repo.refreshForecast(a);
      now = now.subtract(const Duration(hours: 1));
      expect(repo.cachedForecast(a)!.availability, Availability.stale);
    });

    test('a failed refresh keeps the stale covered hour with the failure reason', () async {
      await repo.refreshForecast(a);
      now = now.add(const Duration(hours: 13));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => failed(FailureReason.offline));
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      expect(result.availability, Availability.stale);
      expect(result.reason, FailureReason.offline);
      expect(CachedAirQualityRepository.hourAt(result.payload, now), isNotNull);
    });

    test('without retained data a failure is unavailable with its reason', () async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async => failed(FailureReason.timeout));
      final DataEnvelope<AirQualityForecast> result = await repo.getForecast(a);
      expect(result.availability, Availability.unavailable);
      expect(result.reason, FailureReason.timeout);
      expect(result.payload, isNull);
    });
  });

  group('hourAt never borrows a neighbour', () {
    final DateTime t = DateTime.utc(2026, 10, 11, 10);
    final AirQualityForecast forecast = AirQualityForecast(
      hours: <AirQualityHour>[hour(t, aqi: 10), hour(t.add(const Duration(hours: 2)), aqi: 30)],
      grid: grid,
    );

    test('the hour containing the instant is returned', () {
      expect(CachedAirQualityRepository.hourAt(forecast, t.add(const Duration(minutes: 30)))!.usAqi, 10);
      expect(CachedAirQualityRepository.hourAt(forecast, t.add(const Duration(hours: 2)))!.usAqi, 30);
    });
    test('a missing hour next to a present one is null', () {
      expect(CachedAirQualityRepository.hourAt(forecast, t.add(const Duration(hours: 1, minutes: 30))), isNull);
      expect(CachedAirQualityRepository.hourAt(forecast, t.add(const Duration(hours: 1))), isNull);
    });
    test('a null forecast is null', () {
      expect(CachedAirQualityRepository.hourAt(null, t), isNull);
    });
  });

  group('hours are validated per field and never zero-filled', () {
    final DateTime t0 = DateTime.utc(2026, 10, 11);
    Future<List<AirQualityHour>> storeOf(List<AirQualityHour> response) async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(response));
      await repo.refreshForecast(a);
      return repo.cachedForecast(a)!.payload!.hours;
    }

    test('an hour with both fields null is not stored; one field is stored with the other null', () async {
      final List<AirQualityHour> stored = await storeOf(<AirQualityHour>[
        hour(t0, aqi: null, aod: null),
        hour(t0.add(const Duration(hours: 1)), aqi: 55, aod: null),
        hour(t0.add(const Duration(hours: 2)), aqi: null, aod: 0.3),
      ]);
      expect(stored.map((AirQualityHour h) => h.time), <DateTime>[
        t0.add(const Duration(hours: 1)),
        t0.add(const Duration(hours: 2)),
      ]);
      expect(stored[0].usAqi, 55);
      expect(stored[0].aod550, isNull);
      expect(stored[1].usAqi, isNull);
      expect(stored[1].aod550, 0.3);
    });

    test('an out-of-range field is nulled alone; both out of range drops the hour', () async {
      final List<AirQualityHour> stored = await storeOf(<AirQualityHour>[
        hour(t0, aqi: 501, aod: 0.2),
        hour(t0.add(const Duration(hours: 1)), aqi: 40, aod: 9),
        hour(t0.add(const Duration(hours: 2)), aqi: -1, aod: double.nan),
        hour(t0.add(const Duration(hours: 3)), aqi: 0, aod: 0),
      ]);
      expect(stored, hasLength(3));
      expect(stored[0].usAqi, isNull);
      expect(stored[0].aod550, 0.2);
      expect(stored[1].usAqi, 40);
      expect(stored[1].aod550, isNull);
      expect(stored[2].usAqi, 0);
      expect(stored[2].aod550, 0);
    });

    test('a response with no usable hour is a malformed response, not an empty success', () async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<AirQualityHour>[hour(t0, aqi: null, aod: null)]));
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.payload, isNull);
    });
  });

  group('storage', () {
    test('a restart restores the retained hours without a network call', () async {
      await repo.refreshForecast(a);
      final DateTime fetched = now;
      repo.dispose();
      now = now.add(const Duration(hours: 1));
      clearInteractions(source);
      repo = CachedAirQualityRepository(inner: source, cacheBox: box, eligibleLocations: () => <GeoLocation>[], now: () => now);
      final DataEnvelope<AirQualityForecast> restored = await repo.getForecast(a);
      verifyNever(() => source.fetchForecast(a));
      expect(restored.payload!.hours, hasLength(516));
      expect(restored.payload!.grid, grid);
      expect(restored.provenance!.fetchedAt, fetched);
      expect(restored.provenance!.upstreamId, grid.id);
      expect(restored.provenance!.modelVersion, 'cams_global');
    });

    test('offline after a restart keeps the retained hours past the due interval', () async {
      await repo.refreshForecast(a);
      repo.dispose();
      now = now.add(const Duration(hours: 4));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => failed(FailureReason.offline));
      repo = CachedAirQualityRepository(inner: source, cacheBox: box, eligibleLocations: () => <GeoLocation>[], now: () => now);
      final DataEnvelope<AirQualityForecast> restored = await repo.getForecast(a);
      expect(restored.payload!.hours, hasLength(516));
      await repo.refreshLocation(a);
    });

    test('a corrupt entry is deleted alone and does not affect another place', () async {
      extras = <GeoLocation>[b];
      await repo.refreshEligible();
      final String keyA = hourKeys().firstWhere((dynamic k) => k.toString().endsWith(CachedWeatherRepository.locationKey(a))) as String;
      await box.put(keyA, WeatherCacheEntry(h3Index: '', date: now, jsonData: 'broken', fetchedAt: now, cacheKey: keyA));
      expect(repo.cachedForecast(a), isNull);
      expect(repo.cachedForecast(b), isNotNull);
      for (int i = 0; i < 100 && box.containsKey(keyA); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(box.containsKey(keyA), isFalse);
      expect(repo.cachedForecast(b)!.payload!.hours, hasLength(516));
    });

    test('an entry with a grid outside the valid range is treated as corrupt', () async {
      await repo.refreshForecast(a);
      final String key = hourKeys().single as String;
      await box.put(
        key,
        WeatherCacheEntry(
          h3Index: '',
          date: now,
          fetchedAt: now,
          cacheKey: key,
          jsonData: '{"provider":"p","schema":1,"model":"cams_global","fetchedAt":"${now.toIso8601String()}",'
              '"grid":{"lat":999,"lon":0},"hours":[]}',
        ),
      );
      expect(repo.cachedForecast(a), isNull);
    });

    test('an entry from another schema is treated as not retained', () async {
      await repo.refreshForecast(a);
      final String key = hourKeys().single as String;
      await box.put(
        key,
        WeatherCacheEntry(
          h3Index: '',
          date: now,
          fetchedAt: now,
          cacheKey: key,
          jsonData: '{"provider":"p","schema":2,"model":"cams_global","fetchedAt":"${now.toIso8601String()}",'
              '"grid":{"lat":1,"lon":2},"hours":[]}',
        ),
      );
      expect(repo.cachedForecast(a), isNull);
    });

    test('validated data that cannot be persisted is usable but flagged', () async {
      await box.close();
      final DataEnvelope<AirQualityForecast> result = await repo.refreshForecast(a);
      expect(result.payload!.hours, hasLength(516));
      expect(result.reason, FailureReason.persistenceFailure);
      box = await Hive.openBox<WeatherCacheEntry>('airQualityCache');
    });

    test('a cache that cannot be written backs off and does not notify, so rebuilds never refetch in a loop (WR-01)',
        () async {
      await box.close();
      int notified = 0;
      final StreamSubscription<void> sub = repo.changes.listen((_) => notified++);
      await repo.refreshForecast(a);
      await Future<void>.delayed(Duration.zero);
      final DataEnvelope<AirQualityForecast> again = await repo.refreshForecast(a);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(notified, 0, reason: 'a notify would rebuild the provider, find nothing retained and fetch again');
      verify(() => source.fetchForecast(a)).called(1);
      expect(again.reason, FailureReason.persistenceFailure, reason: 'the backoff answers with the reason');
      box = await Hive.openBox<WeatherCacheEntry>('airQualityCache');
    });

    test('the stored JSON carries the schema number, model, grid and null fields as null', () async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<AirQualityHour>[
            hour(DateTime.utc(2026, 10, 11), aqi: 12, aod: null),
          ]));
      await repo.refreshForecast(a);
      final String json = box.get(hourKeys().single)!.jsonData;
      expect(json, contains('"schema":1'));
      expect(json, contains('"model":"cams_global"'));
      expect(json, contains('"aod":null'));
      expect(json, contains('"aqi":12'));
    });
  });

  group('changes', () {
    test('a successful refresh notifies listeners once', () async {
      int count = 0;
      final StreamSubscription<void> sub = repo.changes.listen((_) => count++);
      await repo.refreshForecast(a);
      await Future<void>.delayed(Duration.zero);
      expect(count, 1);
      await sub.cancel();
    });
  });
}
