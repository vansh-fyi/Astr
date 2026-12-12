import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/config/api_config.dart';
import '../../domain/entities/space_weather.dart';

/// The NOAA host returned an HTTP response outside the product contract.
class NoaaSpaceWeatherStatusException extends FormatException {
  const NoaaSpaceWeatherStatusException(this.statusCode)
      : super('Invalid space-weather response status');

  final int? statusCode;
}

/// NOAA SWPC client for daily 10.7 cm solar flux and planetary Kp, read directly from NOAA.
///
/// The response is untrusted third-party JSON. NOAA changed this file's shape on 2026-03-31
/// (SCN 26-21), so every rule below fails closed: a payload that does not match the verified shape
/// is rejected whole with a [FormatException], never repaired, truncated or zero-filled, and the
/// caller falls back to the bundled predicted-cycle value.
class NoaaSpaceWeatherService {
  /// Creates the client over [_dio]. [now] is the clock used for the freshness rule; tests inject it.
  NoaaSpaceWeatherService(this._dio, {DateTime Function()? now})
      : _now = now ?? DateTime.now;
  final Dio _dio;
  final DateTime Function() _now;

  /// The product path under [ApiConfig.spaceWeatherBaseUrl].
  static const String fluxPath = '/products/10cm-flux-30-day.json';

  /// The planetary Kp product path under [ApiConfig.spaceWeatherBaseUrl].
  static const String kpPath = '/products/noaa-planetary-k-index-forecast.json';

  /// Largest body accepted, in bytes, enforced as the response is read. The real file is about
  /// 1.4 KB. A proposal (reversible: this one constant).
  static const int maxBytes = 65536;

  /// Fewest rows accepted. A proposal (reversible: this one constant).
  static const int minDays = 20;

  /// Most rows accepted; a longer array is rejected, not truncated. A proposal (reversible: this one
  /// constant).
  static const int maxDays = 40;

  /// Fewest Kp rows accepted. A proposal (reversible: this one constant).
  static const int minKpRows = 40;

  /// Most Kp rows accepted. A proposal (reversible: this one constant).
  static const int maxKpRows = 200;

  /// Seconds per Kp bin, pinned to the observed NOAA three-hour UTC cadence.
  static const int binSeconds = KpForecast.binSeconds;

  static const Set<String> _noaaScales = <String>{'G1', 'G2', 'G3', 'G4', 'G5'};

  /// Lowest plausible 10.7 cm flux in sfu. A proposal (reversible: this one constant).
  static const double fluxMin = 50;

  /// Highest plausible 10.7 cm flux in sfu. A proposal (reversible: this one constant).
  static const double fluxMax = 400;

  /// Oldest the newest stamp may be, in days, relative to the fetch. A proposal (reversible: this
  /// one constant).
  static const int maxNewestAgeDays = 3;

  /// The stamps are naive UTC, `YYYY-MM-DDTHH:MM:SS`, with no zone designator and no fraction.
  static final RegExp _stamp = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$');

  static const Duration _timeout = Duration(seconds: 10);

  /// Fetches the 30 day series. Returns `time`, the UTC ISO strings in strictly ascending order, and
  /// `flux`, the parallel `List<double>` in sfu.
  ///
  /// Throws [FormatException] when the response cannot be trusted (status, size, shape, types,
  /// ranges, ordering or freshness). Transport errors surface as the [DioException] they are.
  Future<Map<String, dynamic>> getSolarFlux30Day() async {
    final List<dynamic> decoded = await _getRows(fluxPath);
    // The legacy shape (an array of arrays with a header row) fails the per-row object check below.
    if (decoded.length < minDays || decoded.length > maxDays) {
      throw FormatException(
          'Space-weather response has ${decoded.length} rows, need $minDays to $maxDays');
    }
    final List<String> time = <String>[];
    final List<double> flux = <double>[];
    DateTime? previous;
    for (final Object? row in decoded) {
      if (row is! Map<String, dynamic>) throw const FormatException('Space-weather row is not an object');
      final DateTime stamp = _parseStamp(row['time_tag']);
      final Object? value = row['flux'];
      if (value is! num || !value.isFinite || value < fluxMin || value > fluxMax) {
        throw const FormatException('Space-weather flux is missing or out of range');
      }
      if (previous != null && !stamp.isAfter(previous)) {
        throw const FormatException('Space-weather stamps are not strictly increasing');
      }
      previous = stamp;
      time.add(stamp.toIso8601String());
      flux.add(value.toDouble());
    }
    // A series whose newest day is old is not "the trailing 30 days": reject it, do not use it.
    if (_now().toUtc().difference(previous!).abs() > const Duration(days: maxNewestAgeDays)) {
      throw const FormatException('Space-weather series is not current');
    }
    return <String, dynamic>{'time': time, 'flux': flux};
  }

