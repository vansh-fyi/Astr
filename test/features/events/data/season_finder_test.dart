// SeasonFinder: equinoxes and solstices (the Sun's apparent ecliptic
// longitude of date reaching 0, 90, 180 and 270 degrees) against the
// independent USNO times in docs/data/events-usno-moon-seasons.json, within the
// tolerance the fixture declared before comparison. Four per year, in order.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/season_finder.dart';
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

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('SeasonFinder against USNO', () {
    test('2026 has four seasons in order, each within the declared tolerance', () async {
      final Map<String, dynamic> fixture = _fixture();
      final double tolerance = ((fixture['tolerances'] as Map<String, dynamic>)['seasonSeconds'] as num).toDouble();
      expect(tolerance, 90);
      final List<Map<String, dynamic>> references = (fixture['seasons'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> r) => (r['utc'] as String).startsWith('2026'))
          .toList();
      expect(references, hasLength(4));

      final List<CelestialEvent> found =
          await const SeasonFinder().find(kernel, DateTime.utc(2026), DateTime.utc(2027));
      expect(found, hasLength(4));
      expect(found.map((CelestialEvent e) => e.name),
          <String>['March Equinox', 'June Solstice', 'September Equinox', 'December Solstice']);
      expect(found.map((CelestialEvent e) => e.type),
          <EventType>[EventType.equinox, EventType.solstice, EventType.equinox, EventType.solstice]);
      for (int i = 0; i < 4; i++) {
        final DateTime reference = DateTime.parse(references[i]['utc'] as String);
        expect(found[i].name, references[i]['name']);
        final double difference = found[i].occurrenceUtc.difference(reference).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(tolerance), reason: '${found[i].name} at $reference');
        if (i > 0) expect(found[i].occurrenceUtc.isAfter(found[i - 1].occurrenceUtc), isTrue);
      }
    });

    test('every reference inside the coverage is found, none missing or doubled', () async {
      final Map<String, dynamic> fixture = _fixture();
      final double tolerance = ((fixture['tolerances'] as Map<String, dynamic>)['seasonSeconds'] as num).toDouble();
      final DateTime end = LeapSeconds.verifiedUntil;
      final List<Map<String, dynamic>> references = (fixture['seasons'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .where((Map<String, dynamic> r) => DateTime.parse(r['utc'] as String).isBefore(end))
          .toList();
      // 2026 (four) and the 2027 March equinox and June solstice.
      expect(references, hasLength(6));
      final List<CelestialEvent> found = await const SeasonFinder().find(kernel, DateTime.utc(2026), end);
      expect(found, hasLength(references.length));
      for (int i = 0; i < references.length; i++) {
        expect(found[i].name, references[i]['name']);
        final double difference =
            found[i].occurrenceUtc.difference(DateTime.parse(references[i]['utc'] as String)).inMicroseconds.abs() / 1e6;
        expect(difference, lessThanOrEqualTo(tolerance), reason: found[i].name);
      }
    });

    test('four seasons a year in order over the whole supported range', () async {
      final List<CelestialEvent> found =
          await const SeasonFinder().find(kernel, DateTime.utc(2000), LeapSeconds.verifiedUntil);
      const List<String> order = <String>['March Equinox', 'June Solstice', 'September Equinox', 'December Solstice'];
      for (int year = 2000; year <= 2026; year++) {
        final List<String> names = found
            .where((CelestialEvent e) => e.occurrenceUtc.year == year)
            .map((CelestialEvent e) => e.name)
            .toList();
        expect(names, order, reason: '$year');
      }
    });
  });

  group('SeasonFinder events', () {
    test('a season is an informational instant that looks at the Sun', () async {
      final List<CelestialEvent> found =
          await const SeasonFinder().find(kernel, DateTime.utc(2026, 3), DateTime.utc(2026, 4));
      expect(found, hasLength(1));
      final CelestialEvent e = found.single;
      expect(e.kind, EventKind.informational);
      expect(e.isRateable, isFalse);
      expect(e.allowedStartUtc, isNull);
      expect(e.targets, <EventTarget>[const BodyEventTarget(CelestialBody.sun)]);
      expect(e.id, startsWith('season-march-equinox-20260320T14'));
      expect(const SeasonFinder().windowMargin, Duration.zero);
      expect(const SeasonFinder().types, <EventType>{EventType.equinox, EventType.solstice});
    });

    test('the March equinox is found across the 360 to 0 wrap, with the same instant from any span', () async {
      final CelestialEvent wide = (await const SeasonFinder().find(kernel, DateTime.utc(2026), DateTime.utc(2026, 6))).single;
      final CelestialEvent narrow = (await const SeasonFinder()
              .find(kernel, DateTime.utc(2026, 3, 20, 12), DateTime.utc(2026, 3, 20, 18)))
          .single;
      expect(narrow, wide);
    });

    test('a period with no season is an empty list', () async {
      expect(await const SeasonFinder().find(kernel, DateTime.utc(2026, 4), DateTime.utc(2026, 5)), isEmpty);
    });
  });
}
