import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../../core/services/seeing_calculator.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../../domain/entities/daily_weather_data.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../../domain/repositories/i_weather_repository.dart';
import '../datasources/open_meteo_weather_service.dart';

class WeatherRepositoryImpl implements IWeatherRepository {

  WeatherRepositoryImpl(this._service);
  final OpenMeteoWeatherService _service;
  final SeeingCalculator _seeingCalculator = SeeingCalculator();

  @override
  Future<Either<Failure, Weather>> getWeather(GeoLocation location) async {
    final Either<Failure, List<HourlyForecast>> result = await getHourlyForecast(location);
    return result.fold((Failure f) => Left<Failure, Weather>(f), (List<HourlyForecast> hours) {
      final DateTime now = DateTime.now().toUtc();
      for (final HourlyForecast h in hours) {
        if (!now.isBefore(h.time) && now.isBefore(h.time.add(const Duration(hours: 1)))) {
          return Right<Failure, Weather>(Weather(cloudCover: h.cloudCover, temperatureC: h.temperatureC,
            humidity: h.humidity.toDouble(), windSpeedKph: h.windSpeedKph,
            seeingScore: h.seeingScore, seeingLabel: h.seeingLabel));
        }
      }
      return const Left<Failure, Weather>(ServerFailure('Weather unavailable for current hour.'));
    });
  }

  @override
  Future<Either<Failure, List<HourlyForecast>>> getHourlyForecast(GeoLocation location) async {
    try {
      final Map<String, dynamic> hourlyData = await _service.getHourlyForecast(location);
      final List<HourlyForecast> forecasts = <HourlyForecast>[];
      
      final List<String> times = (hourlyData['time'] as List).cast<String>();
      final List<double> cloudCovers = (hourlyData['cloudCover'] as List).cast<double>();
      final List<double> temperatures = (hourlyData['temperature'] as List).cast<double>();
      final List<double> humidities = (hourlyData['humidity'] as List).cast<double>();
      final List<double> windSpeeds = (hourlyData['windSpeed'] as List).cast<double>();

      for (int i = 0; i < times.length; i++) {
        final DateTime time = DateTime.parse(times[i]);
        
        final (int seeingScore, String seeingLabel) = _seeingCalculator.calculateSeeing(
            temperatures: <double>[temperatures[i]],
            windSpeeds: <double>[windSpeeds[i]],
            humidities: <double>[humidities[i]],
        );

          forecasts.add(HourlyForecast(
            time: time.toUtc(),
            weatherCode: ((hourlyData['weatherCode'] as List)[i] as num).toInt(),

            cloudCover: cloudCovers[i],
            temperatureC: temperatures[i],
            humidity: humidities[i].round(),
            windSpeedKph: windSpeeds[i],
            seeingScore: seeingScore,
            seeingLabel: seeingLabel,
          ));
      }
      
      return Right(forecasts);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<DailyWeatherData>>> getDailyForecast(GeoLocation location) async {
    final Either<Failure, List<HourlyForecast>> result = await getHourlyForecast(location);
    return result.map((List<HourlyForecast> hours) => hours.where((HourlyForecast h) =>
      observerTime(location, h.time).hour == 22 && h.weatherCode != null).map((HourlyForecast h) =>
      DailyWeatherData(date: observerTime(location, h.time), weatherCode: h.weatherCode!,
        weather: Weather(cloudCover: h.cloudCover, temperatureC: h.temperatureC,
          humidity: h.humidity.toDouble(), windSpeedKph: h.windSpeedKph,
          seeingScore: h.seeingScore, seeingLabel: h.seeingLabel))).toList());
  }
}
