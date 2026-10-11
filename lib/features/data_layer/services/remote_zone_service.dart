import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/zone_data.dart';
import '../models/zone_unavailable.dart';

/// Service for fetching zone data from remote Cloudflare R2/Worker API.
///
/// This service makes HTTP requests to retrieve light pollution data
/// for specific H3 indices from the cloud-hosted zones.db.
///
/// **Architecture:**
/// - Cloudflare Worker handles binary search in zones.db
/// - Returns JSON with bortle, ratio, sqm values
/// - Fallback returns null on network/server errors
class RemoteZoneService {
  RemoteZoneService({
    String? baseUrl,
    http.Client? client,
  })  : _baseUrl = baseUrl ?? _defaultBaseUrl,
        _client = client ?? http.Client();

  /// Default API endpoint - update with your Cloudflare Worker URL
  static const String _defaultBaseUrl = 'https://astr-zones.astr-vansh-fyi.workers.dev';

  final String _baseUrl;
  final http.Client _client;

  /// Timeout for API requests
  static const Duration _timeout = Duration(seconds: 10);

  /// The legacy endpoint has no coverage manifest. A 404 cannot prove darkness.
  Future<ZoneData?> getZoneData(BigInt h3Index) async {
    final Uri uri = Uri.parse('$_baseUrl/zone/${h3Index.toRadixString(16)}');
    try {
      final http.Response response = await _client.get(uri).timeout(_timeout);
      if (response.statusCode == 404) {
        throw const ZoneUnavailable(ZoneFailureReason.missingCoverage);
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
      if (decoded['implicit'] == true) {
        throw const ZoneUnavailable(ZoneFailureReason.missingCoverage);
      }
      if (decoded['h3'] != h3Index.toRadixString(16)) {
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
      return data;
    } on ZoneUnavailable {
      rethrow;
    } on TimeoutException {
      throw const ZoneUnavailable(ZoneFailureReason.timeout);
    } on FormatException {
      throw const ZoneUnavailable(ZoneFailureReason.invalidResponse);
    } on http.ClientException {
      throw const ZoneUnavailable(ZoneFailureReason.unavailable);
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
