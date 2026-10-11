// Tests WeatherRepositoryImpl.fetchForecast: provider failures become typed
// reasons and successful responses carry grid identity and provenance.
// See docs/runtime-contracts.md, "Common data envelope".
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_weather_service.dart';
import 'package:astr/features/dashboard/data/repositories/weather_repository_impl.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class ScriptedService extends OpenMeteoWeatherService {
  ScriptedService(this.answer) : super(Dio());
  final Future<Map<String, dynamic>> Function() answer;

  @override
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) => answer();
}

void main() {
  const GeoLocation tLocation = GeoLocation(latitude: 51.5, longitude: 0);
  final DateTime tNow = DateTime.utc(2026, 10, 11, 12);

  WeatherRepositoryImpl sut(Future<Map<String, dynamic>> Function() answer) =>
      WeatherRepositoryImpl(ScriptedService(answer), now: () => tNow);

  DioException dio(DioExceptionType type, [int? status]) {
    final RequestOptions options = RequestOptions(path: '/forecast');
    return DioException(requestOptions: options, type: type,
        response: status == null ? null : Response<dynamic>(requestOptions: options, statusCode: status));
  }

  test('success carries the grid cell, elevation and provenance', () async {
    final DataEnvelope<WeatherForecast> result = await sut(() async => <String, dynamic>{
      'grid': <String, double?>{'latitude': 51.48, 'longitude': 0.0, 'elevation': 24.0},
      'time': <String>['2026-10-11T12:00:00.000Z'], 'cloudCover': <double>[10], 'temperature': <double>[12],
      'humidity': <double>[60], 'windSpeed': <double>[5], 'weatherCode': <double>[1],
    }).fetchForecast(tLocation);

    expect(result.availability, Availability.available);
    expect(result.payload!.grid, const WeatherGrid(latitude: 51.48, longitude: 0, elevationM: 24));
    expect(result.provenance!.provider, WeatherRepositoryImpl.providerId);
    expect(result.provenance!.upstreamId, '51.48:0.0');
    expect(result.provenance!.fetchedAt, tNow);
    expect(result.provenance!.coveredUntil, DateTime.utc(2026, 10, 11, 13));
  });

  final Map<String, (Object, FailureReason)> failures = <String, (Object, FailureReason)>{
    'receive timeout': (dio(DioExceptionType.receiveTimeout), FailureReason.timeout),
    'connection error': (dio(DioExceptionType.connectionError), FailureReason.offline),
    'HTTP 429': (dio(DioExceptionType.badResponse, 429), FailureReason.rateLimited),
    'HTTP 503': (dio(DioExceptionType.badResponse, 503), FailureReason.providerUnavailable),
    'HTTP 400': (dio(DioExceptionType.badResponse, 400), FailureReason.unsupportedRequest),
    'malformed body': (const FormatException('bad'), FailureReason.malformedResponse),
  };
  for (final MapEntry<String, (Object, FailureReason)> failure in failures.entries) {
    test('${failure.key} is reported as ${failure.value.$2.name}', () async {
      final DataEnvelope<WeatherForecast> result =
          await sut(() async => throw failure.value.$1).fetchForecast(tLocation);
      expect(result.availability, Availability.unavailable);
      expect(result.reason, failure.value.$2);
      expect(result.payload, isNull);
    });
  }

  test('a parsed response without a grid is malformed', () async {
    final DataEnvelope<WeatherForecast> result = await sut(() async => <String, dynamic>{
      'time': <String>[], 'cloudCover': <double>[], 'temperature': <double>[],
      'humidity': <double>[], 'windSpeed': <double>[], 'weatherCode': <double>[],
    }).fetchForecast(tLocation);
    expect(result.reason, FailureReason.malformedResponse);
  });
}
