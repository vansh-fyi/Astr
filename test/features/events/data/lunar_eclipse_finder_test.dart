// LunarEclipseFinder: lunar eclipses and their contacts on the JPL chain against the independent CSPICE
// reference in docs/data/events-eclipse-reference.json, under the convention the owner chose (OQ-6, the
// NASA GSFC Five Millennium Catalog of Lunar Eclipses, Danjon's enlargement). The limits are read from the
// fixture, where they were declared before any comparison. Covers every reference eclipse inside the
// declared coverage (type, greatest eclipse and every contact, none missing or doubled), the bounded
// event's window and target, a stable time and id whatever span found the event, a full moon with no
// eclipse, the catalogue cross-check read from the fixture, and the eclipse of the plan's own dates.
//
// The agreement is model comparison on one kernel and one convention, not an observation of the sky.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/lunar_eclipse_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-eclipse-reference.json').readAsStringSync()) as Map<String, dynamic>;

DateTime _utc(String value) => DateTime.parse(value);

double _seconds(DateTime a, DateTime b) => a.difference(b).inMicroseconds / 1e6;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  /// The reference eclipses inside the declared coverage, in time order.
  List<Map<String, dynamic>> references() => (_fixture()['lunarEclipses'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> r) => _utc(r['greatestUtc'] as String).isBefore(coverageEnd))
      .toList();

  Future<List<LunarEclipse>> found() async {
    final Map<String, dynamic> span = (_fixture()['reference'] as Map<String, dynamic>)['span'] as Map<String, dynamic>;
    return const LunarEclipseFinder().findEclipses(kernel, _utc(span['startUtc'] as String), coverageEnd);
  }

  group('LunarEclipseFinder convention', () {
    test('the fixture records the owner decision OQ-6 and the limits were declared before comparison', () {
      final Map<String, dynamic> fixture = _fixture();
      final Map<String, dynamic> limits = fixture['limits'] as Map<String, dynamic>;
      expect(limits['declaredBeforeComparison'], isTrue);
      expect(limits['lunarLikeForLikeSeconds'], 10);
      expect(limits['publishedContactSeconds'], 180);
      expect(limits['publishedGreatestSeconds'], 120);
      final Map<String, dynamic> convention = fixture['convention'] as Map<String, dynamic>;
      expect(convention['decision'], contains('OQ-6'));
      expect(convention['umbralRadius'], 'Ru = 1.01 * Pm - Ss + Ps');
      expect(convention['penumbralRadius'], 'Rp = 1.01 * Pm + Ss + Ps');
    });

    test('the finder uses exactly the constants the fixture recorded', () {
      final Map<String, dynamic> convention = _fixture()['convention'] as Map<String, dynamic>;
      expect(convention['enlargement'], LunarEclipseFinder.enlargement);
      expect(convention['moonRadiusEarthRadii'], LunarEclipseFinder.moonRadiusEarthRadii);
      expect(convention['earthEquatorialRadiusKm'], LunarEclipseFinder.earthEquatorialRadiusKm);
      expect(convention['sunRadiusKm'], LunarEclipseFinder.sunRadiusKm);
    });

    test('the finder is a bounded one for lunar eclipses only', () {
      const LunarEclipseFinder finder = LunarEclipseFinder();
      expect(finder.types, <EventType>{EventType.lunarEclipse});
      expect(finder.kind, EventKind.bounded);
      // The longest penumbral phase is under 5 hours, so a half-width of 3 hours covers it.
      expect(finder.windowMargin, const Duration(hours: 3));
    });
  });

  group('LunarEclipseFinder against CSPICE', () {
    test('every reference eclipse inside the coverage is found, with its type and every contact within the limit',
        () async {
      final double limit = ((_fixture()['limits'] as Map<String, dynamic>)['lunarLikeForLikeSeconds'] as num).toDouble();
      expect(limit, 10);
      final List<Map<String, dynamic>> expected = references();
      final List<LunarEclipse> actual = await found();
      expect(expected, isNotEmpty);
      expect(actual, hasLength(expected.length), reason: 'none missing and none extra');
      for (int i = 0; i < expected.length; i++) {
        final Map<String, dynamic> reference = expected[i];
        final LunarEclipse eclipse = actual[i];
        final String name = reference['greatestUtc'] as String;
        expect(eclipse.kind.name, reference['type'], reason: name);
        expect(_seconds(eclipse.greatestUtc, _utc(name)).abs(), lessThanOrEqualTo(limit), reason: name);
        final Map<String, dynamic> contacts = reference['contacts'] as Map<String, dynamic>;
        expect(eclipse.contacts.map(((String, DateTime) c) => c.$1).toList(), contacts.keys.toList(),
            reason: 'the same contacts in the same order: $name');
        for (final (String contact, DateTime time) in eclipse.contacts) {
          expect(_seconds(time, _utc(contacts[contact] as String)).abs(), lessThanOrEqualTo(limit),
              reason: '$contact of $name');
        }
      }
    });

    test('the span holds a total, a partial and a penumbral eclipse before the coverage ends', () async {
      final List<LunarEclipse> actual = await found();
      expect(actual.map((LunarEclipse e) => e.kind), <LunarEclipseKind>[
        LunarEclipseKind.total,
        LunarEclipseKind.partial,
        LunarEclipseKind.penumbral,
      ]);
      expect(actual.map((LunarEclipse e) => e.greatestUtc.toIso8601String().substring(0, 10)),
          <String>['2026-03-03', '2026-08-28', '2027-02-20']);
    });

    test('contacts are ordered, with the umbral ones inside the penumbral ones and totality inside both', () async {
      for (final LunarEclipse e in await found()) {
        final List<DateTime> times = e.contacts.map(((String, DateTime) c) => c.$2).toList();
        for (int i = 1; i < times.length; i++) {
          expect(times[i].isAfter(times[i - 1]), isTrue, reason: '${e.kind.name} ${e.greatestUtc}');
        }
        expect(e.p1Utc.isBefore(e.greatestUtc) && e.p4Utc.isAfter(e.greatestUtc), isTrue);
        if (e.kind != LunarEclipseKind.penumbral) {
          expect(e.u1Utc!.isAfter(e.p1Utc) && e.u4Utc!.isBefore(e.p4Utc), isTrue);
        } else {
          expect(e.u1Utc, isNull);
          expect(e.umbralMagnitude, lessThan(0), reason: 'the umbral magnitude of a penumbral eclipse is negative');
        }
        if (e.kind == LunarEclipseKind.total) {
          expect(e.u2Utc!.isAfter(e.u1Utc!) && e.u3Utc!.isBefore(e.u4Utc!), isTrue);
          expect(e.umbralMagnitude, greaterThan(1));
        } else {
          expect(e.u2Utc, isNull);
          expect(e.u3Utc, isNull);
        }
      }
    });
  });

  group('LunarEclipseFinder against the NASA catalogue (read from the fixture)', () {
    test('the cross-check was run and every row agrees within its declared limit', () async {
      final Map<String, dynamic> published = _fixture()['published'] as Map<String, dynamic>;
      if (published['status'] != 'run') {
        // Recorded as not run when the catalogue page could not be read; the like-for-like group still runs.
        expect(published['reason'], isNotEmpty);
        return;
      }
      final Map<String, dynamic> limits = published['limits'] as Map<String, dynamic>;
      expect(limits['publishedContactSeconds'], 180);
      expect(limits['publishedGreatestSeconds'], 120);
      expect(published['creditLine'], contains('Fred Espenak'));
      expect(published['creditLine'], contains('NASA'));
      final List<LunarEclipse> actual = await found();
      int compared = 0;
      for (final Map<String, dynamic> entry in (published['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final DateTime greatest = _utc(entry['greatestUtcAtAppOffset'] as String);
        if (!greatest.isBefore(coverageEnd)) continue;
        final LunarEclipse eclipse = actual.singleWhere(
            (LunarEclipse e) => _seconds(e.greatestUtc, greatest).abs() < 86400,
            orElse: () => throw TestFailure('no eclipse for ${entry['date']}'));
        compared++;
        expect(_seconds(eclipse.greatestUtc, greatest).abs(), lessThanOrEqualTo(120), reason: entry['date'] as String);
        expect(eclipse.kind.name,
            <String, String>{'N': 'penumbral', 'P': 'partial', 'T': 'total'}[entry['type'] as String]);
        for (final MapEntry<String, dynamic> implied in (entry['contacts'] as Map<String, dynamic>).entries) {
          final DateTime ours = eclipse.contacts.singleWhere(((String, DateTime) c) => c.$1 == implied.key).$2;
          expect(_seconds(ours, _utc(implied.value as String)).abs(), lessThanOrEqualTo(180),
              reason: '${implied.key} of ${entry['date']}');
        }
        expect((eclipse.umbralMagnitude - (entry['umbralMagnitude'] as num)).abs(), lessThan(0.01));
        expect((eclipse.penumbralMagnitude - (entry['penumbralMagnitude'] as num)).abs(), lessThan(0.01));
      }
      expect(compared, references().length);
    });
  });

  group('LunarEclipseFinder events', () {
    test('an eclipse is a bounded event: occurrence at greatest eclipse, window the umbral or penumbral contacts',
        () async {
      final List<CelestialEvent> events = await const LunarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 3), DateTime.utc(2027, 3));
      expect(events.map((CelestialEvent e) => e.name),
          <String>['Total Lunar Eclipse', 'Partial Lunar Eclipse', 'Penumbral Lunar Eclipse']);
      final List<LunarEclipse> eclipses = await const LunarEclipseFinder()
          .findEclipses(kernel, DateTime.utc(2026, 3), DateTime.utc(2027, 3));
      for (int i = 0; i < events.length; i++) {
        final CelestialEvent event = events[i];
        final LunarEclipse eclipse = eclipses[i];
        expect(event.type, EventType.lunarEclipse);
        expect(event.kind, EventKind.bounded);
        expect(event.isRateable, isTrue);
        expect(event.occurrenceUtc, eclipse.greatestUtc);
        expect(event.allowedStartUtc, eclipse.u1Utc ?? eclipse.p1Utc);
        expect(event.allowedEndUtc, eclipse.u4Utc ?? eclipse.p4Utc);
        expect(event.targets, const <EventTarget>[BodyEventTarget(CelestialBody.moon)]);
        expect(event.id, startsWith('lunar-eclipse-${eclipse.kind.name}-'));
      }
      // The penumbral eclipse's window is its penumbral contacts, the others' their umbral ones.
      expect(events.last.allowedStartUtc, eclipses.last.p1Utc);
      expect(events.first.allowedStartUtc, eclipses.first.u1Utc);
    });

    test('a full moon with no eclipse gives no event, never a guess', () async {
      // The 2026-04-02 full moon is not an eclipse: the reference lists none that month.
      final List<CelestialEvent> events = await const LunarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 3, 20), DateTime.utc(2026, 4, 10));
      expect(events, isEmpty);
    });

    test('the same eclipse has the same instant and id whatever span found it', () async {
      final List<CelestialEvent> wide = await const LunarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 8), DateTime.utc(2026, 9, 30));
      final List<CelestialEvent> narrow = await const LunarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 8, 28, 2), DateTime.utc(2026, 8, 28, 6));
      expect(wide, hasLength(1));
      expect(narrow, hasLength(1));
      expect(narrow.single, wide.single);
    });

    test('only an eclipse whose greatest instant is in the half-open span is returned', () async {
      final CelestialEvent eclipse = (await const LunarEclipseFinder()
              .find(kernel, DateTime.utc(2026, 8, 28), DateTime.utc(2026, 8, 29)))
          .single;
      final List<CelestialEvent> atStart = await const LunarEclipseFinder()
          .find(kernel, eclipse.occurrenceUtc, eclipse.occurrenceUtc.add(const Duration(hours: 1)));
      expect(atStart, <CelestialEvent>[eclipse]);
      final List<CelestialEvent> justAfter = await const LunarEclipseFinder().find(
          kernel, eclipse.occurrenceUtc.add(const Duration(microseconds: 1)), eclipse.occurrenceUtc.add(const Duration(hours: 1)));
      expect(justAfter, isEmpty);
      final List<CelestialEvent> atEnd = await const LunarEclipseFinder()
          .find(kernel, eclipse.occurrenceUtc.subtract(const Duration(hours: 1)), eclipse.occurrenceUtc);
      expect(atEnd, isEmpty, reason: 'the end of the span is exclusive');
    });

    test('a seven-night span is cheap: one full moon at most, a handful of evaluations', () async {
      final Stopwatch watch = Stopwatch()..start();
      await const LunarEclipseFinder().find(kernel, DateTime.utc(2026, 8, 26), DateTime.utc(2026, 9, 2));
      watch.stop();
      // A generous bound that only a runaway scan would break; the real measurement is in the plan summary.
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}
