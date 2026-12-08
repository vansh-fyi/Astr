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

  /// Largest AOD treated as a plausible reading; anything above becomes null. A proposal.
  static const double _aodPlausibleMax = 5;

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
        'forecast_days': 4,
        'past_days': 3,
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
    if (hourlyRaw is! Map<String, dynamic>) {
      throw const FormatException('Invalid air-quality response');
    }
    final Object? times = hourlyRaw['time'];
    final Object? aqiRaw = hourlyRaw['us_aqi'];
    final Object? aodRaw = hourlyRaw['aerosol_optical_depth'];
    if (times is! List<dynamic> || aqiRaw is! List<dynamic> || aodRaw is! List<dynamic> ||
        aqiRaw.length != times.length || aodRaw.length != times.length) {
      throw const FormatException('Air-quality arrays have different lengths');
    }
    // The AOD unit is the empty string in the real response; an absent or different unit rejects the
    // field for every hour rather than reinterpreting it.
    final Object? units = data['hourly_units'];
    final bool aqiUnitOk = units is Map<String, dynamic> && units['us_aqi'] == 'USAQI';
    final bool aodUnitOk = units is Map<String, dynamic> && units['aerosol_optical_depth'] == '';

    final List<String> time = <String>[];
    final List<int?> usAqi = <int?>[];
    final List<double?> aod550 = <double?>[];
    int? previous;
    for (int i = 0; i < times.length; i++) {
      final Object? stamp = times[i];
      if (stamp is! int || (previous != null && stamp <= previous)) {
        throw const FormatException('Invalid air-quality timestamps');
      }
      previous = stamp;
      final Object? aqi = aqiRaw[i];
      final int? aqiValue = aqiUnitOk && aqi is num && aqi.isFinite && aqi >= 0 && aqi <= 500 ? aqi.round() : null;
      final Object? aod = aodRaw[i];
      final double? aodValue =
          aodUnitOk && aod is num && aod.isFinite && aod >= 0 && aod <= _aodPlausibleMax ? aod.toDouble() : null;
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
}
