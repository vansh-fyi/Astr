import 'dart:async';

import 'package:hive_ce/hive.dart';

import '../../../core/data/data_envelope.dart';
import '../models/zone_cache_entry.dart';
import '../models/zone_data.dart';
import '../models/zone_release.dart';
import '../models/zone_unavailable.dart';
import '../services/remote_zone_service.dart';

/// Stores each lookup under the release that produced it.
class CachedZoneRepository {
  CachedZoneRepository({
    required RemoteZoneService remoteService,
    required Box<ZoneCacheEntry> cacheBox,
    required Box<String> prefsBox,
    DateTime Function()? now,
  })  : _remote = remoteService,
        _cache = cacheBox,
        _prefs = prefsBox,
        _now = now ?? DateTime.now,
        _active = prefsBox.get(activeReleaseKey),
        _previous = prefsBox.get(previousReleaseKey);

  static const String providerId = 'astr-zones-worker';
  static const String legacyRelease = 'legacy-unversioned';
  static const String legacyKeyPrefix = 'zone_explicit_v1_';
  static const String activeReleaseKey = 'zone_active_release';
  static const String previousReleaseKey = 'zone_previous_release';
  static const int pruneBatch = 500;

  // Initial provider-side retry interval in runtime-contracts.md.
  static const Duration rediscoveryBackoff = Duration(minutes: 2);
  static const Duration _cacheLifetime = Duration(days: 365);
  static const Duration _discoveryInterval = Duration(days: 1);
  static const ZoneRelease _legacyIdentity = ZoneRelease(
    id: legacyRelease,
    schemaVersion: 1,
    modelVersion: ZoneRelease.legacyThresholds,
  );

  final RemoteZoneService _remote;
  final Box<ZoneCacheEntry> _cache;
  final Box<String> _prefs;
  final DateTime Function() _now;
  final Map<(int, BigInt), Future<DataEnvelope<ZoneData>>> _inFlight =
      <(int, BigInt), Future<DataEnvelope<ZoneData>>>{};
  Future<void> _writes = Future<void>.value();
  String? _active;
  String? _previous;
  DateTime? _lastDiscovery;
  DateTime? _rediscoveryAfter;
  Future<void>? _discoveryInFlight;
  int _generation = 0;

  static String _key(String release, String hex) => 'zone_${release}_$hex';

