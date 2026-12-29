import 'dart:async';
import 'dart:convert';

import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/air_quality_forecast.dart';
import '../../domain/repositories/i_air_quality_source.dart';
import '../datasources/open_meteo_air_quality_service.dart';
import '../models/weather_cache_entry.dart';
import 'air_quality_repository_impl.dart';
import 'cached_weather_repository.dart';

/// One place's retained hours with the identity and time of the fetch that produced them.
class _Stored {
  const _Stored({
    required this.hours,
    required this.grid,
    required this.provider,
    required this.model,
    required this.fetchedAt,
  });

  final List<AirQualityHour> hours;
  final AirQualityGrid grid;
  final String provider;
  final String model;
  final DateTime? fetchedAt;
}

/// Owns the air-quality cache for the selected place and the places the weather repository retains.
///
/// A sibling of [CachedWeatherRepository], deliberately not a refactor of it: the structure (one
/// in-flight request per place, epoch-checked writes, backoff by failure class) is copied and its
/// public backoff helpers are called directly. Retention is exactly the weather window (local
/// midnight of today minus 10 days to local noon of today plus 11 days, end excluded, so the 21
/// observing nights from today minus 10 to today plus 10 are held whole), because air quality is
/// only ever read for a day the weather also covers (D-08).
///
/// Staleness is a label only (D-08a): a hour covered by the cache stays usable however old it is, and
/// an hour the cache does not cover is absent, never borrowed from a neighbour.
class CachedAirQualityRepository {
  /// Creates the cache over [inner] and restores the previously selected place from [cacheBox].
  ///
  /// [eligibleLocations] supplies the places the weather repository retains (its selected place plus
  /// recent extras), so there is one owner of which places are kept and no second visit ledger.
  CachedAirQualityRepository({
    required IAirQualitySource inner,
    required Box<WeatherCacheEntry> cacheBox,
    required List<GeoLocation> Function() eligibleLocations,
    DateTime Function()? now,
  })  : _inner = inner,
        _cache = cacheBox,
        _external = eligibleLocations,
        _now = now ?? DateTime.now {
    _restore();
  }

  /// How long after a successful fetch a refresh is due. A proposal for owner review (RESEARCH A5,
  /// OQ2), not an established limit: Open-Meteo's CAMS global model updates a few times a day, so a
  /// three hour cadence keeps the data current without over-fetching. Reversible: this one constant.
  static const Duration refreshInterval = Duration(hours: 3);

  /// Age at which a retained result is labelled stale. A proposal for owner review (RESEARCH A5,
  /// OQ2), not an established limit; it is a label only and never withholds a covered valid hour.
  /// Reversible: this one constant.
  static const Duration staleAfter = Duration(hours: 12);

  static const String _hoursPrefix = 'aq_hours_';
  static const String _metadataKey = 'aq_locations';

  /// The schema number recorded in every stored entry. An entry of any other schema is dropped.
  static const int _schema = 1;

  final IAirQualitySource _inner;
  final Box<WeatherCacheEntry> _cache;
  final List<GeoLocation> Function() _external;
  final DateTime Function() _now;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, Future<DataEnvelope<AirQualityForecast>>> _requests =
      <String, Future<DataEnvelope<AirQualityForecast>>>{};
  final Map<String, int> _epochs = <String, int>{};
  final Map<String, DateTime> _retryAfter = <String, DateTime>{};
  final Map<String, int> _failures = <String, int>{};

  /// The reason of the last failed fetch per place, kept while a failure's wait runs so a refresh
  /// inside it reports why instead of a generic backoff.
  final Map<String, FailureReason> _lastFailure = <String, FailureReason>{};
  Future<void> _writes = Future<void>.value();
  GeoLocation? _selectedLocation;
  bool _disposed = false;

  /// True once any write to the box has failed. Validated data stays usable in memory regardless.
  bool persistenceFailed = false;

