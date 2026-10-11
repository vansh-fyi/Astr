import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/stellar_aberration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> fixture = jsonDecode(File(
      'test/fixtures/ephemeris/observer_layer_reference.json').readAsStringSync()) as Map<String, dynamic>;
  for (final dynamic item in fixture['receptionPositions'] as List<dynamic>) {
    final Map<String, dynamic> row = item as Map<String, dynamic>;
    test('CSPICE CN+S ${row['target']} at ${row['receptionTdbSeconds']}', () {
      final List<double> result = stellarAberration(
        positionKm: (row['j2000Km'] as List<dynamic>).cast<double>(),
        observerBarycentricVelocityKmPerSecond:
            (row['observerVelocityKmPerSecond'] as List<dynamic>).cast<double>(),
      );
      for (int i = 0; i < 3; i++) {
        expect(result[i], closeTo((row['stellarJ2000Km'] as List<dynamic>)[i] as num,
            (fixture['tolerance'] as Map<String, dynamic>)['stellarPositionKm'] as num));
      }
    });
  }
  test('zero and radial velocity leave direction unchanged', () {
    for (final double speed in <double>[0, 30, -30]) {
      expect(stellarAberration(positionKm: <double>[1, 0, 0],
          observerBarycentricVelocityKmPerSecond: <double>[speed, 0, 0]), <double>[1, 0, 0]);
    }
    expect(stellarAberration(positionKm: <double>[0, 0, 0],
        observerBarycentricVelocityKmPerSecond: <double>[0, 30, 0]), <double>[0, 0, 0]);
  });
  test('rejects malformed vectors and nonphysical speed', () {
    for (final List<double> velocity in <List<double>>[
      <double>[0, 0], <double>[double.nan, 0, 0],
      <double>[299792.458, 0, 0], <double>[0, -300000, 0],
    ]) {
      expect(() => stellarAberration(positionKm: <double>[1, 2, 3],
          observerBarycentricVelocityKmPerSecond: velocity), throwsArgumentError);
    }
    expect(() => stellarAberration(positionKm: <double>[double.infinity, 0, 0],
        observerBarycentricVelocityKmPerSecond: <double>[0, 0, 0]), throwsArgumentError);
  });
}
