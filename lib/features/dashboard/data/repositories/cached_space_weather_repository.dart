import 'dart:async';
import 'dart:convert';

import 'package:hive_ce/hive.dart';

import '../../../../core/data/data_envelope.dart';
import '../../domain/entities/space_weather.dart';
import '../../domain/repositories/i_space_weather_source.dart';
import '../datasources/noaa_space_weather_service.dart';
import '../models/weather_cache_entry.dart';
import 'cached_weather_repository.dart';
import 'space_weather_repository_impl.dart';

/// The 30 day flux series with the identity and time of the fetch that produced it.
class _Stored {
  const _Stored({
    required this.series,
    required this.provider,
    required this.model,
    required this.fetchedAt,
  });

  final SolarFlux30Day series;
  final String provider;
  final String model;
  final DateTime? fetchedAt;
}

/// The Kp forecast with the identity and time of the fetch that produced it.
class _StoredKp {
  const _StoredKp({
    required this.forecast,
    required this.provider,
    required this.model,
    required this.fetchedAt,
  });

  final KpForecast forecast;
  final String provider;
  final String model;
  final DateTime? fetchedAt;
}

/// Owns the global space-weather cache: the NOAA 10.7 cm solar flux and the NOAA planetary Kp
/// forecast, each under its own key with its own epoch, in-flight request and backoff.
///
/// A sibling of [CachedWeatherRepository] and the air-quality cache, deliberately not a refactor of
/// either: the structure (one in-flight request per product, epoch-checked writes, serialised writes,
/// backoff by failure class) is copied and the weather backoff helpers are called directly. Unlike
/// those, the data is global: one entry per product under a fixed key, with no place, no eligibility
/// and no weather window.
///
/// Missing never reads as a measurement (D-22, D-33): a value past [fluxMaxAge] is reported stale and
/// is not returned by [usableSolarFlux], so the provider falls back to the bundled table; a failed,
/// rejected or late reply never replaces the previous good value and never writes zero.
///
/// The Kp forecast differs deliberately from the air-quality cache (D-33): a forecast at or past
/// [kpMaxAge] is not labelled stale and returned, it is unusable, and [getKpForecast] reports no
/// payload for it. Space weather that is missing, too old or not covering the hour is never shown
/// as a last-known value, as zero or as "no aurora".
class CachedSpaceWeatherRepository {
  /// Creates the cache over [inner] and the box [cacheBox]. [now] is injectable for a fixed clock.
  ///
  /// The box is read lazily and never throws into the caller: an unreadable or corrupt entry is read
  /// as absent. Without a box, the source is unavailable and both inputs use their ordinary fallbacks.
  CachedSpaceWeatherRepository({
    required ISpaceWeatherSource inner,
    required Box<WeatherCacheEntry>? cacheBox,
    DateTime Function()? now,
  })  : _inner = inner,
        _cache = cacheBox,
        _now = now ?? DateTime.now,
        persistenceFailed = cacheBox == null;

  /// How long after a successful flux fetch a refresh is due. A proposal for owner review (RESEARCH
  /// D-22): the 30 day mean moves slowly, so a day keeps it current without over-fetching.
  /// Reversible: this one constant.
  static const Duration fluxRefreshInterval = Duration(hours: 24);

  /// Age at which a cached 30 day flux stops being used and the bundled table takes over. A proposal
  /// for owner review (RESEARCH D-22): a month-old trailing mean no longer describes the current
  /// month. Reversible: this one constant.
  static const Duration fluxMaxAge = Duration(days: 30);

  /// The fixed key of the 30 day flux entry. Global, never per place.
  static const String fluxKey = 'flux_30_day';

  /// How long after a successful Kp fetch a refresh is due. A proposal for owner review (RESEARCH
  /// A9): NOAA republishes the forecast file on a cadence of about an hour, so an hour keeps it
  /// current without over-fetching. Reversible: this one constant.
  static const Duration kpRefreshInterval = Duration(minutes: 60);

  /// Age at which a cached Kp forecast is unusable: it is never shown as a last-known value (D-33).
  /// A proposal for owner review (RESEARCH A9): past two missed three-hour bins a forecast no longer
  /// describes the sky. Reversible: this one constant.
  static const Duration kpMaxAge = Duration(hours: 6);