  /// Emits after every successful refresh; the provider layer listens to re-read the cache.
  Stream<void> get changes => _changes.stream;

  String _key(String id) => '$_hoursPrefix$id';

  /// The places whose air quality is retained: the selected place first, then the places the weather
  /// repository retains. Unioning with the selected place makes it race-free against the weather
  /// repository's own listener ordering.
  List<GeoLocation> get eligibleLocations => _eligibleMap().values.toList();

  Map<String, GeoLocation> _eligibleMap() {
    final Map<String, GeoLocation> places = <String, GeoLocation>{};
    final GeoLocation? selected = _selectedLocation;
    if (selected != null) places[CachedWeatherRepository.locationKey(selected)] = selected;
    List<GeoLocation> external;
    try {
      external = _external();
    } on Object {
      // A failing owner list must not stop the selected place from being retained.
      external = const <GeoLocation>[];
    }
    for (final GeoLocation p in external) {
      places.putIfAbsent(CachedWeatherRepository.locationKey(p), () => p);
    }
    return places;
  }

  bool _eligible(String id) => _eligibleMap().containsKey(id);

  /// Makes [location] the selected place and prunes everything no longer retained.
  Future<void> selectLocation(GeoLocation location) async {
    _selectedLocation = location;
    await prune();
    await _saveMetadata();
    _notify();
  }

  Future<void> _serial(Future<void> Function() action) {
    final Future<void> next = _writes.then((_) => action());
    return _writes = next.catchError((Object error) {
      persistenceFailed = true;
    });
  }

  /// Drops every place that is no longer retained and narrows the rest to the weather window.
  ///
  /// A place that left the eligible set gets a new epoch and loses its in-flight request, so a late
  /// reply for it can never be written even if the place becomes eligible again.
  Future<void> prune() async {
    final Map<String, GeoLocation> eligible = _eligibleMap();
    final Set<String> known = <String>{
      ..._epochs.keys,
      ..._requests.keys,
      ..._retryAfter.keys,
      ..._failures.keys,
      ..._lastFailure.keys,
    };
    for (final String id in known) {
      if (eligible.containsKey(id)) continue;
      _epochs[id] = (_epochs[id] ?? 0) + 1;
      unawaited(_requests.remove(id));
      _retryAfter.remove(id);
      _failures.remove(id);
      _lastFailure.remove(id);
    }
    await _serial(() async {
      for (final dynamic key in _cache.keys.toList()) {
        if (key == _metadataKey) continue;
        final String? id = key is String && key.startsWith(_hoursPrefix) ? key.substring(_hoursPrefix.length) : null;
        final GeoLocation? location = id == null ? null : eligible[id];
        if (id == null || location == null) {
          await _cache.delete(key);
          continue;
        }
        final WeatherCacheEntry? entry = _cache.get(key);
        if (entry == null) continue;
        try {
          final _Stored stored = _decode(entry.jsonData);
          final List<AirQualityHour> kept = _withinWindow(location, stored.hours);
          if (kept.isEmpty) {
            await _cache.delete(key);
          } else if (kept.length != stored.hours.length) {
            await _write(id, _copyWithHours(stored, kept));
          }
        } on Object {
          // One unreadable entry is dropped alone and never affects another place.
          await _cache.delete(key);
        }
      }
    });
    await _saveMetadata();
  }

  List<AirQualityHour> _withinWindow(GeoLocation place, List<AirQualityHour> hours) {
    final (DateTime start, DateTime end) = weatherWindow(place, _now());
    return hours.where((AirQualityHour h) => !h.time.isBefore(start) && h.time.isBefore(end)).toList()
      ..sort((AirQualityHour a, AirQualityHour b) => a.time.compareTo(b.time));
  }

  _Stored _copyWithHours(_Stored s, List<AirQualityHour> hours) =>
      _Stored(hours: hours, grid: s.grid, provider: s.provider, model: s.model, fetchedAt: s.fetchedAt);

