// What this tests: MeteorShowerFinder (Phase 19 plan 22; owner decisions D-03-SOURCE and OQ-4B). The table is
// the synthetic fixture test/fixtures/events/meteor_showers_test_table.json (invented names and numbers, never
// bundled), so no real shower value is used and nothing here was compared with a shower source.
//
// What is real: the conversion of a peak solar longitude to an instant. It is checked against the independent
// USNO equinox and solstice times in docs/data/events-usno-moon-seasons.json: a table whose longitudes are 0, 90,
// 180 and 270 degrees must peak at those four instants within the tolerance the fixture declared. The other
// longitudes are checked by reading the Sun's longitude back at the peak.
//
// Owner decision OQ-4B (peak night only): the window of a shower is its peak plus or minus 12 hours.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/events/data/event_finder.dart';
import 'package:astr/features/events/data/finders/meteor_shower_finder.dart';
import 'package:astr/features/events/data/finders/season_finder.dart';
import 'package:astr/features/events/data/jpl_event_source.dart';
import 'package:astr/features/events/data/meteor_shower_table.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _fixturePath = 'test/fixtures/events/meteor_showers_test_table.json';

Map<String, dynamic> _fixture() => jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;

MeteorShowerTable _table() => MeteorShowerTable.parse(File(_fixturePath).readAsStringSync());

/// A table whose showers peak at each of [longitudes], in order, named by index.
MeteorShowerTable _tableAt(List<double> longitudes) {
  final Map<String, dynamic> root = _fixture();
  final Map<String, dynamic> first = (root['showers'] as List<dynamic>).first as Map<String, dynamic>;
  root['showers'] = <Map<String, dynamic>>[
    for (int i = 0; i < longitudes.length; i++)
      <String, dynamic>{...first, 'code': 'XT$i', 'name': 'Test Shower $i', 'peakSolarLongitudeDegrees': longitudes[i]},
  ];
  return MeteorShowerTable.parse(jsonEncode(root));
}

MeteorShowerFinder _finder(MeteorShowerTable table) => MeteorShowerFinder(loadTable: () async => table);

