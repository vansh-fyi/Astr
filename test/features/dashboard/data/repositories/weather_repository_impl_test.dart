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

  group('seeing', () {
    Future<List<HourlyForecast>> hours(List<int> at, List<double> temperatures, List<double?>? upper) async {
      final int n = at.length;
      final Either<Failure, List<HourlyForecast>> result =
          await WeatherRepositoryImpl(FakeOpenMeteoWeatherService(hourlyResponse: <String, dynamic>{
        'grid': <String, double?>{'latitude': 0.0, 'longitude': 0.0, 'elevation': null},
        'time': <String>[for (final int h in at) DateTime.utc(2026, 1, 1, h).toIso8601String()],
        'temperature': temperatures,
        'humidity': List<double>.filled(n, 50),
        'cloudCover': List<double>.filled(n, 10),
        'windSpeed': List<double>.filled(n, 5),
        'weatherCode': List<int>.filled(n, 0),
        if (upper != null) 'upperWind': upper,
      })).getHourlyForecast(tLocation);
      return result.getOrElse((Failure f) => fail(f.message));
    }

    test('follows the upper wind of each hour and is not the same all night', () async {
      final List<HourlyForecast> r =
          await hours(<int>[0, 1, 2, 3], <double>[10, 10, 10, 10], <double?>[30, 120, 200, null]);
      expect(r.map((HourlyForecast h) => h.seeingLabel), <String>['Excellent', 'Good', 'Fair', 'Good']);
      expect(r.map((HourlyForecast h) => h.jetStreamKph), <double?>[30, 120, 200, null]);
    });

    test('counts the temperature change of the last three hours only, never across a gap', () async {
      final List<HourlyForecast> r =
          await hours(<int>[0, 1, 2, 3, 9], <double>[20, 18, 16, 16, 2], <double?>[0, 0, 0, 0, 0]);
      expect(r.map((HourlyForecast h) => h.seeingScore), <int>[10, 10, 9, 10, 10]);
      expect(r.last.temperatureC, 2);
    });

    test('is never Excellent without the upper wind', () async {
      expect((await hours(<int>[0], <double>[10], null)).single.seeingLabel, 'Good');
    });
  });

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