  /// The stored hour whose `[time, time + 1 h)` contains [instant], or null. Never a neighbour: an
  /// hour the cache does not hold is unavailable, not approximated (D-08a).
  static AirQualityHour? hourAt(AirQualityForecast? forecast, DateTime instant) {
    if (forecast == null) return null;
    final DateTime t = instant.toUtc();
    for (final AirQualityHour h in forecast.hours) {
      if (!t.isBefore(h.time) && t.isBefore(h.time.add(const Duration(hours: 1)))) return h;
    }
    return null;
  }

  /// A missing, future or old fetch time cannot prove freshness.
  bool _isStale(DateTime? fetchedAt) {
    if (fetchedAt == null) return true;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return age.isNegative || age >= staleAfter;
  }

  /// Whether the last success is recent enough that no request is due yet.
  bool _isFresh(DateTime? fetchedAt) {
    if (fetchedAt == null) return false;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return !age.isNegative && age < refreshInterval;
  }

  /// Retained air quality for [location] with its availability, or null when none is retained.
  ///
  /// The availability is [Availability.stale] when the last successful fetch is [staleAfter] or more
  /// old (or unknown, or in the future), else [Availability.available]. It is never partial because
  /// of gaps: usability is decided per selected hour, so a covered hour stays readable when stale.
  DataEnvelope<AirQualityForecast>? cachedForecast(GeoLocation location) {
    final _Stored? stored = _read(location);
    return stored == null ? null : _envelope(stored);
  }

  DataEnvelope<AirQualityForecast> _envelope(_Stored stored) => DataEnvelope<AirQualityForecast>(
        availability: _isStale(stored.fetchedAt) ? Availability.stale : Availability.available,
        payload: AirQualityForecast(hours: stored.hours, grid: stored.grid),
        provenance: Provenance(
          provider: stored.provider,
          schemaVersion: _schema,
          upstreamId: stored.grid.id,
          modelVersion: stored.model,
          fetchedAt: stored.fetchedAt,
          coveredFrom: stored.hours.isEmpty ? null : stored.hours.first.time,
          coveredUntil: stored.hours.isEmpty ? null : stored.hours.last.time.add(const Duration(hours: 1)),
        ),
      );

  _Stored? _read(GeoLocation location) {
    final String id = CachedWeatherRepository.locationKey(location);
    if (!_eligible(id)) return null;
    final String key = _key(id);
    final WeatherCacheEntry? entry;
    try {
      entry = _cache.get(key);
    } on Object {
      // Unreadable storage: treat as not retained and reacquire.
      return null;
    }
    if (entry == null) return null;
    try {
      final _Stored stored = _decode(entry.jsonData);
      return _copyWithHours(stored, _withinWindow(location, stored.hours));
    } on Object {
      // A corrupt entry is deleted on its own; the data is re-fetchable.
      unawaited(_serial(() => _cache.delete(key)));
      return null;
    }
  }

  /// Retained air quality when it exists, refreshing in the background when it is due; otherwise
  /// waits for the provider.
  Future<DataEnvelope<AirQualityForecast>> getForecast(GeoLocation location) async {
    final DataEnvelope<AirQualityForecast>? cached = cachedForecast(location);
    if (cached != null && cached.payload!.hours.isNotEmpty) {
      // The due gate inside refreshForecast makes this free inside the refresh interval.
      unawaited(refreshForecast(location));
      return cached;
    }
    return refreshForecast(location);
  }

  /// [refreshForecast] under the name the weather repository's callers use.
  Future<DataEnvelope<AirQualityForecast>> refreshLocation(GeoLocation location, {bool explicit = false}) =>
      refreshForecast(location, explicit: explicit);

