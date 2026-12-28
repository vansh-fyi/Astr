// OppositionFinder: oppositions on the JPL chain against the independent CSPICE
// reference in docs/data/events-geometry-reference.json. The limit is read from
// the fixture, where it was declared before any comparison. Covers every
// reference inside the declared coverage (none missing or doubled, six bodies,
// in order), the instant-with-window kind, the planet as the only target, and
// a stable time and id whatever span found the event.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/opposition_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-geometry-reference.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('OppositionFinder against CSPICE', () {
    test('every reference opposition inside the coverage is found within the declared limit, in order', () async {
      final Map<String, dynamic> fixture = _fixture();
      final Map<String, dynamic> limits = fixture['limits'] as Map<String, dynamic>;
      expect(limits['declaredBeforeComparison'], isTrue);
      final double limit = (limits['oppositionLikeForLikeSeconds'] as num).toDouble();
      expect(limit, 60);
      final DateTime spanStart = DateTime.parse(
          ((fixture['reference'] as Map<String, dynamic>)['span'] as Map<String, dynamic>)['startUtc'] as String);
      final List<Map<String, dynamic>> references = (fixture['oppositions'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> r) => DateTime.parse(r['utc'] as String).isBefore(coverageEnd))
          .toList();
      expect(references.length, greaterThanOrEqualTo(7));

      final List<CelestialEvent> found = await const OppositionFinder().find(kernel, spanStart, coverageEnd);

      // None missing and none doubled: the same count, and the same planet at the same position.
      expect(found.length, references.length);
      for (int i = 0; i < references.length; i++) {
        final DateTime reference = DateTime.parse(references[i]['utc'] as String);
        expect(found[i].name, '${references[i]['planet']} at opposition', reason: 'position $i near $reference');
        final double difference = found[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(limit), reason: '${found[i].name} at $reference');
        if (i > 0) expect(found[i].occurrenceUtc.isAfter(found[i - 1].occurrenceUtc), isTrue);
      }
      expect(found.map((CelestialEvent e) => e.id).toSet().length, found.length, reason: 'ids are unique');
    });

    test('all six outer bodies are present across the span and each appears at most once a synodic period', () async {
      final List<CelestialEvent> found =
          await const OppositionFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      final Set<String> planets = <String>{for (final CelestialEvent e in found) e.name.split(' ').first};
      expect(planets, <String>{'Mars', 'Jupiter', 'Saturn', 'Uranus', 'Neptune', 'Pluto'});
      // Jupiter opposes every 399 days, Mars every 780: two and one in the span.
      expect(found.where((CelestialEvent e) => e.name.startsWith('Jupiter')).length, 2);
      expect(found.where((CelestialEvent e) => e.name.startsWith('Mars')).length, 1);
    });
  });

  group('OppositionFinder events', () {
    test('an opposition is an instant with a viewing window of 12 hours either side, looking at the planet', () async {
      final List<CelestialEvent> found = await const OppositionFinder()
          .find(kernel, DateTime.utc(2027, 2, 15), DateTime.utc(2027, 2, 25));
      expect(found, hasLength(1));
      final CelestialEvent mars = found.single;
      expect(mars.name, 'Mars at opposition');
      expect(mars.type, EventType.opposition);
      expect(mars.kind, EventKind.instantWindow);
      expect(mars.isRateable, isTrue);
      expect(mars.targets, <EventTarget>[const BodyEventTarget(CelestialBody.mars)]);
      expect(mars.allowedStartUtc, mars.occurrenceUtc.subtract(const Duration(hours: 12)));
      expect(mars.allowedEndUtc, mars.occurrenceUtc.add(const Duration(hours: 12)));
      expect(mars.id, startsWith('opposition-mars-20270219T15'));
      expect(const OppositionFinder().kind, EventKind.instantWindow);
      expect(const OppositionFinder().windowMargin, const Duration(hours: 12));
      expect(const OppositionFinder().types, <EventType>{EventType.opposition});
    });

    test('the Sun is never an event target', () async {
      final List<CelestialEvent> found =
          await const OppositionFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      for (final CelestialEvent e in found) {
        expect(e.targets.whereType<BodyEventTarget>().map((BodyEventTarget t) => t.body), isNot(contains(CelestialBody.sun)));
      }
    });

    test('the same opposition has the same instant and id whatever span found it', () async {
      final List<CelestialEvent> wide =
          await const OppositionFinder().find(kernel, DateTime.utc(2026, 9), DateTime.utc(2026, 12));
      final List<CelestialEvent> narrow = await const OppositionFinder()
          .find(kernel, DateTime.utc(2026, 10, 4, 12), DateTime.utc(2026, 10, 4, 13));
      expect(narrow, hasLength(1));
      expect(narrow.single.name, 'Saturn at opposition');
      expect(wide.where((CelestialEvent e) => e.id == narrow.single.id), <CelestialEvent>[narrow.single]);
    });

    test('the span is half-open', () async {
      final CelestialEvent saturn = (await const OppositionFinder()
              .find(kernel, DateTime.utc(2026, 10, 4), DateTime.utc(2026, 10, 5)))
          .single;
      expect(await const OppositionFinder().find(kernel, saturn.occurrenceUtc, saturn.occurrenceUtc.add(const Duration(hours: 1))),
          <CelestialEvent>[saturn]);
      expect(
          await const OppositionFinder().find(kernel, saturn.occurrenceUtc.subtract(const Duration(hours: 1)), saturn.occurrenceUtc),
          isEmpty);
    });

    test('an empty period is an empty list', () async {
      expect(await const OppositionFinder().find(kernel, DateTime.utc(2026, 3), DateTime.utc(2026, 4)), isEmpty);
    });

    test('the planet minus Sun longitude is 180 degrees at the event', () async {
      final CelestialEvent saturn = (await const OppositionFinder()
              .find(kernel, DateTime.utc(2026, 10, 4), DateTime.utc(2026, 10, 5)))
          .single;
      final double at = OppositionFinder.relativeLongitudeDegrees(kernel, saturn.occurrenceUtc, 6);
      expect(at, closeTo(180, 1e-5));
    });
  });
}
