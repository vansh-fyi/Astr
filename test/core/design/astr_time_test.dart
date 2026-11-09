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

List<double> _spring(Map<String, dynamic> data, String which) {
  final Map<String, dynamic> spring = data['spring'] as Map<String, dynamic>;
  final Map<String, dynamic> linear = (spring[which]
      as Map<String, dynamic>)['linear'] as Map<String, dynamic>;
  final List<double> values = (linear['values'] as List<dynamic>)
      .map((dynamic v) => (v as num).toDouble())
      .toList();
  // The CSS string of the same data must hold the same numbers.
  final String css = linear['value'] as String;
  final List<double> fromCss = css
      .substring('linear('.length, css.length - 1)
      .split(',')
      .map((String v) => double.parse(v.trim()))
      .toList();
  if (fromCss.length != values.length ||
      Iterable<int>.generate(values.length)
          .any((int i) => fromCss[i] != values[i])) {
    throw StateError('$which: value and values of time-fit.json disagree');
  }
  return values;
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

    test('orbitIn has the in fit points of time-fit.json', () {
      _expectCubic(AstrCurves.orbitIn, _points(data, 'in'));
      _expectCubic(AstrCurves.orbitIn, <double>[0.358, 0, 0.667, 0.484]);
    });

    test('orbitInOut has the inOut fit points of time-fit.json', () {
      _expectCubic(AstrCurves.orbitInOut, _points(data, 'inOut'));
      _expectCubic(AstrCurves.orbitInOut, <double>[0.357, 0, 0.629, 1]);
    });

    test('orbitIn and orbitInOut are monotone from 0 to 1', () {
      _expectMonotoneEndpoints(AstrCurves.orbitIn);
      _expectMonotoneEndpoints(AstrCurves.orbitInOut);
    });

    test('linear is the identity', () {
      for (int i = 0; i <= 100; i++) {
        expect(AstrCurves.linear.transform(i / 100), i / 100);
      }
    });
  });

  group('AstrCurves.spring', () {
    final List<double> bouncy = _spring(data, 'bouncy');

    test('holds 101 samples and transform(i / 100) is sample i', () {
      expect(bouncy.length, 101);
      for (int i = 0; i <= 100; i++) {
        expect(AstrCurves.spring.transform(i / 100), closeTo(bouncy[i], 1e-9),
            reason: 'sample $i');
      }
    });

    test('interpolates linearly between samples', () {
      for (int i = 0; i < 100; i++) {
        final double mid = (i + 0.5) / 100;
        expect(AstrCurves.spring.transform(mid),
            closeTo((bouncy[i] + bouncy[i + 1]) / 2, 1e-9),
            reason: 'between $i and ${i + 1}');
      }
    });

    test('starts at 0, ends at 1 and overshoots by 27.3 percent', () {
      expect(AstrCurves.spring.transform(0), 0);
      expect(AstrCurves.spring.transform(1), 1);
      double peak = 0;
      for (int i = 0; i <= 1000; i++) {
        final double v = AstrCurves.spring.transform(i / 1000);
        if (v > peak) peak = v;
      }
      expect(peak, greaterThan(1.27));
      expect(peak, lessThan(1.28));
    });
  });

  group('AstrCurves.springSoft', () {
    final List<double> soft = _spring(data, 'soft');

    test('holds 100 samples spread evenly over 0 to 1', () {
      expect(soft.length, 100);
      for (int i = 0; i < 100; i++) {
        expect(AstrCurves.springSoft.transform(i / 99), closeTo(soft[i], 1e-9),
            reason: 'sample $i');
      }
    });

    test('interpolates linearly between samples', () {
      for (int i = 0; i < 99; i++) {
        final double mid = (i + 0.5) / 99;
        expect(AstrCurves.springSoft.transform(mid),
            closeTo((soft[i] + soft[i + 1]) / 2, 1e-9),
            reason: 'between $i and ${i + 1}');
      }
    });

    test('starts at 0, ends at 1 and peaks at 1.0845', () {
      expect(AstrCurves.springSoft.transform(0), 0);
      expect(AstrCurves.springSoft.transform(1), 1);
      // A straight line between samples peaks at a sample, which lies on i / 99.
      double peak = 0;
      for (int i = 0; i <= 99; i++) {
        final double v = AstrCurves.springSoft.transform(i / 99);
        if (v > peak) peak = v;
      }
      expect(peak, closeTo(1.0845, 1e-9));
    });
  });
}
