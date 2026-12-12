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
  double number(Object? value) => (value! as num).toDouble();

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
}
