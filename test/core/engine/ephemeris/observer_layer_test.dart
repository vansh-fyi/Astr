import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/geodetic_site.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> fixture = jsonDecode(
      File('test/fixtures/ephemeris/observer_layer_reference.json')
          .readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> limits =
      fixture['tolerance'] as Map<String, dynamic>;
  for (final dynamic item in fixture['utc'] as List<dynamic>) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    test('UTC to TDB matches pinned CSPICE at ${row['utc']}', () {
      final DateTime utc = DateTime.parse(row['utc'] as String);
      final UtcTaiOffset offset = UtcTaiOffset(
          startUtc: utc,
          endUtc: utc.add(const Duration(microseconds: 1)),
          seconds: row['taiMinusUtcSeconds'] as int,
          source: 'naif0012.tls fixture');
      expect(EphemerisTime.utcToTdbSeconds(utc, offset),
          closeTo(row['tdbSeconds'] as num, limits['timeSeconds'] as num));
    });
  }
  for (final dynamic item in fixture['tt'] as List<dynamic>) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    test('TT to TDB matches pinned CSPICE at ${row['ttSeconds']}', () {
      expect(EphemerisTime.ttToTdbSeconds((row['ttSeconds'] as num).toDouble()),
          closeTo(row['tdbSeconds'] as num, limits['timeSeconds'] as num));
    });
  }
  final Map<String, dynamic> ellipsoid =
      fixture['ellipsoid'] as Map<String, dynamic>;
  for (final dynamic item in fixture['sites'] as List<dynamic>) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    test(
        'ellipsoid position matches CSPICE at ${row['latitudeDegrees']}, ${row['longitudeDegrees']}',
        () {
      final List<double> actual = geodeticToBodyFixed(
          latitudeDegrees: (row['latitudeDegrees'] as num).toDouble(),
          longitudeDegrees: (row['longitudeDegrees'] as num).toDouble(),
          ellipsoidHeightMetres:
              (row['ellipsoidHeightMetres'] as num).toDouble(),
          equatorialRadiusKm:
              (ellipsoid['equatorialRadiusKm'] as num).toDouble(),
          flattening: (ellipsoid['flattening'] as num).toDouble());
      final List<dynamic> expected = row['bodyFixedKm'] as List<dynamic>;
      for (int i = 0; i < 3; i++) {
        expect(actual[i],
            closeTo(expected[i] as num, limits['bodyFixedKm'] as num));
      }
    });
  }
  test('offset validity is bounded and cannot silently extend past expiry', () {
    final DateTime start = DateTime.utc(2017);
    final DateTime end = DateTime.utc(2017, 2);
    final UtcTaiOffset offset = UtcTaiOffset(
        startUtc: start,
        endUtc: end,
        seconds: 37,
        source: 'test interval, not a production bulletin');
    expect(() => EphemerisTime.utcToTdbSeconds(end, offset), throwsStateError);
    expect(
        () => EphemerisTime.utcToTdbSeconds(
            start.subtract(const Duration(microseconds: 1)), offset),
        throwsStateError);
    expect(() => EphemerisTime.utcToTdbSeconds(DateTime(2017), offset),
        throwsArgumentError);
    expect(
        () => UtcTaiOffset(
            startUtc: DateTime.utc(1971),
            endUtc: start,
            seconds: 10,
            source: 'test'),
        throwsArgumentError);
    expect(() => EphemerisTime.ttToTdbSeconds(double.nan), throwsArgumentError);
  });
  test('invalid geodetic inputs are rejected', () {
    expect(
        () => geodeticToBodyFixed(
            latitudeDegrees: 90,
            longitudeDegrees: 0,
            ellipsoidHeightMetres: 0,
            equatorialRadiusKm: 1e308,
            flattening: 1 - 1e-15),
        throwsArgumentError);
    for (final double latitude in <double>[91, -91, double.nan]) {
      expect(
          () => geodeticToBodyFixed(
              latitudeDegrees: latitude,
              longitudeDegrees: 0,
              ellipsoidHeightMetres: 0,
              equatorialRadiusKm: 6378.137,
              flattening: 1 / 298.257223563),
          throwsArgumentError);
    }
    expect(
        () => geodeticToBodyFixed(
            latitudeDegrees: 0,
            longitudeDegrees: 0,
            ellipsoidHeightMetres: 0,
            equatorialRadiusKm: 6378.137,
            flattening: 1),
        throwsArgumentError);
  });
}