  /// The fixed key of the planetary Kp forecast entry. Global, never per place.
  static const String kpKey = 'kp_forecast';

  /// The schema number recorded in every stored entry. An entry of any other schema is dropped.
  static const int _schema = 1;

  /// The `h3Index` field of every stored entry: the data belongs to no place.
  static const String _globalIndex = 'global';

  final ISpaceWeatherSource _inner;
  final Box<WeatherCacheEntry>? _cache;
  final DateTime Function() _now;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final Map<String, Future<DataEnvelope<SolarFlux30Day>>> _requests =
      <String, Future<DataEnvelope<SolarFlux30Day>>>{};
  final Map<String, Future<DataEnvelope<KpForecast>>> _kpRequests =
      <String, Future<DataEnvelope<KpForecast>>>{};
  final Map<String, int> _epochs = <String, int>{};
  final Map<String, DateTime> _retryAfter = <String, DateTime>{};
  final Map<String, int> _failures = <String, int>{};

  /// The reason of the last failed fetch per product, kept while a failure's wait runs so a refresh
  /// inside it reports why instead of a generic backoff.
  final Map<String, FailureReason> _lastFailure = <String, FailureReason>{};
  Future<void> _writes = Future<void>.value();
  bool _disposed = false;

  /// True when the box could not open or a write to it failed.
  bool persistenceFailed;

  /// Emits after every successful refresh; the provider layer listens to re-read the cache.
  Stream<void> get changes => _changes.stream;

  Future<void> _serial(Future<void> Function() action) {
    final Future<void> next = _writes.then((_) => action());
    return _writes = next.catchError((Object error) {
      persistenceFailed = true;
    });
  }

  /// Whether the last success is recent enough that no request is due yet.
  bool _isFresh(DateTime? fetchedAt) {
    if (fetchedAt == null) return false;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return !age.isNegative && age < fluxRefreshInterval;
  }

  /// A missing, future or old fetch time cannot prove the value is current.
  bool _isUsable(DateTime? fetchedAt) {
    if (fetchedAt == null) return false;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return !age.isNegative && age < fluxMaxAge;
  }

  /// The cached 30 day series, only while it is within [fluxMaxAge]; null otherwise. This is what
  /// the flux input resolver receives as its live value, so an old value can never feed the model.
  SolarFlux30Day? usableSolarFlux() => usableSolarFluxEnvelope()?.payload;

  /// The same usable series paired with the age metadata for its next expiry.
  DataEnvelope<SolarFlux30Day>? usableSolarFluxEnvelope() {
    final _Stored? stored = _read();
    if (stored == null || !_isUsable(stored.fetchedAt)) return null;
    return _envelope(stored);
  }

  DataEnvelope<SolarFlux30Day> _envelope(_Stored stored) => DataEnvelope<SolarFlux30Day>(
        availability: _isUsable(stored.fetchedAt) ? Availability.available : Availability.stale,
        payload: stored.series,
        provenance: Provenance(
          provider: stored.provider,
          schemaVersion: _schema,
          upstreamId: stored.series.id,
          modelVersion: stored.model,
          fetchedAt: stored.fetchedAt,
          coveredFrom: stored.series.days.first.time,
          coveredUntil: stored.series.days.last.time,
        ),
      );

  DataEnvelope<SolarFlux30Day>? _cachedFlux() {
    final _Stored? stored = _read();
    return stored == null ? null : _envelope(stored);
  }

  _Stored? _read() {
    final WeatherCacheEntry? entry;
    try {
      entry = _cache?.get(fluxKey);
    } on Object {
      // Unreadable storage: treat as not retained and reacquire.
      return null;
    }
    if (entry == null) return null;
    try {
      return _decode(entry.jsonData);
    } on Object {
      // A corrupt or other-schema entry is deleted on its own; the data is re-fetchable.
      unawaited(_serial(() => _cache!.delete(fluxKey)));
      return null;
    }
  }

