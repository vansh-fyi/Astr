// MoonPhaseFinder: Moon phases on the JPL chain against the independent USNO
// reference times in docs/data/events-usno-moon-seasons.json. The tolerance is
// read from the fixture, where it was declared before any comparison. Covers
// every reference inside the declared coverage (none missing or doubled, in
// order), the informational kind recorded as OQ-4A, a stable time and id
// whatever span found the event, and that a long scan lets the event loop run.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/event_finder.dart';
import 'package:astr/features/events/data/finders/moon_phase_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-usno-moon-seasons.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageStart = DateTime.utc(2000);
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('MoonPhaseFinder against USNO', () {
    test('every reference phase inside the coverage is found within the declared tolerance, in order', () async {
      final Map<String, dynamic> fixture = _fixture();
      final double tolerance = ((fixture['tolerances'] as Map<String, dynamic>)['moonPhaseSeconds'] as num).toDouble();
      expect(tolerance, 90);
      final List<Map<String, dynamic>> references = (fixture['moonPhases'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> r) {
        final DateTime t = DateTime.parse(r['utc'] as String);
        return !t.isBefore(coverageStart) && t.isBefore(coverageEnd);
      }).toList();
      expect(references.length, greaterThan(60));

      final DateTime first = DateTime.parse(references.first['utc'] as String).subtract(const Duration(days: 1));
      final List<CelestialEvent> found = await const MoonPhaseFinder().find(kernel, first, coverageEnd);

      // None missing and none doubled: the same count and the same name at the same position.
      expect(found.length, references.length);
      for (int i = 0; i < references.length; i++) {
        final DateTime reference = DateTime.parse(references[i]['utc'] as String);
        expect(found[i].name, references[i]['phase'], reason: 'position $i near $reference');
        final double difference = found[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(tolerance), reason: '${found[i].name} at $reference');
        if (i > 0) expect(found[i].occurrenceUtc.isAfter(found[i - 1].occurrenceUtc), isTrue);
      }
      expect(found.map((CelestialEvent e) => e.id).toSet().length, found.length, reason: 'ids are unique');
    });

    test('the four phases follow one another in the cycle across the whole 2000 to 2027 span', () async {
      final List<CelestialEvent> found = await const MoonPhaseFinder().find(kernel, coverageStart, coverageEnd);
      const List<String> cycle = <String>['New Moon', 'First Quarter', 'Full Moon', 'Last Quarter'];
      for (int i = 1; i < found.length; i++) {
        expect(found[i].name, cycle[(cycle.indexOf(found[i - 1].name) + 1) % 4], reason: found[i].occurrenceUtc.toString());
        final Duration gap = found[i].occurrenceUtc.difference(found[i - 1].occurrenceUtc);
        // A quarter of a synodic month is 6.4 to 8.3 days.
        expect(gap.inHours, inInclusiveRange(6 * 24, 8 * 24 + 8), reason: found[i].occurrenceUtc.toString());
      }
      // 27.5 years of 12.37 synodic months, four phases each.
      expect(found.length, inInclusiveRange(1350, 1375));
    });
  });

  group('MoonPhaseFinder events', () {
    test('a phase is informational (owner answer OQ-4A) and looks at the Moon', () async {
      final List<CelestialEvent> found = await const MoonPhaseFinder()
          .find(kernel, DateTime.utc(2026, 7, 14), DateTime.utc(2026, 7, 30));
      expect(found.map((CelestialEvent e) => e.name), <String>['New Moon', 'First Quarter', 'Full Moon']);
      for (final CelestialEvent e in found) {
        expect(e.type, EventType.moonPhase);
        expect(e.kind, EventKind.informational);
        expect(e.isRateable, isFalse);
        expect(e.allowedStartUtc, isNull);
        expect(e.allowedEndUtc, isNull);
        expect(e.targets, <EventTarget>[const BodyEventTarget(CelestialBody.moon)]);
      }
      expect(const MoonPhaseFinder().kind, EventKind.informational);
      expect(const MoonPhaseFinder().windowMargin, Duration.zero);
    });

    test('the same phase has the same instant and id whatever span found it', () async {
      final List<CelestialEvent> wide = await const MoonPhaseFinder()
          .find(kernel, DateTime.utc(2026, 7), DateTime.utc(2026, 8, 31));
      final List<CelestialEvent> narrow = await const MoonPhaseFinder()
          .find(kernel, DateTime.utc(2026, 7, 29, 13), DateTime.utc(2026, 7, 29, 17));
      expect(narrow, hasLength(1));
      expect(narrow.single.name, 'Full Moon');
      expect(wide.where((CelestialEvent e) => e.id == narrow.single.id), <CelestialEvent>[narrow.single]);
      expect(narrow.single.id, startsWith('moon-phase-full-20260729T14'));
    });

    test('the span is half-open: a phase exactly at the end is not in it, one exactly at the start is', () async {
      final CelestialEvent full = (await const MoonPhaseFinder()
              .find(kernel, DateTime.utc(2026, 7, 29), DateTime.utc(2026, 7, 30)))
          .single;
      final List<CelestialEvent> atStart =
          await const MoonPhaseFinder().find(kernel, full.occurrenceUtc, full.occurrenceUtc.add(const Duration(hours: 1)));
      final List<CelestialEvent> atEnd = await const MoonPhaseFinder()
          .find(kernel, full.occurrenceUtc.subtract(const Duration(hours: 1)), full.occurrenceUtc);
      expect(atStart, <CelestialEvent>[full]);
      expect(atEnd, isEmpty);
    });

    test('an empty period is an empty list', () async {
      final List<CelestialEvent> found = await const MoonPhaseFinder()
          .find(kernel, DateTime.utc(2026, 9, 12), DateTime.utc(2026, 9, 13));
      expect(found, isEmpty);
    });
  });

  group('findCrossings', () {
    test('lets the event loop run between slices of a long scan', () async {
      bool turnTaken = false;
      Timer.run(() => turnTaken = true);
      final List<bool> turnTakenAtSample = <bool>[];
      await findCrossings(
        quantity: (DateTime utc) {
          turnTakenAtSample.add(turnTaken);
          return utc.difference(DateTime.utc(2026)).inHours.toDouble();
        },
        fromUtc: DateTime.utc(2026),
        toUtc: DateTime.utc(2026, 4),
        step: const Duration(hours: 6),
        targets: const <double>[100],
        wrap: false,
        sliceSteps: 20,
      );
      expect(turnTakenAtSample.first, isFalse);
      expect(turnTakenAtSample.last, isTrue);
    });

    test('a failed scan throws the typed failure', () async {
      await expectLater(
        findCrossings(
          quantity: (DateTime utc) => double.nan,
          fromUtc: DateTime.utc(2026),
          toUtc: DateTime.utc(2026, 1, 3),
          step: const Duration(hours: 6),
          targets: const <double>[0],
        ),
        throwsA(isA<EventFinderException>()),
      );
    });
  });
}
