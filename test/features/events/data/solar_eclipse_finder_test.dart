// SolarEclipseFinder: global solar eclipses on the JPL chain against the independent CSPICE reference in
// docs/data/events-eclipse-reference.json (`solarEclipses`), under the constants the owner recorded as OQ-6.
// The limits are read from the fixture, where they were declared before any comparison. Covers every
// reference eclipse inside the declared coverage (type, signed gamma, greatest eclipse and the penumbral
// span, none missing or doubled), the same eclipses outside the coverage as a check of the algorithm, the
// NASA catalogue and USNO cross-checks read from the fixture, the bounded event's window and target, a stable
// time and id whatever span found the event, and a new moon with no eclipse.
//
// The agreement is model comparison on one kernel, not an observation of the sky. No eye-safety wording is
// tested or added: this finder states nothing beyond the event.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/lunar_eclipse_finder.dart';
import 'package:astr/features/events/data/finders/solar_eclipse_finder.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_kind.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() => jsonDecode(
        File('docs/data/events-eclipse-reference.json').readAsStringSync())
    as Map<String, dynamic>;

Map<String, dynamic> _solar() =>
    _fixture()['solarEclipses'] as Map<String, dynamic>;

Map<String, dynamic> _limits() => _fixture()['limits'] as Map<String, dynamic>;

DateTime _utc(String value) => DateTime.parse(value);

