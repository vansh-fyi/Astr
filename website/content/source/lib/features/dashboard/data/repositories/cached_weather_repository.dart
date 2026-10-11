import 'dart:async';
import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/error/failure.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../data_layer/services/h3_service.dart';
import '../../domain/entities/daily_weather_data.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../../domain/repositories/i_weather_repository.dart';
import '../models/weather_cache_entry.dart';

class _Visit {
  _Visit(this.location, this.visitedAt);
  final GeoLocation location;
  final DateTime visitedAt;
}

/// Owns the five-local-day cache for the selected place and two recent places.
class CachedWeatherRepository implements IWeatherRepository {
  CachedWeatherRepository({
    required IWeatherRepository innerRepository,
    required Box<WeatherCacheEntry> cacheBox,
    H3Service? h3Service,
    DateTime Function()? now,
  }) : _inner = innerRepository, _cache = cacheBox, _now = now ?? DateTime.now {
    _restore();
  }

  final IWeatherRepository _inner;
  final Box<WeatherCacheEntry> _cache;
  final DateTime Function() _now;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, _Visit> _visits = <String, _Visit>{};
  final Map<String, Future<Either<Failure, List<HourlyForecast>>>> _requests =
      <String, Future<Either<Failure, List<HourlyForecast>>>>{};
  final Map<String, int> _epochs = <String, int>{};
  final Map<String, DateTime> _retryAfter = <String, DateTime>{};
  final Map<String, int> _failures = <String, int>{};
  Future<void> _writes = Future<void>.value();
  String? _selected;
  bool _disposed = false;
  bool persistenceFailed = false;
  static const String _metadataKey = 'weather_v2_locations';
  static const Duration refreshInterval = Duration(minutes: 30);

  Stream<void> get changes => _changes.stream;
  static String locationKey(GeoLocation p) => '${p.latitude == 0 ? 0 : p.latitude}:${p.longitude == 0 ? 0 : p.longitude}';
  String _key(String id) => 'weather_v2_hours_$id';

  List<GeoLocation> get eligibleLocations {
    final List<MapEntry<String, _Visit>> extras = _visits.entries.where((MapEntry<String, _Visit> e) =>
      e.key != _selected && _now().toUtc().difference(e.value.visitedAt) < const Duration(days: 6)).toList()
      ..sort((MapEntry<String, _Visit> a, MapEntry<String, _Visit> b) => b.value.visitedAt.compareTo(a.value.visitedAt));
    return <GeoLocation>[
      if (_selected != null && _visits[_selected] != null) _visits[_selected]!.location,
      ...extras.take(2).map((MapEntry<String, _Visit> e) => e.value.location),
    ];
  }

  bool _eligible(String id) => eligibleLocations.any((GeoLocation p) => locationKey(p) == id);

  Future<void> selectLocation(GeoLocation location) async {
    final String id = locationKey(location);
    _selected = id;
    _visits[id] = _Visit(location, _now().toUtc());
    await prune();
    await _saveMetadata();
    _notify();
  }

  Future<void> _serial(Future<void> Function() action) {
    final Future<void> next = _writes.then((_) => action());
    _writes = next.catchError((Object error) { persistenceFailed = true; });
    return _writes;
  }

  Future<void> prune() async {
    final Set<String> eligible = eligibleLocations.map(locationKey).toSet();
    for (final String id in _visits.keys.toList()) {
      if (!eligible.contains(id)) {
        _visits.remove(id);
        _epochs[id] = (_epochs[id] ?? 0) + 1;
        _retryAfter.remove(id);
        _failures.remove(id);
      }
    }
    await _serial(() async {
      for (final dynamic key in _cache.keys.toList()) {
        if (key == _metadataKey) continue;
        final String? id = key is String && key.startsWith('weather_v2_hours_')
            ? key.substring('weather_v2_hours_'.length) : null;
        if (id == null || !_eligible(id)) {
          await _cache.delete(key);
          continue;
        }
        final GeoLocation location = _visits[id]!.location;
        final WeatherCacheEntry? entry = _cache.get(key);
        if (entry == null) continue;
        try {
          final List<HourlyForecast> hours = _withinWindow(location, _decode(entry.jsonData));
          await _writeHours(id, hours, entry.fetchedAt);
        } on FormatException {
          await _cache.delete(key);
        } on TypeError {
          await _cache.delete(key);
        }
      }
    });
    await _saveMetadata();
  }

