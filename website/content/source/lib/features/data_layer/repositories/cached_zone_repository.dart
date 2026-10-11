import 'package:hive_ce/hive.dart';

import '../models/zone_cache_entry.dart';
import '../models/zone_data.dart';
import '../models/zone_unavailable.dart';
import '../services/remote_zone_service.dart';

/// Cache for the transitional legacy endpoint; absence is never a sky measurement.
class CachedZoneRepository {
  CachedZoneRepository({
    required RemoteZoneService remoteService,
    required Box<ZoneCacheEntry> cacheBox,
    DateTime Function()? now,
  }) : _remote = remoteService, _cache = cacheBox, _now = now ?? DateTime.now;

  final RemoteZoneService _remote;
  final Box<ZoneCacheEntry> _cache;
  final DateTime Function() _now;
  final Map<BigInt, Future<ZoneData>> _inFlight = <BigInt, Future<ZoneData>>{};
  int _generation = 0;

  Future<ZoneData> getZoneData(BigInt h3Index) {
    return _inFlight.putIfAbsent(h3Index, () async {
      try {
        return await _load(h3Index, _generation);
      } finally {
        _inFlight.remove(h3Index);
      }
    });
  }

  ZoneData? _read(BigInt index) {
    try {
      final ZoneCacheEntry? entry = _cache.get('zone_explicit_v1_${index.toRadixString(16)}');
      if (entry == null || entry.h3Index != index.toRadixString(16)) return null;
      final DateTime now = _now().toUtc();
      if (entry.fetchedAt.isAfter(now)) return null;
      final ZoneData data = ZoneData(
        astrZone: entry.astrZone, ratio: entry.ratio, sqm: entry.sqm,
        fetchedAt: entry.fetchedAt,
        isStale: now.difference(entry.fetchedAt) >= const Duration(days: 365),
      );
      return data.isValid ? data : null;
    } on Exception {
      return null;
    }
  }

  Future<ZoneData> _load(BigInt index, int generation) async {
    final ZoneData? cached = _read(index);
    if (cached != null && !cached.isStale) return cached;
    ZoneData? remote;
    try {
      remote = await _remote.getZoneData(index);
      if (remote == null) throw const ZoneUnavailable(ZoneFailureReason.unavailable);
      if (!remote.isValid) throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
    } on ZoneUnavailable {
      if (cached != null) return cached.copyWith(isStale: true);
      rethrow;
    }
    final DateTime fetchedAt = _now().toUtc();
    final ZoneData data = remote.copyWith(fetchedAt: fetchedAt);
    if (generation != _generation) return data;
    try {
      await _cache.put('zone_explicit_v1_${index.toRadixString(16)}', ZoneCacheEntry(
        h3Index: index.toRadixString(16), astrZone: data.astrZone,
        ratio: data.ratio, sqm: data.sqm, fetchedAt: fetchedAt,
      ));
      // clearCache may have raced the asynchronous write.
      if (generation != _generation) await _cache.delete('zone_explicit_v1_${index.toRadixString(16)}');
    } on Exception {
      return data.copyWith(persistenceFailed: true);
    }
    return data;
  }

  ZoneData getZoneDataSync(BigInt index) =>
      _read(index) ?? (throw const ZoneUnavailable(ZoneFailureReason.cacheMiss));

  Future<void> prefetchZones(List<BigInt> indices) async {
    for (final BigInt index in indices.toSet()) {
      try {
        await getZoneData(index);
      } on ZoneUnavailable {
        // A prefetch miss is not a cached absence.
      }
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
