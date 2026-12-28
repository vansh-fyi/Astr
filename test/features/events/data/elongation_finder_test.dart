// GreatestElongationFinder: Mercury and Venus greatest elongations on the JPL
// chain against the independent CSPICE (gfsep) reference in
// docs/data/events-geometry-reference.json. The limit is read from the
// fixture, where it was declared before any comparison. Covers every reference
// inside the declared coverage (none missing or doubled, in order), eastern and
// western alternating for each planet, the local maximum property, the
// instant-with-window kind, and a stable time and id whatever span found the
// event.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/elongation_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-geometry-reference.json').readAsStringSync()) as Map<String, dynamic>;

int _naif(String planet) => planet == 'Mercury' ? 199 : 299;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('GreatestElongationFinder against CSPICE', () {
    test('every reference elongation inside the coverage is found within the declared limit, in order', () async {
      final Map<String, dynamic> fixture = _fixture();
      final Map<String, dynamic> limits = fixture['limits'] as Map<String, dynamic>;
      expect(limits['declaredBeforeComparison'], isTrue);
      final double limit = (limits['elongationLikeForLikeSeconds'] as num).toDouble();
      expect(limit, 120);
      final DateTime spanStart = DateTime.parse(
          ((fixture['reference'] as Map<String, dynamic>)['span'] as Map<String, dynamic>)['startUtc'] as String);
      final List<Map<String, dynamic>> references = (fixture['elongations'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> r) => DateTime.parse(r['utc'] as String).isBefore(coverageEnd))
          .toList();
      expect(references.length, greaterThanOrEqualTo(11));
      expect(references.map((Map<String, dynamic> r) => r['planet']).toSet(), <String>{'Mercury', 'Venus'});

      final List<CelestialEvent> found = await const GreatestElongationFinder().find(kernel, spanStart, coverageEnd);

      // None missing and none doubled: the same count, and the same planet and side at the same position.
      expect(found.length, references.length);
      for (int i = 0; i < references.length; i++) {
        final DateTime reference = DateTime.parse(references[i]['utc'] as String);
        expect(found[i].name, '${references[i]['planet']} at greatest ${references[i]['side']} elongation',
            reason: 'position $i near $reference');
        final double difference = found[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(limit), reason: '${found[i].name} at $reference');
        if (i > 0) expect(found[i].occurrenceUtc.isAfter(found[i - 1].occurrenceUtc), isTrue);
      }
      expect(found.map((CelestialEvent e) => e.id).toSet().length, found.length, reason: 'ids are unique');
    });

    test('eastern and western alternate for each planet', () async {
      final List<CelestialEvent> found =
          await const GreatestElongationFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      for (final String planet in <String>['Mercury', 'Venus']) {
        final List<String> sides = <String>[
          for (final CelestialEvent e in found)
            if (e.name.startsWith(planet)) e.name.split(' ')[3],
        ];
        expect(sides.length, greaterThanOrEqualTo(2), reason: planet);
        for (int i = 1; i < sides.length; i++) {
          expect(sides[i], isNot(sides[i - 1]), reason: '$planet position $i');
        }
      }
    });

    test('the separation at each event is greater than a day either side of it', () async {
      final List<CelestialEvent> found =
          await const GreatestElongationFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      expect(found, isNotEmpty);
      for (final CelestialEvent e in found) {
        final int naif = _naif(e.name.split(' ').first);
        double at(DateTime t) => GreatestElongationFinder.separationDegrees(kernel, t, naif);
        final double peak = at(e.occurrenceUtc);
        expect(peak, greaterThan(at(e.occurrenceUtc.subtract(const Duration(days: 1)))), reason: e.name);
        expect(peak, greaterThan(at(e.occurrenceUtc.add(const Duration(days: 1)))), reason: e.name);
        // Mercury never exceeds 28 degrees, Venus 47.
        expect(peak, inInclusiveRange(17.5, 47.5), reason: e.name);
      }
    });

    test('the side follows the sign of the planet minus Sun longitude', () async {
      final List<CelestialEvent> found =
          await const GreatestElongationFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      for (final CelestialEvent e in found) {
        final double signed = GreatestElongationFinder.signedLongitudeDegrees(
            kernel, e.occurrenceUtc, _naif(e.name.split(' ').first));
        expect(signed > 0, e.name.contains('eastern'), reason: e.name);
      }
    });
  });

  group('GreatestElongationFinder events', () {
    test('an elongation is an instant with a viewing window of 12 hours either side, looking at the planet', () async {
      final List<CelestialEvent> found = await const GreatestElongationFinder()
          .find(kernel, DateTime.utc(2026, 8, 10), DateTime.utc(2026, 8, 20));
      expect(found, hasLength(1));
      final CelestialEvent venus = found.single;
      expect(venus.name, 'Venus at greatest eastern elongation');
      expect(venus.type, EventType.greatestElongation);
      expect(venus.kind, EventKind.instantWindow);
      expect(venus.isRateable, isTrue);
      expect(venus.targets, <EventTarget>[const BodyEventTarget(CelestialBody.venus)]);
      expect(venus.allowedStartUtc, venus.occurrenceUtc.subtract(const Duration(hours: 12)));
      expect(venus.allowedEndUtc, venus.occurrenceUtc.add(const Duration(hours: 12)));
      expect(venus.id, startsWith('elongation-venus-eastern-20260815T06'));
      expect(const GreatestElongationFinder().kind, EventKind.instantWindow);
      expect(const GreatestElongationFinder().windowMargin, const Duration(hours: 12));
      expect(const GreatestElongationFinder().types, <EventType>{EventType.greatestElongation});
    });

    test('the Sun is never an event target', () async {
      final List<CelestialEvent> found =
          await const GreatestElongationFinder().find(kernel, DateTime.utc(2026), coverageEnd);
      for (final CelestialEvent e in found) {
        expect(e.targets.whereType<BodyEventTarget>().map((BodyEventTarget t) => t.body), isNot(contains(CelestialBody.sun)));
      }
    });

    test('the same elongation has the same instant and id whatever span found it', () async {
      final List<CelestialEvent> wide =
          await const GreatestElongationFinder().find(kernel, DateTime.utc(2026, 7), DateTime.utc(2026, 10));
      final List<CelestialEvent> narrow = await const GreatestElongationFinder()
          .find(kernel, DateTime.utc(2026, 8, 15, 6), DateTime.utc(2026, 8, 15, 7));
      expect(narrow, hasLength(1));
      expect(narrow.single.name, 'Venus at greatest eastern elongation');
      expect(wide.where((CelestialEvent e) => e.id == narrow.single.id), <CelestialEvent>[narrow.single]);
    });

    test('the span is half-open', () async {
      final CelestialEvent venus = (await const GreatestElongationFinder()
              .find(kernel, DateTime.utc(2026, 8, 15), DateTime.utc(2026, 8, 16)))
          .single;
      expect(
          await const GreatestElongationFinder()
              .find(kernel, venus.occurrenceUtc, venus.occurrenceUtc.add(const Duration(hours: 1))),
          <CelestialEvent>[venus]);
      expect(
          await const GreatestElongationFinder()
              .find(kernel, venus.occurrenceUtc.subtract(const Duration(hours: 1)), venus.occurrenceUtc),
          isEmpty);
    });

    test('an empty period is an empty list', () async {
      expect(await const GreatestElongationFinder().find(kernel, DateTime.utc(2026, 8, 20), DateTime.utc(2026, 8, 25)),
          isEmpty);
    });
  });
}
