// Reports the largest differences between Astr's Earth-orientation port and
// the ERFA fixture: same-function parity and the IAU 2000B model cost.
// dart run scripts/ephemeris/validate_earth_orientation.dart test/fixtures/ephemeris/earth_orientation_reference.json
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/earth_orientation.dart';

void main(List<String> args) {
  final Map<String, dynamic> fixture = jsonDecode(File(args.single).readAsStringSync()) as Map<String, dynamic>;
  double sameAngle = 0;
  double sameMatrix = 0;
  double modelGast = 0;
  double modelMatrix = 0;
  double angle(double a, double b) {
    final double d = (a - b).abs() % (2 * math.pi);
    return math.min(d, 2 * math.pi - d);
  }

  double matrixDiff(Matrix3 a, Object? b) {
    double m = 0;
    final List<dynamic> rows = b! as List<dynamic>;
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 3; j++) {
        m = math.max(m, (a[i][j] - ((rows[i] as List<dynamic>)[j] as num)).abs());
      }
    }
    return m;
  }

  for (final dynamic item in fixture['cases'] as List<dynamic>) {
    final Map<String, dynamic> c = item as Map<String, dynamic>;
    final List<double> tt = (c['tt'] as List<dynamic>).map((dynamic v) => (v as num).toDouble()).toList();
    final List<double> ut = (c['ut1'] as List<dynamic>).map((dynamic v) => (v as num).toDouble()).toList();
    final (double dpsi, double deps) = nutation2000B(tt[0], tt[1]);
    final List<dynamic> nut = c['nutation'] as List<dynamic>;
    final (double g, double p, double s, double e) = precessionAngles2006(tt[0], tt[1]);
    final List<dynamic> pa = c['precessionAngles'] as List<dynamic>;
    for (final double d in <double>[
      (dpsi - (nut[0] as num)).abs(), (deps - (nut[1] as num)).abs(),
      (meanObliquity2006(tt[0], tt[1]) - (c['meanObliquity'] as num)).abs(),
      (g - (pa[0] as num)).abs(), (p - (pa[1] as num)).abs(), (s - (pa[2] as num)).abs(), (e - (pa[3] as num)).abs(),
      angle(earthRotationAngle(ut[0], ut[1]), (c['earthRotationAngle'] as num).toDouble()),
      angle(greenwichMeanSiderealTime2006(ut[0], ut[1], tt[0], tt[1]), (c['gmst06'] as num).toDouble()),
    ]) {
      sameAngle = math.max(sameAngle, d);
    }
    final Matrix3 pn = precessionNutationMatrix(tt[0], tt[1]);
    sameMatrix = math.max(sameMatrix, matrixDiff(pn, c['pnMatrix']));
    modelMatrix = math.max(modelMatrix, matrixDiff(pn, c['pnm06a']));
    modelGast = math.max(modelGast,
        angle(greenwichApparentSiderealTime(ut[0], ut[1], tt[0], tt[1]), (c['gst06a'] as num).toDouble()));
  }
  final Map<String, dynamic> limit = fixture['tolerance'] as Map<String, dynamic>;
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(<String, Object>{
    'passed': sameAngle <= (limit['sameFunctionRadians'] as num) &&
        sameMatrix <= (limit['sameFunctionMatrix'] as num) &&
        modelGast <= (limit['modelTruncationRadians'] as num) &&
        modelMatrix <= (limit['modelTruncationMatrix'] as num),
    'cases': (fixture['cases'] as List<dynamic>).length,
    'maxSameFunctionRadians': sameAngle,
    'maxSameFunctionMatrix': sameMatrix,
    'maxGastVsGst06aRadians': modelGast,
    'maxGastVsGst06aMilliarcsec': modelGast / 4.848136811095359935899141e-9,
    'maxPnVsPnm06aMatrix': modelMatrix,
    'scope': 'ERFA implementation parity and IAU 2000B model cost; no polar motion, UT1 data or apparent-sky acceptance',
  }));
}
