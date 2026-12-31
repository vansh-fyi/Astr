import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_weather_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> body({Object? latitude = 0.0, Object? longitude = 0.0, Object? elevation = 12.0}) =>
      <String, dynamic>{
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (elevation != null) 'elevation': elevation,
        'hourly': <String, dynamic>{
          'time': <int>[0, 3600, 7200], 'cloud_cover': <double?>[20, null, 30],
          'temperature_2m': <int>[10, 10, 10], 'relative_humidity_2m': <int>[40, 40, 40],
          'wind_speed_10m': <int>[5, 5, 5], 'weather_code': <int>[1, 1, 1],
        },
      };

  OpenMeteoWeatherService serviceReturning(Map<String, dynamic> data) {
    final Dio dio = Dio(); addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
      expect(options.queryParameters['timeformat'], 'unixtime');
      expect(options.queryParameters['timezone'], 'auto');
      // The 21-night window plus one guard day each side, within the 16-day forecast maximum.
      expect(options.queryParameters['past_days'], 11);
      expect(options.queryParameters['forecast_days'], 12);
      expect(options.queryParameters['hourly'],
          'temperature_2m,relative_humidity_2m,cloud_cover,wind_speed_10m,weather_code,wind_speed_250hPa');
      handler.resolve(Response<dynamic>(requestOptions: options, statusCode: 200, data: data));
    }));
    return OpenMeteoWeatherService(dio);
  }

  const GeoLocation origin = GeoLocation(latitude: 0, longitude: 0);

  test('requests UTC instants and skips missing hours instead of filling clear weather', () async {
    final Map<String, dynamic> result = await serviceReturning(body()).getHourlyForecast(origin);
    expect(result['time'], <String>['1970-01-01T00:00:00.000Z', '1970-01-01T02:00:00.000Z']);
    expect(result['cloudCover'], <double>[20, 30]);
  });

  test('the upper wind is optional: an hour without it is kept, with no value', () async {
    expect((await serviceReturning(body()).getHourlyForecast(origin))['upperWind'], <double?>[null, null]);

    final Map<String, dynamic> data = body();
    (data['hourly'] as Map<String, dynamic>)['wind_speed_250hPa'] = <num?>[120, 90, null];
    final Map<String, dynamic> result = await serviceReturning(data).getHourlyForecast(origin);
    expect(result['cloudCover'], <double>[20, 30]);
    expect(result['upperWind'], <double?>[120, null], reason: 'aligned with the hours kept');
  });

  test('returns the provider grid cell and its elevation', () async {
    final Map<String, dynamic> result =
        await serviceReturning(body(latitude: 51.48, longitude: -0.02, elevation: 24.0)).getHourlyForecast(origin);
    expect(result['grid'], <String, double?>{'latitude': 51.48, 'longitude': -0.02, 'elevation': 24.0});
  });

  test('a missing or implausible elevation stays unknown, not sea level', () async {
    for (final Object? elevation in <Object?>[null, 'high', 12000.0]) {
      final Map<String, dynamic> result =
          await serviceReturning(body(elevation: elevation)).getHourlyForecast(origin);
      expect((result['grid'] as Map<String, double?>)['elevation'], isNull, reason: '$elevation');
    }
  });

  test('a response without grid identity is malformed', () async {
    for (final Map<String, dynamic> data in <Map<String, dynamic>>[
      body(latitude: null), body(longitude: null), body(latitude: 91.0), body(longitude: 'x'),
    ]) {
      await expectLater(serviceReturning(data).getHourlyForecast(origin), throwsFormatException);
    }
  });
}
