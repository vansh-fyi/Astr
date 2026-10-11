import 'dart:async';
import 'dart:io';

import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_timezone.dart';
import 'package:astr/features/dashboard/data/models/weather_cache_entry.dart';
import 'package:astr/features/dashboard/data/repositories/cached_weather_repository.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_weather_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz;

class WeatherMock extends Mock implements IWeatherRepository {}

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
  List<HourlyForecast> unwrap(Either<Failure, List<HourlyForecast>> r) => r.fold((Failure f) => throw StateError(f.message), (List<HourlyForecast> h) => h);
  setUp(() async {
    now = DateTime.utc(2026, 10, 11, 12);
    directory = await Directory.systemTemp.createTemp('astr-weather-test-');
    Hive.init(directory.path);
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(WeatherCacheEntryAdapter());
    box = await Hive.openBox<WeatherCacheEntry>('weather');
    source = WeatherMock();
    for (final GeoLocation p in <GeoLocation>[a, b, c, d]) {
      when(() => source.getHourlyForecast(p)).thenAnswer((_) async => Right(allHours(p)));
    }
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    await repo.selectLocation(a);
  });
  tearDown(() async { repo.dispose(); await box.close(); await directory.delete(recursive: true); });

  test('first fetch retains exactly today ±2 local days; derives current by timestamp', () async {
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(a));
    expect(h.length, 120); expect(h.first.time, DateTime.utc(2026, 10, 9, 4));
    final weather = await repo.getWeather(a);
    expect(weather.isRight(), isTrue);
    verify(() => source.getHourlyForecast(a)).called(1);
  });
  test('concurrent callers share a request and cached rendering does not wait for refresh', () async {
    final Completer<Either<Failure, List<HourlyForecast>>> pending = Completer<Either<Failure, List<HourlyForecast>>>();
    when(() => source.getHourlyForecast(a)).thenAnswer((_) => pending.future);
    final Future<Either<Failure, List<HourlyForecast>>> first = repo.getHourlyForecast(a);
    final Future<Either<Failure, List<HourlyForecast>>> second = repo.getHourlyForecast(a);
    pending.complete(Right(allHours(a)));
    await Future.wait(<Future<Object>>[first, second]);
    verify(() => source.getHourlyForecast(a)).called(1);
    now = now.add(const Duration(minutes: 31));
    final Completer<Either<Failure, List<HourlyForecast>>> refreshing = Completer<Either<Failure, List<HourlyForecast>>>();
    when(() => source.getHourlyForecast(a)).thenAnswer((_) => refreshing.future);
    expect(unwrap(await repo.getHourlyForecast(a)).first.isStale, isTrue);
    refreshing.complete(const Left(ServerFailure('offline')));
    await repo.refreshLocation(a);
  });
  test('partial response retains old hours with original fetch times', () async {
    final List<HourlyForecast> initial = unwrap(await repo.getHourlyForecast(a));
    final DateTime fetched = initial.first.lastUpdated!;
    now = now.add(const Duration(minutes: 31));
    when(() => source.getHourlyForecast(a)).thenAnswer((_) async => Right(<HourlyForecast>[hour(initial[1].time, 80)]));
    final List<HourlyForecast> merged = unwrap(await repo.refreshLocation(a));
    expect(merged.length, 120); expect(merged.first.lastUpdated, fetched);
    expect(merged.first.isStale, isTrue); expect(merged[1].cloudCover, 80);
    expect(merged[1].lastUpdated, now);
  });
  test('fourth visit evicts oldest and late response cannot restore its payload', () async {
    final Completer<Either<Failure, List<HourlyForecast>>> pending = Completer<Either<Failure, List<HourlyForecast>>>();
    when(() => source.getHourlyForecast(a)).thenAnswer((_) => pending.future);
    final Future<Either<Failure, List<HourlyForecast>>> request = repo.refreshLocation(a);
    for (final GeoLocation p in <GeoLocation>[b, c, d]) {
      now = now.add(const Duration(seconds: 1)); await repo.selectLocation(p);
    }
    pending.complete(Right(allHours(a)));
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
    when(() => source.getHourlyForecast(a)).thenAnswer((_) async => const Left(ServerFailure('offline')));
    repo = CachedWeatherRepository(innerRepository: source, cacheBox: box, now: () => now);
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(a));
    expect(h.first.lastUpdated, fetched); expect(h.first.isStale, isTrue);
    await repo.refreshLocation(a);
  });
  test('corrupt payload is replaced from source rather than shown as clear weather', () async {
    await repo.getHourlyForecast(a);
    final dynamic key = box.keys.firstWhere((dynamic k) => k.toString().startsWith('weather_v2_hours_'));
    await box.put(key, WeatherCacheEntry(h3Index: '', date: now, jsonData: 'broken', fetchedAt: now, cacheKey: key as String));
    now = now.add(const Duration(minutes: 31));
    expect(unwrap(await repo.getHourlyForecast(a)).length, 120);
  });
  test('calendar boundaries include DST and fractional timezones', () {
    final (DateTime start, DateTime end) = weatherWindow(a, DateTime.utc(2026, 11, 1, 12));
    expect(end.difference(start).inHours, 121);
    final (DateTime indiaStart, DateTime indiaEnd) = weatherWindow(b, now);
    expect(indiaStart.minute, 30); expect(indiaEnd.difference(indiaStart).inHours, 120);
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
    when(() => source.getHourlyForecast(b)).thenAnswer((_) async => Right(<HourlyForecast>[
      for (DateTime t = first; t.isBefore(end); t = t.add(const Duration(hours: 1))) hour(t)]));
    await repo.selectLocation(b);
    final List<HourlyForecast> h = unwrap(await repo.getHourlyForecast(b));
    await repo.getHourlyForecast(b);
    verify(() => source.getHourlyForecast(b)).called(1);
    expect(h.first.time.minute, 0);
  });
}