  List<HourlyForecast> _withinWindow(GeoLocation p, List<HourlyForecast> hours) {
    final (DateTime start, DateTime end) = weatherWindow(p, _now());
    return hours.where((HourlyForecast h) => !h.time.isBefore(start) && h.time.isBefore(end)).toList()
      ..sort((HourlyForecast a, HourlyForecast b) => a.time.compareTo(b.time));
  }

  List<HourlyForecast>? cachedHours(GeoLocation location) {
    final String id = locationKey(location);
    if (!_eligible(id)) return null;
    try {
      final WeatherCacheEntry? entry = _cache.get(_key(id));
      if (entry == null) return null;
      final List<HourlyForecast> hours = _withinWindow(location, _decode(entry.jsonData));
      return hours.map((HourlyForecast h) => h.copyWith(isStale: _isStale(h.lastUpdated))).toList();
    } on Exception {
      return null;
    } on TypeError {
      return null;
    }
  }

  /// A missing or future fetch time (clock change, corrupt entry) cannot prove freshness.
  bool _isStale(DateTime? fetchedAt) {
    if (fetchedAt == null) return true;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return age.isNegative || age >= refreshInterval;
  }

  @override
  Future<Either<Failure, List<HourlyForecast>>> getHourlyForecast(GeoLocation location) async {
    final List<HourlyForecast>? cached = cachedHours(location);
    if (cached != null && cached.isNotEmpty) {
      if (cached.any((HourlyForecast h) => h.isStale) || !_complete(location, cached)) {
        unawaited(refreshLocation(location));
      }
      return Right<Failure, List<HourlyForecast>>(cached);
    }
    return refreshLocation(location);
  }

  bool _complete(GeoLocation location, List<HourlyForecast> hours) {
    final (DateTime start, DateTime end) = weatherWindow(location, _now());
    // UTC-hour data may straddle local boundaries in fractional-offset zones.
    final Set<int> stamps = hours.map((HourlyForecast h) => h.time.millisecondsSinceEpoch).toSet();
    DateTime instant = DateTime.fromMillisecondsSinceEpoch(
      ((start.millisecondsSinceEpoch + 3599999) ~/ 3600000) * 3600000, isUtc: true);
    while (instant.isBefore(end)) {
      if (!stamps.contains(instant.millisecondsSinceEpoch)) return false;
      instant = instant.add(const Duration(hours: 1));
    }
    return true;
  }

