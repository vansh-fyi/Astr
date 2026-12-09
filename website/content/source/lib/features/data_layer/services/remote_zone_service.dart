import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/utils/astr_zone_scale.dart';
import '../models/zone_data.dart';
import '../models/zone_release.dart';
import '../models/zone_unavailable.dart';

/// Reads legacy and schema-2 zones from the Cloudflare R2/Worker service.
///
/// Schema-2 release identity and failure reasons follow
/// `docs/data/zones/schema-2-contract.json`. The legacy route can still use
/// D1. Only a confirmed implicit response represents sparse darkness.
class RemoteZoneService {
  RemoteZoneService({
    String? baseUrl,
    http.Client? client,
    Duration timeout = _defaultTimeout,
  })  : _baseUrl = baseUrl ?? _defaultBaseUrl,
        _client = client ?? http.Client(),
        _timeout = timeout;

  /// Default API endpoint - update with your Cloudflare Worker URL
  static const String _defaultBaseUrl = 'https://astr-zones.astr-vansh-fyi.workers.dev';

  final String _baseUrl;
  final http.Client _client;

  /// Timeout for API requests
  static const Duration _defaultTimeout = Duration(seconds: 10);
  final Duration _timeout;

  /// The Worker's reason for an absent cell in its older 404 answer.
  static const String _absentCellReason = 'missing_coverage';

  /// Zone 1 as an absent cell is served: ratio 0 and the natural sky brightness.
  static const ZoneData _implicitZoneOne =
      ZoneData(astrZone: 1, radiance: 0, sqm: AstrZoneScale.referenceSqm);

