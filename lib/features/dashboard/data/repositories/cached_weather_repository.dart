import 'dart:async';
import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../data_layer/services/h3_service.dart';
import '../../domain/entities/daily_weather_data.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/repositories/i_weather_repository.dart';
import '../../domain/repositories/i_weather_source.dart';
import '../models/weather_cache_entry.dart';

class _Visit {
  _Visit(this.location, this.visitedAt);
  final GeoLocation location;
  final DateTime visitedAt;
}

/// One location's retained hours with the provenance of its last successful fetch.
class _Stored {
  const _Stored(this.hours, this.grid, this.provenance);
  final List<HourlyForecast> hours;
  final WeatherGrid grid;
  final Provenance provenance;
}

/// Owns the cache of the 21 observing nights from today minus 10 to today plus 10 for the selected place
/// and two recent places: from local midnight of day minus 10 to local noon of day plus 11, end excluded
/// (see `weatherWindow`).
class CachedWeatherRepository implements IWeatherRepository {
  CachedWeatherRepository({
    required IWeatherSource innerRepository,
    required Box<WeatherCacheEntry> cacheBox,
    H3Service? h3Service,
    DateTime Function()? now,
  }) : _inner = innerRepository, _cache = cacheBox, _now = now ?? DateTime.now {
    _restore();
  }

  final IWeatherSource _inner;
  final Box<WeatherCacheEntry> _cache;
  final DateTime Function() _now;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, _Visit> _visits = <String, _Visit>{};
  final Map<String, Future<DataEnvelope<WeatherForecast>>> _requests =
      <String, Future<DataEnvelope<WeatherForecast>>>{};
  final Map<String, int> _epochs = <String, int>{};
  final Map<String, DateTime> _retryAfter = <String, DateTime>{};
  final Map<String, int> _failures = <String, int>{};

  /// The reason of the last failed fetch per place, kept while a failure's wait
  /// runs so a refresh inside it reports why instead of a generic backoff.
  final Map<String, FailureReason> _lastFailure = <String, FailureReason>{};
  Future<void> _writes = Future<void>.value();
  String? _selected;
  bool _disposed = false;
  bool persistenceFailed = false;
  static const String _metadataKey = 'weather_v2_locations';
  static const Duration refreshInterval = Duration(minutes: 30);

  /// Wait after the nth consecutive transport failure (offline or timeout), in
  /// seconds, repeating the last slot. A proposal for owner review: the design
  /// system has no timing scale for retries, so Fibonacci numbers stay with its
  /// progression. See docs/runtime-contracts.md, "Reconnect recovery".
  static const List<int> transportRetrySeconds = <int>[3, 5, 8, 13, 21];

  /// Whether [reason] is a transport failure: the request never got an answer,
  /// so it may recover as soon as the connection does. Rate limiting, server
  /// errors and malformed answers are provider-side and keep minute backoff.
  static bool isTransportFailure(FailureReason? reason) =>
      reason == FailureReason.offline || reason == FailureReason.timeout;

  /// Wait after the nth consecutive failure of the same class.
  static Duration retryWait(FailureReason reason, int attempts) => isTransportFailure(reason)
      ? Duration(seconds: transportRetrySeconds[(attempts - 1).clamp(0, transportRetrySeconds.length - 1)])
      : Duration(minutes: 1 << attempts.clamp(0, 5));