  /// Fetches [location] from the provider, merging with retained hours of the same grid cell. A
  /// failed refresh returns the retained data with the reason.
  ///
  /// A refresh within [refreshInterval] of the last success makes no request. A failure waits before
  /// the next request, by why it failed: a transport failure (offline, timeout) the next of
  /// [CachedWeatherRepository.transportRetrySeconds], any other failure 2, 4, 8, 16 then 32 minutes.
  /// An [explicit] refresh (the user's Retry) skips a transport wait but never a provider-side
  /// backoff. Callers share one in-flight request per place either way.
  Future<DataEnvelope<AirQualityForecast>> refreshForecast(GeoLocation location, {bool explicit = false}) {
    final String id = CachedWeatherRepository.locationKey(location);
    if (_disposed || !_eligible(id)) {
      return Future<DataEnvelope<AirQualityForecast>>.value(const DataEnvelope<AirQualityForecast>.failed(
          FailureReason.unsupportedRequest,
          message: 'Air quality is not retained for this location.'));
    }
    final Future<DataEnvelope<AirQualityForecast>>? inFlight = _requests[id];
    if (inFlight != null) return inFlight;
    final DateTime? retry = _retryAfter[id];
    final FailureReason? lastFailure = _lastFailure[id];
    if (retry != null &&
        _now().toUtc().isBefore(retry) &&
        !(explicit && CachedWeatherRepository.isTransportFailure(lastFailure))) {
      return Future<DataEnvelope<AirQualityForecast>>.value(
          _fallback(location, lastFailure ?? FailureReason.providerUnavailable, 'Air quality refresh is backing off.'));
    }
    final DataEnvelope<AirQualityForecast>? cached = cachedForecast(location);
    if (cached != null && cached.payload!.hours.isNotEmpty && _isFresh(cached.provenance?.fetchedAt)) {
      return Future<DataEnvelope<AirQualityForecast>>.value(cached);
    }
    final Future<DataEnvelope<AirQualityForecast>> request = _fetch(location, id);
    _requests[id] = request;
    unawaited(request.whenComplete(() {
      if (identical(_requests[id], request)) _requests.remove(id);
    }));
    return request;
  }

  Future<DataEnvelope<AirQualityForecast>> _fetch(GeoLocation location, String id) async {
    final int epoch = _epochs[id] ?? 0;
    bool current() => _eligible(id) && epoch == (_epochs[id] ?? 0) && !_disposed;
    const DataEnvelope<AirQualityForecast> expired = DataEnvelope<AirQualityForecast>.failed(
        FailureReason.unsupportedRequest,
        message: 'Air quality selection expired.');
    try {
      final DataEnvelope<AirQualityForecast> result = await _inner.fetchForecast(location);
      if (!current()) return expired;
      final AirQualityForecast? incoming = result.payload;
      if (incoming == null) {
        final FailureReason reason = result.reason ?? FailureReason.providerUnavailable;
        _recordFailure(id, reason);
        return _fallback(location, reason, result.message);
      }
      final DateTime fetchedAt = _now().toUtc();
      final List<AirQualityHour> valid = _validHours(location, incoming.hours);
      if (valid.isEmpty) {
        _retryAfter[id] = fetchedAt.add(refreshInterval);
        _lastFailure[id] = FailureReason.malformedResponse;
        return _fallback(location, FailureReason.malformedResponse, 'No usable air-quality hours returned.');
      }
      // Hours from a different provider grid cell describe a different place: replace, never merge.
      final _Stored? previous = _read(location);
      final Map<int, AirQualityHour> merged = <int, AirQualityHour>{
        if (previous != null && previous.grid.id == incoming.grid.id)
          for (final AirQualityHour h in previous.hours) h.time.millisecondsSinceEpoch: h,
        for (final AirQualityHour h in valid) h.time.millisecondsSinceEpoch: h,
      };
      final _Stored stored = _Stored(
        hours: _withinWindow(location, merged.values.toList()),
        grid: incoming.grid,
        provider: result.provenance?.provider ?? AirQualityRepositoryImpl.providerId,
        model: result.provenance?.modelVersion ?? OpenMeteoAirQualityService.domain,
        fetchedAt: fetchedAt,
      );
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
      if (!persisted) {
        // WR-01: a cache that cannot be written would make every rebuild find nothing retained and
        // fetch again. Back off for the refresh interval and do not notify, so the failure costs one
        // request per interval, not a loop. The data stays usable in memory for this reply only.
        _retryAfter[id] = fetchedAt.add(refreshInterval);
        _lastFailure[id] = FailureReason.persistenceFailure;
        return _envelope(stored).copyWith(reason: FailureReason.persistenceFailure);
      }
      _failures.remove(id);
      _lastFailure.remove(id);
      _retryAfter.remove(id);
      _notify();
      final DataEnvelope<AirQualityForecast> fresh = cachedForecast(location) ?? _envelope(stored);
      // Validated data stays usable in memory, but must not claim offline retention.
      return fresh;
    } on Object {
      // Any throw from the source (even a programming error) is a provider failure here: the cache
      // must never take the app down, and the sky verdict never waits on it.
      if (!current()) return expired;
      _recordFailure(id, FailureReason.providerUnavailable);
      return _fallback(location, FailureReason.providerUnavailable, 'Air quality request failed.');
    }
  }