double _seconds(DateTime a, DateTime b) => a.difference(b).inMicroseconds / 1e6;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  final DateTime coverageEnd = LeapSeconds.verifiedUntil;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
  });

  List<Map<String, dynamic>> allReferences() =>
      (_solar()['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>();

  /// The reference eclipses inside the declared coverage, in time order.
  List<Map<String, dynamic>> references() => allReferences()
      .where((Map<String, dynamic> r) =>
          _utc(r['greatestUtc'] as String).isBefore(coverageEnd))
      .toList();

  Future<List<SolarEclipse>> found({bool insideCoverageOnly = true}) {
    final Map<String, dynamic> span = _solar()['span'] as Map<String, dynamic>;
    return const SolarEclipseFinder().findEclipses(
        kernel,
        _utc(span['startUtc'] as String),
        insideCoverageOnly ? coverageEnd : _utc(span['endUtc'] as String));
  }

  group('SolarEclipseFinder convention', () {
    test(
        'the limits were declared before comparison and the plan numbers are the ones written',
        () {
      final Map<String, dynamic> limits = _limits();
      expect(limits['declaredBeforeComparison'], isTrue);
      expect(limits['solarGlobalGreatestSeconds'], 30);
      expect(limits['publishedGreatestSeconds'], 120);
      expect(limits['publishedGamma'], 0.01);
      expect(limits['solarGlobalContactSeconds'], isNotNull);
      expect(limits['solarGlobalGamma'], isNotNull);
    });

    test(
        'the finder uses exactly the constants the fixture recorded, the OQ-6 values of the lunar plan',
        () {
      final Map<String, dynamic> convention =
          _solar()['convention'] as Map<String, dynamic>;
      expect(convention['decision'], contains('OQ-6'));
      expect(convention['moonRadiusEarthRadii'],
          LunarEclipseFinder.moonRadiusEarthRadii);
      expect(convention['earthEquatorialRadiusKm'],
          LunarEclipseFinder.earthEquatorialRadiusKm);
      expect(convention['sunRadiusKm'], LunarEclipseFinder.sunRadiusKm);
    });

    test('the finder is a bounded one for solar eclipses only', () {
      const SolarEclipseFinder finder = SolarEclipseFinder();
      expect(finder.types, <EventType>{EventType.solarEclipse});
      expect(finder.kind, EventKind.bounded);
      expect(finder.windowMargin, const Duration(hours: 4));
    });
  });

  group('SolarEclipseFinder against CSPICE', () {
    test(
        'every reference eclipse inside the coverage is found: type, gamma, greatest eclipse and penumbral span',
        () async {
      final Map<String, dynamic> limits = _limits();
      final double greatestLimit =
          (limits['solarGlobalGreatestSeconds'] as num).toDouble();
      final double contactLimit =
          (limits['solarGlobalContactSeconds'] as num).toDouble();
      final double gammaLimit = (limits['solarGlobalGamma'] as num).toDouble();
      final List<Map<String, dynamic>> expected = references();
      final List<SolarEclipse> actual = await found();
      expect(expected, isNotEmpty);
      expect(actual, hasLength(expected.length),
          reason: 'none missing and none extra');
      for (int i = 0; i < expected.length; i++) {
        final Map<String, dynamic> reference = expected[i];
        final SolarEclipse eclipse = actual[i];
        final String name = reference['greatestUtc'] as String;
        expect(eclipse.kind.name, reference['type'], reason: name);
        expect(_seconds(eclipse.greatestUtc, _utc(name)).abs(),
            lessThanOrEqualTo(greatestLimit),
            reason: name);
        expect((eclipse.gamma - (reference['gamma'] as num)).abs(),
            lessThanOrEqualTo(gammaLimit),
            reason: name);
        expect(
            _seconds(eclipse.firstPenumbralContactUtc,
                    _utc(reference['penumbralFirstContactUtc'] as String))
                .abs(),
            lessThanOrEqualTo(contactLimit),
            reason: 'first contact of $name');
        expect(
            _seconds(eclipse.lastPenumbralContactUtc,
                    _utc(reference['penumbralLastContactUtc'] as String))
                .abs(),
            lessThanOrEqualTo(contactLimit),
            reason: 'last contact of $name');
      }
    });

    test(
        'the plan years 2026 to 2028 hold the three annular and three total eclipses, in order',
        () async {
      final List<SolarEclipse> actual =
          (await found(insideCoverageOnly: false)).where((SolarEclipse e) {
        final int year = e.greatestUtc.year;
        return year >= 2026 && year <= 2028;
      }).toList();
      expect(actual.map((SolarEclipse e) => e.kind), <SolarEclipseKind>[
        SolarEclipseKind.annular,
        SolarEclipseKind.total,
        SolarEclipseKind.annular,
        SolarEclipseKind.total,
        SolarEclipseKind.annular,
        SolarEclipseKind.total,
      ]);
      expect(
          actual.map((SolarEclipse e) =>
              e.greatestUtc.toIso8601String().substring(0, 10)),
          <String>[
            '2026-02-17',
            '2026-08-12',
            '2027-02-06',
            '2027-08-02',
            '2028-01-26',
            '2028-07-22',
          ]);
    });

    test(
        'beyond the coverage the algorithm still agrees on every kind: partial, annular, total and hybrid',
        () async {
      // Outside the declared coverage the app never lists these; they check classification only.
      final List<SolarEclipse> actual = await found(insideCoverageOnly: false);
      final List<Map<String, dynamic>> expected = allReferences();
      expect(actual, hasLength(expected.length),
          reason: 'none missing and none extra');
      final double limit =
          (_limits()['solarGlobalGreatestSeconds'] as num).toDouble();
      for (int i = 0; i < expected.length; i++) {
        expect(actual[i].kind.name, expected[i]['type'],
            reason: expected[i]['greatestUtc'] as String);
        expect(
            _seconds(actual[i].greatestUtc,
                    _utc(expected[i]['greatestUtc'] as String))
                .abs(),
            lessThanOrEqualTo(limit));
      }
      expect(actual.map((SolarEclipse e) => e.kind).toSet(),
          SolarEclipseKind.values.toSet());
    });

    test(
        'geometry is self-consistent: the penumbral span brackets greatest eclipse and fits the window margin',
        () async {
      const SolarEclipseFinder finder = SolarEclipseFinder();
      for (final SolarEclipse e in await found(insideCoverageOnly: false)) {
        final String reason = '${e.kind.name} ${e.greatestUtc}';
        expect(e.firstPenumbralContactUtc.isBefore(e.greatestUtc), isTrue,
            reason: reason);
        expect(e.lastPenumbralContactUtc.isAfter(e.greatestUtc), isTrue,
            reason: reason);
        expect(e.penumbralRadius, inInclusiveRange(0.5, 0.6), reason: reason);
        expect(e.gamma.abs(), lessThan(1 + e.penumbralRadius), reason: reason);
        final Duration half =
            e.lastPenumbralContactUtc.difference(e.firstPenumbralContactUtc) ~/
                2;
        expect(half, lessThan(finder.windowMargin), reason: reason);
        switch (e.kind) {
          case SolarEclipseKind.total:
            expect(e.umbralRadius, greaterThan(0), reason: reason);
          case SolarEclipseKind.annular:
            expect(e.umbralRadius, lessThan(0), reason: reason);
          case SolarEclipseKind.hybrid:
            // The vertex is within one Earth radius of the surface: a tiny negative umbral radius.
            expect(e.umbralRadius, inInclusiveRange(-0.005, 0), reason: reason);
          case SolarEclipseKind.partial:
            expect(e.gamma.abs(), greaterThan(1 - 0.0001),
                reason: 'the axis misses Earth: $reason');
        }
      }
    });

    test(
        'the sign of gamma follows the side of Earth the axis crosses: south in February 2026, north in 2027-08',
        () async {
      final List<SolarEclipse> actual = await found();
      final SolarEclipse feb2026 = actual.singleWhere((SolarEclipse e) =>
          e.greatestUtc.toIso8601String().startsWith('2026-02-17'));
      final SolarEclipse aug2027 = (await found(insideCoverageOnly: false))
          .singleWhere((SolarEclipse e) =>
              e.greatestUtc.toIso8601String().startsWith('2027-08-02'));
      expect(feb2026.gamma, lessThan(0));
      expect(aug2027.gamma, greaterThan(0));
      expect(feb2026.gamma, closeTo(-0.9743, 0.01));
      expect(aug2027.gamma, closeTo(0.1421, 0.01));
    });
  });

  group(
      'SolarEclipseFinder against the published tables (read from the fixture)',
      () {
    test(
        'the NASA catalogue was read and every row agrees within its declared limits',
        () async {
      final Map<String, dynamic> nasa = (_solar()['published']
          as Map<String, dynamic>)['nasa'] as Map<String, dynamic>;
      if (nasa['status'] != 'run') {
        // Recorded as not run when the page could not be read; the like-for-like group still runs.
        expect(nasa['reason'], isNotEmpty);
        return;
      }
      expect(nasa['creditLine'], contains('Fred Espenak'));
      expect(nasa['creditLine'], contains('NASA'));
      final double greatestLimit =
          (_limits()['publishedGreatestSeconds'] as num).toDouble();
      final double gammaLimit = (_limits()['publishedGamma'] as num).toDouble();
      final List<SolarEclipse> actual = await found(insideCoverageOnly: false);
      int compared = 0;
      for (final Map<String, dynamic> entry
          in (nasa['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>()) {
        final DateTime greatest =
            _utc(entry['greatestUtcAtAppOffset'] as String);
        final SolarEclipse eclipse = actual.singleWhere(
            (SolarEclipse e) => _seconds(e.greatestUtc, greatest).abs() < 86400,
            orElse: () => throw TestFailure('no eclipse for ${entry['date']}'));
        compared++;
        expect(_seconds(eclipse.greatestUtc, greatest).abs(),
            lessThanOrEqualTo(greatestLimit),
            reason: entry['date'] as String);
        expect((eclipse.gamma - (entry['gamma'] as num)).abs(),
            lessThanOrEqualTo(gammaLimit),
            reason: entry['date'] as String);
        expect(eclipse.kind.name, entry['type'],
            reason: entry['date'] as String);
      }
      expect(compared, actual.length,
          reason: 'a published row for every eclipse, none extra');
      expect(nasa['unmatchedRows'], isEmpty);
      expect(nasa['referenceEclipsesWithoutRow'], isEmpty);
    });

    test('the USNO list was read and agrees by date and type for 2026 to 2028',
        () async {
      final Map<String, dynamic> usno = (_solar()['published']
          as Map<String, dynamic>)['usno'] as Map<String, dynamic>;
      if (usno['status'] != 'run') {
        expect(usno['reason'], isNotEmpty);
        return;
      }
      final List<SolarEclipse> actual = await found(insideCoverageOnly: false);
      final List<Map<String, dynamic>> listed =
          (usno['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(listed, hasLength(6));
      for (final Map<String, dynamic> entry in listed) {
        final DateTime day = DateTime.utc(entry['year'] as int,
            entry['month'] as int, entry['day'] as int, 12);
        final SolarEclipse eclipse = actual.singleWhere(
            (SolarEclipse e) => _seconds(e.greatestUtc, day).abs() < 86400);
        expect(eclipse.greatestUtc.day, entry['day'],
            reason: entry['event'] as String);
        expect(eclipse.kind.name, entry['type'],
            reason: entry['event'] as String);
      }
      expect(usno['listedWithNoReferenceEclipse'], isEmpty);
      expect(usno['referenceEclipsesNotListed'], isEmpty);
    });
  });

  group('SolarEclipseFinder events', () {
    test(
        'an eclipse is a bounded event: occurrence at greatest eclipse, window the global penumbral span, the Sun',
        () async {
      final DateTime start = DateTime.utc(2026, 2);
      final DateTime end = DateTime.utc(2027, 3);
      final List<CelestialEvent> events =
          await const SolarEclipseFinder().find(kernel, start, end);
      expect(events.map((CelestialEvent e) => e.name), <String>[
        'Annular Solar Eclipse',
        'Total Solar Eclipse',
        'Annular Solar Eclipse'
      ]);
      final List<SolarEclipse> eclipses =
          await const SolarEclipseFinder().findEclipses(kernel, start, end);
      for (int i = 0; i < events.length; i++) {
        final CelestialEvent event = events[i];
        final SolarEclipse eclipse = eclipses[i];
        expect(event.type, EventType.solarEclipse);
        expect(event.kind, EventKind.bounded);
        expect(event.isRateable, isTrue);
        expect(event.occurrenceUtc, eclipse.greatestUtc);
        expect(event.allowedStartUtc, eclipse.firstPenumbralContactUtc);
        expect(event.allowedEndUtc, eclipse.lastPenumbralContactUtc);
        expect(event.targets,
            const <EventTarget>[BodyEventTarget(CelestialBody.sun)]);
        expect(event.id, startsWith('solar-eclipse-${eclipse.kind.name}-'));
      }
    });

    test('a new moon with no eclipse gives no event, never a guess', () async {
      // The new moon of 2026-01-18 is not an eclipse: the reference lists none then.
      final List<CelestialEvent> events = await const SolarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 1, 10), DateTime.utc(2026, 2, 10));
      expect(events, isEmpty);
    });

    test('the same eclipse has the same instant and id whatever span found it',
        () async {
      final List<CelestialEvent> wide = await const SolarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 8), DateTime.utc(2026, 9));
      final List<CelestialEvent> narrow = await const SolarEclipseFinder().find(
          kernel, DateTime.utc(2026, 8, 12, 17), DateTime.utc(2026, 8, 12, 19));
      expect(wide, hasLength(1));
      expect(narrow, hasLength(1));
      expect(narrow.single, wide.single);
    });

    test(
        'only an eclipse whose greatest instant is in the half-open span is returned',
        () async {
      final CelestialEvent eclipse = (await const SolarEclipseFinder().find(
              kernel, DateTime.utc(2026, 8, 12), DateTime.utc(2026, 8, 13)))
          .single;
      expect(
          await const SolarEclipseFinder().find(kernel, eclipse.occurrenceUtc,
              eclipse.occurrenceUtc.add(const Duration(hours: 1))),
          <CelestialEvent>[eclipse]);
      expect(
          await const SolarEclipseFinder().find(
              kernel,
              eclipse.occurrenceUtc.add(const Duration(microseconds: 1)),
              eclipse.occurrenceUtc.add(const Duration(hours: 1))),
          isEmpty);
      expect(
          await const SolarEclipseFinder().find(
              kernel,
              eclipse.occurrenceUtc.subtract(const Duration(hours: 1)),
              eclipse.occurrenceUtc),
          isEmpty,
          reason: 'the end of the span is exclusive');
    });

    test('a seven-night span is cheap: one new moon at most', () async {
      final Stopwatch watch = Stopwatch()..start();
      await const SolarEclipseFinder()
          .find(kernel, DateTime.utc(2026, 8, 10), DateTime.utc(2026, 8, 17));
      watch.stop();
      // A generous bound that only a runaway scan would break; the real measurement is in the plan summary.
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}
