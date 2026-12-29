import 'package:dio/dio.dart';

import '../../../../core/config/api_config.dart';
import '../../../context/domain/entities/geo_location.dart';

/// Open-Meteo air-quality client: US AQI and aerosol optical depth at 550 nm (AOD550).
///
/// Unlike the weather service, each field is validated on its own. An hour is dropped only when both
/// fields are unusable, and a missing value is never written as 0 (a missing AOD is not clean air).
class OpenMeteoAirQualityService {
  OpenMeteoAirQualityService(this._dio);
  final Dio _dio;

  /// The model domain, pinned so AOD is always present and its provenance is known. A proposal
  /// (reversible, this one constant): `auto` mixes models per variable and never reports which.
  static const String domain = 'cams_global';

  /// Largest AOD treated as a plausible reading; anything above becomes null. A proposal
  /// (RESEARCH A6, reversible: this one constant).
  // ignore: prefer_int_literals
  static const double aodMax = 5.0;

  /// Most hourly entries accepted in one response; a longer list is rejected whole, never
  /// truncated. The request covers 16 days (11 past plus 5 forecast, 384 hourly rows), so 400 leaves
  /// headroom. A proposal, this one constant.
  ///
  /// CAMS global forecasts only about 4 days ahead, so hours beyond that arrive as nulls or are
  /// absent. They are never extrapolated: the verdict computes them on the default optical depth and
  /// the aerosol line shows `--:--` with one short pill (D-19, unchanged by the wider window).
  static const int maxHours = 400;

  /// The forecast days the request asks for. Today counts as the first of them, so the last hour a
  /// request can return is before the local midnight that opens the day after today plus
  /// `forecastDays - 1`; a later hour is never fetched and a Retry cannot bring it. The horizon of
  /// `AirQualityEligibility.requestableEnd` reads this same constant.
  static const int forecastDays = 5;

  /// Fetches the hourly forecast for [location]. Returns the provider `grid`, UTC ISO `time` strings
  /// and the parallel nullable lists `usAqi` (`List<int?>`) and `aod550` (`List<double?>`).
  ///
  /// Throws [FormatException] when the response shape cannot be trusted.
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '${ApiConfig.airQualityBaseUrl}/air-quality',
      options: Options(receiveTimeout: const Duration(seconds: 10), sendTimeout: const Duration(seconds: 10)),
      queryParameters: <String, dynamic>{
        'latitude': location.latitude,
        'longitude': location.longitude,
        'hourly': 'us_aqi,aerosol_optical_depth',
        'domains': domain,
        'forecast_days': forecastDays,
        'past_days': 11,
        'timezone': 'auto',
        'timeformat': 'unixtime',
      },
    );
    if (response.statusCode != 200 || response.data is! Map<String, dynamic>) {
      throw const FormatException('Invalid air-quality response');
    }
    final Map<String, dynamic> data = response.data as Map<String, dynamic>;
    final Object? gridLat = data['latitude'];
    final Object? gridLon = data['longitude'];
    // The provider grid cell is the data's identity; without it the hours cannot be attributed.
    if (gridLat is! num || gridLon is! num || !gridLat.isFinite || !gridLon.isFinite ||
        gridLat.abs() > 90 || gridLon.abs() > 180) {
      throw const FormatException('Air-quality response has no grid identity');
    }
    final Object? elevation = data['elevation'];
    final Object? hourlyRaw = data['hourly'];
    final Object? units = data['hourly_units'];
    if (hourlyRaw is! Map<String, dynamic> || units is! Map<String, dynamic>) {
      throw const FormatException('Invalid air-quality response');
    }
    final Object? times = hourlyRaw['time'];
    if (times is! List<dynamic>) throw const FormatException('Invalid air-quality response');
    // An oversize list is rejected whole, never truncated: its tail would be unvalidated.
    if (times.length > maxHours) throw const FormatException('Air-quality response has too many hours');
    // The units are exact strings (AOD's is the empty string in the real response). A different or
    // absent unit rejects that field for every hour rather than reinterpreting it.
    final bool aqiUnitOk = units['us_aqi'] == 'USAQI';
    final bool aodUnitOk = units['aerosol_optical_depth'] == '';
    final List<dynamic>? aqiRaw = _valueArray(hourlyRaw, 'us_aqi', aqiUnitOk, times.length);
    final List<dynamic>? aodRaw = _valueArray(hourlyRaw, 'aerosol_optical_depth', aodUnitOk, times.length);

    final List<String> time = <String>[];
    final List<int?> usAqi = <int?>[];
    final List<double?> aod550 = <double?>[];
    int? previous;
    for (int i = 0; i < times.length; i++) {
      final Object? stamp = times[i];
      // Strictly increasing whole quarter-hour marks (multiples of 900 seconds). With `timezone=auto`, half-hour and 45-minute
      // zones (India, Nepal) return hourly marks at :30 and :45 UTC, so a whole-hour rule would
      // reject every response for them.
      if (stamp is! int || stamp < 0 || stamp % 900 != 0 || (previous != null && stamp <= previous)) {
        throw const FormatException('Invalid air-quality timestamps');
      }
      previous = stamp;
      final Object? aqi = aqiRaw?[i];
      final int? aqiValue = aqiUnitOk && aqi is num && aqi.isFinite && aqi >= 0 && aqi <= 500 ? aqi.round() : null;
      final Object? aod = aodRaw?[i];
      final double? aodValue =
          aodUnitOk && aod is num && aod.isFinite && aod >= 0 && aod <= aodMax ? aod.toDouble() : null;
      // Each field is independent; only an hour with neither is a gap. Never substitute 0.
      if (aqiValue == null && aodValue == null) continue;
      time.add(DateTime.fromMillisecondsSinceEpoch(stamp * 1000, isUtc: true).toIso8601String());
      usAqi.add(aqiValue);
      aod550.add(aodValue);
    }
    return <String, dynamic>{
      'grid': <String, double?>{
        'latitude': gridLat.toDouble(),
        'longitude': gridLon.toDouble(),
        // Unknown elevation stays unknown rather than becoming sea level.
        'elevation': elevation is num && elevation.isFinite && elevation >= -500 && elevation <= 9000
            ? elevation.toDouble() : null,
      },
      'time': time,
      'usAqi': usAqi,
      'aod550': aod550,
    };
  }

  /// The value array for [key], or null when its key is absent and its unit was rejected (the field
  /// is then null for every hour). A present array must be a list of exactly [length] entries, and an
  /// absent array with an accepted unit is an error.
  static List<dynamic>? _valueArray(Map<String, dynamic> hourly, String key, bool unitOk, int length) {
    if (!hourly.containsKey(key)) {
      if (!unitOk) return null;
      throw FormatException('Air-quality response lacks $key');
    }
    final Object? raw = hourly[key];
    if (raw is! List<dynamic> || raw.length != length) {
      throw const FormatException('Air-quality arrays have different lengths');
    }
    return raw;
  }
}
