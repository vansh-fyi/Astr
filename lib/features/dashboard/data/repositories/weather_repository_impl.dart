import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../../core/services/seeing_calculator.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../../domain/entities/daily_weather_data.dart';
import '../../domain/entities/hourly_forecast.dart';
import '../../domain/entities/weather.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/repositories/i_weather_repository.dart';
import '../../domain/repositories/i_weather_source.dart';
import '../datasources/open_meteo_weather_service.dart';

class WeatherRepositoryImpl implements IWeatherRepository, IWeatherSource {

  WeatherRepositoryImpl(this._service, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final OpenMeteoWeatherService _service;
  final DateTime Function() _now;
  static const String providerId = 'open-meteo';

  /// Version of the parsed response shape; bump when fields change.
  static const int schemaVersion = 1;
  final SeeingCalculator _seeingCalculator = SeeingCalculator();

  @override
  Future<Either<Failure, Weather>> getWeather(GeoLocation location) async {
    final Either<Failure, List<HourlyForecast>> result = await getHourlyForecast(location);
    return result.fold((Failure f) => Left<Failure, Weather>(f), (List<HourlyForecast> hours) {
      final DateTime now = _now().toUtc();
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
    final DataEnvelope<WeatherForecast> result = await fetchForecast(location);
    final WeatherForecast? forecast = result.payload;
    return forecast == null
        ? Left<Failure, List<HourlyForecast>>(ServerFailure(result.message ?? result.reason?.name ?? 'Weather unavailable.'))
        : Right<Failure, List<HourlyForecast>>(forecast.hours);
  }

  @override
  Future<DataEnvelope<WeatherForecast>> fetchForecast(GeoLocation location) async {
    final Map<String, dynamic> data;
    try {
      data = await _service.getHourlyForecast(location);
    } on DioException catch (error) {
      return DataEnvelope<WeatherForecast>.failed(_reason(error), message: error.message);
    } on FormatException catch (error) {
      return DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on TypeError {
      return const DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse);
    } on Exception catch (error) {
      return DataEnvelope<WeatherForecast>.failed(FailureReason.providerUnavailable, message: error.toString());
    }
    try {
      final Map<String, dynamic> grid = data['grid'] as Map<String, dynamic>;
      final List<String> times = (data['time'] as List<dynamic>).cast<String>();
      final List<double> cloudCovers = (data['cloudCover'] as List<dynamic>).cast<double>();
      final List<double> temperatures = (data['temperature'] as List<dynamic>).cast<double>();
      final List<double> humidities = (data['humidity'] as List<dynamic>).cast<double>();
      final List<double> windSpeeds = (data['windSpeed'] as List<dynamic>).cast<double>();
      final List<dynamic> codes = data['weatherCode'] as List<dynamic>;
      final List<HourlyForecast> forecasts = <HourlyForecast>[
        for (int i = 0; i < times.length; i++) _hour(DateTime.parse(times[i]).toUtc(), cloudCovers[i],
            temperatures[i], humidities[i], windSpeeds[i], (codes[i] as num).toInt()),
      ];
      final WeatherGrid cell = WeatherGrid(latitude: (grid['latitude'] as num).toDouble(),
          longitude: (grid['longitude'] as num).toDouble(), elevationM: (grid['elevation'] as num?)?.toDouble());
      return DataEnvelope<WeatherForecast>(
        availability: Availability.available,
        payload: WeatherForecast(hours: forecasts, grid: cell),
        provenance: Provenance(
          provider: providerId,
          schemaVersion: schemaVersion,
          upstreamId: cell.id,
          fetchedAt: _now().toUtc(),
          coveredFrom: forecasts.isEmpty ? null : forecasts.first.time,
          coveredUntil: forecasts.isEmpty ? null : forecasts.last.time.add(const Duration(hours: 1)),
        ),
      );
    } on TypeError {
      return const DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse);
    } on FormatException catch (error) {
      return DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse, message: error.message);
    } on RangeError {
      return const DataEnvelope<WeatherForecast>.failed(FailureReason.malformedResponse);
    }
  }

  HourlyForecast _hour(DateTime time, double cloud, double temperature, double humidity, double wind, int code) {
    final (int seeingScore, String seeingLabel) = _seeingCalculator.calculateSeeing(
        temperatures: <double>[temperature], windSpeeds: <double>[wind], humidities: <double>[humidity]);
    return HourlyForecast(time: time, weatherCode: code, cloudCover: cloud, temperatureC: temperature,
        humidity: humidity.round(), windSpeedKph: wind, seeingScore: seeingScore, seeingLabel: seeingLabel);
  }

  static FailureReason _reason(DioException error) => switch (error.type) {
        DioExceptionType.connectionTimeout || DioExceptionType.sendTimeout || DioExceptionType.receiveTimeout =>
          FailureReason.timeout,
        DioExceptionType.connectionError => FailureReason.offline,
        DioExceptionType.badResponse => switch (error.response?.statusCode) {
            429 => FailureReason.rateLimited,
            final int code when code >= 500 => FailureReason.providerUnavailable,
            _ => FailureReason.unsupportedRequest,
          },
        _ => FailureReason.providerUnavailable,
      };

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
