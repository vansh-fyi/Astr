import 'package:dio/dio.dart';
import '../../../../core/config/api_config.dart';
import '../../../../features/context/domain/entities/geo_location.dart';

class OpenMeteoWeatherService {

  OpenMeteoWeatherService(this._dio);
  final Dio _dio;

  /// Wind near the jet stream, about 10 km up, for the seeing estimate only.
  static const String _upperWind = 'wind_speed_250hPa';

  /// Fetches current weather data (cloud cover only for backward compatibility)
  /// AC#3: This method is now deprecated in favor of getHourlyForecast
  Future<double> getCloudCover(GeoLocation location) async {
    final Response response = await _dio.get(
      '${ApiConfig.weatherBaseUrl}/forecast',
      queryParameters: <String, dynamic>{
        'latitude': location.latitude,
        'longitude': location.longitude,
        'current': 'cloud_cover',
      },
    );

    if (response.statusCode == 200) {
      final data = response.data;
      final current = data['current'];
      if (current != null && current['cloud_cover'] != null) {
        return (current['cloud_cover'] as num).toDouble();
      }
    }
    
    throw Exception('Failed to fetch weather data');
  }

  /// Requests 11 past and 12 forecast days, within the provider's 16-day forecast
  /// maximum, so DST and zone offsets cannot leave a gap. The retained window
  /// (see `weatherWindow`) holds the 21 observing nights from today minus 10 to
  /// today plus 10, from local midnight of day minus 10 to local noon of day
  /// plus 11, end excluded; the last of the 12 forecast days is the day that
  /// closes the night of plus 10.
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) async {
    final Response<dynamic> response = await _dio.get<dynamic>(
      '${ApiConfig.weatherBaseUrl}/forecast',
      options: Options(receiveTimeout: const Duration(seconds: 10), sendTimeout: const Duration(seconds: 10)),
      queryParameters: <String, dynamic>{
        'latitude': location.latitude,
        'longitude': location.longitude,
        'hourly': 'temperature_2m,relative_humidity_2m,cloud_cover,wind_speed_10m,weather_code,$_upperWind',
        'forecast_days': 12,
        'past_days': 11,
        'timezone': 'auto',
        'timeformat': 'unixtime',
      },
    );
    if (response.statusCode != 200 || response.data is! Map<String, dynamic>) {
      throw const FormatException('Invalid weather response');
    }
    final Map<String, dynamic> data = response.data as Map<String, dynamic>;
    final Object? gridLat = data['latitude'];
    final Object? gridLon = data['longitude'];
    // The provider grid cell is the data's identity; without it the hours cannot be attributed.
    if (gridLat is! num || gridLon is! num || !gridLat.isFinite || !gridLon.isFinite ||
        gridLat.abs() > 90 || gridLon.abs() > 180) {
      throw const FormatException('Weather response has no grid identity');
    }
    final Object? elevation = data['elevation'];
    final Map<String, dynamic> hourly = data['hourly'] as Map<String, dynamic>;
    final List<dynamic> times = hourly['time'] as List<dynamic>;
    const Map<String, String> fields = <String, String>{
      'temperature': 'temperature_2m', 'humidity': 'relative_humidity_2m',
      'cloudCover': 'cloud_cover', 'windSpeed': 'wind_speed_10m', 'weatherCode': 'weather_code',
    };
    final Map<String, dynamic> result = <String, dynamic>{
      'grid': <String, double?>{
        'latitude': gridLat.toDouble(),
        'longitude': gridLon.toDouble(),
        // Unknown elevation stays unknown rather than becoming sea level.
        'elevation': elevation is num && elevation.isFinite && elevation >= -500 && elevation <= 9000
            ? elevation.toDouble() : null,
      },
      'time': <String>[], for (final String key in fields.keys) key: <double>[],
      // Optional: an hour without it is still a weather hour, so it is null, never a gap.
      'upperWind': <double?>[],
    };
    final Object? upper = hourly[_upperWind];
    for (final String field in fields.values) {
      if (hourly[field] is! List<dynamic> || (hourly[field] as List<dynamic>).length != times.length) {
        throw const FormatException('Weather arrays have different lengths');
      }
    }
    int? previous;
    for (int i = 0; i < times.length; i++) {
      final Object? stamp = times[i];
      if (stamp is! int || (previous != null && stamp <= previous)) {
        throw const FormatException('Invalid weather timestamps');
      }
      previous = stamp;
      final Map<String, double> values = <String, double>{};
      for (final MapEntry<String, String> field in fields.entries) {
        final Object? value = (hourly[field.value] as List<dynamic>)[i];
        if (value is num && value.isFinite) values[field.key] = value.toDouble();
      }
      // Missing weather is a gap, never a zero-cloud observation.
      if (values.length != fields.length) continue;
      if (values['cloudCover']! < 0 || values['cloudCover']! > 100 ||
          values['humidity']! < 0 || values['humidity']! > 100 || values['windSpeed']! < 0) continue;
      (result['time'] as List<String>).add(DateTime.fromMillisecondsSinceEpoch(stamp * 1000, isUtc: true).toIso8601String());
      for (final MapEntry<String, double> value in values.entries) {
        (result[value.key] as List<double>).add(value.value);
      }
      final Object? aloft = upper is List<dynamic> && upper.length == times.length ? upper[i] : null;
      (result['upperWind'] as List<double?>)
          .add(aloft is num && aloft.isFinite && aloft >= 0 ? aloft.toDouble() : null);
    }
    return result;
  }
}
