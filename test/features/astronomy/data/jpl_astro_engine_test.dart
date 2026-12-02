// JplAstroEngine on the bundled DE442s: magnitudes and the Moon's phase angle
// against Astronomy Engine (formula parity; different ephemerides), Moon
// illumination against CSPICE, and positions from the validated chain.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../scripts/ephemeris/validate_phase11_topocentric.dart'
    show positionErrorArcsec;

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/ephemeris/$name').readAsStringSync()) as Map<String, dynamic>;

T _right<T>(Either<Failure, T> result) => result.fold((Failure f) => throw StateError(f.message), (T v) => v);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  late JplAstroEngine sut;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
    sut = JplAstroEngine(loadKernel: () async => kernel);
  });

  test('the bundled engine Moon direction matches CSPICE at the nominal site', () async {
    final Map<String, dynamic> fixture = _fixture('phase11_topocentric_reference.json');
    final Map<String, dynamic> reference =
        (fixture['cases'] as List<dynamic>).single as Map<String, dynamic>;
    expect(JplObservingEphemeris.naifId(CelestialBody.moon), reference['target']);
    expect(reference['heightMetres'], 0);
    final CelestialPosition moon = _right(await JplAstroEngine().getPosition(
      body: CelestialBody.moon,
      time: DateTime.parse(reference['utc'] as String),
      latitude: (reference['latitude'] as num).toDouble(),
      longitude: (reference['longitude'] as num).toDouble(),
    ));
    final Map<String, dynamic> tolerance = fixture['tolerance'] as Map<String, dynamic>;
    expect(positionErrorArcsec(reference, moon.altitude, moon.azimuth),
        lessThanOrEqualTo(tolerance['utcVerifiedHeightArcsec'] as num));
  });

  test('magnitudes and the Moon phase angle match Astronomy Engine', () async {
    final Map<String, dynamic> fixture = _fixture('magnitude_reference.json');
    final Map<String, dynamic> tolerance = fixture['tolerance'] as Map<String, dynamic>;
    final Map<int, CelestialBody> byId = <int, CelestialBody>{
      for (final CelestialBody b in CelestialBody.values) JplObservingEphemeris.naifId(b): b,
    };
    for (final dynamic c in fixture['cases'] as List<dynamic>) {
      final Map<String, dynamic> row = c as Map<String, dynamic>;
      final DateTime time = DateTime.parse(row['utc'] as String);
      final MoonPhaseInfo moon = _right(await sut.getMoonPhaseInfo(time: time));
      expect(moon.phaseAngle, closeTo((row['moonPhaseAngle'] as num).toDouble(),
          (tolerance['moonPhaseAngleDegrees'] as num).toDouble()), reason: '${row['utc']} phase');
      for (final dynamic b in row['bodies'] as List<dynamic>) {
        final Map<String, dynamic> body = b as Map<String, dynamic>;
        final CelestialPosition p = _right(await sut.getPosition(
            body: byId[body['target']]!, time: time, latitude: 51.48, longitude: 0));
        expect(p.magnitude, closeTo((body['magnitude'] as num).toDouble(), (tolerance['magnitude'] as num).toDouble()),
            reason: '${row['utc']} ${body['target']}');
      }
    }
  });

  test('Moon illumination matches CSPICE phaseq', () async {
    final Map<String, dynamic> fixture = _fixture('moon_illumination_reference.json');
    for (final dynamic c in fixture['cases'] as List<dynamic>) {
      final Map<String, dynamic> row = c as Map<String, dynamic>;
      final MoonPhaseInfo moon = _right(await sut.getMoonPhaseInfo(time: DateTime.parse(row['utc'] as String)));
      expect(moon.illumination, closeTo((row['illuminatedFraction'] as num).toDouble(), 1e-6));
    }
  });

  test('positions agree with the observing ephemeris; stars use the fixed path', () async {
    final DateTime time = DateTime.utc(2026, 7, 15, 20);
    final CelestialPosition jupiter =
        _right(await sut.getPosition(body: CelestialBody.jupiter, time: time, latitude: -33.86, longitude: 151.21));
    final double curve = (await JplObservingEphemeris(loadKernel: () async => kernel)
            .calculateAltitudeTrajectory(body: CelestialBody.jupiter, startTime: time, lat: -33.86, long: 151.21,
                duration: Duration.zero))
        .single
        .value;
    expect(jupiter.altitude, curve);
    final CelestialPosition vega = _right(await sut.getDeepSkyPosition(
        ra: 279.234735, dec: 38.783689, name: 'Vega', time: DateTime.utc(2026, 7, 15, 22), latitude: 51.48, longitude: 0));
    expect(vega.altitude, greaterThan(60));
  });

  test('a calculation failure is a typed failure, never a default value', () async {
    final JplAstroEngine broken = JplAstroEngine(loadKernel: () async => throw StateError('no kernel'));
    expect((await broken.getMoonPhaseInfo(time: DateTime.utc(2026))).isLeft(), isTrue);
    expect((await broken.getPosition(body: CelestialBody.moon, time: DateTime.utc(2026), latitude: 0, longitude: 0)).isLeft(),
        isTrue);
  });
}
