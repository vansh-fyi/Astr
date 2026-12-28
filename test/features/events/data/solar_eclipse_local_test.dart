// solarEclipseLocal: the contacts, the maximum and the magnitude of a solar eclipse at one site, against the
// independent CSPICE and ERFA reference in docs/data/events-eclipse-reference.json
// (`solarEclipses.localCircumstances`), at three fixed public places (Reykjavik, Madrid, Sydney). The limits
// are read from the fixture, where they were declared before any comparison.
//
// Covers every eclipse before the Earth-rotation end at every site (contacts C1 to C4, maximum, magnitude and
// obscuration within the declared limits; a site with no local eclipse returns the absent outcome), the
// order of the contacts, the typed unsupported outcome past the Earth-rotation end (and an eclipse that
// straddles it), and the hygiene of the fixture: exactly the three named public sites and no other
// coordinate.
//
// Published local circumstances for 2026 to 2028 are not available from the USNO API (its eclipse service
// ends in 2024) and none was used. The agreement is model comparison on one kernel, not an observation of
// the sky. No eye-safety wording is tested or added.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/events/data/finders/solar_eclipse_finder.dart';
import 'package:astr/features/events/data/solar_eclipse_local.dart';
import 'package:astr/features/events/domain/entities/celestial_event.dart';
import 'package:astr/features/events/domain/entities/event_target.dart';
import 'package:astr/features/events/domain/entities/event_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fixture() =>
    jsonDecode(File('docs/data/events-eclipse-reference.json').readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> _local() =>
    (_fixture()['solarEclipses'] as Map<String, dynamic>)['localCircumstances'] as Map<String, dynamic>;

Map<String, dynamic> _limits() => _fixture()['limits'] as Map<String, dynamic>;

DateTime _utc(String value) => DateTime.parse(value);

double _seconds(DateTime a, DateTime b) => a.difference(b).inMicroseconds / 1e6;

/// The app's own time limit, with an optional earlier Earth-rotation end.
SolarTimeLimit _limit([JplOperationCoverage coverage = const JplOperationCoverage()]) =>
    (DateTime from, DateTime to) => coverage.qualifiedTimeWindow(from, to).limit;

ObservingSite _site(Map<String, dynamic> site) => ObservingSite(
      latitudeDegrees: (site['latitudeDegrees'] as num).toDouble(),
      longitudeDegrees: (site['longitudeDegrees'] as num).toDouble(),
      ellipsoidHeightMetres: (site['heightMetres'] as num).toDouble(),
      equatorialRadiusKm: 6378.137,
      flattening: 1 / 298.257223563,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  late List<CelestialEvent> events;

  setUpAll(() async {
    kernel = await BundledKernel.load(rootBundle);
    final Map<String, dynamic> span = (_fixture()['solarEclipses'] as Map<String, dynamic>)['span'] as Map<String, dynamic>;
    events = await const SolarEclipseFinder()
        .find(kernel, _utc(span['startUtc'] as String), _utc(span['endUtc'] as String));
  });

  CelestialEvent eventAt(String greatestUtc) => events.firstWhere(
        (CelestialEvent e) => _seconds(e.occurrenceUtc, _utc(greatestUtc)).abs() < 30,
        orElse: () => throw StateError('no eclipse near $greatestUtc'),
      );

  List<Map<String, dynamic>> cases() => (_local()['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

  Map<String, dynamic> siteNamed(String name) => (_local()['sites'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .firstWhere((Map<String, dynamic> s) => s['name'] == name);

  group('the reference fixture', () {
    test('the local limits were declared before comparison and the plan number is the one written', () {
      final Map<String, dynamic> limits = _limits();
      expect(limits['declaredBeforeComparison'], isTrue);
      expect(limits['localContactSeconds'], 10);
      expect(limits['localMaximumSeconds'], isNotNull);
      expect(limits['localMagnitude'], isNotNull);
      expect(limits['localObscuration'], isNotNull);
    });

    test('says that published local circumstances for 2026 to 2028 were not available and not used', () {
      final Map<String, dynamic> published = _local()['published'] as Map<String, dynamic>;
      expect(published['status'], 'not available');
      expect(published['reason'], contains('USNO'));
      expect(published['reason'], contains('2024'));
    });

    test('lists exactly the three named public sites, with heights, and no other coordinate', () {
      final List<Map<String, dynamic>> sites = (_local()['sites'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(sites.map((Map<String, dynamic> s) => s['name']).toList(), <String>['Reykjavik', 'Madrid', 'Sydney']);
      expect(<(num, num)>[for (final Map<String, dynamic> s in sites) (s['latitudeDegrees'] as num, s['longitudeDegrees'] as num)],
          <(num, num)>[(64.1466, -21.9426), (40.4168, -3.7038), (-33.8688, 151.2093)]);
      for (final Map<String, dynamic> s in sites) {
        expect(s['heightMetres'], isA<num>(), reason: s['name'] as String);
      }
      // A coordinate-bearing key appears nowhere else in the local block: the cases name a site, never a place.
      final String text = jsonEncode(<String, dynamic>{..._local()}..remove('sites'));
      expect(text.contains('latitude'), isFalse);
      expect(text.contains('longitude'), isFalse);
      expect(<String>{for (final Map<String, dynamic> c in cases()) c['site'] as String},
          <String>{'Reykjavik', 'Madrid', 'Sydney'});
    });

    test('holds every eclipse before the Earth-rotation end at every site, and none after it', () {
      final DateTime end = _utc(_local()['rotationEndUtc'] as String);
      expect(end, JplOperationCoverage.rotationEndUtc);
      final Set<String> greatest = <String>{for (final Map<String, dynamic> c in cases()) c['greatestUtc'] as String};
      final List<Map<String, dynamic>> all =
          ((_fixture()['solarEclipses'] as Map<String, dynamic>)['eclipses'] as List<dynamic>).cast<Map<String, dynamic>>();
      final Set<String> before = <String>{
        for (final Map<String, dynamic> e in all)
          if (_utc(e['penumbralLastContactUtc'] as String).isBefore(end)) e['greatestUtc'] as String,
      };
      expect(greatest.length, before.length);
      for (final String g in greatest) {
        expect(before.any((String b) => _seconds(_utc(b), _utc(g)).abs() < 1), isTrue, reason: g);
      }
      expect(cases(), hasLength(before.length * 3));
      expect(_local()['beyondEarthRotationEnd'] as List<dynamic>, isNotEmpty);
    });

    test('has at least one site with a total phase, one with only a partial phase and sites with no eclipse', () {
      final List<Map<String, dynamic>> visible =
          cases().where((Map<String, dynamic> c) => c['visible'] == true).toList();
      expect(visible.any((Map<String, dynamic> c) => c['secondContactUtc'] != null), isTrue);
      expect(visible.any((Map<String, dynamic> c) => c['secondContactUtc'] == null), isTrue);
      expect(cases().any((Map<String, dynamic> c) => c['visible'] == false), isTrue);
    });
  });

  group('solarEclipseLocal against CSPICE and ERFA', () {
    test('every case: contacts, maximum, magnitude and obscuration within the declared limits', () {
      final Map<String, dynamic> limits = _limits();
      final double contact = (limits['localContactSeconds'] as num).toDouble();
      final double maximum = (limits['localMaximumSeconds'] as num).toDouble();
      final double magnitude = (limits['localMagnitude'] as num).toDouble();
      final double obscuration = (limits['localObscuration'] as num).toDouble();
      double worstContact = 0;
      double worstMaximum = 0;
      double worstMagnitude = 0;
      double worstObscuration = 0;
      int compared = 0;
      for (final Map<String, dynamic> c in cases()) {
        final String name = '${c['site']} ${c['greatestUtc']}';
        final SolarEclipseLocalOutcome outcome =
            solarEclipseLocal(kernel, eventAt(c['greatestUtc'] as String), _site(siteNamed(c['site'] as String)), timeLimit: _limit());
        if (c['visible'] == false) {
          expect(outcome, isA<SolarEclipseLocalAbsent>(), reason: name);
          continue;
        }
        expect(outcome, isA<SolarEclipseLocalFound>(), reason: name);
        final SolarEclipseLocal local = (outcome as SolarEclipseLocalFound).local;
        compared++;
        void within(String label, DateTime? actual, String? expected, double limit) {
          if (expected == null) {
            expect(actual, isNull, reason: '$label of $name');
            return;
          }
          expect(actual, isNotNull, reason: '$label of $name');
          final double difference = _seconds(actual!, _utc(expected)).abs();
          if (label == 'maximum') {
            worstMaximum = difference > worstMaximum ? difference : worstMaximum;
          } else {
            worstContact = difference > worstContact ? difference : worstContact;
          }
          expect(difference, lessThanOrEqualTo(limit), reason: '$label of $name');
        }

        within('C1', local.firstContactUtc, c['firstContactUtc'] as String, contact);
        within('C2', local.secondContactUtc, c['secondContactUtc'] as String?, contact);
        within('maximum', local.maximumUtc, c['maximumUtc'] as String, maximum);
        within('C3', local.thirdContactUtc, c['thirdContactUtc'] as String?, contact);
        within('C4', local.lastContactUtc, c['lastContactUtc'] as String, contact);
        final double dm = (local.magnitude - (c['magnitude'] as num)).abs();
        final double dob = (local.obscuration - (c['obscuration'] as num)).abs();
        worstMagnitude = dm > worstMagnitude ? dm : worstMagnitude;
        worstObscuration = dob > worstObscuration ? dob : worstObscuration;
        expect(dm, lessThanOrEqualTo(magnitude), reason: 'magnitude of $name');
        expect(dob, lessThanOrEqualTo(obscuration), reason: 'obscuration of $name');
        expect((local.maximumSunAltitudeDegrees - (c['sunAltitudeAtMaximumDegrees'] as num)).abs(), lessThan(0.01),
            reason: 'Sun altitude at the maximum of $name');
      }
      expect(compared, greaterThanOrEqualTo(10));
      // The real differences, for the record of the run.
      // ignore: avoid_print
      print('local contacts: largest contact difference ${worstContact.toStringAsFixed(3)} s, maximum '
          '${worstMaximum.toStringAsFixed(3)} s, magnitude ${worstMagnitude.toStringAsFixed(6)}, obscuration '
          '${worstObscuration.toStringAsFixed(6)} over $compared visible cases');
    });

    test('the contacts are in order C1, C2, maximum, C3, C4 and the maximum lies between C1 and C4', () {
      int centrals = 0;
      for (final Map<String, dynamic> c in cases().where((Map<String, dynamic> c) => c['visible'] == true)) {
        final SolarEclipseLocalOutcome outcome =
            solarEclipseLocal(kernel, eventAt(c['greatestUtc'] as String), _site(siteNamed(c['site'] as String)), timeLimit: _limit());
        final SolarEclipseLocal local = (outcome as SolarEclipseLocalFound).local;
        final String name = '${c['site']} ${c['greatestUtc']}';
        expect(local.firstContactUtc.isBefore(local.maximumUtc), isTrue, reason: name);
        expect(local.maximumUtc.isBefore(local.lastContactUtc), isTrue, reason: name);
        expect(local.magnitude, greaterThan(0), reason: name);
        expect(local.obscuration, inInclusiveRange(0, 1), reason: name);
        if (local.isCentral) {
          centrals++;
          expect(local.firstContactUtc.isBefore(local.secondContactUtc!), isTrue, reason: name);
          expect(local.secondContactUtc!.isBefore(local.maximumUtc), isTrue, reason: name);
          expect(local.maximumUtc.isBefore(local.thirdContactUtc!), isTrue, reason: name);
          expect(local.thirdContactUtc!.isBefore(local.lastContactUtc), isTrue, reason: name);
          expect(local.obscuration, greaterThan(0.99), reason: name);
        } else {
          expect(local.secondContactUtc, isNull, reason: name);
          expect(local.thirdContactUtc, isNull, reason: name);
        }
      }
      expect(centrals, greaterThan(0));
    });

    test('Reykjavik on 2026-08-12 sees a total eclipse: magnitude of one or more, a total phase of about a minute', () {
      final CelestialEvent event = eventAt('2026-08-12T17:46:00Z');
      final SolarEclipseLocal local =
          (solarEclipseLocal(kernel, event, _site(siteNamed('Reykjavik')), timeLimit: _limit()) as SolarEclipseLocalFound).local;
      expect(local.isCentral, isTrue);
      expect(local.magnitude, greaterThanOrEqualTo(1));
      expect(local.obscuration, closeTo(1, 1e-9));
      expect(local.thirdContactUtc!.difference(local.secondContactUtc!).inSeconds, inInclusiveRange(30, 120));
      expect(local.maximumSunAltitudeDegrees, greaterThan(5));
    });

    test('a site that is never touched by the penumbra has no local eclipse, not a failure', () {
      // The 2026-08-12 total eclipse does not touch Sydney (the reference records how far it misses).
      final SolarEclipseLocalOutcome outcome =
          solarEclipseLocal(kernel, eventAt('2026-08-12T17:46:00Z'), _site(siteNamed('Sydney')), timeLimit: _limit());
      expect(outcome, isA<SolarEclipseLocalAbsent>());
    });

    test('an event that is not a solar eclipse is refused', () {
      final CelestialEvent other = CelestialEvent.instantWindow(
        id: 'conjunction-test',
        type: EventType.conjunction,
        name: 'A conjunction',
        occurrenceUtc: DateTime.utc(2026, 8, 12, 17),
        notBeforeUtc: DateTime.utc(2026, 8, 12, 16),
        notAfterUtc: DateTime.utc(2026, 8, 12, 18),
        targets: const <EventTarget>[BodyEventTarget(CelestialBody.mars), BodyEventTarget(CelestialBody.jupiter)],
      );
      expect(() => solarEclipseLocal(kernel, other, _site(siteNamed('Madrid')), timeLimit: _limit()), throwsArgumentError);
    });
  });

  group('the Earth-rotation limit', () {
    test('an eclipse after the Earth-rotation end gives the typed unsupported outcome, never a guessed time', () {
      final CelestialEvent event = eventAt('2026-08-12T17:46:00Z');
      final SolarEclipseLocalOutcome outcome = solarEclipseLocal(kernel, event, _site(siteNamed('Reykjavik')),
          timeLimit: _limit(JplOperationCoverage(rotationEndUtc: DateTime.utc(2026, 8, 12))));
      expect(outcome, isA<SolarEclipseLocalUnsupported>());
      expect((outcome as SolarEclipseLocalUnsupported).limit, AstronomyCoverageLimit.earthRotation);
    });

    test('an eclipse that straddles the Earth-rotation end is unsupported as a whole', () {
      final CelestialEvent event = eventAt('2026-08-12T17:46:00Z');
      final SolarEclipseLocalOutcome outcome = solarEclipseLocal(kernel, event, _site(siteNamed('Reykjavik')),
          timeLimit: _limit(JplOperationCoverage(rotationEndUtc: DateTime.utc(2026, 8, 12, 17, 50))));
      expect(outcome, isA<SolarEclipseLocalUnsupported>());
      expect((outcome as SolarEclipseLocalUnsupported).limit, AstronomyCoverageLimit.earthRotation);
    });

    test('an eclipse before the end is computed, so the limit is the end and nothing earlier', () {
      final CelestialEvent event = eventAt('2026-08-12T17:46:00Z');
      final SolarEclipseLocalOutcome outcome = solarEclipseLocal(kernel, event, _site(siteNamed('Reykjavik')),
          timeLimit: _limit(JplOperationCoverage(rotationEndUtc: DateTime.utc(2026, 8, 13))));
      expect(outcome, isA<SolarEclipseLocalFound>());
    });

    test('the eclipse of 2027-08-02, past the verified time scale, is unsupported with its own limit', () {
      final CelestialEvent event = eventAt('2027-08-02T10:06:39Z');
      final SolarEclipseLocalOutcome outcome = solarEclipseLocal(kernel, event, _site(siteNamed('Madrid')), timeLimit: _limit());
      expect(outcome, isA<SolarEclipseLocalUnsupported>());
      expect((outcome as SolarEclipseLocalUnsupported).limit, AstronomyCoverageLimit.utcTai);
    });
  });
}
