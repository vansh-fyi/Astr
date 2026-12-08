// Tracer for phase 13: one recorded air-quality response travels through the real datasource into the
// sky verdict. Offline: the Dio is stubbed with a recorded-shape fixture, no live API call is made and
// the project Worker is never contacted.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/data/datasources/open_meteo_air_quality_service.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.2);

  Map<String, dynamic> fixture() =>
      jsonDecode(File('test/fixtures/air_quality/cams_global_ok.json').readAsStringSync()) as Map<String, dynamic>;

  Future<Map<String, dynamic>> parse(Map<String, dynamic> body) {
    final Dio dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (RequestOptions o, RequestInterceptorHandler h) {
      expect(o.uri.toString(), startsWith('https://air-quality-api.open-meteo.com/v1/air-quality'));
      expect(o.queryParameters['hourly'], 'us_aqi,aerosol_optical_depth');
      expect(o.queryParameters['domains'], OpenMeteoAirQualityService.domain);
      expect(o.queryParameters['timeformat'], 'unixtime');
      expect(o.queryParameters['timezone'], 'auto');
      expect(o.queryParameters['past_days'], 3);
      expect(o.queryParameters['forecast_days'], 4);
      h.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: body));
    }));
    return OpenMeteoAirQualityService(dio).getHourlyForecast(london);
  }

  /// Twelve hours: twilight at the ends, dark from the third to the tenth. [aod] per hour index.
  List<SkyHourInput> night(DateTime t0, {double moonAltitude = -30, double? Function(int)? aod}) => <SkyHourInput>[
        for (int i = 0; i < 12; i++)
          SkyHourInput(
            time: t0.add(Duration(hours: i)),
            sunAltitude: i >= 2 && i < 10 ? -30 : -10,
            moonAltitude: moonAltitude,
            cloudPercent: 5,
            aod550: aod?.call(i),
          ),
      ];

  SkyVerdict verdict(List<SkyHourInput> hours, {double illumination = 0}) {
    final (SkyVerdict? v, SkyVerdictGap? gap) = SkyVerdictCalculator.compute(
      hours: hours,
      radiance: 0,
      moonIllumination: illumination,
      elevationM: 30,
      now: hours.first.time.add(const Duration(hours: 4, minutes: 30)),
    );
    expect(gap, isNull);
    return v!;
  }

  const List<SkyState> bestToWorst = <SkyState>[
    SkyState.milkyWayVisible,
    SkyState.starrySkies,
    SkyState.planetsVisible,
    SkyState.fewStars,
  ];

  test('the recorded response parses with per-field values and the requested contract', () async {
    final Map<String, dynamic> parsed = await parse(fixture());
    expect((parsed['time'] as List<String>).length, 24);
    expect((parsed['time'] as List<String>).first, '2026-12-08T00:00:00.000Z');
    expect(parsed['aod550'], everyElement(0.6));
    expect((parsed['usAqi'] as List<int?>).first, 20);
    expect((parsed['usAqi'] as List<int?>).last, 43);
    expect((parsed['grid'] as Map<String, double?>)['elevation'], 47.0);
  });

  test('a hazy fixture AOD makes the night strictly worse than the clean-air default, and a missing AOD is counted',
      () async {
    final Map<String, dynamic> parsed = await parse(fixture());
    final DateTime t0 = DateTime.parse((parsed['time'] as List<String>).first);
    final List<double?> aod = parsed['aod550'] as List<double?>;

    final SkyVerdict hazy = verdict(night(t0, aod: (int i) => aod[i]));
    final SkyVerdict defaulted = verdict(night(t0));

    // (a) hazy air is strictly later in the best-to-worst order than the default-AOD night.
    expect(bestToWorst.indexOf(hazy.state!), greaterThan(bestToWorst.indexOf(defaulted.state!)));
    expect(defaulted.state, SkyState.milkyWayVisible);
    // (b) the missing AOD is disclosed through the count, never silently clean.
    expect(defaulted.darkHours, 8);
    expect(defaulted.aerosolDefaultedHours, defaulted.darkHours);
    expect(hazy.aerosolDefaultedHours, 0);
  });

  test('a missing AOD gives the same verdict as AOD at the clean-air reference', () async {
    final DateTime t0 = DateTime.utc(2026, 12, 8);
    final SkyVerdict missing = verdict(night(t0, moonAltitude: 60), illumination: 1);
    final SkyVerdict atReference =
        verdict(night(t0, moonAltitude: 60, aod: (int _) => AstrSkyModel.aodReference), illumination: 1);
    expect(missing.state, atReference.state);
    expect(missing.cause!.moonLoss, atReference.cause!.moonLoss);
    expect(missing.aerosolDefaultedHours, 8);
    expect(atReference.aerosolDefaultedHours, 0);
  });

  test('a bright high moon scatters more light through hazy air than through the reference air', () async {
    final Map<String, dynamic> parsed = await parse(fixture());
    final DateTime t0 = DateTime.parse((parsed['time'] as List<String>).first);
    final List<double?> aod = parsed['aod550'] as List<double?>;

    final SkyVerdict hazy = verdict(night(t0, moonAltitude: 60, aod: (int i) => aod[i]), illumination: 1);
    final SkyVerdict reference =
        verdict(night(t0, moonAltitude: 60, aod: (int _) => AstrSkyModel.aodReference), illumination: 1);

    // (c) the scattered-moonlight loss is larger and the state is not better.
    expect(hazy.cause!.moonLoss, greaterThan(reference.cause!.moonLoss));
    expect(bestToWorst.indexOf(hazy.state!), greaterThanOrEqualTo(bestToWorst.indexOf(reference.state!)));
    // And the moonlight term itself, at the zenith geometry the verdict uses.
    double moon(double aod) => AstrSkyModel.moonRatio(
          obsZenithDeg: 0,
          moonZenithDeg: 30,
          separationDeg: 30,
          phaseAngleDeg: 0,
          kV: AstrSkyModel.extinctionKV(aod550: aod, elevationM: 30),
        );
    expect(moon(0.6), greaterThan(moon(AstrSkyModel.aodReference)));
  });

  test('AQI is parsed independently and never reaches the verdict', () async {
    final Map<String, dynamic> a = fixture();
    final Map<String, dynamic> b = fixture();
    (b['hourly'] as Map<String, dynamic>)['us_aqi'] = <int>[for (int i = 0; i < 24; i++) 400 - i];

    final Map<String, dynamic> parsedA = await parse(a);
    final Map<String, dynamic> parsedB = await parse(b);
    // (d) the AQI values come through on their own...
    expect(parsedA['usAqi'], isNot(parsedB['usAqi']));
    expect((parsedB['usAqi'] as List<int?>).first, 400);

    // ...and an entirely different AQI leaves the verdict untouched.
    SkyVerdict run(Map<String, dynamic> parsed) {
      final DateTime t0 = DateTime.parse((parsed['time'] as List<String>).first);
      final List<double?> aod = parsed['aod550'] as List<double?>;
      return verdict(night(t0, moonAltitude: 60, aod: (int i) => aod[i]), illumination: 1);
    }

    final SkyVerdict va = run(parsedA);
    final SkyVerdict vb = run(parsedB);
    expect(vb.state, va.state);
    expect(vb.cause!.primary, va.cause!.primary);
    expect(vb.cause!.moonLoss, va.cause!.moonLoss);
    expect(vb.aerosolDefaultedHours, va.aerosolDefaultedHours);
  });

  test('one field missing keeps the hour, and a wrong AOD unit rejects the field, never zero', () async {
    final Map<String, dynamic> body = fixture();
    final Map<String, dynamic> hourly = body['hourly'] as Map<String, dynamic>;
    (hourly['aerosol_optical_depth'] as List<dynamic>)[3] = null;
    final Map<String, dynamic> parsed = await parse(body);
    expect((parsed['time'] as List<String>).length, 24);
    expect((parsed['aod550'] as List<double?>)[3], isNull);
    expect((parsed['usAqi'] as List<int?>)[3], 23);

    final Map<String, dynamic> wrongUnit = fixture();
    (wrongUnit['hourly_units'] as Map<String, dynamic>)['aerosol_optical_depth'] = 'ug/m3';
    final Map<String, dynamic> rejected = await parse(wrongUnit);
    expect(rejected['aod550'], everyElement(isNull));
    expect(rejected['usAqi'], isNotEmpty);
  });
}
