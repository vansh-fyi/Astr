// AstrTime and AstrCurves: the Dart side of the Time rules (website/content/
// time.mdx). The values are read back from website/content/data/time-fit.json,
// the same data scale.css and tokens.ts are checked against, so a drift in any
// duration or orbit curve fails here.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/design/astr_time.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _data() => jsonDecode(
        File('website/content/data/time-fit.json').readAsStringSync())
    as Map<String, dynamic>;

int _ladderMs(Map<String, dynamic> data, int f) {
  final List<dynamic> steps =
      (data['ladder'] as Map<String, dynamic>)['steps'] as List<dynamic>;
  final Map<String, dynamic> step = steps
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['f'] == f);
  return step['ms'] as int;
}

List<double> _points(Map<String, dynamic> data, String kind) {
  final Map<String, dynamic> kinds =
      (data['fit'] as Map<String, dynamic>)['kinds'] as Map<String, dynamic>;
  final Map<String, dynamic> kepler =
      (kinds[kind] as Map<String, dynamic>)['kepler'] as Map<String, dynamic>;
  return (kepler['points'] as List<dynamic>)
      .map((dynamic p) => (p as num).toDouble())
      .toList();
}

void _expectCubic(Cubic curve, List<double> p) {
  expect(curve.a, p[0]);
  expect(curve.b, p[1]);
  expect(curve.c, p[2]);
  expect(curve.d, p[3]);
}

void _expectMonotoneEndpoints(Curve curve) {
  expect(curve.transform(0), 0);
  expect(curve.transform(1), 1);
  double previous = curve.transform(0);
  for (int i = 1; i <= 200; i++) {
    final double value = curve.transform(i / 200);
    expect(value, greaterThanOrEqualTo(previous - 1e-12),
        reason: 'not monotone at ${i / 200}');
    previous = value;
  }
}

void main() {
  final Map<String, dynamic> data = _data();

  group('AstrTime', () {
    test('the six interface steps are the ladder of time-fit.json', () {
      expect(AstrTime.f13, Duration(milliseconds: _ladderMs(data, 13)));
      expect(AstrTime.f21, Duration(milliseconds: _ladderMs(data, 21)));
      expect(AstrTime.f34, Duration(milliseconds: _ladderMs(data, 34)));
      expect(AstrTime.f55, Duration(milliseconds: _ladderMs(data, 55)));
      expect(AstrTime.f89, Duration(milliseconds: _ladderMs(data, 89)));
      expect(AstrTime.f144, Duration(milliseconds: _ladderMs(data, 144)));
    });

    test('the steps are 47, 96, 198, 408, 840 and 1728 ms', () {
      expect(AstrTime.f13.inMilliseconds, 47);
      expect(AstrTime.f21.inMilliseconds, 96);
      expect(AstrTime.f34.inMilliseconds, 198);
      expect(AstrTime.f55.inMilliseconds, 408);
      expect(AstrTime.f89.inMilliseconds, 840);
      expect(AstrTime.f144.inMilliseconds, 1728);
    });

    test('times gives the 2P and 4P loop periods', () {
      expect(AstrTime.times(AstrTime.f144, 2), const Duration(milliseconds: 3456));
      expect(AstrTime.times(AstrTime.f144, 4), const Duration(milliseconds: 6912));
      expect(AstrTime.times(AstrTime.f55, 1), AstrTime.f55);
    });
  });

  group('AstrCurves', () {
    test('orbitOut has the out fit points of time-fit.json', () {
      _expectCubic(AstrCurves.orbitOut, _points(data, 'out'));
      _expectCubic(AstrCurves.orbitOut, <double>[0.325, 0.519, 0.637, 1]);
    });

    test('orbitOut is monotone from 0 to 1', () {
      _expectMonotoneEndpoints(AstrCurves.orbitOut);
    });
  });
}