  /// Zone for [h3Index]. An absent cell is implicit Zone 1 (owner decision of
  /// 2026-11-07): the Worker answers it with 200 and `implicit: true`, and the
  /// Worker deployed today still answers HTTP 404 whose JSON body carries
  /// `reason: "missing_coverage"` and the requested cell. A 404 is implicit
  /// darkness only with that body for that cell; any other 404 (empty, not JSON,
  /// a proxy or captive-portal page, another cell) is [ZoneFailureReason.unavailable].
  /// Timeout, offline (a client or DNS failure), 429, other statuses and malformed answers keep their own
  /// reason and never produce Zone 1.
  Future<ZoneData?> getZoneData(BigInt h3Index) async {
    final String hex = h3Index.toRadixString(16);
    final Uri uri = Uri.parse('$_baseUrl/zone/$hex');
    try {
      final http.Response response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode == 404) {
        if (_responseReason(response.body, hex) == 'outside_coverage') {
          throw const ZoneUnavailable(ZoneFailureReason.outsideCoverage);
        }
        if (_isAbsentCellAnswer(response.body, hex)) return _implicitZoneOne;
        throw const ZoneUnavailable(ZoneFailureReason.unavailable);
      }
      if (response.statusCode == 429) {
        throw const ZoneUnavailable(ZoneFailureReason.rateLimited);
      }
      if (response.statusCode != 200) {
        throw const ZoneUnavailable(ZoneFailureReason.unavailable);
      }
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      if (decoded['h3'] != hex) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      final Object? zone = decoded['bortle'];
      final Object? ratio = decoded['ratio'];
      final Object? sqm = decoded['sqm'];
      if (zone is! num || ratio is! num || sqm is! num ||
          !zone.isFinite || zone != zone.roundToDouble()) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      final ZoneData data = ZoneData(
        astrZone: zone.toInt(), radiance: ratio.toDouble(), sqm: sqm.toDouble(),
      );
      if (!data.isValid) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      // An implicit answer is by definition Zone 1.
      if (decoded['implicit'] == true && data.astrZone != 1) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      return data.copyWith(implicit: decoded['implicit'] == true);
    } on ZoneUnavailable {
      rethrow;
    } on TimeoutException {
      throw const ZoneUnavailable(ZoneFailureReason.timeout);
    } on FormatException {
      throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
    } on http.ClientException {
      // No connection or no DNS: a transport failure, not an absent cell.
      throw const ZoneUnavailable(ZoneFailureReason.offline);
    }
  }

  /// Read a stored cell from the versioned release endpoint.
  Future<ZoneData> getReleaseZone(BigInt h3Index, {String? release}) async {
    final String hex = h3Index.toRadixString(16);
    final Uri uri = Uri.parse('$_baseUrl/zone/$hex').replace(queryParameters: <String, String>{
      'schema': '2',
      if (release != null) 'release': release,
    });
    const ZoneUnavailable invalid = ZoneUnavailable(ZoneFailureReason.invalidResponse);
    try {
      final http.Response response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode != 200) {
        final String? reason = _responseReason(response.body, hex);
        throw ZoneUnavailable(switch ((response.statusCode, reason)) {
          (400, _) => ZoneFailureReason.invalidResponse,
          (409, 'release_unavailable') => ZoneFailureReason.releaseUnavailable,
          (429, _) => ZoneFailureReason.rateLimited,
          (503, 'release_corrupt') => ZoneFailureReason.releaseCorrupt,
          _ => ZoneFailureReason.unavailable,
        });
      }
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw invalid;
      final Object? id = decoded['release'];
      final Object? model = decoded['modelVersion'];
      if (decoded['h3'] != hex ||
          id is! String || id.isEmpty || (release != null && release != id) ||
          decoded['schemaVersion'] != 2 ||
          model is! String || !ZoneRelease.supportedModels.contains(model)) {
        throw invalid;
      }
      const Set<String> dataFields = <String>{'zone', 'r', 'radiance', 'sqm'};
      if (!dataFields.every(decoded.containsKey)) throw invalid;
      final ZoneRelease identity = ZoneRelease(
        id: id, schemaVersion: 2, modelVersion: model,
      );
      if (decoded['coverage'] == 'outside') {
        if (decoded['implicit'] != false ||
            !dataFields.every((String key) => decoded[key] == null)) throw invalid;
        throw const ZoneUnavailable(ZoneFailureReason.outsideCoverage);
      }
      final Object? zone = decoded['zone'];
      final Object? radiance = decoded['radiance'];
      final Object? r = decoded['r'];
      final Object? sqm = decoded['sqm'];
      if (decoded['coverage'] != 'inside' || zone is! int ||
          zone < 1 || zone > identity.maxZone) throw invalid;
      if (decoded['implicit'] == true) {
        if (zone != 1 || radiance != null || r != null || sqm != null ||
            decoded['rUpperBound'] != identity.implicitUpperBound) throw invalid;
        return ZoneData(
          astrZone: zone, radiance: null, sqm: null, release: identity,
          implicit: true, rUpperBound: identity.implicitUpperBound,
        );
      }
      if (decoded['implicit'] != false ||
          radiance is! num || !radiance.isFinite || radiance < 0 ||
          sqm is! num || !sqm.isFinite || sqm <= 0 ||
          (identity.hasStoredRatio
              ? (r is! num || !r.isFinite || r < 0 ||
                 identity.zoneForSerializedRatio(r.toDouble()) != zone)
              : r != null)) {
        throw invalid;
      }
      return ZoneData(
        astrZone: zone, radiance: radiance.toDouble(), sqm: sqm.toDouble(),
        r: (r as num?)?.toDouble(), release: identity,
      );
    } on TimeoutException {
      throw const ZoneUnavailable(ZoneFailureReason.timeout);
    } on FormatException {
      throw invalid;
    } on http.ClientException {
      throw const ZoneUnavailable(ZoneFailureReason.offline);
    }
  }

  static bool _isAbsentCellAnswer(String body, String hex) =>
      _responseReason(body, hex) == _absentCellReason;

  static String? _responseReason(String body, String hex) {
    try {
      final Object? decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['h3'] == hex) {
        final Object? reason = decoded['reason'];
        return reason is String ? reason : null;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  /// Batch fetch zone data for multiple H3 indices.
  /// 
  /// Useful for pre-caching nearby cells.
  /// Returns a map of h3Index -> ZoneData (excludes failed/not-found).
  Future<Map<BigInt, ZoneData>> getZoneDataBatch(List<BigInt> h3Indices) async {
    final Map<BigInt, ZoneData> results = <BigInt, ZoneData>{};
    
    // Process in parallel with max 5 concurrent requests
    const int batchSize = 5;
    for (int i = 0; i < h3Indices.length; i += batchSize) {
      final List<BigInt> batch = h3Indices.skip(i).take(batchSize).toList();
      final List<Future<MapEntry<BigInt, ZoneData?>?>> futures = batch.map((BigInt index) async {
        try {
          final ZoneData? data = await getZoneData(index);
          return data != null ? MapEntry<BigInt, ZoneData>(index, data) : null;
        } on ZoneUnavailable {
          return null;
        }
      }).toList();
      
      final List<MapEntry<BigInt, ZoneData?>?> batchResults = await Future.wait(futures);
      for (final MapEntry<BigInt, ZoneData?>? entry in batchResults) {
        if (entry != null && entry.value != null) {
          results[entry.key] = entry.value!;
        }
      }
    }
    
    return results;
  }

  /// Dispose the HTTP client when done.
  void dispose() {
    _client.close();
  }
}