  /// The cached flux when it exists, refreshing in the background when it is due; otherwise waits for
  /// the provider.
  ///
  /// A value past [fluxMaxAge] is returned with [Availability.stale] (and is not
  /// [usableSolarFlux]), still kept until a replacement succeeds.
  Future<DataEnvelope<SolarFlux30Day>> getSolarFlux() async {
    final DataEnvelope<SolarFlux30Day>? cached = _cachedFlux();
    if (cached != null) {
      // The due gate inside refreshSolarFlux makes this free inside the refresh interval.
      unawaited(refreshSolarFlux());
      return cached;
    }
    return refreshSolarFlux();
  }

  /// Refreshes the flux when it is due, never throwing: any failure is already a failed envelope.
  Future<void> refreshDue() async {
    try {
      await refreshSolarFlux();
    } on Object {
      // A refresh that cannot even start is not worth taking the foreground tick down.
    }
  }

  /// Fetches the 30 day flux from the provider. A failed refresh returns the retained value with the
  /// reason, and a refresh that finds nothing retained returns a failed envelope.
  ///
  /// A refresh within [fluxRefreshInterval] of the last success makes no request. A failure waits
  /// before the next request, by why it failed: a transport failure (offline, timeout) the next of
  /// [CachedWeatherRepository.transportRetrySeconds], any other failure 2, 4, 8, 16 then 32 minutes.
  /// An [explicit] refresh (the user's Retry) skips a transport wait but never a provider-side
  /// backoff. Callers share one in-flight request either way.
  Future<DataEnvelope<SolarFlux30Day>> refreshSolarFlux({bool explicit = false}) {
    if (_disposed) return Future<DataEnvelope<SolarFlux30Day>>.value(_expired);
    if (_cache == null) {
      return Future<DataEnvelope<SolarFlux30Day>>.value(
        const DataEnvelope<SolarFlux30Day>.failed(FailureReason.persistenceFailure),
      );
    }
    final Future<DataEnvelope<SolarFlux30Day>>? inFlight = _requests[fluxKey];
    if (inFlight != null) return inFlight;
    final DateTime? retry = _retryAfter[fluxKey];
    final FailureReason? lastFailure = _lastFailure[fluxKey];
    if (retry != null &&
        _now().toUtc().isBefore(retry) &&
        !(explicit && CachedWeatherRepository.isTransportFailure(lastFailure))) {
      return Future<DataEnvelope<SolarFlux30Day>>.value(
          _fallback(lastFailure ?? FailureReason.providerUnavailable, 'Solar flux refresh is backing off.'));
    }
    final DataEnvelope<SolarFlux30Day>? cached = _cachedFlux();
    if (cached != null && _isFresh(cached.provenance?.fetchedAt)) {
      return Future<DataEnvelope<SolarFlux30Day>>.value(cached);
    }
    final Future<DataEnvelope<SolarFlux30Day>> request = _fetchFlux();
    _requests[fluxKey] = request;
    unawaited(request.whenComplete(() {
      if (identical(_requests[fluxKey], request)) _requests.remove(fluxKey);
    }));
    return request;
  }

  static const DataEnvelope<SolarFlux30Day> _expired = DataEnvelope<SolarFlux30Day>.failed(
    FailureReason.unsupportedRequest,
    message: 'Solar flux request expired.',
  );

