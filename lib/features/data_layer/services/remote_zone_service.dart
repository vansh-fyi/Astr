import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/utils/astr_zone_scale.dart';
import '../models/zone_data.dart';
import '../models/zone_release.dart';
import '../models/zone_unavailable.dart';

/// Service for fetching zone data from remote Cloudflare R2/Worker API.
///
/// This service makes HTTP requests to retrieve light pollution data
/// for specific H3 indices from the cloud-hosted zones.db.
///
/// **Architecture:**
/// - Cloudflare Worker handles binary search in zones.db
/// - Returns JSON with bortle, ratio, sqm values
/// - A cell absent from the table is implicit Zone 1 (a dark site), because the
///   validated global table stores only lit cells; see
///   `website/content/zone-scale.mdx` (edge cases) and `docs/runtime-contracts.md`
///   (Zone failure semantics)
/// - Failures throw [ZoneUnavailable] with their own reason and none of them yields Zone 1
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
      ZoneData(astrZone: 1, ratio: 0, sqm: AstrZoneScale.referenceSqm);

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
        astrZone: zone.toInt(), ratio: ratio.toDouble(), sqm: sqm.toDouble(),
      );
      if (!data.isValid) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      // An implicit answer is by definition Zone 1.
      if (decoded['implicit'] == true && data.astrZone != 1) {
        throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
      }
      return data;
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
      if (response.statusCode == 429) {
        throw const ZoneUnavailable(ZoneFailureReason.rateLimited);
      }
      if (response.statusCode != 200) {
        throw const ZoneUnavailable(ZoneFailureReason.unavailable);
      }
      final Object? decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw invalid;
      final Object? id = decoded['release'];
      final Object? model = decoded['modelVersion'];
      final Object? zone = decoded['zone'];
      final Object? radiance = decoded['radiance'];
      final Object? r = decoded['r'];
      final Object? sqm = decoded['sqm'];
      if (decoded['h3'] != hex ||
          id is! String ||
          id.isEmpty ||
          (release != null && release != id) ||
          decoded['schemaVersion'] != 2 ||
          model is! String ||
          !ZoneRelease.supportedModels.contains(model) ||
          decoded['coverage'] != 'inside' ||
          decoded['implicit'] != false ||
          zone is! int ||
          radiance is! num ||
          !radiance.isFinite ||
          radiance < 0 ||
          r is! num ||
          !r.isFinite ||
          r < 0 ||
          sqm is! num ||
          !sqm.isFinite) {
        throw invalid;
      }
      final ZoneRelease identity =
          ZoneRelease(id: id, schemaVersion: 2, modelVersion: model);
      if (zone < 1 || zone > identity.maxZone) throw invalid;
      return ZoneData(
        astrZone: zone,
        ratio: radiance.toDouble(),
        sqm: sqm.toDouble(),
        r: r.toDouble(),
        release: identity,
      );
    } on TimeoutException {
      throw const ZoneUnavailable(ZoneFailureReason.timeout);
    } on FormatException {
      throw invalid;
    } on http.ClientException {
      throw const ZoneUnavailable(ZoneFailureReason.offline);
    }
  }

  /// True only for the Worker's own absent-cell body for the requested [hex].
  static bool _isAbsentCellAnswer(String body, String hex) {
    try {
      final Object? decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> &&
          decoded['reason'] == _absentCellReason &&
          decoded['h3'] == hex;
    } on FormatException {
      return false;
    }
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