  Future<T> _serialize<T>(Future<T> Function() action) {
    final Future<T> next = _writes.then((_) => action());
    _writes = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<DataEnvelope<ZoneData>> getZone(BigInt h3Index) {
    final (int, BigInt) request = (_generation, h3Index);
    return _inFlight.putIfAbsent(request, () async {
      try {
        return await _load(h3Index, request.$1);
      } finally {
        unawaited(_inFlight.remove(request));
      }
    });
  }

  Future<ZoneData> getZoneData(BigInt h3Index) async {
    final DataEnvelope<ZoneData> result = await getZone(h3Index);
    return result.payload ?? (throw ZoneUnavailable(_zoneReason(result)));
  }

  static ZoneFailureReason _zoneReason(DataEnvelope<ZoneData> result) {
    if (result.availability == Availability.missingCoverage) {
      return ZoneFailureReason.outsideCoverage;
    }
    return switch (result.reason) {
      FailureReason.timeout => ZoneFailureReason.timeout,
      FailureReason.offline => ZoneFailureReason.offline,
      FailureReason.rateLimited => ZoneFailureReason.rateLimited,
      FailureReason.malformedResponse => ZoneFailureReason.invalidResponse,
      _ => ZoneFailureReason.unavailable,
    };
  }

  static FailureReason _reason(ZoneFailureReason reason) => switch (reason) {
        ZoneFailureReason.timeout => FailureReason.timeout,
        ZoneFailureReason.offline => FailureReason.offline,
        ZoneFailureReason.rateLimited => FailureReason.rateLimited,
        ZoneFailureReason.invalidResponse => FailureReason.malformedResponse,
        ZoneFailureReason.outsideCoverage => FailureReason.unsupportedRequest,
        _ => FailureReason.providerUnavailable,
      };

  DataEnvelope<ZoneData> _answer(
          String hex, ZoneData data, Availability availability,
          {FailureReason? reason}) =>
      DataEnvelope<ZoneData>(
        availability: availability,
        payload: data,
        reason: reason,
        provenance: Provenance(
          provider: providerId,
          schemaVersion: data.release!.schemaVersion,
          release: data.release!.id,
          modelVersion: data.release!.modelVersion,
          upstreamId: hex,
          fetchedAt: data.fetchedAt,
        ),
      );

  ZoneData? _read(String release, String hex) {
    try {
      final ZoneCacheEntry? versioned = _cache.get(_key(release, hex));
      final ZoneCacheEntry? entry = versioned ??
          (release == legacyRelease
              ? _cache.get('$legacyKeyPrefix$hex')
              : null);
      if (entry == null || entry.h3Index != hex) return null;
      final DateTime now = _now().toUtc();
      if (entry.fetchedAt.isAfter(now)) return null;
      final ZoneRelease identity;
      if (versioned == null) {
        identity = _legacyIdentity;
      } else {
        final String? model = entry.modelVersion;
        if (entry.release != release ||
            entry.schemaVersion != 2 ||
            !ZoneRelease.supportedModels.contains(model)) {
          return null;
        }
        identity =
            ZoneRelease(id: release, schemaVersion: 2, modelVersion: model!);
      }
      final bool implicit = entry.implicit ?? false;
      final ZoneData data = ZoneData(
        astrZone: entry.astrZone,
        radiance: entry.radiance,
        sqm: entry.sqm,
        fetchedAt: entry.fetchedAt,
        release: identity,
        r: entry.r,
        implicit: implicit,
        rUpperBound: implicit ? identity.implicitUpperBound : null,
        isStale: now.difference(entry.fetchedAt) >= _cacheLifetime,
      );
      if (versioned != null && !_matchesProfile(data, identity)) return null;
      return data.isValid ? data : null;
    } on Object {
      return null;
    }
  }

  static bool _matchesProfile(ZoneData data, ZoneRelease release) {
    final double? ratio = data.r;
    if (data.implicit) {
      return ratio == null && data.radiance == null && data.sqm == null;
    }
    if (!release.hasStoredRatio) return ratio == null;
    return ratio != null &&
        ratio.isFinite &&
        ratio >= 0 &&
        data.astrZone == release.zoneForSerializedRatio(ratio);
  }

  ZoneData? _readFallback(String hex) {
    for (final String id
        in <String?>{_active, _previous, legacyRelease}.whereType<String>()) {
      final ZoneData? candidate = _read(id, hex);
      if (candidate != null) return candidate;
    }
    return null;
  }

  DataEnvelope<ZoneData> _failed(String hex, FailureReason reason) {
    final ZoneData? fallback = _readFallback(hex);
    return fallback == null
        ? DataEnvelope<ZoneData>.failed(reason)
        : _answer(hex, fallback.copyWith(isStale: true), Availability.stale,
            reason: reason);
  }

  Future<DataEnvelope<ZoneData>> _load(BigInt index, int generation) async {
    final String hex = index.toRadixString(16);
    final DateTime now = _now().toUtc();
    if (_discoveryInFlight case final Future<void> discovery) {
      await discovery;
    }
    if (generation != _generation) {
      return _failed(hex, FailureReason.providerUnavailable);
    }
    final String? pinned = _active;
    final ZoneData? cached = pinned == null ? null : _read(pinned, hex);
    final bool backedOff = _rediscoveryAfter?.isAfter(now) ?? false;
    final DateTime? last = _lastDiscovery;
    final bool discoveryDue = !backedOff &&
        (pinned == null ||
            last == null ||
            now.difference(last) >= _discoveryInterval);
    if (!discoveryDue && cached != null && !cached.isStale) {
      return _answer(hex, cached, Availability.available);
    }
    if (pinned == null && backedOff) {
      return _failed(hex, FailureReason.persistenceFailure);
    }

    if (discoveryDue) return _discover(index, hex, pinned, generation);
    try {
      final ZoneData fresh =
          await _remote.getReleaseZone(index, release: pinned);
      return await _accept(hex, fresh, pinned, pinned, generation);
    } on Exception catch (failure) {
      if (failure is ZoneUnavailable &&
          failure.reason == ZoneFailureReason.releaseUnavailable &&
          !backedOff) {
        if (_discoveryInFlight case final Future<void> discovery) {
          await discovery;
          return generation == _generation
              ? await _load(index, generation)
              : _failed(hex, FailureReason.providerUnavailable);
        }
        return _discover(index, hex, pinned, generation);
      }
      return _handleFailure(hex, failure, generation, pinned);
    }
  }

  Future<DataEnvelope<ZoneData>> _discover(
      BigInt index, String hex, String? pinned, int generation) {
    final Future<DataEnvelope<ZoneData>> lookup =
        _discoverRelease(index, hex, pinned, generation);
    final Future<void> discovery = lookup.then<void>((_) {});
    _discoveryInFlight = discovery;
    return lookup.whenComplete(() {
      if (identical(_discoveryInFlight, discovery)) _discoveryInFlight = null;
    });
  }

  Future<DataEnvelope<ZoneData>> _discoverRelease(
      BigInt index, String hex, String? pinned, int generation) async {
    try {
      final ZoneData fresh = await _remote.getReleaseZone(index);
      final DataEnvelope<ZoneData> result =
          await _accept(hex, fresh, pinned, null, generation);
      if (result.reason == null) _lastDiscovery = _now().toUtc();
      return result;
    } on Exception catch (failure) {
      _rediscoveryAfter = _now().toUtc().add(rediscoveryBackoff);
      return _handleFailure(hex, failure, generation, pinned);
    }
  }

  DataEnvelope<ZoneData> _handleFailure(
      String hex, Exception failure, int generation, String? pinned) {
    if (failure is ZoneUnavailable &&
        failure.reason == ZoneFailureReason.outsideCoverage &&
        generation == _generation &&
        pinned == _active) {
      return const DataEnvelope<ZoneData>.failed(
        FailureReason.unsupportedRequest,
        availability: Availability.missingCoverage,
      );
    }
    return _failed(
        hex,
        failure is ZoneUnavailable
            ? _reason(failure.reason)
            : FailureReason.providerUnavailable);
  }

  Future<DataEnvelope<ZoneData>> _accept(
    String hex,
    ZoneData answer,
    String? pinned,
    String? requested,
    int generation,
  ) {
    final ZoneRelease? identity = answer.release;
    if (identity == null ||
        identity.schemaVersion != 2 ||
        !ZoneRelease.supportedModels.contains(identity.modelVersion) ||
        !answer.isValid ||
        !_matchesProfile(answer, identity) ||
        (requested != null && identity.id != requested)) {
      throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
    }
    return _serialize(() async {
      if (pinned != _active || generation != _generation) {
        return _failed(hex, FailureReason.providerUnavailable);
      }
      final DateTime now = _now().toUtc();
      final ZoneData data = answer.copyWith(fetchedAt: now);
      final String key = _key(identity.id, hex);
      final bool adopting = identity.id != pinned;
      bool written = false;
      try {
        // Persist the value before switching active identity. The previous
        // release remains readable if storage fails during activation.
        await _cache.put(
            key,
            ZoneCacheEntry(
              h3Index: hex,
              astrZone: data.astrZone,
              radiance: data.radiance,
              sqm: data.sqm,
              fetchedAt: now,
              release: identity.id,
              schemaVersion: identity.schemaVersion,
              modelVersion: identity.modelVersion,
              r: data.r,
              implicit: data.implicit,
            ));
        written = true;
        if (generation != _generation) {
          await _cache.delete(key);
          return _failed(hex, FailureReason.providerUnavailable);
        }
        if (adopting) {
          await _prefs.putAll(<String, String>{
            if (pinned != null) previousReleaseKey: pinned,
            activeReleaseKey: identity.id,
          });
          _previous = pinned;
          _active = identity.id;
        }
      } on Object {
        _rediscoveryAfter = now.add(rediscoveryBackoff);
        if (written && adopting) await _tryDelete(key);
        return _answer(
            hex, data.copyWith(persistenceFailed: true), Availability.available,
            reason: FailureReason.persistenceFailure);
      }
      if (adopting || _previous != null) {
        if (_previous case final String previous) {
          await _tryDelete(_key(previous, hex));
        }
        if (identity.id != legacyRelease) {
          await _tryDelete('$legacyKeyPrefix$hex');
        }
        await _prune(pruneBatch);
      }
      return _answer(hex, data, Availability.available);
    });
  }

  Future<void> _tryDelete(dynamic key) async {
    try {
      await _cache.delete(key);
    } on Exception {
      // Keep remaining keys eligible for the next bounded prune.
    }
  }

  Future<void> _prune(int limit) async {
    final List<dynamic> obsolete = _cache.keys
        .where((dynamic key) {
          if (key is! String || !key.startsWith('zone_')) return false;
          final int separator = key.lastIndexOf('_');
          if (separator <= 'zone_'.length || key.startsWith(legacyKeyPrefix)) {
            return false;
          }
          final String id = key.substring('zone_'.length, separator);
          return id != _active && id != _previous;
        })
        .take(limit)
        .toList();
    for (final dynamic key in obsolete) {
      await _tryDelete(key);
    }
  }

  Future<void> pruneReleases({int limit = pruneBatch}) =>
      _serialize(() => _prune(limit));

  ZoneData getZoneDataSync(BigInt index) {
    final String hex = index.toRadixString(16);
    final ZoneData? data = _readFallback(hex);
    if (data == null) throw const ZoneUnavailable(ZoneFailureReason.cacheMiss);
    return data.release!.id == _active ? data : data.copyWith(isStale: true);
  }

  Future<void> prefetchZones(List<BigInt> indices) async {
    for (final BigInt index in indices.toSet()) {
      await getZone(index);
    }
  }

  Map<String, dynamic> getCacheStats() => <String, dynamic>{
        'totalEntries': _cache.length,
        'keys': _cache.keys.take(10).toList(),
      };

  Future<void> clearCache() {
    _generation++;
    return _serialize(() async {
      await _cache.clear();
    });
  }
}
