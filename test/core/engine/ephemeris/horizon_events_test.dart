// Rise/set search and refraction on synthetic altitude curves with exact
// answers. Accuracy on real ephemerides is checked against the independent
// CSPICE event reference by scripts/ephemeris/validate_events.dart.
import 'dart:math' as math;

import 'package:astr/core/engine/ephemeris/horizon_events.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime t0 = DateTime.utc(2026, 10, 12);
  double hours(DateTime t) => t.difference(t0).inMicroseconds / 3.6e9;

  test('a sinusoidal day gives one rise and one set at the exact crossings', () {
    // Altitude = 30 sin(2 pi (h - 6) / 24): crosses -0.8333 deg slightly before 6 h and after 18 h.
    double alt(DateTime t) => 30 * math.sin(2 * math.pi * (hours(t) - 6) / 24);
    final HorizonEvents r = findHorizonEvents(
        altitudeAt: alt, eventAltitude: (_) => sunEventAltitudeDegrees, start: t0, end: t0.add(const Duration(days: 1)));
    expect(r, isA<EventsFound>());
    final List<HorizonEvent> e = (r as EventsFound).events;
    expect(e.map((HorizonEvent x) => x.kind), <HorizonEventKind>[HorizonEventKind.rise, HorizonEventKind.set]);
    final double offset = math.asin(sunEventAltitudeDegrees / 30) * 24 / (2 * math.pi);
    expect(hours(e[0].utc), closeTo(6 + offset, 1 / 36000));
    expect(hours(e[1].utc), closeTo(18 - offset, 1 / 36000));
  });

  test('no crossing is a typed outcome, never a null', () {
    expect(findHorizonEvents(altitudeAt: (_) => 10, eventAltitude: (_) => pointEventAltitudeDegrees,
        start: t0, end: t0.add(const Duration(days: 1))), isA<AlwaysAbove>());
    expect(findHorizonEvents(altitudeAt: (_) => -20, eventAltitude: (_) => pointEventAltitudeDegrees,
        start: t0, end: t0.add(const Duration(days: 1))), isA<AlwaysBelow>());
  });

  test('a moving event altitude is honoured', () {
    // Constant altitude 0; the threshold rises through it at 12 h.
    final HorizonEvents r = findHorizonEvents(
        altitudeAt: (_) => 0, eventAltitude: (DateTime t) => (hours(t) - 12) / 10,
        start: t0, end: t0.add(const Duration(days: 1)));
    final List<HorizonEvent> e = (r as EventsFound).events;
    expect(e.single.kind, HorizonEventKind.set);
    expect(hours(e.single.utc), closeTo(12, 1 / 36000));
  });

  test('the Moon threshold follows its distance; bad distances are rejected', () {
    expect(moonEventAltitudeDegrees(384400), closeTo(-(34 + 15.54) / 60, 0.005));
    expect(moonEventAltitudeDegrees(356500), lessThan(moonEventAltitudeDegrees(406700)));
    for (final double d in <double>[double.nan, 1000, -5]) {
      expect(() => moonEventAltitudeDegrees(d), throwsArgumentError);
    }
  });

  test('standard event altitudes', () {
    expect(sunEventAltitudeDegrees, closeTo(-0.8333, 1e-4));
    expect(pointEventAltitudeDegrees, closeTo(-0.5667, 1e-4));
  });

  test('display refraction is about 29 arcmin at the horizon and vanishes at the zenith', () {
    expect(refractionArcminutes(0), closeTo(29.0, 0.1));
    expect(refractionArcminutes(45), closeTo(1.0, 0.05));
    expect(refractionArcminutes(90), closeTo(0, 0.001));
    expect(refractionArcminutes(-5), refractionArcminutes(-1));
  });

  test('invalid windows are rejected', () {
    expect(() => findHorizonEvents(altitudeAt: (_) => 0, eventAltitude: (_) => 0, start: t0, end: t0),
        throwsArgumentError);
    expect(() => findHorizonEvents(altitudeAt: (_) => 0, eventAltitude: (_) => 0,
        start: DateTime(2026), end: DateTime(2027)), throwsArgumentError);
  });
}
