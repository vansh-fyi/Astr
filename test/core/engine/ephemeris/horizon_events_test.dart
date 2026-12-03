// Rise/set search and refraction on synthetic altitude curves with exact
// answers. Accuracy on real ephemerides is checked against the independent
// CSPICE event reference by scripts/ephemeris/validate_events.dart.
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/horizon_events.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 12);
  double hours(DateTime t) => t.difference(t0).inMicroseconds / 3.6e9;

  test('a sinusoidal day gives one rise and one set at the exact crossings',
      () {
    // Altitude = 30 sin(2 pi (h - 6) / 24): crosses -0.8333 deg slightly before 6 h and after 18 h.
    double alt(DateTime t) => 30 * math.sin(2 * math.pi * (hours(t) - 6) / 24);
    final HorizonEvents r = findHorizonEvents(
        altitudeAt: alt,
        eventAltitude: (_) => sunEventAltitudeDegrees,
        start: t0,
        end: t0.add(const Duration(days: 1)));
    expect(r, isA<EventsFound>());
    final List<HorizonEvent> e = (r as EventsFound).events;
    expect(e.map((HorizonEvent x) => x.kind),
        <HorizonEventKind>[HorizonEventKind.rise, HorizonEventKind.set]);
    final double offset =
        math.asin(sunEventAltitudeDegrees / 30) * 24 / (2 * math.pi);
    expect(hours(e[0].utc), closeTo(6 + offset, 1 / 36000));
    expect(hours(e[1].utc), closeTo(18 - offset, 1 / 36000));
  });

  test('no crossing is a typed outcome, never a null', () {
    expect(
        findHorizonEvents(
            altitudeAt: (_) => 10,
            eventAltitude: (_) => pointEventAltitudeDegrees,
            start: t0,
            end: t0.add(const Duration(days: 1))),
        isA<AlwaysAbove>());
    expect(
        findHorizonEvents(
            altitudeAt: (_) => -20,
            eventAltitude: (_) => pointEventAltitudeDegrees,
            start: t0,
            end: t0.add(const Duration(days: 1))),
        isA<AlwaysBelow>());
  });

  test('a moving event altitude is honoured', () {
    // Constant altitude 0; the threshold rises through it at 12 h.
    final HorizonEvents r = findHorizonEvents(
        altitudeAt: (_) => 0,
        eventAltitude: (DateTime t) => (hours(t) - 12) / 10,
        start: t0,
        end: t0.add(const Duration(days: 1)));
    final List<HorizonEvent> e = (r as EventsFound).events;
    expect(e.single.kind, HorizonEventKind.set);
    expect(hours(e.single.utc), closeTo(12, 1 / 36000));
  });

  test('the Moon threshold follows its distance; bad distances are rejected',
      () {
    expect(
        moonEventAltitudeDegrees(384400), closeTo(-(34 + 15.54) / 60, 0.005));
    expect(moonEventAltitudeDegrees(356500),
        lessThan(moonEventAltitudeDegrees(406700)));
    for (final double d in <double>[double.nan, 1000, -5]) {
      expect(() => moonEventAltitudeDegrees(d), throwsArgumentError);
    }
  });

  test('standard event altitudes', () {
    expect(sunEventAltitudeDegrees, closeTo(-0.8333, 1e-4));
    expect(pointEventAltitudeDegrees, closeTo(-0.5667, 1e-4));
  });

  test(
      'display refraction is about 29 arcmin at the horizon and vanishes at the zenith',
      () {
    expect(refractionArcminutes(0), closeTo(29.0, 0.1));
    expect(refractionArcminutes(45), closeTo(1.0, 0.05));
    expect(refractionArcminutes(90), closeTo(0, 0.001));
    expect(refractionArcminutes(-5), refractionArcminutes(-1));
  });

  test('invalid windows are rejected', () {
    expect(
        () => findHorizonEvents(
            altitudeAt: (_) => 0, eventAltitude: (_) => 0, start: t0, end: t0),
        throwsArgumentError);
    expect(
        () => findHorizonEvents(
            altitudeAt: (_) => 0,
            eventAltitude: (_) => 0,
            start: DateTime(2026),
            end: DateTime(2027)),
        throwsArgumentError);
  });

  group('qualified search', () {
    DateTime atSeconds(int s) => t0.add(Duration(seconds: s));
    double seconds(DateTime t) => t.difference(t0).inMicroseconds / 1e6;

    HorizonSearchReport search(
      double Function(DateTime) residual, {
      int start = 0,
      int end = 600,
      int maxEvaluations = 4096,
    }) =>
        searchHorizonEvents(
          altitudeAt: residual,
          eventAltitude: (_) => 0,
          start: atSeconds(start),
          end: atSeconds(end),
          maxEvaluations: maxEvaluations,
        );

    test('two strict crossings inside one coarse sample survive', () {
      final HorizonSearchReport report = search((DateTime t) {
        final double x = seconds(t) - 280;
        return (400 - x * x) * 1e-7;
      });
      expect(report.isComplete, isTrue);
      expect(report.crossings.map((HorizonEvent e) => e.kind),
          HorizonEventKind.values);
      expect(seconds(report.crossings.first.utc), closeTo(260, 0.1));
      expect(seconds(report.crossings.last.utc), closeTo(300, 0.1));
      expect(report.wholeWindowSide, isNull);
    });

    test('an exact touch from either side never produces a crossing', () {
      for (final int side in <int>[-1, 1]) {
        final HorizonSearchReport report = search((DateTime t) {
          final double x = seconds(t) - 300;
          return side * x * x * 1e-7;
        });
        expect(report.crossings, isEmpty);
        expect(report.isComplete, isFalse);
        expect(report.wholeWindowSide, isNull);
      }
    });

    test('a remote failed span preserves a strict rise and withholds absence',
        () {
      double residual(DateTime t) {
        final double s = seconds(t);
        return s >= 1600 && s <= 2200 ? double.nan : (s - 240) * 0.001;
      }

      final HorizonSearchReport report = search(residual, end: 2400);
      expect(report.crossings.single.kind, HorizonEventKind.rise);
      expect(seconds(report.crossings.single.utc), closeTo(240, 0.1));
      expect(report.isComplete, isFalse);
      expect(report.unresolvedSpans, isNotEmpty);
      expect(report.unresolvedSpans.first.cause,
          HorizonUnresolvedCause.invalidSample);
      expect(report.wholeWindowSide, isNull);
      expect(
        () => findHorizonEvents(
          altitudeAt: residual,
          eventAltitude: (_) => 0,
          start: t0,
          end: atSeconds(2400),
        ),
        throwsA(isA<HorizonSearchIndeterminate>()),
      );
    });

    test('evaluation budget cannot produce a whole-window claim', () {
      int samples = 0;
      final HorizonSearchReport report = search((_) {
        samples++;
        return 0;
      }, maxEvaluations: 8);
      expect(samples, 8);
      expect(report.unresolvedSpans.last.cause,
          HorizonUnresolvedCause.evaluationBudget);
      expect(report.crossings, isEmpty);
      expect(report.wholeWindowSide, isNull);
    });

    test('a midnight crossing belongs exactly to the window that starts there',
        () {
      double residual(DateTime t) => seconds(t) * 0.001;
      final HorizonSearchReport previous =
          search(residual, start: -600, end: 0);
      final HorizonSearchReport next = search(residual);
      expect(previous.isComplete, isTrue);
      expect(previous.crossings, isEmpty);
      expect(previous.wholeWindowSide, HorizonSide.below);
      expect(next.isComplete, isTrue);
      expect(next.crossings.single.utc, t0);
      expect(next.crossings.single.kind, HorizonEventKind.rise);
    });
  });
}