  /// Fetches the planetary Kp product as parallel UTC time, Kp, status and NOAA scale lists.
  Future<Map<String, dynamic>> getKpForecast() async {
    final List<dynamic> rows = await _getRows(kpPath, kp: true);
    if (rows.length < minKpRows || rows.length > maxKpRows) {
      throw FormatException(
          'Kp response has ${rows.length} rows, need $minKpRows to $maxKpRows');
    }
    final List<String> time = <String>[];
    final List<double> kp = <double>[];
    final List<String> status = <String>[];
    final List<String?> noaaScale = <String?>[];
    DateTime? previous;
    for (final Object? row in rows) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('Kp row is not an object');
      }
      final DateTime stamp = _parseStamp(row['time_tag']);
      if (!KpForecast.isBinStart(stamp) ||
          (previous != null &&
              stamp.difference(previous).inSeconds != binSeconds)) {
        throw const FormatException(
            'Kp stamps do not follow three-hour UTC bins');
      }
      final Object? value = row['kp'];
      if (value is! num || !value.isFinite || value < 0 || value > 9) {
        throw const FormatException('Kp is missing or out of range');
      }
      final Object? origin = row['observed'];
      if (origin is! String ||
          (origin != 'observed' && origin != 'estimated' && origin != 'predicted')) {
        throw const FormatException('Kp status is invalid');
      }
      final Object? scale = row['noaa_scale'];
      if (!row.containsKey('noaa_scale') ||
          (scale != null && !_noaaScales.contains(scale))) {
        throw const FormatException('Kp NOAA scale is invalid');
      }
      previous = stamp;
      time.add(stamp.toIso8601String());
      kp.add(value.toDouble());
      status.add(origin);
      noaaScale.add(scale as String?);
    }
    return <String, dynamic>{
      'time': time,
      'kp': kp,
      'status': status,
      'noaa_scale': noaaScale
    };
  }

  Future<List<dynamic>> _getRows(String path, {bool kp = false}) async {
    final CancelToken request = CancelToken();
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        '${ApiConfig.spaceWeatherBaseUrl}$path',
        cancelToken: request,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: _timeout,
          sendTimeout: _timeout,
          followRedirects: kp ? false : null,
          validateStatus: kp ? (_) => true : null,
        ),
      );
      if (response.statusCode != 200 && kp) {
        throw NoaaSpaceWeatherStatusException(response.statusCode);
      }
      final Object? body = response.data;
      if (response.statusCode != 200 || body is! ResponseBody) {
        throw const FormatException('Invalid space-weather response');
      }
      final BytesBuilder bytes = BytesBuilder(copy: false);
      await for (final Uint8List chunk in body.stream) {
        if (chunk.length > maxBytes - bytes.length) {
          request.cancel();
          throw const FormatException('Space-weather response is too large');
        }
        bytes.add(chunk);
      }
      final Object? decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (decoded is! List<dynamic>) {
        throw const FormatException('Space-weather response is not an array');
      }
      return decoded;
    } on Object {
      // Dio also uses this token to cancel the upstream stream on a bad
      // status or transport failure, before any further body is buffered.
      if (!request.isCancelled) request.cancel();
      rethrow;
    }
  }

  /// A naive UTC stamp as a UTC [DateTime]. Rejects a zone designator, a fraction, a non-string and
  /// an impossible calendar day (a lenient parser would roll 2026-11-31 into December).
  static DateTime _parseStamp(Object? raw) {
    if (raw is! String || !_stamp.hasMatch(raw)) {
      throw const FormatException('Space-weather stamp is not a naive UTC time');
    }
    final DateTime parsed = DateTime.parse('${raw}Z');
    if (parsed.toIso8601String() != '$raw.000Z') {
      throw const FormatException('Space-weather stamp is not a real time');
    }
    return parsed;
  }
}