  /// Counts the failure and sets the wait. The count restarts when the failure class changes, so a
  /// provider-side answer after an outage starts at 2 minutes, not at a long one.
  void _recordFailure(String id, FailureReason reason) {
    final int attempts = CachedWeatherRepository.isTransportFailure(_lastFailure[id]) ==
            CachedWeatherRepository.isTransportFailure(reason)
        ? (_failures[id] ?? 0) + 1
        : 1;
    _failures[id] = attempts;
    _lastFailure[id] = reason;
    _retryAfter[id] = _now().toUtc().add(CachedWeatherRepository.retryWait(reason, attempts));
  }

  /// Keeps an hour when at least one field is valid, nulling an invalid field; drops hours outside
  /// the window and hours with nothing valid. A null is never replaced by zero.
  List<AirQualityHour> _validHours(GeoLocation location, List<AirQualityHour> hours) {
    final List<AirQualityHour> kept = <AirQualityHour>[];
    for (final AirQualityHour h in _withinWindow(location, hours)) {
      final int? aqi = h.usAqi != null && h.usAqi! >= 0 && h.usAqi! <= 500 ? h.usAqi : null;
      final double? aod = h.aod550 != null &&
              h.aod550!.isFinite &&
              h.aod550! >= 0 &&
              h.aod550! <= OpenMeteoAirQualityService.aodMax
          ? h.aod550
          : null;
      if (aqi == null && aod == null) continue;
      kept.add(AirQualityHour(time: h.time.toUtc(), usAqi: aqi, aod550: aod));
    }
    return kept;
  }

  DataEnvelope<AirQualityForecast> _fallback(GeoLocation location, FailureReason reason, String? message) {
    final DataEnvelope<AirQualityForecast>? cached = cachedForecast(location);
    return cached == null || cached.payload!.hours.isEmpty
        ? DataEnvelope<AirQualityForecast>.failed(reason, message: message)
        : cached.copyWith(reason: reason, message: message);
  }

  /// Prunes, then refreshes each retained place; a refresh inside its due interval is free.
  Future<void> refreshEligible() async {
    await prune();
    for (final GeoLocation location in eligibleLocations) {
      await refreshForecast(location);
    }
  }

  Future<void> _write(String id, _Stored stored) {
    final DateTime fetchedAt = stored.fetchedAt ?? _now().toUtc();
    return _cache.put(
      _key(id),
      WeatherCacheEntry(
        h3Index: id,
        date: fetchedAt,
        fetchedAt: fetchedAt,
        cacheKey: _key(id),
        // A null stays null in storage: zero would read as clean air.
        jsonData: jsonEncode(<String, dynamic>{
          'provider': stored.provider,
          'schema': _schema,
          'model': stored.model,
          'fetchedAt': stored.fetchedAt?.toUtc().toIso8601String(),
          'grid': <String, dynamic>{
            'lat': stored.grid.latitude,
            'lon': stored.grid.longitude,
            'elevation': stored.grid.elevationM,
          },
          'hours': stored.hours
              .map((AirQualityHour h) => <String, dynamic>{
                    'time': h.time.toUtc().toIso8601String(),
                    'aqi': h.usAqi,
                    'aod': h.aod550,
                  })
              .toList(),
        }),
      ),
    );
  }