  Future<DataEnvelope<SolarFlux30Day>> _fetchFlux() async {
    final int epoch = _epochs[fluxKey] ?? 0;
    bool current() => epoch == (_epochs[fluxKey] ?? 0) && !_disposed;
    try {
      final DataEnvelope<SolarFlux30Day> result = await _inner.fetchSolarFlux30Day();
      if (!current()) return _expired;
      final SolarFlux30Day? incoming = result.payload;
      if (incoming == null) {
        final FailureReason reason = result.reason ?? FailureReason.providerUnavailable;
        _recordFailure(fluxKey, reason);
        return _fallback(reason, result.message);
      }
      try {
        _checkSeries(incoming.days);
      } on FormatException catch (error) {
        // A rejected payload is never written and never replaces the previous good value.
        _recordFailure(fluxKey, FailureReason.malformedResponse);
        return _fallback(FailureReason.malformedResponse, error.message);
      }
      final DateTime fetchedAt = _now().toUtc();
      final _Stored stored = _Stored(
        series: incoming,
        provider: result.provenance?.provider ?? SpaceWeatherRepositoryImpl.providerId,
        model: result.provenance?.modelVersion ?? SpaceWeatherRepositoryImpl.model,
        fetchedAt: fetchedAt,
      );
      bool persisted = true;
      await _serial(() async {
        if (!current()) return;
        try {
          await _write(stored);
        } on Object {
          persisted = false;
          rethrow;
        }
      });
      if (!current()) return _expired;
      if (!persisted) {
        // A cache that cannot be written would make every rebuild find nothing retained and fetch
        // again. Count the failure and wait, and do not notify, so the failure costs one request per
        // wait, not a loop. The previous good value stays in place.
        _recordFailure(fluxKey, FailureReason.persistenceFailure);
        return _fallback(FailureReason.persistenceFailure, 'Solar flux cache could not be written.');
      }
      _failures.remove(fluxKey);
      _lastFailure.remove(fluxKey);
      _retryAfter.remove(fluxKey);
      _notify();
      return _cachedFlux() ?? _envelope(stored);
    } on Object {
      // Any throw from the source (even a programming error) is a provider failure here: the cache
      // must never take the app down, and the sky verdict never waits on it.
      if (!current()) return _expired;
      _recordFailure(fluxKey, FailureReason.providerUnavailable);
      return _fallback(FailureReason.providerUnavailable, 'Solar flux request failed.');
    }
  }

  /// Counts the failure and sets the wait. The count restarts when the failure class changes, so a
  /// provider-side answer after an outage starts at 2 minutes, not at a long one.
  void _recordFailure(String key, FailureReason reason) {
    final int attempts = CachedWeatherRepository.isTransportFailure(_lastFailure[key]) ==
            CachedWeatherRepository.isTransportFailure(reason)
        ? (_failures[key] ?? 0) + 1
        : 1;
    _failures[key] = attempts;
    _lastFailure[key] = reason;
    _retryAfter[key] = _now().toUtc().add(CachedWeatherRepository.retryWait(reason, attempts));
  }

  DataEnvelope<SolarFlux30Day> _fallback(FailureReason reason, String? message) {
    final DataEnvelope<SolarFlux30Day>? cached = _cachedFlux();
    return cached == null
        ? DataEnvelope<SolarFlux30Day>.failed(reason, message: message)
        : cached.copyWith(reason: reason, message: message);
  }

  /// Throws [FormatException] unless [days] is a series the datasource would have accepted: the
  /// right length, finite values in the verified range and strictly ascending times. Applied to
  /// every payload before it is written and to every entry before it is read, so a poisoned or
  /// other-version entry can never reach the airglow term.
  static void _checkSeries(List<SolarFluxDay> days) {
    if (days.length < NoaaSpaceWeatherService.minDays || days.length > NoaaSpaceWeatherService.maxDays) {
      throw FormatException('Solar flux series has ${days.length} days');
    }
    DateTime? previous;
    for (final SolarFluxDay day in days) {
      if (!day.sfu.isFinite || day.sfu < NoaaSpaceWeatherService.fluxMin || day.sfu > NoaaSpaceWeatherService.fluxMax) {
        throw const FormatException('Solar flux value is outside the verified range');
      }
      if (previous != null && !day.time.isAfter(previous)) {
        throw const FormatException('Solar flux times are not strictly increasing');
      }
      previous = day.time;
    }
  }

  Future<void> _write(_Stored stored) {
    final DateTime fetchedAt = stored.fetchedAt ?? _now().toUtc();
    return _cache!.put(
      fluxKey,
      WeatherCacheEntry(
        h3Index: _globalIndex,
        date: DateTime.utc(fetchedAt.year, fetchedAt.month, fetchedAt.day),
        fetchedAt: fetchedAt,
        cacheKey: fluxKey,
        jsonData: jsonEncode(<String, dynamic>{
          'provider': stored.provider,
          'schema': _schema,
          'model': stored.model,
          'fetchedAt': stored.fetchedAt?.toUtc().toIso8601String(),
          'days': stored.series.days
              .map((SolarFluxDay d) => <String, dynamic>{'time': d.time.toUtc().toIso8601String(), 'sfu': d.sfu})
              .toList(),
        }),
      ),
    );
  }

