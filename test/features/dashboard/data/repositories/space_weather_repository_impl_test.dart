// Tests SpaceWeatherRepositoryImpl.fetchSolarFlux30Day over the real NoaaSpaceWeatherService: a valid
// recorded payload carries provenance naming the NOAA product, and every failure becomes a typed
// reason, never a thrown error and never a zero (NSKY-03, D-22, D-33). Offline: the Dio resolves or
// rejects through an interceptor, no live call is made and the project Worker is never contacted.
// See docs/runtime-contracts.md, "Common data envelope".
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/dashboard/data/datasources/noaa_space_weather_service.dart';
import 'package:astr/features/dashboard/data/repositories/space_weather_repository_impl.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:astr/features/dashboard/domain/repositories/i_space_weather_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// A service whose answer is scripted, for exceptions Dio would otherwise wrap into a DioException.
class ScriptedService extends NoaaSpaceWeatherService {
  ScriptedService(this.answer) : super(Dio());
  final Future<Map<String, dynamic>> Function() answer;

  @override
  Future<Map<String, dynamic>> getSolarFlux30Day() => answer();

  @override
  Future<Map<String, dynamic>> getKpForecast() => answer();
}

void main() {
  /// A few hours after the newest stamp of the recorded fixture.
  final DateTime tNow = DateTime.utc(2026, 12, 12, 6);

  Object loadJson(String path) => jsonDecode(File(path).readAsStringSync()) as Object;
  List<dynamic> good() => loadJson('test/fixtures/space_weather/flux_30_day_ok.json') as List<dynamic>;
  Object? shape(String key) {
    final Map<String, dynamic> all =
        loadJson('test/fixtures/space_weather/response_shapes.json') as Map<String, dynamic>;
    return (all[key] as Map<String, dynamic>)['body'];
  }

  /// A source over a Dio whose every request is answered by [answer].
  ISpaceWeatherSource sut(void Function(RequestOptions, RequestInterceptorHandler) answer) {
    final Dio dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: answer));
    return SpaceWeatherRepositoryImpl(NoaaSpaceWeatherService(dio, now: () => tNow), now: () => tNow);
  }

  ISpaceWeatherSource returning(Object? body, {int status = 200}) => sut(
      (RequestOptions o, RequestInterceptorHandler h) =>
          h.resolve(Response<dynamic>(
            requestOptions: o,
            statusCode: status,
            data: ResponseBody.fromString(jsonEncode(body), status),
          )));

  ISpaceWeatherSource failingWith(DioExceptionType type, {int? status, Object? body}) =>
      sut((RequestOptions o, RequestInterceptorHandler h) {
        h.reject(DioException(
          requestOptions: o,
          type: type,
          response: status == null ? null : Response<dynamic>(requestOptions: o, statusCode: status, data: body),
        ));
      });

  ISpaceWeatherSource scripted(Future<Map<String, dynamic>> Function() answer) =>
      SpaceWeatherRepositoryImpl(ScriptedService(answer), now: () => tNow);

  group('success', () {
    test('carries the series and provenance naming the NOAA product', () async {
      final DataEnvelope<SolarFlux30Day> result = await returning(good()).fetchSolarFlux30Day();
      expect(result.availability, Availability.available);
      expect(result.reason, isNull);
      final SolarFlux30Day series = result.payload!;
      expect(series.days, hasLength(30));
      expect(series.days.first.time, DateTime.utc(2026, 11, 12, 20));
      expect(series.days.last.time, DateTime.utc(2026, 12, 11, 20));
      final List<num> raw = good().map((dynamic r) => (r as Map<String, dynamic>)['flux'] as num).toList();
      expect(series.mean30, closeTo(raw.reduce((num a, num b) => a + b) / raw.length, 1e-9));
      final Provenance provenance = result.provenance!;
      expect(provenance.provider, SpaceWeatherRepositoryImpl.providerId);
      expect(provenance.provider, 'noaa-swpc');
      expect(provenance.schemaVersion, SpaceWeatherRepositoryImpl.schemaVersion);
      expect(provenance.upstreamId, SolarFlux30Day.productId);
      expect(provenance.modelVersion, SpaceWeatherRepositoryImpl.model);
      expect(provenance.fetchedAt, tNow);
      expect(provenance.coveredFrom, DateTime.utc(2026, 11, 12, 20));
      expect(provenance.coveredUntil, DateTime.utc(2026, 12, 11, 20));
    });
  });

  group('the planetary Kp product', () {
    List<dynamic> kpRows() => loadJson('test/fixtures/space_weather/kp_forecast_ok.json') as List<dynamic>;

    test('retains NOAA fetch time, model, coverage and bin status', () async {
      final DataEnvelope<KpForecast> result = await returning(kpRows()).fetchKpForecast();
      expect(result.availability, Availability.available);
      expect(result.reason, isNull);
      final KpForecast forecast = result.payload!;
      expect(forecast.bins, hasLength(81));
      expect(forecast.binFor(DateTime.utc(2026, 12, 12, 3))?.kp, 3.67);
      expect(forecast.binFor(DateTime.utc(2026, 12, 12, 13))?.status, KpStatus.estimated);
      expect(forecast.binFor(DateTime.utc(2026, 12, 13, 2, 59))?.status, KpStatus.predicted);
      expect(result.provenance, Provenance(
        provider: 'noaa-swpc',
        schemaVersion: 1,
        upstreamId: KpForecast.productId,
        modelVersion: 'noaa-planetary-k-index-forecast',
        fetchedAt: tNow,
        coveredFrom: DateTime.utc(2026, 12, 5),
        coveredUntil: DateTime.utc(2026, 12, 15, 3),
      ));
    });

    test('does not collapse malformed, transport and HTTP failures into a valid forecast', () async {
      final List<(ISpaceWeatherSource, FailureReason)> cases = <(ISpaceWeatherSource, FailureReason)>[
        (returning(shape('kp_null')), FailureReason.malformedResponse),
        (returning(kpRows(), status: 429), FailureReason.rateLimited),
        (returning(kpRows(), status: 503), FailureReason.providerUnavailable),
        (returning(kpRows(), status: 404), FailureReason.unsupportedRequest),
        (failingWith(DioExceptionType.receiveTimeout), FailureReason.timeout),
        (failingWith(DioExceptionType.connectionError), FailureReason.offline),
      ];
      for (final (ISpaceWeatherSource source, FailureReason reason) in cases) {
        final DataEnvelope<KpForecast> result = await source.fetchKpForecast();
        expect(result.reason, reason);
        expect(result.payload, isNull);
      }
    });

    test('rejects a parsed map that is internally inconsistent instead of repairing it', () async {
      final List<Map<String, dynamic>> maps = <Map<String, dynamic>>[
        <String, dynamic>{
          'time': <String>['2026-12-12T06:00:00.000Z'],
          'kp': <double>[1, 3],
          'status': <String>['estimated'],
        },
        <String, dynamic>{
          'time': <String>['2026-12-12T06:00:00.000Z'],
          'kp': <double>[1],
          'status': <String>['forecast'],
        },
        <String, dynamic>{
          'time': <String>['2026-12-12T06:00:00.000Z'],
          'kp': <double>[9.5],
          'status': <String>['estimated'],
        },
        <String, dynamic>{
          'time': <String>['2026-12-12T06:30:00.000Z'],
          'kp': <double>[1],
          'status': <String>['estimated'],
        },
        <String, dynamic>{'time': 'not a list', 'kp': <double>[1], 'status': <String>['estimated']},
      ];
      for (final Map<String, dynamic> map in maps) {
        final DataEnvelope<KpForecast> result = await scripted(() async => map).fetchKpForecast();
        expect(result.reason, FailureReason.malformedResponse, reason: '$map');
        expect(result.payload, isNull);
      }
    });
  });

  group('transport failures keep their class', () {
    test('timeouts are timeout', () async {
      for (final DioExceptionType type in <DioExceptionType>[
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final DataEnvelope<SolarFlux30Day> result = await failingWith(type).fetchSolarFlux30Day();
        expect(result.reason, FailureReason.timeout, reason: '$type');
        expect(result.payload, isNull);
        expect(result.availability, Availability.unavailable);
      }
    });

    test('a connection error is offline', () async {
      final DataEnvelope<SolarFlux30Day> result =
          await failingWith(DioExceptionType.connectionError).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.offline);
      expect(result.payload, isNull);
    });

    test('429 is rateLimited, 5xx is providerUnavailable, other 4xx is unsupportedRequest', () async {
      expect((await failingWith(DioExceptionType.badResponse, status: 429).fetchSolarFlux30Day()).reason,
          FailureReason.rateLimited);
      expect((await failingWith(DioExceptionType.badResponse, status: 503).fetchSolarFlux30Day()).reason,
          FailureReason.providerUnavailable);
      expect((await failingWith(DioExceptionType.badResponse, status: 404).fetchSolarFlux30Day()).reason,
          FailureReason.unsupportedRequest);
    });

    test('any other Dio failure is providerUnavailable', () async {
      final DataEnvelope<SolarFlux30Day> result =
          await failingWith(DioExceptionType.cancel).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.providerUnavailable);
    });
  });

  group('rejected payloads are malformedResponse, never a value', () {
    for (final String name in <String>[
      'legacy_header_row',
      'rows_19',
      'rows_41',
      'empty_array',
      'object_body',
      'null_flux',
      'string_flux',
      'flux_below_range',
      'flux_above_range',
      'stamp_with_z',
      'non_monotone_pair',
      'stale_newest',
      'row_not_object',
    ]) {
      test('the recorded shape $name', () async {
        final DataEnvelope<SolarFlux30Day> result = await returning(shape(name)).fetchSolarFlux30Day();
        expect(result.reason, FailureReason.malformedResponse);
        expect(result.payload, isNull);
        expect(result.availability, Availability.unavailable);
      });
    }

    test('a non-200 status with a valid body is malformedResponse', () async {
      final DataEnvelope<SolarFlux30Day> result = await returning(good(), status: 204).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.payload, isNull);
    });
  });

  group('scripted datasource answers', () {
    test('a FormatException is malformedResponse and keeps its message', () async {
      final DataEnvelope<SolarFlux30Day> result =
          await scripted(() async => throw const FormatException('bad shape')).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.message, 'bad shape');
    });

    test('a TypeError thrown by the datasource is malformedResponse', () async {
      final DataEnvelope<SolarFlux30Day> result = await scripted(() async {
        const Object notAString = 1;
        return <String, dynamic>{'time': notAString as String};
      }).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
    });

    test('any other exception is providerUnavailable', () async {
      final DataEnvelope<SolarFlux30Day> result =
          await scripted(() async => throw Exception('boom')).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.providerUnavailable);
      expect(result.payload, isNull);
    });

    test('a map of the wrong types is malformedResponse', () async {
      final DataEnvelope<SolarFlux30Day> result = await scripted(() async => <String, dynamic>{
            'time': <dynamic>['2026-12-11T20:00:00.000Z'],
            'flux': 'not a list',
          }).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
    });

    test('a series too short to be a 30 day mean is malformedResponse, not a mean of a few days', () async {
      final DataEnvelope<SolarFlux30Day> result = await scripted(() async => <String, dynamic>{
            'time': <dynamic>['2026-12-10T20:00:00.000Z', '2026-12-11T20:00:00.000Z'],
            'flux': <dynamic>[100.0, 110.0],
          }).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
      expect(result.payload, isNull);
    });

    test('mismatched time and flux lengths are malformedResponse', () async {
      final List<dynamic> rows = good();
      final DataEnvelope<SolarFlux30Day> result = await scripted(() async => <String, dynamic>{
            'time': rows.map((dynamic r) => '${(r as Map<String, dynamic>)['time_tag']}.000Z').toList(),
            'flux': rows.map((dynamic r) => ((r as Map<String, dynamic>)['flux'] as num).toDouble()).take(25).toList(),
          }).fetchSolarFlux30Day();
      expect(result.reason, FailureReason.malformedResponse);
    });
  });
}
