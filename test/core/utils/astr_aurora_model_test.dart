import 'dart:convert';
import 'dart:io';

import 'package:astr/core/utils/astr_aurora_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> vectors = jsonDecode(
    File('test/fixtures/astr_aurora.vectors.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  Map<String, dynamic> table(String name) =>
      vectors[name] as Map<String, dynamic>;
  List<Map<String, dynamic>> cases(String name) =>
      (table(name)['cases'] as List<dynamic>).cast<Map<String, dynamic>>();
  double number(Object? value) =>
      value is String ? double.parse(value) : (value! as num).toDouble();
  double? optionalNumber(Object? value) => value == null ? null : number(value);

  test('IGRF-14 dipole constants and eligibility threshold', () {
    final Map<String, double> constants = <String, double>{
      'g10': AstrAuroraModel.g10,
      'g11': AstrAuroraModel.g11,
      'h11': AstrAuroraModel.h11,
      'b0': AstrAuroraModel.b0,
      'pole_lat_deg': AstrAuroraModel.poleLatDeg,
      'pole_lon_deg': AstrAuroraModel.poleLonDeg,
      'eligible_min_deg': AstrAuroraModel.eligibleMinDeg,
    };
    final double tolerance = number(table('constants')['tolerance']);
    for (final Map<String, dynamic> c in cases('constants')) {
      final String name = c['name'] as String;
      expect(constants[name], closeTo(number(c['value']), tolerance),
          reason: name);
    }
  });

  test('dipole latitude of places in both hemispheres', () {
    final double tolerance = number(table('dipole_latitude')['tolerance']);
    for (final Map<String, dynamic> c in cases('dipole_latitude')) {
      expect(
        AstrAuroraModel.dipoleLatitudeDeg(number(c['lat']), number(c['lon'])),
        closeTo(number(c['phi']), tolerance),
        reason: c['name'] as String,
      );
    }
  });

  test('place eligibility', () {
    for (final Map<String, dynamic> c in cases('eligibility')) {
      expect(
        AstrAuroraModel.eligible(number(c['lat']), number(c['lon'])),
        c['eligible'],
        reason: c['name'] as String,
      );
    }
  });

  test('latitude-level eligibility includes 45 degrees in both hemispheres',
      () {
    for (final Map<String, dynamic> c in cases('latitude_level')) {
      final double latitude = number(c['phi']);
      expect(AstrAuroraModel.eligibleDipoleLatitude(latitude), c['eligible'],
          reason: 'latitude $latitude');
    }
  });

  test('Kp thresholds match NOAA and the cited ramp', () {
    final double tolerance = number(table('k_need')['tolerance']);
    for (final Map<String, dynamic> c in cases('k_need')) {
      final double? actual = AstrAuroraModel.kNeed(number(c['phi']));
      expect(
          actual,
          c['expected'] == null
              ? isNull
              : closeTo(number(c['expected']), tolerance),
          reason: 'latitude ${c['phi']}');
    }
  });

  test('chance bands use exact boundaries and unrounded thirds', () {
    for (final Map<String, dynamic> c in cases('chance_level')) {
      final AuroraLevel? level =
          AstrAuroraModel.chanceLevel(number(c['kp']), number(c['phi']));
      expect(level?.name, c['expected'],
          reason: 'Kp ${c['kp']} at latitude ${c['phi']}');
    }
  });

  test('viewing notes follow precedence and ignore unusable inputs', () {
    for (final Map<String, dynamic> c in cases('blocker')) {
      final AuroraBlocker blocker = AstrAuroraModel.blocker(
        sunAltitudeDeg: optionalNumber(c['sun_altitude_deg']),
        cloudFraction: optionalNumber(c['cloud_fraction']),
        moonAltitudeDeg: optionalNumber(c['moon_altitude_deg']),
        moonIllumination: optionalNumber(c['moon_illumination']),
        zone: optionalNumber(c['zone']),
      );
      expect(blocker.name, c['expected'], reason: c['name'] as String);
    }
  });

  test('assessment keeps the level independent of the viewing note', () {
    final double tolerance = number(table('assessment')['tolerance']);
    for (final Map<String, dynamic> c in cases('assessment')) {
      final String name = c['name'] as String;
      final double latitude = number(c['lat']);
      final double longitude = number(c['lon']);
      if (c.containsKey('eligible')) {
        expect(AstrAuroraModel.eligible(latitude, longitude), c['eligible'],
            reason: name);
      }
      final AuroraAssessment? assessment = AstrAuroraModel.assess(
        number(c['kp']),
        latitude,
        longitude,
        sunAltitudeDeg: optionalNumber(c['sun_altitude_deg']),
        cloudFraction: optionalNumber(c['cloud_fraction']),
        moonAltitudeDeg: optionalNumber(c['moon_altitude_deg']),
        moonIllumination: optionalNumber(c['moon_illumination']),
        zone: optionalNumber(c['zone']),
      );
      final Map<String, dynamic>? expected =
          c['expected'] as Map<String, dynamic>?;
      if (expected == null) {
        expect(assessment, isNull, reason: name);
      } else {
        expect(assessment, isNotNull, reason: name);
        expect(assessment!.level.name, expected['level'], reason: name);
        expect(assessment.blocker.name, expected['blocker'], reason: name);
        expect(assessment.kNeed, closeTo(number(expected['k_need']), tolerance),
            reason: name);
        expect(assessment.dipoleLatitude,
            closeTo(number(expected['dipole_latitude']), tolerance),
            reason: name);
      }
    }
  });

  test('bin starts are in UTC even across local half-hour offsets', () {
    for (final Map<String, dynamic> c in cases('kp_bin')) {
      final int epoch =
          DateTime.parse(c['instant'] as String).millisecondsSinceEpoch ~/ 1000;
      expect(epoch, c['epoch']);
      expect(AstrAuroraModel.kpBinStartEpoch(epoch), c['expected'],
          reason: c['name'] as String);
    }
  });

  test('display rounds half up with no clamping', () {
    for (final Map<String, dynamic> c in cases('kp_display')) {
      expect(AstrAuroraModel.kpDisplay(number(c['kp'])), c['expected'],
          reason: 'Kp ${c['kp']}');
    }
  });
}