  Stream<void> get changes => _changes.stream;
  static String locationKey(GeoLocation p) => '${p.latitude == 0 ? 0 : p.latitude}:${p.longitude == 0 ? 0 : p.longitude}';
  static const String _hoursPrefix = 'weather_v3_hours_';
  String _key(String id) => '$_hoursPrefix$id';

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
        _lastFailure.remove(id);
      }
    }
    await _serial(() async {
      for (final dynamic key in _cache.keys.toList()) {
        if (key == _metadataKey) continue;
        // Older schemas cannot attribute hours to a grid cell and are discarded.
        final String? id = key is String && key.startsWith(_hoursPrefix)
            ? key.substring(_hoursPrefix.length) : null;
        if (id == null || !_eligible(id)) {
          await _cache.delete(key);
          continue;
        }
        final GeoLocation location = _visits[id]!.location;
        final WeatherCacheEntry? entry = _cache.get(key);
        if (entry == null) continue;
        try {
          final _Stored stored = _decode(entry.jsonData);
          await _write(id, _Stored(_withinWindow(location, stored.hours), stored.grid, stored.provenance));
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

  List<HourlyForecast>? cachedHours(GeoLocation location) => cachedForecast(location)?.payload?.hours;

  /// Retained weather for [location] with its availability, or null when none is retained.
  DataEnvelope<WeatherForecast>? cachedForecast(GeoLocation location) {
    final _Stored? stored = _read(location);
    if (stored == null) return null;
    final List<HourlyForecast> hours =
        stored.hours.map((HourlyForecast h) => h.copyWith(isStale: _isStale(h.lastUpdated))).toList();
    return DataEnvelope<WeatherForecast>(
      availability: hours.any((HourlyForecast h) => h.isStale) ? Availability.stale
          : _complete(location, hours) ? Availability.available : Availability.partial,
      payload: WeatherForecast(hours: hours, grid: stored.grid),
      provenance: Provenance(
        provider: stored.provenance.provider,
        schemaVersion: stored.provenance.schemaVersion,
        upstreamId: stored.provenance.upstreamId,
        fetchedAt: stored.provenance.fetchedAt,
        coveredFrom: hours.isEmpty ? null : hours.first.time,
        coveredUntil: hours.isEmpty ? null : hours.last.time.add(const Duration(hours: 1)),
      ),
    );
  }

  _Stored? _read(GeoLocation location) {
    final String id = locationKey(location);
    if (!_eligible(id)) return null;
    try {
      final WeatherCacheEntry? entry = _cache.get(_key(id));
      if (entry == null) return null;
      final _Stored stored = _decode(entry.jsonData);
      return _Stored(_withinWindow(location, stored.hours), stored.grid, stored.provenance);
    } on Object {
      // Unreadable storage or a corrupt entry: treat as not retained and reacquire.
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
  Future<Either<Failure, List<HourlyForecast>>> getHourlyForecast(GeoLocation location) async =>
      _hoursOf(await getForecast(location));

  /// Cached weather when retained, refreshing in the background when it is
  /// stale or incomplete; otherwise waits for the provider.
  Future<DataEnvelope<WeatherForecast>> getForecast(GeoLocation location) async {
    final DataEnvelope<WeatherForecast>? cached = cachedForecast(location);
    if (cached != null && cached.payload!.hours.isNotEmpty) {
      if (cached.availability != Availability.available) unawaited(refreshForecast(location));
      return cached;
    }
    return refreshForecast(location);
  }

  static Either<Failure, List<HourlyForecast>> _hoursOf(DataEnvelope<WeatherForecast> result) {
    final WeatherForecast? forecast = result.payload;
    if (forecast != null && forecast.hours.isNotEmpty) return Right<Failure, List<HourlyForecast>>(forecast.hours);
    final String message = result.message ?? 'Weather unavailable.';
    return Left<Failure, List<HourlyForecast>>(switch (result.reason) {
      FailureReason.unsupportedRequest || FailureReason.persistenceFailure => CacheFailure(message),
      _ => ServerFailure(message),
    });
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

  Future<Either<Failure, List<HourlyForecast>>> refreshLocation(GeoLocation location, {bool explicit = false}) async =>
      _hoursOf(await refreshForecast(location, explicit: explicit));

  /// Fetches [location] from the provider, merging with retained hours from the
  /// same grid cell. A failed refresh returns retained data with the reason.
  ///
  /// A failure waits before the next request, by why it failed: a transport
  /// failure (offline, timeout) the next of [transportRetrySeconds], any other
  /// failure 2, 4, 8, 16 then 32 minutes. An [explicit] refresh (the user's
  /// Retry) skips a transport wait but never a provider-side backoff. Callers
  /// share one in-flight request per place either way.
  Future<DataEnvelope<WeatherForecast>> refreshForecast(GeoLocation location, {bool explicit = false}) {
    final String id = locationKey(location);
    if (!_eligible(id)) {
      return Future<DataEnvelope<WeatherForecast>>.value(const DataEnvelope<WeatherForecast>.failed(
          FailureReason.unsupportedRequest, message: 'Weather is not retained for this location.'));
    }
    final DateTime? retry = _retryAfter[id];
    final FailureReason? lastFailure = _lastFailure[id];
    if (retry != null && _now().toUtc().isBefore(retry) &&
        !(explicit && isTransportFailure(lastFailure))) {
      return Future<DataEnvelope<WeatherForecast>>.value(_fallback(location,
        lastFailure ?? FailureReason.providerUnavailable, 'Weather refresh is backing off.'));
    }
    return _requests.putIfAbsent(id, () async {
      final int epoch = _epochs[id] ?? 0;
      bool current() => _eligible(id) && epoch == (_epochs[id] ?? 0) && !_disposed;
      const DataEnvelope<WeatherForecast> expired = DataEnvelope<WeatherForecast>.failed(
          FailureReason.unsupportedRequest, message: 'Weather selection expired.');
      try {
        final DataEnvelope<WeatherForecast> result = await _inner.fetchForecast(location);
        if (!current()) return expired;
        final WeatherForecast? incoming = result.payload;
        if (incoming == null) {
          final FailureReason reason = result.reason ?? FailureReason.providerUnavailable;
          // The count restarts when the class changes, so a provider-side
          // answer after an outage starts at 2 minutes, not at a long one.
          final int attempts = isTransportFailure(_lastFailure[id]) == isTransportFailure(reason)
              ? (_failures[id] ?? 0) + 1
              : 1;
          _failures[id] = attempts;
          _lastFailure[id] = reason;
          _retryAfter[id] = _now().toUtc().add(retryWait(reason, attempts));
          return _fallback(location, reason, result.message);
        }
        final DateTime fetchedAt = _now().toUtc();
        final List<HourlyForecast> valid = _withinWindow(location, incoming.hours).where((HourlyForecast h) =>
          h.cloudCover.isFinite && h.cloudCover >= 0 && h.cloudCover <= 100 &&
          h.temperatureC.isFinite && h.windSpeedKph.isFinite && h.humidity >= 0 && h.humidity <= 100).toList();
        if (valid.isEmpty) {
          _retryAfter[id] = fetchedAt.add(refreshInterval);
          _lastFailure[id] = FailureReason.malformedResponse;
          return _fallback(location, FailureReason.malformedResponse, 'No usable weather hours returned.');
        }
        // Hours from a different provider grid cell describe a different place.
        final _Stored? previous = _read(location);
        final Map<int, HourlyForecast> merged = <int, HourlyForecast>{
          if (previous != null && previous.grid.id == incoming.grid.id)
            for (final HourlyForecast h in previous.hours) h.time.millisecondsSinceEpoch: h,
          for (final HourlyForecast h in valid) h.time.millisecondsSinceEpoch: h.copyWith(time: h.time.toUtc(), lastUpdated: fetchedAt, isStale: false),
        };
        final _Stored stored = _Stored(_withinWindow(location, merged.values.toList()), incoming.grid, Provenance(
          provider: result.provenance?.provider ?? 'unknown',
          schemaVersion: result.provenance?.schemaVersion ?? 0,
          upstreamId: incoming.grid.id,
          fetchedAt: fetchedAt,
        ));
        bool persisted = true;
        await _serial(() async {
          if (!current()) return;
          try {
            await _write(id, stored);
          } on Object {
            persisted = false;
            rethrow;
          }
        });
        if (!current()) return expired;
        _failures.remove(id);
        _lastFailure.remove(id);
        // Also bounds retries for incomplete but successful responses.
        _retryAfter[id] = fetchedAt.add(refreshInterval);
        _notify();
        final DataEnvelope<WeatherForecast> fresh = cachedForecast(location) ?? _envelope(location, stored);
        // Validated data stays usable in memory, but must not claim offline retention.
        return persisted ? fresh : _envelope(location, stored).copyWith(reason: FailureReason.persistenceFailure);
      } on Exception {
        _retryAfter[id] = _now().toUtc().add(refreshInterval);
        _lastFailure[id] = FailureReason.providerUnavailable;
        return _fallback(location, FailureReason.providerUnavailable, 'Weather request failed.');
      } finally {
        _requests.remove(id);
      }
    });
  }

  DataEnvelope<WeatherForecast> _envelope(GeoLocation location, _Stored stored) => DataEnvelope<WeatherForecast>(
    availability: _complete(location, stored.hours) ? Availability.available : Availability.partial,
    payload: WeatherForecast(hours: stored.hours, grid: stored.grid),
    provenance: stored.provenance,
  );

  DataEnvelope<WeatherForecast> _fallback(GeoLocation location, FailureReason reason, String? message) {
    final DataEnvelope<WeatherForecast>? cached = cachedForecast(location);
    return cached == null || cached.payload!.hours.isEmpty
        ? DataEnvelope<WeatherForecast>.failed(reason, message: message)
        : cached.copyWith(reason: reason, message: message);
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

  Future<void> _write(String id, _Stored stored) {
    final DateTime fetchedAt = stored.provenance.fetchedAt ?? _now().toUtc();
    return _cache.put(_key(id), WeatherCacheEntry(h3Index: id, date: fetchedAt, fetchedAt: fetchedAt,
      cacheKey: _key(id), jsonData: jsonEncode(<String, dynamic>{
        'provider': stored.provenance.provider,
        'schema': stored.provenance.schemaVersion,
        'fetchedAt': stored.provenance.fetchedAt?.toUtc().toIso8601String(),
        'grid': <String, dynamic>{'lat': stored.grid.latitude, 'lon': stored.grid.longitude, 'elevation': stored.grid.elevationM},
        'hours': stored.hours.map((HourlyForecast h) => <String, dynamic>{
          'time': h.time.toUtc().toIso8601String(), 'cloud': h.cloudCover, 'temperature': h.temperatureC,
          'humidity': h.humidity, 'wind': h.windSpeedKph, 'jet': h.jetStreamKph, 'seeing': h.seeingScore, 'label': h.seeingLabel,
          'code': h.weatherCode, 'fetchedAt': h.lastUpdated?.toUtc().toIso8601String(),
        }).toList(),
      })));
  }

  _Stored _decode(String json) {
    final Map<String, dynamic> data = jsonDecode(json) as Map<String, dynamic>;
    final Map<String, dynamic> grid = data['grid'] as Map<String, dynamic>;
    final double lat = (grid['lat'] as num).toDouble();
    final double lon = (grid['lon'] as num).toDouble();
    final double? elevation = (grid['elevation'] as num?)?.toDouble();
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180 ||
        (elevation != null && !elevation.isFinite)) {
      throw const FormatException('Invalid weather grid');
    }
    final WeatherGrid cell = WeatherGrid(latitude: lat, longitude: lon, elevationM: elevation);
    final List<HourlyForecast> hours = (data['hours'] as List<dynamic>).map((dynamic raw) {
      final Map<String, dynamic> h = raw as Map<String, dynamic>;
      return HourlyForecast(time: DateTime.parse(h['time'] as String).toUtc(), cloudCover: (h['cloud'] as num).toDouble(),
        temperatureC: (h['temperature'] as num).toDouble(), humidity: h['humidity'] as int,
        windSpeedKph: (h['wind'] as num).toDouble(), jetStreamKph: (h['jet'] as num?)?.toDouble(), seeingScore: h['seeing'] as int, seeingLabel: h['label'] as String,
        weatherCode: h['code'] as int?, lastUpdated: DateTime.tryParse(h['fetchedAt'] as String? ?? ''));
    }).toList();
    return _Stored(hours, cell, Provenance(
      provider: data['provider'] as String,
      schemaVersion: data['schema'] as int,
      upstreamId: cell.id,
      fetchedAt: DateTime.tryParse(data['fetchedAt'] as String? ?? '')?.toUtc(),
    ));
  }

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
