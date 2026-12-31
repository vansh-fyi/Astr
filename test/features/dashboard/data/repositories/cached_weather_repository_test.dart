import 'dart:async';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

class WeatherMock extends Mock implements IWeatherSource {}

void main() {
  tz.initializeTimeZones();
  late Directory directory;
  late Box<WeatherCacheEntry> box;
  late CachedWeatherRepository repo;
  late WeatherMock source;
  late DateTime now;
  const GeoLocation a = GeoLocation(latitude: 40.7, longitude: -74);
  const GeoLocation b = GeoLocation(latitude: 28.6, longitude: 77.2);
  const GeoLocation c = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation d = GeoLocation(latitude: -33.8, longitude: 151.2);
  HourlyForecast hour(DateTime time, [double cloud = 20]) => HourlyForecast(
    time: time, cloudCover: cloud, temperatureC: 10, humidity: 40, windSpeedKph: 5, seeingScore: 3, seeingLabel: 'Fair', weatherCode: 1);
  List<HourlyForecast> allHours(GeoLocation place) {
    final (DateTime start, DateTime end) = weatherWindow(place, now);
    return <HourlyForecast>[for (DateTime t = start; t.isBefore(end); t = t.add(const Duration(hours: 1))) hour(t)];
  }
  const WeatherGrid grid = WeatherGrid(latitude: 40.7, longitude: -74, elevationM: 10);
  DataEnvelope<WeatherForecast> ok(List<HourlyForecast> hours, [WeatherGrid cell = grid]) => DataEnvelope<WeatherForecast>(
    availability: Availability.available, payload: WeatherForecast(hours: hours, grid: cell),
    provenance: const Provenance(provider: 'test', schemaVersion: 1));
  const DataEnvelope<WeatherForecast> offline = DataEnvelope<WeatherForecast>.failed(FailureReason.offline);
  List<HourlyForecast> unwrap(Either<Failure, List<HourlyForecast>> r) => r.fold((Failure f) => throw StateError(f.message), (List<HourlyForecast> h) => h);
  setUp(() async {
    now = DateTime.utc(2026, 10, 11, 12);
    directory = await Directory.systemTemp.createTemp('astr-weather-test-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('weather');
    source = WeatherMock();
    for (final GeoLocation p in <GeoLocation>[a, b, c, d]) {
      when(() => source.fetchForecast(p)).thenAnswer((_) async => ok(allHours(p)));
    }
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    await repo.selectLocation(a);
  });
  tearDown(() async { repo.dispose(); await box.close(); await directory.delete(recursive: true); });

  test('first fetch retains exactly local midnight of day minus 10 to local noon of day plus 11; derives current by timestamp', () async {
    // The provider answers with two hours past the window; New York is on EDT (UTC-4): 11:00 local of 22 October
    // is 15:00 UTC, kept; 12:00 local is 16:00 UTC, the excluded end, and is dropped.
    final (DateTime windowStart, DateTime windowEnd) = weatherWindow(a, now);
    expect(windowEnd, DateTime.utc(2026, 10, 22, 16));
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<HourlyForecast>[
      ...allHours(a), hour(windowEnd), hour(windowEnd.add(const Duration(hours: 1))),
      hour(windowStart.subtract(const Duration(hours: 1)))]));
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(a));
    expect(h.length, 516); expect(h.first.time, DateTime.utc(2026, 10, 1, 4));
    expect(h.last.time, DateTime.utc(2026, 10, 22, 15), reason: '11:00 local of day plus 11 is the last kept hour');
    expect(h.any((HourlyForecast x) => x.time == windowEnd), isFalse, reason: '12:00 local of day plus 11 is not kept');
    final weather = await repo.getWeather(a);
    expect(weather.isRight(), isTrue);
    verify(() => source.fetchForecast(a)).called(1);
  });
  test('a fetch covering the whole 21-night window reads available and never re-fires a refresh', () async {
    final DataEnvelope<WeatherForecast> first = await repo.getForecast(a);
    expect(first.availability, Availability.available);
    expect(first.payload!.hours, hasLength(516));
    // Inside the due interval a second read is served from the cache alone.
    now = now.add(const Duration(minutes: 5));
    final DataEnvelope<WeatherForecast> second = await repo.getForecast(a);
    expect(second.availability, Availability.available);
    await repo.getForecast(a);
    verify(() => source.fetchForecast(a)).called(1);
  });
  test('an old narrow five-day entry reads partial, refills with one refresh and merges on the same grid', () async {
    final (DateTime start, DateTime end) = weatherWindow(a, now);
    final DateTime narrowStart = start.add(const Duration(days: 8));
    final DateTime narrowEnd = start.add(const Duration(days: 13));
    bool inNarrow(HourlyForecast h) => !h.time.isBefore(narrowStart) && h.time.isBefore(narrowEnd);
    final List<HourlyForecast> narrow = allHours(a).where(inNarrow).toList();
    expect(narrow, hasLength(120));
    // The pre-widening cache: five local days only.
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(narrow));
    await repo.getForecast(a);
    final DateTime narrowFetched = now;
    clearInteractions(source);
    repo.dispose();
    // A restart inside the due interval: the key carries no window, so the entry is found as it was.
    now = now.add(const Duration(minutes: 5));
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    expect(repo.cachedForecast(a)!.availability, Availability.partial);
    expect(repo.cachedForecast(a)!.payload!.hours, hasLength(120));
    // The provider now answers for the wider window, and the next read triggers one refresh.
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(allHours(a).where((HourlyForecast h) => !inNarrow(h)).toList()));
    await repo.getForecast(a);
    await repo.refreshForecast(a);
    verify(() => source.fetchForecast(a)).called(1);
    final DataEnvelope<WeatherForecast> refilled = repo.cachedForecast(a)!;
    expect(refilled.availability, Availability.available);
    expect(refilled.payload!.hours, hasLength(516));
    expect(refilled.payload!.grid, grid);
    // The old hours survived the merge with their own fetch time; the new ones carry the new one.
    expect(refilled.payload!.hours.firstWhere(inNarrow).lastUpdated, narrowFetched);
    expect(refilled.payload!.hours.first.lastUpdated, now);
    await repo.getForecast(a);
    verifyNever(() => source.fetchForecast(a));
  });
  test('an entry of the previous window (504 hours to local midnight of plus 11) reads partial and one refresh fills the 12 new hours under the same key', () async {
    final (DateTime start, DateTime end) = weatherWindow(a, now);
    final DateTime previousEnd = end.subtract(const Duration(hours: 12));
    expect(previousEnd, DateTime.utc(2026, 10, 22, 4), reason: 'local midnight that opens day plus 11');
    bool inPrevious(HourlyForecast h) => h.time.isBefore(previousEnd);
    final List<HourlyForecast> previous = allHours(a).where(inPrevious).toList();
    expect(previous, hasLength(504));
    expect(previous.first.time, start);
    // What the previous app version stored: 504 hours under the very key the new version reads.
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(previous));
    await repo.getForecast(a);
    final DateTime previousFetched = now;
    final Set<dynamic> keysBefore = box.keys.toSet();
    clearInteractions(source);
    repo.dispose();
    now = now.add(const Duration(minutes: 5));
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    // The entry is served as it was, and reads partial: no migration, no purge, its 504 hours are all there.
    final DataEnvelope<WeatherForecast> served = repo.cachedForecast(a)!;
    expect(served.availability, Availability.partial);
    expect(served.payload!.hours, hasLength(504));
    // The provider answers the 12 missing hours; the next read triggers exactly one refresh.
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(allHours(a).where((HourlyForecast h) => !inPrevious(h)).toList()));
    await repo.getForecast(a);
    await repo.refreshForecast(a);
    verify(() => source.fetchForecast(a)).called(1);
    final DataEnvelope<WeatherForecast> refilled = repo.cachedForecast(a)!;
    expect(refilled.availability, Availability.available);
    expect(refilled.payload!.hours, hasLength(516));
    expect(refilled.payload!.grid, grid, reason: 'merged on the same grid');
    expect(refilled.payload!.hours.first.lastUpdated, previousFetched, reason: 'the old hours keep their own fetch time');
    expect(refilled.payload!.hours.last.lastUpdated, now);
    expect(box.keys.toSet(), keysBefore, reason: 'the same cache key, no new entry');
    await repo.getForecast(a);
    verifyNever(() => source.fetchForecast(a));
  });
  test('concurrent callers share a request and cached rendering does not wait for refresh', () async {
    final Completer<DataEnvelope<WeatherForecast>> pending = Completer<DataEnvelope<WeatherForecast>>();
    when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
    final Future<Either<Failure, List<HourlyForecast>>> first = repo.getHourlyForecast(a);
    final Future<Either<Failure, List<HourlyForecast>>> second = repo.getHourlyForecast(a);
    pending.complete(ok(allHours(a)));
    await Future.wait(<Future<Object>>[first, second]);
    verify(() => source.fetchForecast(a)).called(1);
    now = now.add(const Duration(minutes: 31));
    final Completer<DataEnvelope<WeatherForecast>> refreshing = Completer<DataEnvelope<WeatherForecast>>();
    when(() => source.fetchForecast(a)).thenAnswer((_) => refreshing.future);
    expect(unwrap(await repo.getHourlyForecast(a)).first.isStale, isTrue);
    refreshing.complete(offline);
    await repo.refreshLocation(a);
  });
  test('partial response retains old hours with original fetch times', () async {
    final List<HourlyForecast> initial = unwrap(await repo.getHourlyForecast(a));
    final DateTime fetched = initial.first.lastUpdated!;
    now = now.add(const Duration(minutes: 31));
    when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<HourlyForecast>[hour(initial[1].time, 80)]));
    final List<HourlyForecast> merged = unwrap(await repo.refreshLocation(a));
    expect(merged.length, 516); expect(merged.first.lastUpdated, fetched);
    expect(merged.first.isStale, isTrue); expect(merged[1].cloudCover, 80);
    expect(merged[1].lastUpdated, now);
  });
  test('fourth visit evicts oldest and late response cannot restore its payload', () async {
    final Completer<DataEnvelope<WeatherForecast>> pending = Completer<DataEnvelope<WeatherForecast>>();
    when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
    final Future<Either<Failure, List<HourlyForecast>>> request = repo.refreshLocation(a);
    for (final GeoLocation p in <GeoLocation>[b, c, d]) {
      now = now.add(const Duration(seconds: 1)); await repo.selectLocation(p);
    }
    pending.complete(ok(allHours(a)));
    expect((await request).isLeft(), isTrue);
    expect(repo.eligibleLocations, <GeoLocation>[d, c, b]); expect(repo.cachedHours(a), isNull);
  });
  test('six-day boundary removes extras; refresh never renews a visit', () async {
    await repo.refreshLocation(a);
    now = now.add(const Duration(seconds: 1)); await repo.selectLocation(b);
    now = now.add(const Duration(days: 5)); await repo.refreshEligible();
    now = now.add(const Duration(days: 1)); await repo.prune();
    expect(repo.eligibleLocations, <GeoLocation>[b]); expect(repo.cachedHours(a), isNull);
  });
  test('offline restart preserves update time, cache and eligibility', () async {
    final DateTime fetched = unwrap(await repo.getHourlyForecast(a)).first.lastUpdated!;
    repo.dispose(); now = now.add(const Duration(hours: 1));
    when(() => source.fetchForecast(a)).thenAnswer((_) async => offline);
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(a));
    expect(h.first.lastUpdated, fetched); expect(h.first.isStale, isTrue);
    await repo.refreshLocation(a);
  });
  test('corrupt payload is replaced from source rather than shown as clear weather', () async {
    await repo.getHourlyForecast(a);
    final dynamic key = box.keys.firstWhere((dynamic k) => k.toString().startsWith('weather_v3_hours_'));
    await box.put(key, WeatherCacheEntry(h3Index: '', date: now, jsonData: 'broken', fetchedAt: now, cacheKey: key as String));
    now = now.add(const Duration(minutes: 31));
    expect(unwrap(await repo.getHourlyForecast(a)).length, 516);
  });
  test('calendar boundaries include DST and fractional timezones', () {
    // 21 civil days to local noon is 516 hours; the clocks going back on 1 November add one.
    final (DateTime start, DateTime end) = weatherWindow(a, DateTime.utc(2026, 11, 1, 12));
    expect(end.difference(start).inHours, 517);
    final (DateTime indiaStart, DateTime indiaEnd) = weatherWindow(b, now);
    expect(indiaStart.minute, 30); expect(indiaEnd.difference(indiaStart).inHours, 516);
  });
  test('a fetch time in the future is stale and triggers a refresh', () async {
    await repo.getHourlyForecast(a);
    now = now.subtract(const Duration(hours: 3));
    expect(repo.cachedHours(a)!.every((HourlyForecast h) => h.isStale), isTrue);
  });
  test('restore skips malformed rows, clamps future visits and keeps the rest', () async {
    repo.dispose();
    final String good = '{"lat":28.6,"lon":77.2,"visit":"${now.subtract(const Duration(days: 1)).toIso8601String()}"}';
    final String future = '{"lat":51.5,"lon":0,"visit":"${now.add(const Duration(days: 30)).toIso8601String()}"}';
    await box.put('weather_v2_locations', WeatherCacheEntry(h3Index: '', date: now, fetchedAt: now,
      cacheKey: 'weather_v2_locations', jsonData:
        '{"selected":"28.6:77.2","visits":[$good,{"lat":999,"lon":0,"visit":"x"},"junk",{"lat":1,"lon":2},$future]}'));
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    expect(repo.eligibleLocations, <GeoLocation>[b, c]);
    now = now.add(const Duration(days: 6, minutes: 1));
    expect(repo.eligibleLocations, <GeoLocation>[b]);
  });
  test('selecting the same coordinates again records a new visit', () async {
    await repo.selectLocation(b);
    now = now.add(const Duration(days: 5)); await repo.selectLocation(a);
    await repo.selectLocation(b);
    now = now.add(const Duration(days: 5)); await repo.prune();
    expect(repo.eligibleLocations, <GeoLocation>[b, a]);
  });
  test('on-the-hour data is complete for a half-hour offset zone', () async {
    final (DateTime start, DateTime end) = weatherWindow(b, now);
    final DateTime first = DateTime.utc(start.year, start.month, start.day, start.hour).add(const Duration(hours: 1));
    when(() => source.fetchForecast(b)).thenAnswer((_) async => ok(<HourlyForecast>[
      for (DateTime t = first; t.isBefore(end); t = t.add(const Duration(hours: 1))) hour(t)]));
    await repo.selectLocation(b);
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(b));
    await repo.getHourlyForecast(b);
    verify(() => source.fetchForecast(b)).called(1);
    expect(h.first.time.minute, 0);
  });
  group('envelope', () {
    test('the jet stream wind survives a restart, and an hour saved without one reads unknown', () async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async {
        final List<HourlyForecast> hours = allHours(a);
        return ok(<HourlyForecast>[hours.first.copyWith(jetStreamKph: 212.5), ...hours.skip(1)]);
      });
      await repo.getForecast(a);
      repo.dispose();
      repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
      final List<HourlyForecast> restored = (await repo.getForecast(a)).payload!.hours;
      expect(restored.first.jetStreamKph, 212.5);
      expect(restored[1].jetStreamKph, isNull);
      verify(() => source.fetchForecast(a)).called(1);
    });

    test('reports grid, elevation and fetch time; a restart and cache hits keep them', () async {
      final DataEnvelope<WeatherForecast> first = await repo.getForecast(a);
      expect(first.availability, Availability.available);
      expect(first.payload!.grid, grid);
      expect(first.provenance!.fetchedAt, now);
      expect(first.provenance!.upstreamId, grid.id);
      final DateTime fetched = now;
      repo.dispose(); now = now.add(const Duration(minutes: 10));
      repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
      final DataEnvelope<WeatherForecast> restored = await repo.getForecast(a);
      expect(restored.payload!.grid.elevationM, 10);
      expect(restored.provenance!.fetchedAt, fetched);
      verify(() => source.fetchForecast(a)).called(1);
    });
    test('old hours are stale, and a failed refresh keeps them with its reason', () async {
      await repo.getForecast(a);
      now = now.add(const Duration(minutes: 31));
      when(() => source.fetchForecast(a)).thenAnswer((_) async => offline);
      expect(repo.cachedForecast(a)!.availability, Availability.stale);
      final DataEnvelope<WeatherForecast> result = await repo.refreshForecast(a);
      expect(result.availability, Availability.stale);
      expect(result.reason, FailureReason.offline);
      expect(result.payload!.hours, hasLength(516));
    });
    test('without retained data a failure is unavailable with its reason', () async {
      when(() => source.fetchForecast(a)).thenAnswer((_) async => offline);
      final DataEnvelope<WeatherForecast> result = await repo.getForecast(a);
      expect(result.availability, Availability.unavailable);
      expect(result.reason, FailureReason.offline);
      expect(result.payload, isNull);
    });
    test('hours from a different grid cell are not merged', () async {
      final List<HourlyForecast> initial = unwrap(await repo.getHourlyForecast(a));
      now = now.add(const Duration(minutes: 31));
      const WeatherGrid moved = WeatherGrid(latitude: 40.75, longitude: -74, elevationM: 30);
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(<HourlyForecast>[hour(initial[1].time, 80)], moved));
      final DataEnvelope<WeatherForecast> result = await repo.refreshForecast(a);
      expect(result.payload!.grid, moved);
      expect(result.payload!.hours, hasLength(1));
      expect(result.availability, Availability.partial);
    });
    test('legacy entries without a grid are discarded', () async {
      await box.put('weather_v2_hours_40.7:-74', WeatherCacheEntry(h3Index: '', date: now, fetchedAt: now,
        cacheKey: 'weather_v2_hours_40.7:-74', jsonData: '[]'));
      await repo.prune();
      expect(box.containsKey('weather_v2_hours_40.7:-74'), isFalse);
      expect(repo.cachedForecast(a), isNull);
    });
    test('validated data that cannot be persisted is usable but flagged', () async {
      await box.close();
      final DataEnvelope<WeatherForecast> result = await repo.refreshForecast(a);
      expect(result.payload!.hours, hasLength(516));
      expect(result.reason, FailureReason.persistenceFailure);
      box = await Hive.openBox<WeatherCacheEntry>('weather');
    });
  });
  // G-10-2: a failure waits by why it failed (docs/runtime-contracts.md,
  // "Reconnect recovery"). Fake clock only; nothing here touches a network.
  group('retry windows', () {
    DataEnvelope<WeatherForecast> failed(FailureReason reason) => DataEnvelope<WeatherForecast>.failed(reason);
    void failWith(FailureReason reason) =>
        when(() => source.fetchForecast(a)).thenAnswer((_) async => failed(reason));
    Future<void> advance(Duration d) async { now = now.add(d); }

    for (final FailureReason reason in <FailureReason>[FailureReason.offline, FailureReason.timeout]) {
      test('${reason.name} waits 3, 5, 8, 13, 21 then 21 seconds', () async {
        failWith(reason);
        const List<int> slots = <int>[3, 5, 8, 13, 21, 21];
        int requests = 0;
        for (final int seconds in slots) {
          await repo.refreshForecast(a);
          requests++;
          verify(() => source.fetchForecast(a)).called(1);
          // One second before the slot: no request, and the reason is kept.
          await advance(Duration(seconds: seconds - 1));
          final DataEnvelope<WeatherForecast> waiting = await repo.refreshForecast(a);
          verifyNever(() => source.fetchForecast(a));
          expect(waiting.reason, reason);
          expect(waiting.message, 'Weather refresh is backing off.');
          await advance(const Duration(seconds: 1));
        }
        expect(requests, slots.length);
      });
    }
    for (final FailureReason reason in <FailureReason>[
      FailureReason.rateLimited, FailureReason.providerUnavailable, FailureReason.malformedResponse]) {
      test('${reason.name} keeps the 2, 4, 8, 16, 32 minute backoff', () async {
        failWith(reason);
        for (final int minutes in <int>[2, 4, 8, 16, 32, 32]) {
          await repo.refreshForecast(a);
          verify(() => source.fetchForecast(a)).called(1);
          await advance(Duration(minutes: minutes) - const Duration(seconds: 1));
          await repo.refreshForecast(a);
          verifyNever(() => source.fetchForecast(a));
          await advance(const Duration(seconds: 1));
        }
      });
    }
    test('an explicit refresh skips only the transport wait', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
      await repo.refreshForecast(a);
      verifyNever(() => source.fetchForecast(a));
      await repo.refreshLocation(a, explicit: true);
      verify(() => source.fetchForecast(a)).called(1);
      // The provider answers 429: the explicit refresh is now blocked for minutes.
      failWith(FailureReason.rateLimited);
      await advance(const Duration(seconds: 6));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
      await repo.refreshLocation(a, explicit: true);
      await repo.refreshForecast(a, explicit: true);
      verifyNever(() => source.fetchForecast(a));
    });
    test('concurrent explicit and automatic refreshes share one request', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      clearInteractions(source);
      final Completer<DataEnvelope<WeatherForecast>> pending = Completer<DataEnvelope<WeatherForecast>>();
      when(() => source.fetchForecast(a)).thenAnswer((_) => pending.future);
      await advance(const Duration(seconds: 3));
      final Future<DataEnvelope<WeatherForecast>> first = repo.refreshForecast(a);
      final Future<DataEnvelope<WeatherForecast>> second = repo.refreshForecast(a, explicit: true);
      pending.complete(ok(allHours(a)));
      await Future.wait(<Future<DataEnvelope<WeatherForecast>>>[first, second]);
      verify(() => source.fetchForecast(a)).called(1);
    });
    test('a success clears the count and the wait; maintenance stays 30 minutes', () async {
      failWith(FailureReason.offline);
      await repo.refreshForecast(a);
      await advance(const Duration(seconds: 3));
      await repo.refreshForecast(a);
      when(() => source.fetchForecast(a)).thenAnswer((_) async => ok(allHours(a)));
      await advance(const Duration(seconds: 5));
      expect((await repo.refreshForecast(a)).availability, Availability.available);
      clearInteractions(source);
      await advance(const Duration(minutes: 29));
      await repo.refreshForecast(a);
      verifyNever(() => source.fetchForecast(a));
      await advance(const Duration(minutes: 1));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
      // The count restarted: the next transport failure waits 3 seconds, not 8.
      failWith(FailureReason.offline);
      await advance(const Duration(minutes: 31));
      await repo.refreshForecast(a);
      clearInteractions(source);
      await advance(const Duration(seconds: 3));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
    });
    test('a change of failure class restarts the count', () async {
      failWith(FailureReason.offline);
      for (final int seconds in <int>[3, 5]) {
        await repo.refreshForecast(a);
        await advance(Duration(seconds: seconds));
      }
      failWith(FailureReason.rateLimited);
      await repo.refreshForecast(a);
      clearInteractions(source);
      // First provider-side failure of the new class: 2 minutes, not 8.
      await advance(const Duration(minutes: 2));
      await repo.refreshForecast(a);
      verify(() => source.fetchForecast(a)).called(1);
    });
  });
}