  /// Throws [FormatException] or [TypeError] on any entry that is not exactly what [_write] stores;
  /// the caller catches per entry.
  _Stored _decode(String json) {
    final Object? raw = jsonDecode(json);
    if (raw is! Map<String, dynamic>) throw const FormatException('Invalid space-weather cache entry');
    if (raw['schema'] != _schema) throw const FormatException('Unsupported space-weather cache schema');
    final List<SolarFluxDay> days = (raw['days'] as List<dynamic>).map((dynamic item) {
      final Map<String, dynamic> d = item as Map<String, dynamic>;
      return SolarFluxDay(time: DateTime.parse(d['time'] as String).toUtc(), sfu: (d['sfu'] as num).toDouble());
    }).toList();
    _checkSeries(days);
    return _Stored(
      series: SolarFlux30Day(days),
      provider: raw['provider'] as String,
      model: raw['model'] as String,
      fetchedAt: DateTime.tryParse(raw['fetchedAt'] as String? ?? '')?.toUtc(),
    );
  }

  // --- Planetary Kp forecast (AUR-02, D-25, D-33) -------------------------------------------------

  /// Whether the last Kp success is recent enough that no request is due yet.
  bool _isKpFresh(DateTime? fetchedAt) {
    if (fetchedAt == null) return false;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return !age.isNegative && age < kpRefreshInterval;
  }

  /// A missing, future or old fetch time cannot prove the forecast is current.
  bool _isKpUsable(DateTime? fetchedAt) {
    if (fetchedAt == null) return false;
    final Duration age = _now().toUtc().difference(fetchedAt);
    return !age.isNegative && age < kpMaxAge;
  }

  /// The cached Kp forecast, only while it is younger than [kpMaxAge]; null otherwise. An old
  /// forecast is never returned as a last-known value (D-33). Whether it covers the selected hour is
  /// the caller's question, answered by [KpForecast.binFor].
  KpForecast? usableKpForecast() {
    final _StoredKp? stored = _readKp();
    if (stored == null || !_isKpUsable(stored.fetchedAt)) return null;
    return stored.forecast;
  }

  DataEnvelope<KpForecast> _kpEnvelope(_StoredKp stored) => DataEnvelope<KpForecast>(
        availability: Availability.available,
        payload: stored.forecast,
        provenance: Provenance(
          provider: stored.provider,
          schemaVersion: _schema,
          upstreamId: KpForecast.productId,
          modelVersion: stored.model,
          fetchedAt: stored.fetchedAt,
          coveredFrom: stored.forecast.coveredFrom,
          coveredUntil: stored.forecast.coveredUntil,
        ),
      );

  /// The usable cached forecast as an envelope, or null when none is retained or it is too old.
  DataEnvelope<KpForecast>? _cachedKp() {
    final _StoredKp? stored = _readKp();
    return stored == null || !_isKpUsable(stored.fetchedAt) ? null : _kpEnvelope(stored);
  }

  _StoredKp? _readKp() {
    final WeatherCacheEntry? entry;
    try {
      entry = _cache?.get(kpKey);
    } on Object {
      // Unreadable storage: treat as not retained and reacquire.
      return null;
    }
    if (entry == null) return null;
    try {
      return _decodeKp(entry.jsonData);
    } on Object {
      // A corrupt or other-schema entry is deleted on its own; the data is re-fetchable.
      unawaited(_serial(() => _cache!.delete(kpKey)));
      return null;
    }
  }

  /// The Kp forecast when a usable one is cached, refreshing in the background when it is due;
  /// otherwise waits for the provider. A forecast at or past [kpMaxAge] has no payload here: the
  /// result carries the reason the refresh failed, never the old forecast.
  Future<DataEnvelope<KpForecast>> getKpForecast() async {
    final DataEnvelope<KpForecast>? cached = _cachedKp();
    if (cached != null) {
      // The due gate inside refreshKpForecast makes this free inside the refresh interval.
      unawaited(refreshKpForecast());
      return cached;
    }
    return refreshKpForecast();
  }

  /// Refreshes the Kp forecast when it is due, never throwing and never requesting flux. Only the
  /// aurora provider and the foreground tick may call this, and only after the place has passed the
  /// eligibility check (D-40): [refreshDue] never requests Kp.
  Future<void> refreshKpDue() async {
    try {
      await refreshKpForecast();
    } on Object {
      // A refresh that cannot even start is not worth taking the foreground tick down.
    }
  }

