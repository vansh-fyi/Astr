// JplObservingEphemeris on the bundled DE442s against independent CSPICE
// references (events, Moon illumination) and its own validated chain.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/ephemeris/$name').readAsStringSync()) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();
  late SpkType2 kernel;
  late JplObservingEphemeris sut;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
    sut = JplObservingEphemeris(loadKernel: () async => kernel);
    await sut.init();
  });

  Map<String, dynamic> window(String site, String start, int target) =>
      (_fixture('event_reference.json')['windows'] as List<dynamic>).cast<Map<String, dynamic>>().firstWhere(
          (Map<String, dynamic> w) => w['site'] == site && w['startUtc'] == start && w['target'] == target);

  test('Sun rise and set at Greenwich match the CSPICE event reference', () async {
    // Europe/London is UTC in December, so the local day is the reference window.
    final Map<String, DateTime?> times = await sut.calculateRiseSetTransit(
        body: CelestialBody.sun, date: DateTime.utc(2023, 12, 1, 12), lat: 51.4779, long: -0.0015);
    final List<dynamic> events = window('Greenwich', '2023-12-01T00:00:00Z', 10)['events'] as List<dynamic>;
    for (final dynamic e in events) {
      final Map<String, dynamic> event = e as Map<String, dynamic>;
      final DateTime want = DateTime.parse(event['utc'] as String);
      expect(times[event['kind']]!.difference(want).inMilliseconds.abs(), lessThan(5000), reason: '${event['kind']}');
    }
    final DateTime transit = times['transit']!;
    expect(transit.toUtc().hour, 11, reason: 'local noon at Greenwich, early December');
  });

  test('Moon illumination matches CSPICE phaseq', () async {
    final Map<String, dynamic> fixture = _fixture('moon_illumination_reference.json');
    final double tolerance = ((fixture['tolerance'] as Map<String, dynamic>)['illuminatedFraction'] as num).toDouble();
    for (final dynamic c in fixture['cases'] as List<dynamic>) {
      final Map<String, dynamic> row = c as Map<String, dynamic>;
      expect(await sut.getMoonPhase(DateTime.parse(row['utc'] as String)),
          closeTo((row['illuminatedFraction'] as num).toDouble(), tolerance), reason: row['utc'] as String);
    }
  });

  test('altitude curves are the validated chain sampled every 15 minutes', () async {
    final DateTime start = DateTime.utc(2026, 7, 15, 20);
    final List<GraphPoint> curve = await sut.calculateAltitudeTrajectory(
        body: CelestialBody.jupiter, startTime: start, lat: -33.8568, long: 151.2153);
    expect(curve, hasLength(49));
    final double direct = TopocentricFrame(
            kernel: kernel, utc: start, utcTaiOffset: LeapSeconds.at(start).offset, ut1MinusUtcSeconds: 0,
            site: const ObservingSite(latitudeDegrees: -33.8568, longitudeDegrees: 151.2153, ellipsoidHeightMetres: 0,
                equatorialRadiusKm: 6378.137, flattening: 1 / 298.257223563))
        .body(5)
        .altitudeDegrees;
    expect(curve.first.value, direct);
  });

  test('a star curve uses the fixed-direction path', () async {
    final List<GraphPoint> curve = await sut.calculateFixedObjectTrajectory(
        ra: 279.234735, dec: 38.783689, startTime: DateTime.utc(2026, 7, 15, 22), lat: 51.4779, long: 0,
        duration: const Duration(hours: 1));
    expect(curve, hasLength(5));
    expect(curve.every((GraphPoint p) => p.value > 60), isTrue, reason: 'Vega is high over London in July');
  });

  test('the observing night: a normal night, polar day and polar night', () async {
    final ObservingNight greenwich =
        await sut.observingNightFor(civilDate: DateTime(2023, 12, 1), lat: 51.4779, long: -0.0015);
    expect(greenwich, isA<NightInterval>());
    final DateTime sunset = DateTime.parse(((window('Greenwich', '2023-12-01T00:00:00Z', 10)['events'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((Map<String, dynamic> e) => e['kind'] == 'set'))['utc'] as String);
    expect((greenwich as NightInterval).start.difference(sunset).inMilliseconds.abs(), lessThan(5000));
    expect(greenwich.hasSunset && greenwich.hasSunrise, isTrue);

    expect(await sut.observingNightFor(civilDate: DateTime(2025, 6, 21), lat: 69.6492, long: 18.9553), isA<NoNight>());
    final ObservingNight polar = await sut.observingNightFor(civilDate: DateTime(2024, 12, 21), lat: 69.6492, long: 18.9553);
    expect(polar, isA<NightInterval>());
    expect((polar as NightInterval).hasSunset || polar.hasSunrise, isFalse);
  });

  test('a body with no event that day reports null, not an invented time', () async {
    final Map<String, DateTime?> times = await sut.calculateRiseSetTransit(
        body: CelestialBody.sun, date: DateTime.utc(2025, 6, 21, 12), lat: 69.6492, long: 18.9553);
    expect(times['rise'], isNull);
    expect(times['set'], isNull);
  });
}