/// Signed difference of two longitudes in degrees, in [-180, 180).
double _lonDiff(double a, double b) => ((a - b + 540) % 360) - 180;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  group('the peak instant', () {
    test('the four quarter longitudes peak at the USNO equinoxes and solstices of 2026', () async {
      final Map<String, dynamic> usno =
          jsonDecode(File('docs/data/events-usno-moon-seasons.json').readAsStringSync()) as Map<String, dynamic>;
      final double tolerance = ((usno['tolerances'] as Map<String, dynamic>)['seasonSeconds'] as num).toDouble();
      final List<DateTime> references = (usno['seasons'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map((Map<String, dynamic> r) => DateTime.parse(r['utc'] as String))
          .where((DateTime t) => t.year == 2026)
          .toList();
      expect(references, hasLength(4));

      final List<CelestialEvent> found =
          await _finder(_tableAt(<double>[0, 90, 180, 270])).find(kernel, DateTime.utc(2026), DateTime.utc(2027));

      // Found in time order, which here is the order of the longitudes.
      expect(found, hasLength(4));
      for (int i = 0; i < 4; i++) {
        final double seconds = found[i].occurrenceUtc.difference(references[i]).inMicroseconds.abs() / 1e6;
        expect(seconds, lessThanOrEqualTo(tolerance), reason: found[i].name);
      }
    });

    test('the Sun is at the stated longitude at every peak, in two years', () async {
      final MeteorShowerTable table = _table();
      final List<CelestialEvent> found = await _finder(table).find(kernel, DateTime.utc(2026), DateTime.utc(2028));
      // Three showers, each once a year; the longitude 283.5 peaks in January.
      expect(found, hasLength(6));
      final Map<String, double> longitudeByName = <String, double>{
        for (final MeteorShower s in table.showers) s.name: s.peakSolarLongitudeDegrees,
      };
      for (final CelestialEvent event in found) {
        final double sun = SeasonFinder.sunLongitudeDegrees(kernel, event.occurrenceUtc);
        expect(_lonDiff(sun, longitudeByName[event.name]!).abs(), lessThan(1e-4), reason: '${event.name} ${event.occurrenceUtc}');
      }
      for (int i = 1; i < found.length; i++) {
        expect(found[i].occurrenceUtc.isBefore(found[i - 1].occurrenceUtc), isFalse);
      }
      expect(found.where((CelestialEvent e) => e.name == 'Test Shower A').map((CelestialEvent e) => e.occurrenceUtc.year),
          <int>[2026, 2027]);
    });

    test('a longitude of 0 degrees wraps correctly and an event is never doubled across spans', () async {
      final MeteorShowerFinder finder = _finder(_tableAt(<double>[0]));
      final List<CelestialEvent> whole = await finder.find(kernel, DateTime.utc(2026), DateTime.utc(2028));
      expect(whole, hasLength(2));
      final List<CelestialEvent> first = await finder.find(kernel, DateTime.utc(2026), DateTime.utc(2026, 6));
      final List<CelestialEvent> second = await finder.find(kernel, DateTime.utc(2026, 6), DateTime.utc(2028));
      expect(<CelestialEvent>[...first, ...second], whole);
    });
  });

  group('the event', () {
    test('is a multi-night event looking at the radiant, with the peak night as its window (OQ-4B)', () async {
      final List<CelestialEvent> found = await _finder(_table()).find(kernel, DateTime.utc(2026, 6), DateTime.utc(2026, 8));
      expect(found, hasLength(1));
      final CelestialEvent event = found.single;
      expect(event.type, EventType.meteorShower);
      expect(event.kind, EventKind.multiNight);
      expect(event.isRateable, isTrue);
      expect(event.name, 'Test Shower A');
      expect(event.targets, <EventTarget>[const FixedEventTarget('Test Shower A', 120, 30)]);
      expect(event.detail, 50);
      expect(event.allowedStartUtc, event.occurrenceUtc.subtract(const Duration(hours: 12)));
      expect(event.allowedEndUtc, event.occurrenceUtc.add(const Duration(hours: 12)));
      expect(event.id, startsWith('meteor-xta-'));
      expect(event.occurrenceUtc.isUtc, isTrue);
    });

    test('the finder declares the type, the kind and a 12 hour margin', () {
      final MeteorShowerFinder finder = _finder(_table());
      expect(finder.types, <EventType>{EventType.meteorShower});
      expect(finder.kind, EventKind.multiNight);
      expect(finder.windowMargin, const Duration(hours: 12));
    });

    test('the span is half open at the peak instant', () async {
      // The source widens the span by the margin itself; the finder keeps only peaks inside what it is asked.
      final CelestialEvent peak = (await _finder(_tableAt(<double>[100])).find(kernel, DateTime.utc(2026, 6), DateTime.utc(2026, 8))).single;
      final List<CelestialEvent> before = await _finder(_tableAt(<double>[100])).find(kernel, DateTime.utc(2026, 6), peak.occurrenceUtc);
      expect(before, isEmpty, reason: 'the span is half open: a span ending at the peak does not hold it');
      final List<CelestialEvent> at = await _finder(_tableAt(<double>[100]))
          .find(kernel, peak.occurrenceUtc, peak.occurrenceUtc.add(const Duration(days: 1)));
      expect(at, hasLength(1));
    });
  });

  group('the activity period and an empty table', () {
    test('an activity period that wraps the new year does not change where the peak is', () async {
      final MeteorShowerTable table = _table();
      final MeteorShower wrapping = table.showers.firstWhere((MeteorShower s) => s.code == 'XTB');
      expect(wrapping.activityStart, const MeteorMonthDay(12, 28));
      expect(wrapping.activityEnd, const MeteorMonthDay(1, 12));
      // A span across the new year holds the January peak of 2027 once, with the same window as any other.
      final List<CelestialEvent> found = await _finder(table).find(kernel, DateTime.utc(2026, 12, 20), DateTime.utc(2027, 1, 20));
      expect(found, hasLength(1));
      expect(found.single.name, 'Test Shower B');
      expect(found.single.occurrenceUtc.year, 2027);
      expect(found.single.occurrenceUtc.month, 1);
      expect(found.single.allowedEndUtc!.difference(found.single.allowedStartUtc!), const Duration(hours: 24));
    });

    test('a table of zero showers is a valid, empty answer', () async {
      final MeteorShowerTable empty = _tableAt(<double>[]);
      expect(empty.showers, isEmpty);
      expect(await _finder(empty).find(kernel, DateTime.utc(2026), DateTime.utc(2027)), isEmpty);
    });

    test('a table that cannot be loaded offers no shower and does not throw', () async {
      final MeteorShowerFinder finder = MeteorShowerFinder(loadTable: () async => throw const FormatException('rejected'));
      expect(await finder.find(kernel, DateTime.utc(2026), DateTime.utc(2027)), isEmpty);
    });
  });

  group('the default finder list', () {
    test('lists the type exactly when a table ships, which today it does not', () {
      final Set<EventType> types = defaultEventFinders().expand((EventFinder f) => f.types).toSet();
      expect(types.contains(EventType.meteorShower), kMeteorShowersShipped);
      expect(kMeteorShowersShipped, isFalse);
      expect(JplEventSource().coverage.supports(EventType.meteorShower), isFalse);
    });
  });
}
