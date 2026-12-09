import 'package:hive_ce/hive.dart';

import '../../../core/data/data_envelope.dart';
import '../models/zone_cache_entry.dart';
import '../models/zone_data.dart';
import '../models/zone_unavailable.dart';
import '../services/remote_zone_service.dart';

/// Cache for the transitional legacy endpoint. An absent zone-table cell arrives
/// as an ordinary Zone 1 measurement (owner decision of 2026-11-07); failures are
/// reported with their own reason and are never relabelled as a dark sky.
class CachedZoneRepository {
  CachedZoneRepository({
    required RemoteZoneService remoteService,
    required Box<ZoneCacheEntry> cacheBox,
    DateTime Function()? now,
  }) : _remote = remoteService, _cache = cacheBox, _now = now ?? DateTime.now;

  final RemoteZoneService _remote;
  final Box<ZoneCacheEntry> _cache;
  final DateTime Function() _now;
  final Map<BigInt, Future<DataEnvelope<ZoneData>>> _inFlight = <BigInt, Future<DataEnvelope<ZoneData>>>{};
  int _generation = 0;

  static const String providerId = 'astr-zones-worker';

  /// The legacy endpoint has no published release; B3 replaces this with a
  /// versioned dataset identity.
  static const String legacyRelease = 'legacy-unversioned';
  static const int schemaVersion = 1;

  /// Zone for [h3Index] with availability and provenance. An absent cell is Zone 1
  /// like any measurement (cached and persisted the same way); a timeout, offline,
  /// rate limit, server error or malformed answer is a failed envelope with its
  /// reason, or the stale value when a compatible one exists; none of them yields Zone 1.
  /// Identical requests share one fetch.
  Future<DataEnvelope<ZoneData>> getZone(BigInt h3Index) {
    return _inFlight.putIfAbsent(h3Index, () async {
      try {
        return await _load(h3Index, _generation);
      } finally {
        _inFlight.remove(h3Index);
      }
    });
  }

  /// Adapter for callers that need a value or an exception.
  Future<ZoneData> getZoneData(BigInt h3Index) async {
    final DataEnvelope<ZoneData> result = await getZone(h3Index);
    return result.payload ?? (throw ZoneUnavailable(_zoneReason(result)));
  }

  static ZoneFailureReason _zoneReason(DataEnvelope<ZoneData> result) => switch (result.reason) {
        FailureReason.timeout => ZoneFailureReason.timeout,
        FailureReason.offline => ZoneFailureReason.offline,
        FailureReason.rateLimited => ZoneFailureReason.rateLimited,
        FailureReason.malformedResponse => ZoneFailureReason.invalidResponse,
        _ => ZoneFailureReason.unavailable,
      };

  static FailureReason _reason(ZoneFailureReason reason) => switch (reason) {
        ZoneFailureReason.timeout => FailureReason.timeout,
        ZoneFailureReason.offline => FailureReason.offline,
        ZoneFailureReason.rateLimited => FailureReason.rateLimited,
        ZoneFailureReason.invalidResponse => FailureReason.malformedResponse,
        ZoneFailureReason.outsideCoverage => FailureReason.unsupportedRequest,
        ZoneFailureReason.unavailable || ZoneFailureReason.cacheMiss ||
        ZoneFailureReason.releaseUnavailable || ZoneFailureReason.releaseCorrupt => FailureReason.providerUnavailable,
      };

  static Provenance _provenance(BigInt index, DateTime? fetchedAt) => Provenance(
        provider: providerId,
        schemaVersion: schemaVersion,
        release: legacyRelease,
        upstreamId: index.toRadixString(16),
        fetchedAt: fetchedAt,
      );

  ZoneData? _read(BigInt index) {
    try {
      final ZoneCacheEntry? entry = _cache.get('zone_explicit_v1_${index.toRadixString(16)}');
      if (entry == null || entry.h3Index != index.toRadixString(16)) return null;
      final DateTime now = _now().toUtc();
      if (entry.fetchedAt.isAfter(now)) return null;
      final ZoneData data = ZoneData(
        astrZone: entry.astrZone, radiance: entry.radiance, sqm: entry.sqm,
        fetchedAt: entry.fetchedAt,
        isStale: now.difference(entry.fetchedAt) >= const Duration(days: 365),
      );
      return data.isValid ? data : null;
    } on Object {
      // Unreadable storage or a corrupt entry is not retained data.
      return null;
    }
  }

  Future<DataEnvelope<ZoneData>> _load(BigInt index, int generation) async {
    final ZoneData? cached = _read(index);
    if (cached != null && !cached.isStale) {
      return DataEnvelope<ZoneData>(availability: Availability.available, payload: cached,
          provenance: _provenance(index, cached.fetchedAt));
    }
    final ZoneData remote;
    try {
      final ZoneData? fetched = await _remote.getZoneData(index);
      if (fetched == null) throw const ZoneUnavailable(ZoneFailureReason.unavailable);
      if (!fetched.isValid) throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      remote = fetched;
    } on Exception catch (error) {
      final ZoneFailureReason reason = error is ZoneUnavailable ? error.reason : ZoneFailureReason.unavailable;
      // A compatible older value may be shown, labelled stale; it is never relabelled fresh.
      if (cached != null) {
        return DataEnvelope<ZoneData>(availability: Availability.stale, payload: cached.copyWith(isStale: true),
            provenance: _provenance(index, cached.fetchedAt), reason: _reason(reason));
      }
      return DataEnvelope<ZoneData>.failed(_reason(reason));
    }
    final DateTime fetchedAt = _now().toUtc();
    final ZoneData data = remote.copyWith(fetchedAt: fetchedAt);
    final DataEnvelope<ZoneData> fresh = DataEnvelope<ZoneData>(availability: Availability.available,
        payload: data, provenance: _provenance(index, fetchedAt));
    if (generation != _generation) return fresh;
    try {
      await _cache.put('zone_explicit_v1_${index.toRadixString(16)}', ZoneCacheEntry(
        h3Index: index.toRadixString(16), astrZone: data.astrZone,
        radiance: data.radiance, sqm: data.sqm, fetchedAt: fetchedAt,
      ));
      // clearCache may have raced the asynchronous write.
      if (generation != _generation) await _cache.delete('zone_explicit_v1_${index.toRadixString(16)}');
    } on Object {
      return DataEnvelope<ZoneData>(availability: Availability.available,
          payload: data.copyWith(persistenceFailed: true), provenance: _provenance(index, fetchedAt),
          reason: FailureReason.persistenceFailure);
    }
    return fresh;
  }

  ZoneData getZoneDataSync(BigInt index) =>
      _read(index) ?? (throw const ZoneUnavailable(ZoneFailureReason.cacheMiss));

  Future<void> prefetchZones(List<BigInt> indices) async {
    for (final BigInt index in indices.toSet()) {
      // A prefetch miss is not a cached absence; nothing is stored for it.
      await getZone(index);
    }
  }

  Map<String, dynamic> getCacheStats() => <String, dynamic>{
    'totalEntries': _cache.length, 'keys': _cache.keys.take(10).toList(),
  };

  Future<void> clearCache() async {
    _generation++;
    await _cache.clear();
  }
}