  /// Fetches the Kp forecast from the provider. A failed refresh returns the retained forecast with
  /// the reason while it is still usable, and a failed envelope without payload otherwise.
  ///
  /// A refresh within [kpRefreshInterval] of the last success makes no request. Failure waits and
  /// the [explicit] Retry rule are those of [refreshSolarFlux], kept per product. Callers share one
  /// in-flight request either way.
  Future<DataEnvelope<KpForecast>> refreshKpForecast({bool explicit = false}) {
    if (_disposed) return Future<DataEnvelope<KpForecast>>.value(_kpExpired);
    if (_cache == null) {
      return Future<DataEnvelope<KpForecast>>.value(
        const DataEnvelope<KpForecast>.failed(FailureReason.persistenceFailure),
      );
    }
    final Future<DataEnvelope<KpForecast>>? inFlight = _kpRequests[kpKey];
    if (inFlight != null) return inFlight;
    final DateTime? retry = _retryAfter[kpKey];
    final FailureReason? lastFailure = _lastFailure[kpKey];
    if (retry != null &&
        _now().toUtc().isBefore(retry) &&
        !(explicit && CachedWeatherRepository.isTransportFailure(lastFailure))) {
      return Future<DataEnvelope<KpForecast>>.value(
          _kpFallback(lastFailure ?? FailureReason.providerUnavailable, 'Kp forecast refresh is backing off.'));
    }
    final DataEnvelope<KpForecast>? cached = _cachedKp();
    if (cached != null && _isKpFresh(cached.provenance?.fetchedAt)) {
      return Future<DataEnvelope<KpForecast>>.value(cached);
    }
    final Future<DataEnvelope<KpForecast>> request = _fetchKp();
    _kpRequests[kpKey] = request;
    unawaited(request.whenComplete(() {
      if (identical(_kpRequests[kpKey], request)) _kpRequests.remove(kpKey);
    }));
    return request;
  }

  static const DataEnvelope<KpForecast> _kpExpired = DataEnvelope<KpForecast>.failed(
    FailureReason.unsupportedRequest,
    message: 'Kp forecast request expired.',
  );

  Future<DataEnvelope<KpForecast>> _fetchKp() async {
    final int epoch = _epochs[kpKey] ?? 0;
    bool current() => epoch == (_epochs[kpKey] ?? 0) && !_disposed;
    try {
      final DataEnvelope<KpForecast> result = await _inner.fetchKpForecast();
      if (!current()) return _kpExpired;
      final KpForecast? incoming = result.payload;
      if (incoming == null) {
        final FailureReason reason = result.reason ?? FailureReason.providerUnavailable;
        _recordFailure(kpKey, reason);
        return _kpFallback(reason, result.message);
      }
      try {
        _checkForecast(incoming);
      } on FormatException catch (error) {
        // A rejected payload is never written and never replaces the previous good forecast.
        _recordFailure(kpKey, FailureReason.malformedResponse);
        return _kpFallback(FailureReason.malformedResponse, error.message);
      }
      final DateTime fetchedAt = _now().toUtc();
      final _StoredKp stored = _StoredKp(
        forecast: incoming,
        provider: result.provenance?.provider ?? SpaceWeatherRepositoryImpl.providerId,
        model: result.provenance?.modelVersion ?? SpaceWeatherRepositoryImpl.kpModel,
        fetchedAt: fetchedAt,
      );
      bool persisted = true;
      await _serial(() async {
        if (!current()) return;
        try {
          await _writeKp(stored);
        } on Object {
          persisted = false;
          rethrow;
        }
      });
      if (!current()) return _kpExpired;
      if (!persisted) {
        // As for flux: count the failure and wait, do not notify, keep the previous good forecast.
        _recordFailure(kpKey, FailureReason.persistenceFailure);
        return _kpFallback(FailureReason.persistenceFailure, 'Kp forecast cache could not be written.');
      }
      _failures.remove(kpKey);
      _lastFailure.remove(kpKey);
      _retryAfter.remove(kpKey);
      _notify();
      return _cachedKp() ?? _kpEnvelope(stored);
    } on Object {
      // Any throw from the source (even a programming error) is a provider failure here: the cache
      // must never take the app down.
      if (!current()) return _kpExpired;
      _recordFailure(kpKey, FailureReason.providerUnavailable);
      return _kpFallback(FailureReason.providerUnavailable, 'Kp forecast request failed.');
    }
  }

