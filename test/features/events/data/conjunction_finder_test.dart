// ConjunctionFinder: Moon pair conjunctions on the JPL chain against the independent CSPICE reference in
// docs/data/events-geometry-reference.json, under the convention the owner chose (OQ-5, equal ecliptic
// longitude, geocentric). The limits are read from the fixture, where they were declared before any
// comparison. Covers every reference inside the declared coverage (none missing or doubled, in order),
// the qualifying separation, the instant-with-window kind, both bodies as targets in order, a stable time
// and id whatever span found the event, and a bounded scan cost for a seven-night span.
//
// The agreement is model comparison on one kernel, not an observation of the sky.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/event_finder.dart' show findCrossings;
import 'package:astr/features/events/data/finders/conjunction_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-geometry-reference.json').readAsStringSync()) as Map<String, dynamic>;

int _naif(CelestialBody body) =>
    ConjunctionFinder.bodies.firstWhere(((CelestialBody, int) b) => b.$1 == body).$2;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  /// The reference conjunctions of one class inside the declared coverage, in time order.
  List<Map<String, dynamic>> references(String pairClass) => (_fixture()['conjunctions'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> r) =>
          r['class'] == pairClass && DateTime.parse(r['utc'] as String).isBefore(coverageEnd))
      .toList();

  /// Every conjunction of one class the finder returns over the reference span, in time order.
  Future<List<CelestialEvent>> found(String pairClass) async {
    final Map<String, dynamic> span = (_fixture()['reference'] as Map<String, dynamic>)['span'] as Map<String, dynamic>;
    final List<CelestialEvent> all = await const ConjunctionFinder()
        .find(kernel, DateTime.parse(span['startUtc'] as String), coverageEnd);
    return all
        .where((CelestialEvent e) => (e.name.startsWith('Moon ')) == (pairClass == 'moon'))
        .toList();
  }

  group('ConjunctionFinder convention', () {
    test('the fixture records the owner decision OQ-5 and the limits were declared before comparison', () {
      final Map<String, dynamic> fixture = _fixture();
      final Map<String, dynamic> limits = fixture['limits'] as Map<String, dynamic>;
      expect(limits['declaredBeforeComparison'], isTrue);
      expect(limits['moonPairLikeForLikeSeconds'], 60);
      expect(limits['planetPairLikeForLikeSeconds'], 600);
      expect(limits['publishedConventionSeconds'], 1800);
      final Map<String, dynamic> convention = fixture['conjunctionConvention'] as Map<String, dynamic>;
      expect(convention['name'], 'equal ecliptic longitude, geocentric');
      expect(convention['decision'], contains('OQ-5'));
      final Map<String, dynamic> separation = convention['qualifyingSeparationDegrees'] as Map<String, dynamic>;
      expect(separation['moonWithPlanet'], ConjunctionFinder.moonSeparationLimitDegrees);
      expect(separation['twoPlanets'], ConjunctionFinder.planetSeparationLimitDegrees);
      expect(convention['bodies'],
          ConjunctionFinder.bodies.map(((CelestialBody, int) b) => b.$1.displayName).toList());
    });

    test('the bodies are the Moon and Mercury to Neptune, never the Sun or Pluto', () {
      final List<CelestialBody> bodies =
          ConjunctionFinder.bodies.map(((CelestialBody, int) b) => b.$1).toList();
      expect(bodies.first, CelestialBody.moon);
      expect(bodies, isNot(contains(CelestialBody.sun)));
      expect(bodies, isNot(contains(CelestialBody.pluto)));
      expect(bodies, hasLength(8));
    });
  });

  group('ConjunctionFinder Moon pairs against CSPICE', () {
    test('every reference conjunction inside the coverage is found within the declared limit, in order', () async {
      final Map<String, dynamic> limits = _fixture()['limits'] as Map<String, dynamic>;
      final double limit = (limits['moonPairLikeForLikeSeconds'] as num).toDouble();
      expect(limit, 60);
      final List<Map<String, dynamic>> expected = references('moon');
      expect(expected.length, greaterThanOrEqualTo(60));

      final List<CelestialEvent> actual = await found('moon');

      // None missing and none extra: the same count, and the same pair at the same position.
      expect(actual.length, expected.length);
      for (int i = 0; i < expected.length; i++) {
        final DateTime reference = DateTime.parse(expected[i]['utc'] as String);
        expect(actual[i].name, '${expected[i]['first']} and ${expected[i]['second']} conjunction',
            reason: 'position $i near $reference');
        final double difference = actual[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(limit), reason: '${actual[i].name} at $reference');
        if (i > 0) expect(!actual[i].occurrenceUtc.isBefore(actual[i - 1].occurrenceUtc), isTrue);
      }
      expect(actual.map((CelestialEvent e) => e.id).toSet().length, actual.length, reason: 'ids are unique');
    });

    test('every Moon conjunction has the Moon as the first target, a planet as the second and a qualifying separation',
        () async {
      for (final CelestialEvent event in await found('moon')) {
        expect(event.targets, hasLength(2));
        final List<CelestialBody> bodies = event.targets.cast<BodyEventTarget>().map((BodyEventTarget t) => t.body).toList();
        expect(bodies.first, CelestialBody.moon, reason: event.name);
        expect(bodies.last, isNot(CelestialBody.moon));
        expect(bodies, isNot(contains(CelestialBody.sun)));
        final double separation = ConjunctionFinder.separationDegrees(
            kernel, event.occurrenceUtc, _naif(bodies.first), _naif(bodies.last));
        expect(separation, lessThanOrEqualTo(ConjunctionFinder.moonSeparationLimitDegrees), reason: event.name);
      }
    });

    test('the longitude difference is zero at the event and the reference separation is the finder separation', () async {
      final List<Map<String, dynamic>> expected = references('moon');
      final List<CelestialEvent> actual = await found('moon');
      for (int i = 0; i < expected.length; i += 7) {
        final List<CelestialBody> bodies =
            actual[i].targets.cast<BodyEventTarget>().map((BodyEventTarget t) => t.body).toList();
        final double difference = ConjunctionFinder.longitudeDifferenceDegrees(
            kernel, actual[i].occurrenceUtc, _naif(bodies.first), _naif(bodies.last));
        expect(difference.abs(), lessThan(1e-4), reason: actual[i].name);
        final double separation = ConjunctionFinder.separationDegrees(
            kernel, actual[i].occurrenceUtc, _naif(bodies.first), _naif(bodies.last));
        // Frame independent: the reference (J2000 vectors) and the finder (of date) agree to arcseconds.
        expect(separation, closeTo((expected[i]['separationDegrees'] as num).toDouble(), 0.005), reason: actual[i].name);
      }
    });
  });

  group('ConjunctionFinder planet pairs against CSPICE', () {
    test('every reference conjunction inside the coverage is found within the planet pair limit, in order', () async {
      final Map<String, dynamic> limits = _fixture()['limits'] as Map<String, dynamic>;
      final double limit = (limits['planetPairLikeForLikeSeconds'] as num).toDouble();
      // A planet pair's relative motion is slow: an arcsecond of frame difference is minutes of time, so the
      // limit was declared ten times the Moon pair limit, before any comparison.
      expect(limit, 600);
      expect(limit, greaterThan((limits['moonPairLikeForLikeSeconds'] as num).toDouble()));
      final List<Map<String, dynamic>> expected = references('planet');
      expect(expected.length, greaterThanOrEqualTo(15));

      final List<CelestialEvent> actual = await found('planet');

      expect(actual.length, expected.length);
      for (int i = 0; i < expected.length; i++) {
        final DateTime reference = DateTime.parse(expected[i]['utc'] as String);
        expect(actual[i].name, '${expected[i]['first']} and ${expected[i]['second']} conjunction',
            reason: 'position $i near $reference');
        final double difference = actual[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(limit), reason: '${actual[i].name} at $reference');
        if (i > 0) expect(!actual[i].occurrenceUtc.isBefore(actual[i - 1].occurrenceUtc), isTrue);
      }
      expect(actual.map((CelestialEvent e) => e.id).toSet().length, actual.length, reason: 'ids are unique');
    });

    test('every planet conjunction has two planets as targets, the earlier planet first, within 3 degrees', () async {
      final List<CelestialBody> order =
          ConjunctionFinder.bodies.map(((CelestialBody, int) b) => b.$1).toList();
      for (final CelestialEvent event in await found('planet')) {
        final List<CelestialBody> bodies =
            event.targets.cast<BodyEventTarget>().map((BodyEventTarget t) => t.body).toList();
        expect(bodies, hasLength(2));
        expect(bodies, isNot(contains(CelestialBody.moon)));
        expect(bodies, isNot(contains(CelestialBody.sun)));
        expect(order.indexOf(bodies.first), lessThan(order.indexOf(bodies.last)), reason: event.name);
        expect(event.name, '${bodies.first.displayName} and ${bodies.last.displayName} conjunction');
        expect(
            ConjunctionFinder.separationDegrees(kernel, event.occurrenceUtc, _naif(bodies.first), _naif(bodies.last)),
            lessThanOrEqualTo(ConjunctionFinder.planetSeparationLimitDegrees),
            reason: event.name);
        expect(
            ConjunctionFinder.longitudeDifferenceDegrees(kernel, event.occurrenceUtc, _naif(bodies.first), _naif(bodies.last))
                .abs(),
            lessThan(1e-4),
            reason: event.name);
      }
    });
  });

  group('ConjunctionFinder events', () {
    test('a conjunction is an instant with a viewing window of 12 hours either side, looking at both bodies', () async {
      final List<CelestialEvent> events = await const ConjunctionFinder()
          .find(kernel, DateTime.utc(2026, 1, 3), DateTime.utc(2026, 1, 4));
      final CelestialEvent moonJupiter = events.singleWhere((CelestialEvent e) => e.name == 'Moon and Jupiter conjunction');
      expect(moonJupiter.type, EventType.conjunction);
      expect(moonJupiter.kind, EventKind.instantWindow);
      expect(moonJupiter.isRateable, isTrue);
      expect(moonJupiter.targets,
          <EventTarget>[const BodyEventTarget(CelestialBody.moon), const BodyEventTarget(CelestialBody.jupiter)]);
      expect(moonJupiter.allowedStartUtc, moonJupiter.occurrenceUtc.subtract(const Duration(hours: 12)));
      expect(moonJupiter.allowedEndUtc, moonJupiter.occurrenceUtc.add(const Duration(hours: 12)));
      expect(moonJupiter.id, startsWith('conjunction-moon-jupiter-20260103T22'));
      expect(const ConjunctionFinder().kind, EventKind.instantWindow);
      expect(const ConjunctionFinder().windowMargin, const Duration(hours: 12));
      expect(const ConjunctionFinder().types, <EventType>{EventType.conjunction});
    });

    test('the same conjunction has the same instant and id whatever span found it', () async {
      final List<CelestialEvent> wide =
          await const ConjunctionFinder().find(kernel, DateTime.utc(2026), DateTime.utc(2026, 2));
      final List<CelestialEvent> narrow = await const ConjunctionFinder()
          .find(kernel, DateTime.utc(2026, 1, 3, 22), DateTime.utc(2026, 1, 3, 23, 30));
      expect(narrow.map((CelestialEvent e) => e.name), contains('Moon and Jupiter conjunction'));
      for (final CelestialEvent e in narrow) {
        expect(wide.where((CelestialEvent w) => w.id == e.id), <CelestialEvent>[e]);
      }
    });

    test('the span is half-open', () async {
      final CelestialEvent event = (await const ConjunctionFinder()
              .find(kernel, DateTime.utc(2026, 1, 3, 22), DateTime.utc(2026, 1, 3, 23, 30)))
          .singleWhere((CelestialEvent e) => e.name == 'Moon and Jupiter conjunction');
      final List<CelestialEvent> atStart = await const ConjunctionFinder()
          .find(kernel, event.occurrenceUtc, event.occurrenceUtc.add(const Duration(hours: 1)));
      expect(atStart.map((CelestialEvent e) => e.id), contains(event.id));
      final List<CelestialEvent> atEnd = await const ConjunctionFinder()
          .find(kernel, event.occurrenceUtc.subtract(const Duration(hours: 1)), event.occurrenceUtc);
      expect(atEnd.map((CelestialEvent e) => e.id), isNot(contains(event.id)));
    });

    test('a pair with the right longitude but too far apart in latitude is not listed', () async {
      // Every longitude crossing of the Moon with a planet in the first quarter of 2026, listed or not.
      final DateTime from = DateTime.utc(2026);
      final DateTime to = DateTime.utc(2026, 4);
      final List<CelestialEvent> listed = await const ConjunctionFinder().find(kernel, from, to);
      int crossings = 0;
      int tooFar = 0;
      for (final (CelestialBody planet, int naif) in ConjunctionFinder.bodies.skip(1)) {
        final List<(int, DateTime)> all = await findCrossings(
          quantity: (DateTime utc) => ConjunctionFinder.longitudeDifferenceDegrees(kernel, utc, 301, naif),
          fromUtc: from,
          toUtc: to,
          step: ConjunctionFinder.moonScanStep,
          targets: const <double>[0],
        );
        for (final (int _, DateTime time) in all) {
          crossings++;
          final bool isListed = listed.any((CelestialEvent e) =>
              e.name == 'Moon and ${planet.displayName} conjunction' && e.occurrenceUtc == time);
          final double separation = ConjunctionFinder.separationDegrees(kernel, time, 301, naif);
          expect(isListed, separation <= ConjunctionFinder.moonSeparationLimitDegrees,
              reason: 'Moon and ${planet.displayName} at $time, ${separation.toStringAsFixed(2)} degrees apart');
          if (!isListed) tooFar++;
        }
      }
      expect(crossings, greaterThan(listed.where((CelestialEvent e) => e.name.startsWith('Moon ')).length));
      expect(tooFar, greaterThan(0));
    });

    test('a seven-night span is scanned with a bounded number of evaluations', () async {
      int evaluations = 0;
      final List<CelestialEvent> events = await ConjunctionFinder(evaluationProbe: () => evaluations++)
          .find(kernel, DateTime.utc(2026, 7), DateTime.utc(2026, 7, 9));
      expect(events, isA<List<CelestialEvent>>());
      // Eight days (a seven-night request widened by the window margin): 7 Moon pairs at 3 hours is 65
      // samples each, 21 planet pairs at one day is 9 samples each, plus at most about 16 bisections for each
      // crossing found. Well under 1500; a rewrite that scanned finer or twice would exceed it.
      expect(evaluations, greaterThan(0));
      expect(evaluations, lessThan(1500));
    });
  });

  test('every event id of the reference span is unique across both pair classes', () async {
    final List<CelestialEvent> all = await const ConjunctionFinder()
        .find(kernel, DateTime.utc(2026), DateTime.utc(2026, 7));
    expect(all.map((CelestialEvent e) => e.id).toSet().length, all.length);
  });
}