  /// Throws [FormatException] or [TypeError] on any entry that is not exactly what [_write] stores;
  /// callers catch per entry.
  _Stored _decode(String json) {
    final Object? raw = jsonDecode(json);
    if (raw is! Map<String, dynamic>) throw const FormatException('Invalid air-quality cache entry');
    if (raw['schema'] != _schema) throw const FormatException('Unsupported air-quality cache schema');
    final Map<String, dynamic> grid = raw['grid'] as Map<String, dynamic>;
    final double lat = (grid['lat'] as num).toDouble();
    final double lon = (grid['lon'] as num).toDouble();
    final double? elevation = (grid['elevation'] as num?)?.toDouble();
    if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180 || (elevation != null && !elevation.isFinite)) {
      throw const FormatException('Invalid air-quality grid');
    }
    final List<AirQualityHour> hours = (raw['hours'] as List<dynamic>).map((dynamic item) {
      final Map<String, dynamic> h = item as Map<String, dynamic>;
      final Object? aqiRaw = h['aqi'];
      final Object? aodRaw = h['aod'];
      final int? aqi = aqiRaw == null ? null : aqiRaw as int;
      final double? aod = aodRaw == null ? null : (aodRaw as num).toDouble();
      if (aqi != null && (aqi < 0 || aqi > 500)) throw const FormatException('Invalid stored AQI');
      if (aod != null && (!aod.isFinite || aod < 0 || aod > OpenMeteoAirQualityService.aodMax)) {
        throw const FormatException('Invalid stored AOD');
      }
      if (aqi == null && aod == null) throw const FormatException('Stored hour has no value');
      return AirQualityHour(time: DateTime.parse(h['time'] as String).toUtc(), usAqi: aqi, aod550: aod);
    }).toList();
    return _Stored(
      hours: hours,
      grid: AirQualityGrid(latitude: lat, longitude: lon, elevationM: elevation),
      provider: raw['provider'] as String,
      model: raw['model'] as String,
      fetchedAt: DateTime.tryParse(raw['fetchedAt'] as String? ?? '')?.toUtc(),
    );
  }

  void _restore() {
    try {
      final WeatherCacheEntry? entry = _cache.get(_metadataKey);
      if (entry == null) return;
      final Map<String, dynamic> data = jsonDecode(entry.jsonData) as Map<String, dynamic>;
      final Map<String, dynamic>? selected = data['selected'] as Map<String, dynamic>?;
      if (selected == null) return;
      final double lat = (selected['lat'] as num).toDouble();
      final double lon = (selected['lon'] as num).toDouble();
      if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) return;
      _selectedLocation = GeoLocation(latitude: lat, longitude: lon);
    } on Object {
      _selectedLocation = null;
    }
  }

  Future<void> _saveMetadata() => _serial(() async {
        final DateTime now = _now().toUtc();
        final GeoLocation? selected = _selectedLocation;
        await _cache.put(
          _metadataKey,
          WeatherCacheEntry(
            h3Index: '',
            date: now,
            fetchedAt: now,
            cacheKey: _metadataKey,
            jsonData: jsonEncode(<String, dynamic>{
              'selected': selected == null
                  ? null
                  : <String, dynamic>{'lat': selected.latitude, 'lon': selected.longitude},
            }),
          ),
        );
      });

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  /// Stops notifying and discards every reply still in flight.
  void dispose() {
    _disposed = true;
    unawaited(_changes.close());
  }
}
