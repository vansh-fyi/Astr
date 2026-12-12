// Tests NoaaSpaceWeatherService: the request contract and the strict validation of the untrusted
// third-party 10.7 cm flux response (NSKY-03, T-14.1-07). Offline: Dio resolves recorded-shape
// fixtures through an interceptor, no live call is made and the project Worker is never contacted.
//
// test/fixtures/space_weather/flux_30_day_ok.json is one GET of
// https://services.swpc.noaa.gov/products/10cm-flux-30-day.json recorded verbatim on 2026-12-12.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/config/api_config.dart';
import 'package:astr/features/dashboard/data/datasources/noaa_space_weather_service.dart';
import 'package:astr/features/dashboard/domain/entities/space_weather.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The test clock: a few hours after the newest stamp of the recorded fixture.
  final DateTime clock = DateTime.utc(2026, 12, 12, 6);

  Object loadJson(String path) => jsonDecode(File(path).readAsStringSync()) as Object;

  List<dynamic> good() => loadJson('test/fixtures/space_weather/flux_30_day_ok.json') as List<dynamic>;
  Object? shape(String key) {
    final Map<String, dynamic> all =
        loadJson('test/fixtures/space_weather/response_shapes.json') as Map<String, dynamic>;
    return (all[key] as Map<String, dynamic>)['body'];
  }

  /// Runs the service against [body] carried by a response with [status].
  Future<Map<String, dynamic>> parseText(
    Object? body, {
    int status = 200,
    void Function(RequestOptions)? inspect,
    DateTime? now,
    bool kp = false,
  }) {
    final Dio dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions o, RequestInterceptorHandler h) {
      inspect?.call(o);
      h.resolve(Response<dynamic>(
        requestOptions: o,
        statusCode: status,
        data: body is String ? ResponseBody.fromString(body, status) : body,
      ));
    }));
    final NoaaSpaceWeatherService service = NoaaSpaceWeatherService(dio, now: () => now ?? clock);
    return kp ? service.getKpForecast() : service.getSolarFlux30Day();
  }

  Future<Map<String, dynamic>> parse(Object? body, {void Function(RequestOptions)? inspect, DateTime? now}) =>
      parseText(jsonEncode(body), inspect: inspect, now: now);

  Future<void> expectMalformed(Object? body) => expectLater(parse(body), throwsFormatException);

  group('the recorded good payload', () {
    test('parses to ascending UTC times and finite flux values', () async {
      final Map<String, dynamic> out = await parse(good());
      final List<String> time = out['time'] as List<String>;
      final List<double> flux = out['flux'] as List<double>;
      expect(time, hasLength(30));
      expect(flux, hasLength(30));
      final List<DateTime> parsed = time.map(DateTime.parse).toList();
      expect(parsed.every((DateTime t) => t.isUtc), isTrue);
      for (int i = 1; i < parsed.length; i++) {
        expect(parsed[i].isAfter(parsed[i - 1]), isTrue);
      }
      expect(time.first, '2026-11-12T20:00:00.000Z');
      expect(time.last, '2026-12-11T20:00:00.000Z');
      expect(flux.every((double f) => f.isFinite && f >= 50 && f <= 400), isTrue);
    });

    test('the mean of the returned values equals the mean of the fixture', () async {
      final Map<String, dynamic> out = await parse(good());
      final List<double> flux = out['flux'] as List<double>;
      final List<num> raw = good().map((dynamic r) => (r as Map<String, dynamic>)['flux'] as num).toList();
      final double expected = raw.reduce((num a, num b) => a + b) / raw.length;
      expect(flux.reduce((double a, double b) => a + b) / flux.length, closeTo(expected, 1e-9));
    });

    test('accepts the bounds: 20 and 40 rows, fluxes of exactly 50 and 400', () async {
      final List<dynamic> twenty = good().sublist(10);
      expect((await parse(twenty))['flux'] as List<double>, hasLength(20));
      final List<Map<String, dynamic>> edge =
          good().map((dynamic r) => Map<String, dynamic>.of(r as Map<String, dynamic>)).toList();
      edge[0]['flux'] = 50;
      edge[1]['flux'] = 400;
      final List<double> flux = (await parse(edge))['flux'] as List<double>;
      expect(flux[0], 50);
      expect(flux[1], 400);
      final List<dynamic> forty = (shape('rows_41')! as List<dynamic>).sublist(1);
      expect((await parse(forty))['flux'] as List<double>, hasLength(40));
    });

    test('a newest stamp exactly 3 days old is accepted', () async {
      final Map<String, dynamic> out = await parse(good(), now: DateTime.utc(2026, 12, 14, 20));
      expect(out['time'] as List<String>, hasLength(30));
    });
  });

  group('rejected payloads, each with a FormatException and no partial result', () {
    for (final String name in <String>[
      'legacy_header_row',
      'rows_19',
      'rows_41',
      'empty_array',
      'object_body',
      'null_flux',
      'string_flux',
      'bool_flux',
      'flux_below_range',
      'flux_above_range',
      'missing_flux_key',
      'stamp_with_z',
      'stamp_with_offset',
      'unparseable_stamp',
      'impossible_calendar_day',
      'non_monotone_pair',
      'repeated_stamp',
      'stale_newest',
      'row_not_object',
    ]) {
      test(name, () => expectMalformed(shape(name)));
    }

    test('every named shape has a note explaining it', () {
      final Map<String, dynamic> all =
          loadJson('test/fixtures/space_weather/response_shapes.json') as Map<String, dynamic>;
      for (final MapEntry<String, dynamic> e in all.entries) {
        expect((e.value as Map<String, dynamic>)['note'], isA<String>(), reason: e.key);
      }
    });

    test('a body above 64 KB is rejected before it is decoded', () async {
      // Whitespace padding keeps the JSON valid, so only the size rule can reject it.
      final String padded = '${jsonEncode(good())}${' ' * 70000}';
      expect(padded.length, greaterThan(NoaaSpaceWeatherService.maxBytes));
      await expectLater(parseText(padded), throwsFormatException);
    });

    test('a body at the cap is not rejected by size alone', () async {
      final String body = jsonEncode(good());
      final String padded = body + ' ' * (NoaaSpaceWeatherService.maxBytes - body.length);
      expect(padded.length, NoaaSpaceWeatherService.maxBytes);
      expect((await parseText(padded))['flux'] as List<double>, hasLength(30));
    });

    test('streaming past the cumulative byte cap cancels without waiting for the body to end', () async {
      final Completer<void> stoppedReading = Completer<void>();
      final StreamController<Uint8List> body =
          StreamController<Uint8List>(onCancel: stoppedReading.complete)
            ..add(Uint8List(NoaaSpaceWeatherService.maxBytes))
            ..add(Uint8List(1));
      addTearDown(body.close);
      late RequestOptions seen;

      await expectLater(
        parseText(ResponseBody(body.stream, 200), inspect: (RequestOptions o) => seen = o)
            .timeout(const Duration(seconds: 2)),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('too large'))),
      );
      expect(seen.cancelToken?.isCancelled, isTrue);
      await stoppedReading.future;
    });

    test('a multi-byte body is measured in bytes, not characters', () async {
      final String padded = '${jsonEncode(good())}${'é' * 33000}';
      expect(padded.length, lessThan(NoaaSpaceWeatherService.maxBytes));
      await expectLater(parseText(padded), throwsFormatException);
    });

    test('a non-200 status is rejected', () async {
      await expectLater(parseText(jsonEncode(good()), status: 503), throwsFormatException);
    });

    test('a body that is not JSON text is rejected', () async {
      await expectLater(parseText('<html>maintenance</html>'), throwsFormatException);
    });

    test('a response without a byte stream is rejected', () async {
      final Dio dio = Dio();
      addTearDown(dio.close);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions o, RequestInterceptorHandler h) {
        h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: good()));
      }));
      await expectLater(NoaaSpaceWeatherService(dio, now: () => clock).getSolarFlux30Day(), throwsFormatException);
    });

    test('a newest stamp more than 3 days old is rejected at the boundary', () async {
      await expectLater(parse(good(), now: DateTime.utc(2026, 12, 14, 20, 0, 1)), throwsFormatException);
    });
  });

  group('request contract', () {
    test('asks the direct NOAA host for the product with a 10 second timeout and no query', () async {
      late RequestOptions seen;
      await parse(good(), inspect: (RequestOptions o) => seen = o);
      expect(seen.uri.scheme, 'https');
      expect(seen.uri.host, 'services.swpc.noaa.gov');
      expect(seen.uri.path, '/products/10cm-flux-30-day.json');
      expect(seen.uri.query, isEmpty);
      expect(seen.queryParameters, isEmpty);
      expect(seen.method, 'GET');
      expect(seen.receiveTimeout, const Duration(seconds: 10));
      expect(seen.sendTimeout, const Duration(seconds: 10));
      expect(seen.responseType, ResponseType.stream);
    });

    test('the base URL is the direct NOAA host and does not go through the proxy', () {
      expect(ApiConfig.spaceWeatherBaseUrl, 'https://services.swpc.noaa.gov');
    });

    test('names the proposal constants publicly', () {
      expect(NoaaSpaceWeatherService.maxBytes, 65536);
      expect(NoaaSpaceWeatherService.minDays, 20);
      expect(NoaaSpaceWeatherService.maxDays, 40);
      expect(NoaaSpaceWeatherService.fluxMin, 50);
      expect(NoaaSpaceWeatherService.fluxMax, 400);
      expect(NoaaSpaceWeatherService.maxNewestAgeDays, 3);
    });
  });

  group('the NOAA Kp forecast', () {
    String goodKpText() =>
        File('test/fixtures/space_weather/kp_forecast_ok.json')
            .readAsStringSync();
    List<dynamic> goodKp() => jsonDecode(goodKpText()) as List<dynamic>;

    test('parses and requests the recorded Kp product with three-hour UTC bins',
        () async {
      late RequestOptions seen;
      final Map<String, dynamic> forecast = await parseText(
        goodKpText(),
        kp: true,
        inspect: (RequestOptions options) => seen = options,
      );
      expect(forecast['time'], hasLength(81));
      final List<DateTime> times =
          (forecast['time'] as List<String>).map(DateTime.parse).toList();
      expect(times.first, DateTime.utc(2026, 12, 5));
      expect(times.last, DateTime.utc(2026, 12, 15));
      for (int i = 1; i < times.length; i++) {
        expect(times[i].isUtc, isTrue);
        expect(times[i].difference(times[i - 1]), const Duration(hours: 3));
      }
      final List<double> values = forecast['kp'] as List<double>;
      expect(values[1], 2.33);
      expect(values[times.indexOf(DateTime.utc(2026, 12, 12, 3))], 3.67);
      expect((forecast['status'] as List<String>).toSet(),
          <String>{'observed', 'estimated', 'predicted'});
      expect(forecast['noaa_scale'], everyElement(isNull));
      expect(seen.uri.toString(),
          'https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json');
      expect(seen.method, 'GET');
      expect(seen.receiveTimeout, const Duration(seconds: 10));
      expect(seen.sendTimeout, const Duration(seconds: 10));
      expect(seen.responseType, ResponseType.stream);
      expect(seen.followRedirects, isFalse);
    });

    test('the forecast selects exactly the containing UTC bin', () {
      final DateTime zero = DateTime.utc(2026, 12, 12);
      final KpBin first = KpBin(start: zero, kp: 0, status: KpStatus.estimated);
      final KpBin second = KpBin(
        start: zero.add(const Duration(hours: 3)),
        kp: 9,
        status: KpStatus.predicted,
      );
      final KpForecast forecast = KpForecast(<KpBin>[first, second]);
      expect(forecast.coveredFrom, zero);
      expect(forecast.coveredUntil, zero.add(const Duration(hours: 6)));
      expect(forecast.binFor(second.start), second);
      expect(forecast.binFor(second.start.subtract(const Duration(seconds: 1))),
          first);
      expect(forecast.binFor(zero.subtract(const Duration(microseconds: 1))),
          isNull);
      expect(forecast.binFor(forecast.coveredUntil), isNull);
    });

    test('accepts Kp 0 and 9, G1 through G5 and the 40- and 200-row boundaries',
        () async {
      final List<dynamic> forty = goodKp().take(40).toList();
      for (int i = 0; i < 5; i++) {
        (forty[i] as Map<String, dynamic>)['noaa_scale'] = 'G${i + 1}';
      }
      (forty[0] as Map<String, dynamic>)['kp'] = 0;
      (forty[1] as Map<String, dynamic>)['kp'] = 9;
      final Map<String, dynamic> parsed =
          await parseText(jsonEncode(forty), kp: true);
      expect(parsed['time'], hasLength(40));
      expect((parsed['kp'] as List<double>).take(2), <double>[0, 9]);
      expect(
        (parsed['noaa_scale'] as List<String?>).take(5),
        <String>['G1', 'G2', 'G3', 'G4', 'G5'],
      );
      final List<dynamic> twoHundred =
          (shape('kp_rows_201')! as List<dynamic>).take(200).toList();
      expect((await parseText(jsonEncode(twoHundred), kp: true))['kp'],
          hasLength(200));
    });

    for (final String name in <String>[
      'kp_legacy_header',
      'kp_rows_39',
      'kp_rows_201',
      'kp_object_body',
      'kp_null',
      'kp_string',
      'kp_bool',
      'kp_above_9',
      'kp_below_0',
      'kp_unknown_status',
      'kp_z_stamp',
      'kp_unparseable_stamp',
      'kp_impossible_date',
      'kp_repeat',
      'kp_gap',
      'kp_unaligned_bin',
      'kp_unknown_scale',
      'kp_missing_scale',
    ]) {
      test('rejects $name whole', () async {
        await expectLater(parseText(jsonEncode(shape(name)), kp: true),
            throwsFormatException);
      });
    }

    test('rejects a non-200 status and a response without a byte stream', () async {
      await expectLater(parseText(goodKpText(), status: 503, kp: true),
          throwsFormatException);
      await expectLater(parseText(goodKp(), kp: true), throwsFormatException);
    });

    test('enforces the byte cap before decoding', () async {
      final String valid = goodKpText();
      final String atCap = valid +
          ' ' * (NoaaSpaceWeatherService.maxBytes - utf8.encode(valid).length);
      expect((await parseText(atCap, kp: true))['kp'], hasLength(81));
      await expectLater(parseText('$atCap ', kp: true), throwsFormatException);
      await expectLater(
        parseText('$valid${'é' * 33000}', kp: true),
        throwsA(isA<FormatException>().having(
            (FormatException error) => error.message,
            'reason',
            contains('too large'))),
      );
    });
  });
}
