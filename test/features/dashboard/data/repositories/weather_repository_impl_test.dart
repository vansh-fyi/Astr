import 'package:timezone/data/latest.dart' as tz;
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_weather_service.dart';
import 'package:astr/features/dashboard/data/repositories/weather_repository_impl.dart';
import 'package:astr/features/dashboard/domain/entities/daily_weather_data.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

class FakeOpenMeteoWeatherService extends OpenMeteoWeatherService {

  FakeOpenMeteoWeatherService({this.hourlyResponse, this.error}) : super(Dio());
  final Map<String, dynamic>? hourlyResponse;
  final Exception? error;

  @override
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) async {
    if (error != null) throw error!;
    return hourlyResponse!;
  }
}

void main() {
  tz.initializeTimeZones();
  late WeatherRepositoryImpl repository;

  const GeoLocation tLocation = GeoLocation(latitude: 0, longitude: 0);

  group('getDailyForecast', () {
    test('should return list of DailyWeatherData when service call is successful', () async {
      // Arrange
      const int count = 168;
      final Map<String, Object> mockHourlyData = <String, Object>{
        'grid': <String, double?>{'latitude': 0.0, 'longitude': 0.0, 'elevation': null},
        'time': List.generate(count, (int i) => DateTime.now().add(Duration(hours: i)).toIso8601String()),
        'temperature': List.filled(count, 20.0),
        'humidity': List.filled(count, 50.0),
        'cloudCover': List.filled(count, 10.0),
        'windSpeed': List.filled(count, 5.0),
        'weatherCode': List.filled(count, 0),
      };

      final FakeOpenMeteoWeatherService fakeService = FakeOpenMeteoWeatherService(hourlyResponse: mockHourlyData);
      repository = WeatherRepositoryImpl(fakeService);

      // Act
      final Either<Failure, List<DailyWeatherData>> result = await repository.getDailyForecast(tLocation);

      // Assert
      expect(result, isA<Right<Failure, List<DailyWeatherData>>>());
      result.fold(
        (Failure l) => fail('Should not return failure'),
        (List<DailyWeatherData> r) {
          expect(r.length, 7);
          expect(r[0].weather.temperatureC, 20.0);
          expect(r[0].weatherCode, 0);
        },
      );
    });

    test('should return ServerFailure when service throws exception', () async {
      // Arrange
      final FakeOpenMeteoWeatherService fakeService = FakeOpenMeteoWeatherService(error: Exception('API Error'));
      repository = WeatherRepositoryImpl(fakeService);

      // Act
      final Either<Failure, List<DailyWeatherData>> result = await repository.getDailyForecast(tLocation);

      // Assert
      expect(result, isA<Left<Failure, List<DailyWeatherData>>>());
    });
  });

  group('getHourlyForecast', () {
    test('should return list of HourlyForecast when service call is successful', () async {
      // Arrange
      const int count = 24;
      final DateTime now = DateTime.now();
      final Map<String, Object> mockHourlyData = <String, Object>{
        'grid': <String, double?>{'latitude': 0.0, 'longitude': 0.0, 'elevation': null},
        'time': List.generate(count, (int i) => now.add(Duration(hours: i)).toIso8601String()),
        'temperature': List.filled(count, 15.0),
        'humidity': List.filled(count, 60.0),
        'cloudCover': List.filled(count, 25.0),
        'windSpeed': List.filled(count, 10.0),
        'weatherCode': List.filled(count, 1),
      };

      final FakeOpenMeteoWeatherService fakeService = FakeOpenMeteoWeatherService(hourlyResponse: mockHourlyData);
      repository = WeatherRepositoryImpl(fakeService);

      // Act
      final Either<Failure, List<HourlyForecast>> result = await repository.getHourlyForecast(tLocation);

      // Assert
      expect(result, isA<Right<Failure, List<HourlyForecast>>>());
      result.fold(
        (Failure l) => fail('Should not return failure'),
        (List<HourlyForecast> r) {
          expect(r.length, 24);
          expect(r[0].cloudCover, 25.0);
          expect(r[0].temperatureC, 15.0);
          // Verify time parsing (ignoring microsecond differences)
          expect(r[0].time.year, now.toUtc().year);
          expect(r[0].time.month, now.toUtc().month);
          expect(r[0].time.day, now.toUtc().day);
          expect(r[0].time.hour, now.toUtc().hour);
        },
      );
    });

    test('should return ServerFailure when service throws exception', () async {
      // Arrange
      final FakeOpenMeteoWeatherService fakeService = FakeOpenMeteoWeatherService(error: Exception('API Error'));
      repository = WeatherRepositoryImpl(fakeService);

      // Act
      final Either<Failure, List<HourlyForecast>> result = await repository.getHourlyForecast(tLocation);

      // Assert
      expect(result, isA<Left<Failure, List<HourlyForecast>>>());
    });
  });
}
