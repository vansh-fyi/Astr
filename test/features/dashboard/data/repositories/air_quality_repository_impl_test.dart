// Tests AirQualityRepositoryImpl.fetchForecast over the real OpenMeteoAirQualityService: a valid
// response carries provenance naming the pinned model, nulls stay null, and every failure becomes a
// typed reason (AIR-01). Offline: the Dio resolves or rejects through an interceptor, no live API
// call is made and the project Worker is never contacted.
// See docs/runtime-contracts.md, "Common data envelope".
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_air_quality_service.dart';
import 'package:astr/features/dashboard/data/repositories/air_quality_repository_impl.dart';
import 'package:astr/features/dashboard/domain/entities/air_quality_forecast.dart';
import 'package:astr/features/dashboard/domain/repositories/i_air_quality_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// A service whose answer is scripted, for exceptions Dio would otherwise wrap into a DioException.
class ScriptedService extends OpenMeteoAirQualityService {
  ScriptedService(this.answer) : super(Dio());
  final Future<Map<String, dynamic>> Function() answer;

  @override
  Future<Map<String, dynamic>> getHourlyForecast(GeoLocation location) => answer();
}

void main() {
  const GeoLocation tLocation = GeoLocation(latitude: 51.5, longitude: -0.2);
  final DateTime tNow = DateTime.utc(2026, 12, 8, 12);

  Map<String, dynamic> loadJson(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  Map<String, dynamic> shape(String key) =>
      loadJson('test/fixtures/air_quality/response_shapes.json')[key] as Map<String, dynamic>;

  /// A source over a Dio whose every request is answered by [answer].
  IAirQualitySource sut(void Function(RequestOptions, RequestInterceptorHandler) answer) {
    final Dio dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: answer));
    return AirQualityRepositoryImpl(OpenMeteoAirQualityService(dio), now: () => tNow);
  }

  IAirQualitySource returning(Map<String, dynamic> body) => sut(
      (RequestOptions o, RequestInterceptorHandler h) =>
          h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: body)));

  IAirQualitySource failingWith(DioExceptionType type, {int? status, Object? body}) =>
      sut((RequestOptions o, RequestInterceptorHandler h) {
        h.reject(DioException(
          requestOptions: o,
          type: type,
          response: status == null ? null : Response<dynamic>(requestOptions: o, statusCode: status, data: body),
        ));
      });

  group('success', () {
    test('carries the forecast, grid and provenance naming the pinned model', () async {
      final DataEnvelope<AirQualityForecast> result =
          await returning(loadJson('test/fixtures/air_quality/cams_global_ok.json')).fetchForecast(tLocation);

      expect(result.availability, Availability.available);
      expect(result.reason, isNull);
      final AirQualityForecast forecast = result.payload!;
      expect(forecast.hours, hasLength(24));
      expect(forecast.grid, const AirQualityGrid(latitude: 51.5, longitude: -0.19999695, elevationM: 47));
      expect(forecast.hours.first,
          AirQualityHour(time: DateTime.utc(2026, 12, 8), usAqi: 20, aod550: 0.6));

      final Provenance p = result.provenance!;
      expect(p.provider, 'open-meteo-air-quality');
      expect(p.provider, AirQualityRepositoryImpl.providerId);
      expect(p.schemaVersion, 1);
      expect(p.schemaVersion, AirQualityRepositoryImpl.schemaVersion);
      expect(p.upstreamId, '51.5:-0.19999695');
      expect(p.upstreamId, forecast.grid.id);
      expect(p.modelVersion, 'cams_global');
      expect(p.modelVersion, AirQualityRepositoryImpl.model);
      expect(p.fetchedAt, tNow);
      expect(p.fetchedAt!.isUtc, isTrue);
      expect(p.coveredFrom, DateTime.utc(2026, 12, 8));
      expect(p.coveredUntil, DateTime.utc(2026, 12, 9));
    });

    test('hours are UTC instants', () async {
      final DataEnvelope<AirQualityForecast> result =
          await returning(loadJson('test/fixtures/air_quality/cams_global_ok.json')).fetchForecast(tLocation);
      expect(result.payload!.hours.every((AirQualityHour h) => h.time.isUtc), isTrue);
    });

    test('Europe fixture keeps AQI with AOD null, never zero', () async {
      final DataEnvelope<AirQualityForecast> result =
          await returning(shape('europe_aod_null')).fetchForecast(tLocation);
      final List<AirQualityHour> hours = result.payload!.hours;
      expect(hours, hasLength(8));
      expect(hours.first.usAqi, 23);
      expect(hours.every((AirQualityHour h) => h.aod550 == null), isTrue);
      expect(hours.any((AirQualityHour h) => h.usAqi == 0), isFalse);
    });

    test('edge fixture keeps both partial hours with their other value null', () async {
      final DataEnvelope<AirQualityForecast> result =
          await returning(shape('edge_independent_nulls')).fetchForecast(tLocation);
      final List<AirQualityHour> hours = result.payload!.hours;
      expect(hours, hasLength(5));
      expect(hours[1], AirQualityHour(time: DateTime.utc(2026, 12, 8, 1), aod550: 0.15));
      expect(hours[2], AirQualityHour(time: DateTime.utc(2026, 12, 8, 2), usAqi: 45));
    });

    test('a half-hour zone is available with its :30 marks', () async {
      final DataEnvelope<AirQualityForecast> result =
          await returning(shape('half_hour_zone')).fetchForecast(tLocation);
      expect(result.availability, Availability.available);
      expect(result.payload!.hours.first.time, DateTime.utc(2026, 12, 8, 0, 30));
      expect(result.provenance!.coveredUntil, DateTime.utc(2026, 12, 8, 6, 30));
    });
  });

  group('failures', () {
    final Map<String, (DioExceptionType, int?, FailureReason)> cases =
        <String, (DioExceptionType, int?, FailureReason)>{
      'connection timeout': (DioExceptionType.connectionTimeout, null, FailureReason.timeout),
      'send timeout': (DioExceptionType.sendTimeout, null, FailureReason.timeout),
      'receive timeout': (DioExceptionType.receiveTimeout, null, FailureReason.timeout),
      'connection error': (DioExceptionType.connectionError, null, FailureReason.offline),
      'HTTP 429': (DioExceptionType.badResponse, 429, FailureReason.rateLimited),
      'HTTP 500': (DioExceptionType.badResponse, 500, FailureReason.providerUnavailable),
      'HTTP 503': (DioExceptionType.badResponse, 503, FailureReason.providerUnavailable),
      'HTTP 400': (DioExceptionType.badResponse, 400, FailureReason.unsupportedRequest),
      'HTTP 404': (DioExceptionType.badResponse, 404, FailureReason.unsupportedRequest),
      'cancelled': (DioExceptionType.cancel, null, FailureReason.providerUnavailable),
      'unknown': (DioExceptionType.unknown, null, FailureReason.providerUnavailable),
      'bad certificate': (DioExceptionType.badCertificate, null, FailureReason.providerUnavailable),
    };
    for (final MapEntry<String, (DioExceptionType, int?, FailureReason)> c in cases.entries) {
      test('${c.key} is reported as ${c.value.$3.name}', () async {
        final DataEnvelope<AirQualityForecast> result =
            await failingWith(c.value.$1, status: c.value.$2).fetchForecast(tLocation);
        expect(result.availability, Availability.unavailable);
        expect(result.reason, c.value.$3);
        expect(result.payload, isNull);
        expect(result.provenance, isNull);
      });
    }

    test('the 400 No data body maps to unsupportedRequest', () async {
      final DataEnvelope<AirQualityForecast> result =
          await failingWith(DioExceptionType.badResponse, status: 400, body: shape('http_400_no_data'))
              .fetchForecast(tLocation);
      expect(result.reason, FailureReason.unsupportedRequest);
      expect(result.availability, Availability.unavailable);
    });

    test('a non-map 200 body is malformedResponse', () async {
      final DataEnvelope<AirQualityForecast> result = await sut((RequestOptions o, RequestInterceptorHandler h) =>
          h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: 'oops'))).fetchForecast(tLocation);
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.message, isNotNull);
    });

    test('a validation failure from the datasource is malformedResponse with its message', () async {
      final Map<String, dynamic> body = loadJson('test/fixtures/air_quality/cams_global_ok.json');
      (body['hourly'] as Map<String, dynamic>)['time'] = <int>[1796688060];
      (body['hourly'] as Map<String, dynamic>)['us_aqi'] = <int>[20];
      (body['hourly'] as Map<String, dynamic>)['aerosol_optical_depth'] = <double>[0.1];
      final DataEnvelope<AirQualityForecast> result = await returning(body).fetchForecast(tLocation);
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.message, 'Invalid air-quality timestamps');
    });

    test('a TypeError is malformedResponse', () async {
      final DataEnvelope<AirQualityForecast> result =
          await AirQualityRepositoryImpl(ScriptedService(() async => throw TypeError()), now: () => tNow)
              .fetchForecast(tLocation);
      expect(result.reason, FailureReason.malformedResponse);
    });

    test('a FormatException is malformedResponse with its message', () async {
      final DataEnvelope<AirQualityForecast> result = await AirQualityRepositoryImpl(
              ScriptedService(() async => throw const FormatException('bad')), now: () => tNow)
          .fetchForecast(tLocation);
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.message, 'bad');
    });

    test('any other exception is providerUnavailable', () async {
      final DataEnvelope<AirQualityForecast> result = await AirQualityRepositoryImpl(
              ScriptedService(() async => throw const SocketException('x')), now: () => tNow)
          .fetchForecast(tLocation);
      expect(result.reason, FailureReason.providerUnavailable);
    });

    test('a parsed map without a grid is malformedResponse', () async {
      final DataEnvelope<AirQualityForecast> result = await AirQualityRepositoryImpl(
              ScriptedService(() async => <String, dynamic>{
                    'time': <String>['2026-12-08T00:00:00.000Z'],
                    'usAqi': <int?>[20],
                    'aod550': <double?>[0.1],
                  }),
              now: () => tNow)
          .fetchForecast(tLocation);
      expect(result.reason, FailureReason.malformedResponse);
    });

    test('no usable hour is malformedResponse with the empty-hours message', () async {
      final Map<String, dynamic> body = loadJson('test/fixtures/air_quality/cams_global_ok.json');
      (body['hourly_units'] as Map<String, dynamic>)['us_aqi'] = 'x';
      (body['hourly_units'] as Map<String, dynamic>)['aerosol_optical_depth'] = 'y';
      final DataEnvelope<AirQualityForecast> result = await returning(body).fetchForecast(tLocation);
      expect(result.availability, Availability.unavailable);
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.message, 'No usable air-quality hours returned.');
    });
  });
}
