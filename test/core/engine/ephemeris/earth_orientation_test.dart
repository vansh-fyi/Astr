// Earth orientation port against ERFA 2.0.1 (pyerfa): same-function parity
// and the measured cost of IAU 2000B and the omitted complementary terms
// against the full IAU 2006/2000A functions. Tolerances come from the fixture.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/earth_orientation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final Map<String, dynamic> fixture = jsonDecode(
      File('test/fixtures/ephemeris/earth_orientation_reference.json').readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> limit = fixture['tolerance'] as Map<String, dynamic>;
  final double same = (limit['sameFunctionRadians'] as num).toDouble();
  final double sameMatrix = (limit['sameFunctionMatrix'] as num).toDouble();
  final double model = (limit['modelTruncationRadians'] as num).toDouble();
  final double modelMatrix = (limit['modelTruncationMatrix'] as num).toDouble();

  List<double> pair(Object? v) => (v! as List<dynamic>).map((dynamic x) => (x as num).toDouble()).toList();
  double angleDiff(double a, double b) {
    final double d = (a - b).abs() % (2 * math.pi);
    return math.min(d, 2 * math.pi - d);
  }

  void expectMatrix(Matrix3 actual, Object? expected, double tolerance) {
    final List<dynamic> rows = expected! as List<dynamic>;
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 3; j++) {
        expect(actual[i][j], closeTo(((rows[i] as List<dynamic>)[j] as num).toDouble(), tolerance));
      }
    }
  }

  for (final dynamic item in fixture['cases'] as List<dynamic>) {
    final Map<String, dynamic> c = item as Map<String, dynamic>;
    final List<double> tt = pair(c['tt']);
    final List<double> ut1 = pair(c['ut1']);
    group('TT ${tt[0]} + ${tt[1]}', () {
      test('nutation, obliquity and precession angles match ERFA', () {
        final (double dpsi, double deps) = nutation2000B(tt[0], tt[1]);
        expect(dpsi, closeTo(pair(c['nutation'])[0], same));
        expect(deps, closeTo(pair(c['nutation'])[1], same));
        expect(meanObliquity2006(tt[0], tt[1]), closeTo((c['meanObliquity'] as num).toDouble(), same));
        final (double g, double p, double s, double e) = precessionAngles2006(tt[0], tt[1]);
        final List<double> want = pair(c['precessionAngles']);
        expect(<double>[g, p, s, e], <Matcher>[for (final double w in want) closeTo(w, same)]);
      });
      test('precession-nutation matrix matches ERFA fw2m', () {
        expectMatrix(precessionNutationMatrix(tt[0], tt[1]), c['pnMatrix'], sameMatrix);
      });
      test('Earth rotation angle and GMST match ERFA', () {
        expect(angleDiff(earthRotationAngle(ut1[0], ut1[1]), (c['earthRotationAngle'] as num).toDouble()),
            lessThan(same));
        expect(angleDiff(greenwichMeanSiderealTime2006(ut1[0], ut1[1], tt[0], tt[1]), (c['gmst06'] as num).toDouble()),
            lessThan(same));
      });
      test('the model choice stays within its budget against IAU 2006/2000A', () {
        expect(angleDiff(greenwichApparentSiderealTime(ut1[0], ut1[1], tt[0], tt[1]), (c['gst06a'] as num).toDouble()),
            lessThan(model));
        expectMatrix(precessionNutationMatrix(tt[0], tt[1]), c['pnm06a'], modelMatrix);
      });
    });
  }

  test('celestial-to-terrestrial is a proper rotation', () {
    final Matrix3 r = celestialToTerrestrial(2460229.5, 0.875, 2460229.5, 0.8758);
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 3; j++) {
        double dot = 0;
        for (int k = 0; k < 3; k++) {
          dot += r[i][k] * r[j][k];
        }
        expect(dot, closeTo(i == j ? 1 : 0, 1e-14));
      }
    }
  });
}