  /// The retained forecast with [reason] while it is usable; a failed envelope with no payload when
  /// none is retained or the retained one is too old (D-33).
  DataEnvelope<KpForecast> _kpFallback(FailureReason reason, String? message) {
    final DataEnvelope<KpForecast>? cached = _cachedKp();
    return cached == null
        ? DataEnvelope<KpForecast>.failed(reason, message: message)
        : cached.copyWith(reason: reason, message: message);
  }

  /// Throws [FormatException] unless [forecast] is one the datasource would have accepted: the
  /// right number of bins (the bins themselves are validated by [KpForecast]). Applied to every
  /// payload before it is written and to every entry before it is read.
  static void _checkForecast(KpForecast forecast) {
    if (forecast.bins.length < NoaaSpaceWeatherService.minKpRows ||
        forecast.bins.length > NoaaSpaceWeatherService.maxKpRows) {
      throw FormatException('Kp forecast has ${forecast.bins.length} bins');
    }
  }

  Future<void> _writeKp(_StoredKp stored) {
    final DateTime fetchedAt = stored.fetchedAt ?? _now().toUtc();
    return _cache!.put(
      kpKey,
      WeatherCacheEntry(
        h3Index: _globalIndex,
        date: DateTime.utc(fetchedAt.year, fetchedAt.month, fetchedAt.day),
        fetchedAt: fetchedAt,
        cacheKey: kpKey,
        jsonData: jsonEncode(<String, dynamic>{
          'provider': stored.provider,
          'schema': _schema,
          'model': stored.model,
          'fetchedAt': stored.fetchedAt?.toUtc().toIso8601String(),
          'bins': stored.forecast.bins
              .map((KpBin b) => <String, dynamic>{
                    'time': b.start.toUtc().toIso8601String(),
                    'kp': b.kp,
                    'status': b.status.name,
                  })
              .toList(),
        }),
      ),
    );
  }

  /// Throws on any entry that is not exactly what [_writeKp] stores; the caller catches per entry.
  _StoredKp _decodeKp(String json) {
    final Object? raw = jsonDecode(json);
    if (raw is! Map<String, dynamic>) throw const FormatException('Invalid space-weather cache entry');
    if (raw['schema'] != _schema) throw const FormatException('Unsupported space-weather cache schema');
    final KpForecast forecast = KpForecast((raw['bins'] as List<dynamic>).map((dynamic item) {
      final Map<String, dynamic> b = item as Map<String, dynamic>;
      return KpBin(
        start: DateTime.parse(b['time'] as String).toUtc(),
        kp: (b['kp'] as num).toDouble(),
        status: KpStatus.values.byName(b['status'] as String),
      );
    }).toList());
    _checkForecast(forecast);
    return _StoredKp(
      forecast: forecast,
      provider: raw['provider'] as String,
      model: raw['model'] as String,
      fetchedAt: DateTime.tryParse(raw['fetchedAt'] as String? ?? '')?.toUtc(),
    );
  }

  /// Discards everything: bumps the epoch so a reply still in flight is dropped, forgets the backoff
  /// and deletes the stored value. For a data reset; the cache is usable again straight after.
  Future<void> reset() async {
    for (final String key in <String>{..._epochs.keys, ..._requests.keys, ..._kpRequests.keys, fluxKey, kpKey}) {
      _epochs[key] = (_epochs[key] ?? 0) + 1;
    }
    _requests.clear();
    _kpRequests.clear();
    _retryAfter.clear();
    _failures.clear();
    _lastFailure.clear();
    final Box<WeatherCacheEntry>? cache = _cache;
    if (cache == null) return;
    await _serial(() => cache.delete(fluxKey));
    await _serial(() => cache.delete(kpKey));
  }

  void _notify() {
    if (!_disposed) _changes.add(null);
  }

  /// Stops notifying and discards every reply still in flight.
  void dispose() {
    _disposed = true;
    unawaited(_changes.close());
  }
}
