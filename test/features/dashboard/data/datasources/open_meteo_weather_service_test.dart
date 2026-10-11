import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_weather_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('requests UTC instants and skips missing hours instead of filling clear weather', () async {
    final Dio dio = Dio(); addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
      expect(options.queryParameters['timeformat'], 'unixtime');
      expect(options.queryParameters['timezone'], 'auto');
      handler.resolve(Response<dynamic>(requestOptions: options, statusCode: 200, data: <String, dynamic>{
        'hourly': <String, dynamic>{
          'time': <int>[0, 3600, 7200], 'cloud_cover': <double?>[20, null, 30],
          'temperature_2m': <int>[10, 10, 10], 'relative_humidity_2m': <int>[40, 40, 40],
          'wind_speed_10m': <int>[5, 5, 5], 'weather_code': <int>[1, 1, 1],
        },
      }));
    }));
    final Map<String, dynamic> result = await OpenMeteoWeatherService(dio).getHourlyForecast(const GeoLocation(latitude: 0, longitude: 0));
    expect(result['time'], <String>['1970-01-01T00:00:00.000Z', '1970-01-01T02:00:00.000Z']);
    expect(result['cloudCover'], <double>[20, 30]);
  });
}