  Future<Either<Failure, List<HourlyForecast>>> refreshLocation(GeoLocation location) {
    final String id = locationKey(location);
    if (!_eligible(id)) return Future<Either<Failure, List<HourlyForecast>>>.value(
      const Left<Failure, List<HourlyForecast>>(CacheFailure('Weather is not retained for this location.')));
    final DateTime? retry = _retryAfter[id];
    if (retry != null && _now().toUtc().isBefore(retry)) {
      return Future<Either<Failure, List<HourlyForecast>>>.value(_fallback(location,
        const ServerFailure('Weather refresh is backing off.')));
    }
    return _requests.putIfAbsent(id, () async {
      final int epoch = _epochs[id] ?? 0;
      try {
        final Either<Failure, List<HourlyForecast>> result = await _inner.getHourlyForecast(location);
        if (!_eligible(id) || epoch != (_epochs[id] ?? 0) || _disposed) {
          return const Left<Failure, List<HourlyForecast>>(CacheFailure('Weather selection expired.'));
        }
        return await result.fold((Failure failure) async {
          final int attempts = (_failures[id] ?? 0) + 1;
          _failures[id] = attempts;
          _retryAfter[id] = _now().toUtc().add(Duration(minutes: (1 << attempts.clamp(0, 5))));
          return _fallback(location, failure);
        }, (List<HourlyForecast> incoming) async {
          final DateTime fetchedAt = _now().toUtc();
          final List<HourlyForecast> valid = _withinWindow(location, incoming).where((HourlyForecast h) =>
            h.cloudCover.isFinite && h.cloudCover >= 0 && h.cloudCover <= 100 &&
            h.temperatureC.isFinite && h.windSpeedKph.isFinite && h.humidity >= 0 && h.humidity <= 100).toList();
          if (valid.isEmpty) {
            _retryAfter[id] = fetchedAt.add(refreshInterval);
            return _fallback(location, const ServerFailure('No usable weather hours returned.'));
          }
          final Map<int, HourlyForecast> merged = <int, HourlyForecast>{
            for (final HourlyForecast h in cachedHours(location) ?? <HourlyForecast>[]) h.time.millisecondsSinceEpoch: h,
            for (final HourlyForecast h in valid) h.time.millisecondsSinceEpoch: h.copyWith(time: h.time.toUtc(), lastUpdated: fetchedAt, isStale: false),
          };
          final List<HourlyForecast> hours = _withinWindow(location, merged.values.toList());
          await _serial(() async {
            if (!_eligible(id) || epoch != (_epochs[id] ?? 0) || _disposed) return;
            await _writeHours(id, hours, fetchedAt);
          });
          if (!_eligible(id) || epoch != (_epochs[id] ?? 0) || _disposed) {
            return const Left<Failure, List<HourlyForecast>>(CacheFailure('Weather selection expired.'));
          }
          _failures.remove(id);
          // Also bounds retries for incomplete but successful responses.
          _retryAfter[id] = fetchedAt.add(refreshInterval);
          _notify();
          return Right<Failure, List<HourlyForecast>>(hours);
        });
      } on Exception {
        _retryAfter[id] = _now().toUtc().add(refreshInterval);
        return _fallback(location, const ServerFailure('Weather request failed.'));
      } finally {
        _requests.remove(id);
      }
    });
  }

  Either<Failure, List<HourlyForecast>> _fallback(GeoLocation location, Failure failure) {
    final List<HourlyForecast>? cached = cachedHours(location);
    return cached == null || cached.isEmpty ? Left<Failure, List<HourlyForecast>>(failure)
      : Right<Failure, List<HourlyForecast>>(cached);
  }

  Future<void> refreshEligible() async {
    await prune();
    for (final GeoLocation location in eligibleLocations) {
      await refreshLocation(location);
    }
  }

  @override
  Future<Either<Failure, Weather>> getWeather(GeoLocation location) async {
    final Either<Failure, List<HourlyForecast>> result = await getHourlyForecast(location);
    return result.fold((Failure f) => Left<Failure, Weather>(f), (List<HourlyForecast> hours) {
      final DateTime now = _now().toUtc();
      for (final HourlyForecast h in hours) {
        if (!now.isBefore(h.time) && now.isBefore(h.time.add(const Duration(hours: 1)))) {
          return Right<Failure, Weather>(_weather(h));
        }
      }
      return const Left<Failure, Weather>(CacheFailure('Weather unavailable for the current hour.'));
    });
  }

  static Weather _weather(HourlyForecast h) => Weather(cloudCover: h.cloudCover,
    temperatureC: h.temperatureC, humidity: h.humidity.toDouble(), windSpeedKph: h.windSpeedKph,
    seeingScore: h.seeingScore, seeingLabel: h.seeingLabel, isStale: h.isStale, lastUpdated: h.lastUpdated);

