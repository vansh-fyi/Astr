// Tests OpenMeteoAirQualityService: the request contract and the field-by-field validation of the
// untrusted third-party response (AIR-01). Offline: the Dio resolves recorded-shape fixtures through
// an interceptor, no live API call is made and the project Worker is never contacted.
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_air_quality_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.2);

  Map<String, dynamic> loadJson(String path) =>
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

  Map<String, dynamic> base() => loadJson('test/fixtures/air_quality/cams_global_ok.json');
  Map<String, dynamic> shape(String key) =>
      loadJson('test/fixtures/air_quality/response_shapes.json')[key] as Map<String, dynamic>;

  Map<String, dynamic> hourly(Map<String, dynamic> body) => body['hourly'] as Map<String, dynamic>;
  Map<String, dynamic> units(Map<String, dynamic> body) => body['hourly_units'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> parse(Map<String, dynamic> body, {void Function(RequestOptions)? inspect}) {
    final Dio dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions o, RequestInterceptorHandler h) {
      inspect?.call(o);
      h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: body));
    }));
    return OpenMeteoAirQualityService(dio).getHourlyForecast(london);
  }

  Future<void> expectMalformed(Map<String, dynamic> body) =>
      expectLater(parse(body), throwsFormatException);

  /// Body with [aqi] and [aod] as the only two hours, hourly stamps from the base fixture.
  Map<String, dynamic> twoHours(Object? aqi, Object? aod) {
    final Map<String, dynamic> body = base();
    hourly(body)['time'] = <int>[1796688000, 1796691600];
    hourly(body)['us_aqi'] = <Object?>[aqi, 30];
    hourly(body)['aerosol_optical_depth'] = <Object?>[aod, 0.3];
    return body;
  }

  group('request contract', () {
    test('asks the direct host for the pinned domain and unix time', () async {
      late RequestOptions seen;
      await parse(base(), inspect: (RequestOptions o) => seen = o);
      expect(seen.uri.host, 'air-quality-api.open-meteo.com');
      expect(seen.uri.path, '/v1/air-quality');
      expect(seen.queryParameters['hourly'], 'us_aqi,aerosol_optical_depth');
      expect(seen.queryParameters['domains'], 'cams_global');
      // 11 past plus 5 forecast days: the 21-night window's air quality. CAMS global itself only
      // reaches about 4 days ahead, so the last hours come back null (see the shape and size group).
      expect(seen.queryParameters['forecast_days'], 5);
      expect(seen.queryParameters['past_days'], 11);
      expect(seen.queryParameters['timezone'], 'auto');
      expect(seen.queryParameters['timeformat'], 'unixtime');
    });

    test('names the caps as public constants', () {
      expect(OpenMeteoAirQualityService.maxHours, 400);
      expect(OpenMeteoAirQualityService.aodMax, 5.0);
      expect(OpenMeteoAirQualityService.domain, 'cams_global');
    });
  });

  group('units', () {
    test('a us_aqi unit other than USAQI rejects AQI for every hour and keeps AOD', () async {
      final Map<String, dynamic> body = base();
      units(body)['us_aqi'] = 'EAQI';
      final Map<String, dynamic> out = await parse(body);
      expect(out['usAqi'] as List<int?>, everyElement(isNull));
      expect(out['aod550'] as List<double?>, everyElement(0.6));
      expect(out['time'] as List<String>, hasLength(24));
    });

    test('an aerosol_optical_depth unit other than the empty string rejects AOD and keeps AQI', () async {
      final Map<String, dynamic> body = base();
      units(body)['aerosol_optical_depth'] = 'ug/m3';
      final Map<String, dynamic> out = await parse(body);
      expect(out['aod550'] as List<double?>, everyElement(isNull));
      expect((out['usAqi'] as List<int?>).first, 20);
      expect(out['time'] as List<String>, hasLength(24));
    });

    test('the empty string AOD unit is accepted', () async {
      final Map<String, dynamic> out = await parse(base());
      expect(out['aod550'] as List<double?>, everyElement(0.6));
    });

    test('a missing unit key rejects only that field', () async {
      final Map<String, dynamic> body = base();
      units(body).remove('us_aqi');
      final Map<String, dynamic> out = await parse(body);
      expect(out['usAqi'] as List<int?>, everyElement(isNull));
      expect(out['aod550'] as List<double?>, everyElement(0.6));
    });

    test('both units rejected leaves no usable hour and an empty result, not zeros', () async {
      final Map<String, dynamic> body = base();
      units(body)['us_aqi'] = 'x';
      units(body)['aerosol_optical_depth'] = 'y';
      final Map<String, dynamic> out = await parse(body);
      expect(out['time'], isEmpty);
    });
  });

  group('value bounds', () {
    test('US AQI 0 and 500 are kept', () async {
      final Map<String, dynamic> body = twoHours(0, 0.2);
      hourly(body)['us_aqi'] = <Object?>[0, 500];
      final Map<String, dynamic> out = await parse(body);
      expect(out['usAqi'], <int?>[0, 500]);
    });

    test('US AQI -1, 501, NaN and a string become null for that hour only', () async {
      for (final Object bad in <Object>[-1, 501, double.nan, '42']) {
        final Map<String, dynamic> out = await parse(twoHours(bad, 0.2));
        expect(out['usAqi'], <int?>[null, 30], reason: '$bad');
        expect(out['aod550'], <double?>[0.2, 0.3], reason: '$bad');
      }
    });

    test('US AQI 41.6 rounds to 42', () async {
      final Map<String, dynamic> out = await parse(twoHours(41.6, 0.2));
      expect((out['usAqi'] as List<int?>).first, 42);
    });

    test('AOD 0 and the 5.0 cap are kept', () async {
      final Map<String, dynamic> body = twoHours(20, 0);
      hourly(body)['aerosol_optical_depth'] = <Object?>[0, 5];
      final Map<String, dynamic> out = await parse(body);
      expect(out['aod550'], <double?>[0, 5]);
    });

    test('AOD -0.1, 5.1 and NaN become null for that hour only', () async {
      for (final Object bad in <Object>[-0.1, 5.1, double.nan]) {
        final Map<String, dynamic> out = await parse(twoHours(20, bad));
        expect(out['aod550'], <double?>[null, 0.3], reason: '$bad');
        expect(out['usAqi'], <int?>[20, 30], reason: '$bad');
      }
    });
  });

  group('independent nulls', () {
    test('an hour with one value keeps it, an hour with both missing is dropped', () async {
      final Map<String, dynamic> out = await parse(shape('edge_independent_nulls'));
      expect(out['time'] as List<String>, hasLength(5));
      expect(out['usAqi'], <int?>[40, null, 45, null, 50]);
      expect(out['aod550'], <double?>[0.12, 0.15, null, 0.2, null]);
    });

    test('AQI null with AOD present for the same hour is kept', () async {
      final Map<String, dynamic> out = await parse(twoHours(null, 0.4));
      expect((out['usAqi'] as List<int?>).first, isNull);
      expect((out['aod550'] as List<double?>).first, 0.4);
    });

    test('AOD null with AQI present for the same hour is kept', () async {
      final Map<String, dynamic> out = await parse(twoHours(33, null));
      expect((out['usAqi'] as List<int?>).first, 33);
      expect((out['aod550'] as List<double?>).first, isNull);
    });

    test('an hour with both null is dropped and its neighbour is not borrowed', () async {
      final Map<String, dynamic> out = await parse(twoHours(null, null));
      expect(out['time'] as List<String>, <String>['2026-12-08T01:00:00.000Z']);
      expect(out['usAqi'], <int?>[30]);
      expect(out['aod550'], <double?>[0.3]);
    });

    test('the Europe fixture keeps every AQI hour with AOD null and never zero', () async {
      final Map<String, dynamic> out = await parse(shape('europe_aod_null'));
      expect(out['time'] as List<String>, hasLength(8));
      expect((out['usAqi'] as List<int?>).first, 23);
      expect((out['usAqi'] as List<int?>)[6], 79);
      expect(out['aod550'] as List<double?>, everyElement(isNull));
    });

    test('a rejected-unit field whose array is absent is exempt and stays null', () async {
      final Map<String, dynamic> body = base();
      units(body)['aerosol_optical_depth'] = 'ug/m3';
      hourly(body).remove('aerosol_optical_depth');
      final Map<String, dynamic> out = await parse(body);
      expect(out['aod550'] as List<double?>, everyElement(isNull));
      expect((out['usAqi'] as List<int?>).first, 20);
    });

    test('a present array of the wrong length is an error even when its unit is rejected', () async {
      final Map<String, dynamic> body = base();
      units(body)['aerosol_optical_depth'] = 'ug/m3';
      hourly(body)['aerosol_optical_depth'] = <double>[0.1];
      await expectMalformed(body);
    });
  });

  group('timestamps', () {
    test('half-hour zone marks at :30 UTC are accepted', () async {
      final Map<String, dynamic> out = await parse(shape('half_hour_zone'));
      expect((out['time'] as List<String>).first, '2026-12-08T00:30:00.000Z');
      expect(out['time'] as List<String>, hasLength(6));
    });

    test('45-minute zone marks at :45 UTC are accepted', () async {
      final Map<String, dynamic> body = twoHours(20, 0.2);
      hourly(body)['time'] = <int>[1796688000 + 2700, 1796688000 + 2700 + 3600];
      final Map<String, dynamic> out = await parse(body);
      expect((out['time'] as List<String>).first, '2026-12-08T00:45:00.000Z');
    });

    test('a mark off the quarter hour is rejected', () async {
      final Map<String, dynamic> body = twoHours(20, 0.2);
      hourly(body)['time'] = <int>[1796688000 + 60, 1796691600 + 60];
      await expectMalformed(body);
    });

    test('a repeated stamp is rejected', () async {
      final Map<String, dynamic> body = twoHours(20, 0.2);
      hourly(body)['time'] = <int>[1796688000, 1796688000];
      await expectMalformed(body);
    });

    test('a decreasing stamp is rejected', () async {
      final Map<String, dynamic> body = twoHours(20, 0.2);
      hourly(body)['time'] = <int>[1796691600, 1796688000];
      await expectMalformed(body);
    });

    test('a non-int stamp is rejected', () async {
      for (final Object bad in <Object>[1796688000.5, '1796688000', double.nan]) {
        final Map<String, dynamic> body = twoHours(20, 0.2);
        hourly(body)['time'] = <Object>[bad, 1796691600];
        await expectMalformed(body);
      }
    });

    test('a negative stamp is rejected', () async {
      final Map<String, dynamic> body = twoHours(20, 0.2);
      hourly(body)['time'] = <int>[-900, 0];
      await expectMalformed(body);
    });
  });

  group('shape and size', () {
    test('more than the hour cap is rejected, exactly the cap is accepted', () async {
      Map<String, dynamic> sized(int n) {
        final Map<String, dynamic> body = base();
        hourly(body)['time'] = <int>[for (int i = 0; i < n; i++) 1796688000 + i * 3600];
        hourly(body)['us_aqi'] = List<int>.filled(n, 30);
        hourly(body)['aerosol_optical_depth'] = List<double>.filled(n, 0.2);
        return body;
      }

      final Map<String, dynamic> ok = await parse(sized(OpenMeteoAirQualityService.maxHours));
      expect(ok['time'] as List<String>, hasLength(OpenMeteoAirQualityService.maxHours));
      await expectMalformed(sized(OpenMeteoAirQualityService.maxHours + 1));
    });

    test('a 16-day request of 384 hourly rows is accepted whole', () async {
      final Map<String, dynamic> body = base();
      hourly(body)['time'] = <int>[for (int i = 0; i < 384; i++) 1796688000 + i * 3600];
      hourly(body)['us_aqi'] = List<int>.filled(384, 30);
      hourly(body)['aerosol_optical_depth'] = List<double>.filled(384, 0.2);
      final Map<String, dynamic> out = await parse(body);
      expect(out['time'] as List<String>, hasLength(384));
    });

    test('401 hourly rows are rejected whole and nothing is returned', () async {
      final Map<String, dynamic> body = base();
      hourly(body)['time'] = <int>[for (int i = 0; i < 401; i++) 1796688000 + i * 3600];
      hourly(body)['us_aqi'] = List<int>.filled(401, 30);
      hourly(body)['aerosol_optical_depth'] = List<double>.filled(401, 0.2);
      await expectLater(
        parse(body),
        throwsA(isA<FormatException>().having((FormatException e) => e.message, 'message', contains('too many hours'))),
      );
    });

    test('data that stops at about plus 4 days stores no value for the hours after it', () async {
      // 384 rows (11 past + 5 forecast days); the provider answers null from the 364th row on.
      const int rows = 384;
      const int lastData = 363;
      final Map<String, dynamic> body = base();
      hourly(body)['time'] = <int>[for (int i = 0; i < rows; i++) 1796688000 + i * 3600];
      hourly(body)['us_aqi'] = <int?>[for (int i = 0; i < rows; i++) i <= lastData ? 30 : null];
      hourly(body)['aerosol_optical_depth'] = <double?>[for (int i = 0; i < rows; i++) i <= lastData ? 0.2 : null];
      final Map<String, dynamic> out = await parse(body);
      final List<String> time = out['time'] as List<String>;
      expect(time, hasLength(lastData + 1));
      expect(time.last, DateTime.fromMillisecondsSinceEpoch((1796688000 + lastData * 3600) * 1000, isUtc: true).toIso8601String());
      expect(out['aod550'] as List<double?>, everyElement(0.2));
      expect(out['usAqi'] as List<int?>, everyElement(30));
    });

    test('arrays of differing length are rejected', () async {
      final Map<String, dynamic> body = base();
      hourly(body)['us_aqi'] = <int>[20, 21];
      await expectMalformed(body);
    });

    test('a value array that is not a list is rejected', () async {
      final Map<String, dynamic> body = base();
      hourly(body)['us_aqi'] = 'x';
      await expectMalformed(body);
    });

    test('an accepted-unit field whose array is absent is rejected', () async {
      final Map<String, dynamic> body = base();
      hourly(body).remove('us_aqi');
      await expectMalformed(body);
    });

    test('missing or non-map hourly is rejected', () async {
      final Map<String, dynamic> missing = base()..remove('hourly');
      await expectMalformed(missing);
      final Map<String, dynamic> wrong = base()..['hourly'] = <int>[1];
      await expectMalformed(wrong);
    });

    test('missing or non-map hourly_units is rejected', () async {
      final Map<String, dynamic> missing = base()..remove('hourly_units');
      await expectMalformed(missing);
      final Map<String, dynamic> wrong = base()..['hourly_units'] = 'x';
      await expectMalformed(wrong);
    });

    test('a time value that is not a list is rejected', () async {
      final Map<String, dynamic> body = base();
      hourly(body)['time'] = 'x';
      await expectMalformed(body);
    });

    test('an invalid grid is rejected', () async {
      for (final Map<String, dynamic> patch in <Map<String, dynamic>>[
        <String, dynamic>{'latitude': 91.0},
        <String, dynamic>{'longitude': 181.0},
        <String, dynamic>{'latitude': double.nan},
        <String, dynamic>{'longitude': 'x'},
        <String, dynamic>{'latitude': null},
      ]) {
        await expectMalformed(base()..addAll(patch));
      }
    });

    test('a non-map body is rejected', () async {
      final Dio dio = Dio();
      addTearDown(dio.close);
      dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions o, RequestInterceptorHandler h) {
        h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: <int>[1]));
      }));
      await expectLater(OpenMeteoAirQualityService(dio).getHourlyForecast(london), throwsFormatException);
    });

    test('elevation outside -500 to 9000 or absent stays unknown', () async {
      for (final Object? elevation in <Object?>[null, 'high', 9001.0, -501.0]) {
        final Map<String, dynamic> body = base()..['elevation'] = elevation;
        final Map<String, dynamic> out = await parse(body);
        expect((out['grid'] as Map<String, double?>)['elevation'], isNull, reason: '$elevation');
      }
    });

    test('the grid is returned as the provider reported it', () async {
      final Map<String, dynamic> out = await parse(base());
      expect(out['grid'], <String, double?>{'latitude': 51.5, 'longitude': -0.19999695, 'elevation': 47.0});
    });
  });
}