  @override
  Future<Either<Failure, List<DailyWeatherData>>> getDailyForecast(GeoLocation location) async {
    final Either<Failure, List<HourlyForecast>> result = await getHourlyForecast(location);
    return result.map((List<HourlyForecast> hours) => hours.where((HourlyForecast h) =>
      observerTime(location, h.time).hour == 22 && h.weatherCode != null).map((HourlyForecast h) =>
      DailyWeatherData(date: observerTime(location, h.time), weather: _weather(h),
        weatherCode: h.weatherCode!, isStale: h.isStale)).toList());
  }

  Future<void> _writeHours(String id, List<HourlyForecast> hours, DateTime fetchedAt) =>
    _cache.put(_key(id), WeatherCacheEntry(h3Index: id, date: fetchedAt, fetchedAt: fetchedAt,
      cacheKey: _key(id), jsonData: jsonEncode(hours.map((HourlyForecast h) => <String, dynamic>{
        'time': h.time.toUtc().toIso8601String(), 'cloud': h.cloudCover, 'temperature': h.temperatureC,
        'humidity': h.humidity, 'wind': h.windSpeedKph, 'seeing': h.seeingScore, 'label': h.seeingLabel,
        'code': h.weatherCode, 'fetchedAt': h.lastUpdated?.toUtc().toIso8601String(),
      }).toList())));

  List<HourlyForecast> _decode(String json) => (jsonDecode(json) as List<dynamic>).map((dynamic raw) {
    final Map<String, dynamic> h = raw as Map<String, dynamic>;
    return HourlyForecast(time: DateTime.parse(h['time'] as String).toUtc(), cloudCover: (h['cloud'] as num).toDouble(),
      temperatureC: (h['temperature'] as num).toDouble(), humidity: h['humidity'] as int,
      windSpeedKph: (h['wind'] as num).toDouble(), seeingScore: h['seeing'] as int, seeingLabel: h['label'] as String,
      weatherCode: h['code'] as int?, lastUpdated: DateTime.tryParse(h['fetchedAt'] as String? ?? ''));
  }).toList();

  void _restore() {
    try {
      final WeatherCacheEntry? entry = _cache.get(_metadataKey);
      if (entry == null) return;
      final Map<String, dynamic> data = jsonDecode(entry.jsonData) as Map<String, dynamic>;
      final DateTime now = _now().toUtc();
      for (final dynamic raw in data['visits'] as List<dynamic>) {
        // One bad row must not discard the other retained places.
        try {
          final Map<String, dynamic> row = raw as Map<String, dynamic>;
          final double lat = (row['lat'] as num).toDouble();
          final double lon = (row['lon'] as num).toDouble();
          if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) continue;
          final GeoLocation p = GeoLocation(latitude: lat, longitude: lon);
          final DateTime visit = DateTime.parse(row['visit'] as String).toUtc();
          // A future visit would never expire and would outrank real visits.
          _visits[locationKey(p)] = _Visit(p, visit.isAfter(now) ? now : visit);
        } on Object {
          continue;
        }
      }
      final String? selected = data['selected'] as String?;
      _selected = selected != null && _visits.containsKey(selected) ? selected : null;
    } on Object {
      _selected = null;
      _visits.clear();
    }
  }

  Future<void> _saveMetadata() => _serial(() async {
    final DateTime now = _now().toUtc();
    await _cache.put(_metadataKey, WeatherCacheEntry(h3Index: '', date: now, fetchedAt: now,
      cacheKey: _metadataKey, jsonData: jsonEncode(<String, dynamic>{
        'selected': _selected,
        'visits': _visits.values.map((_Visit v) => <String, dynamic>{
          'lat': v.location.latitude, 'lon': v.location.longitude, 'visit': v.visitedAt.toIso8601String(),
        }).toList(),
      })));
  });

  void _notify() { if (!_disposed) _changes.add(null); }
  void dispose() { _disposed = true; unawaited(_changes.close()); }
}
