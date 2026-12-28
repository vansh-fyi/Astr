// Comet and asteroid observing (Phase 16, D-02, D-03, D-05). Thresholds were
// predeclared in docs/small-body-qualification.md before any comparison.
//
// Public evidence: CSPICE two-body states, and CSPICE topocentric directions
// and rise/set of synthetic orbits (committed fixture). Real objects are
// compared with JPL Horizons from a local, git-ignored dataset; that group is
// skipped where scripts/ephemeris/generate_small_body_reference.py has not
// built it.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/small_body_propagation.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/data/services/small_body_observing.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const String _fixturePath = 'test/fixtures/ephemeris/small_body_conics_reference.json';
const String _localPath = 'data/reference-cache/small-bodies/dataset.json';

// Predeclared Horizons thresholds.
const double _barDegrees = 0.5;
const double _windowErrorDegrees = 0.25;
const Duration _eventTolerance = Duration(minutes: 5);
const double _magnitudeTolerance = 0.1;
const List<int> _candidateDays = <int>[7, 15, 30, 60, 90, 180, 365];

const double _j2000 = 2451545;

DateTime _fromJd(double jd) =>
    DateTime.utc(2000, 1, 1, 12).add(Duration(microseconds: ((jd - _j2000) * Duration.microsecondsPerDay).round()));

/// Angle between two horizontal directions, degrees.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  List<double> unit(double altitude, double azimuth) {
    final double a = altitude * math.pi / 180;
    final double z = azimuth * math.pi / 180;
    return <double>[math.cos(a) * math.cos(z), math.cos(a) * math.sin(z), math.sin(a)];
  }

  final List<double> u = unit(altitude1, azimuth1);
  final List<double> v = unit(altitude2, azimuth2);
  final List<double> cross = <double>[
    u[1] * v[2] - u[2] * v[1],
    u[2] * v[0] - u[0] * v[2],
    u[0] * v[1] - u[1] * v[0],
  ];
  final double dot = u[0] * v[0] + u[1] * v[1] + u[2] * v[2];
  return math.atan2(math.sqrt(cross.fold<double>(0, (double s, double c) => s + c * c)), dot) * 180 / math.pi;
}

AstronomyObserverSite _site(Map<String, dynamic> m, {String? zone}) => AstronomyObserverSite(
      latitudeDegrees: (m['latitude'] as num).toDouble(),
      longitudeDegrees: (m['longitude'] as num).toDouble(),
      timeZoneId: zone ?? m['timeZone'] as String,
      verifiedHeight:
          VerifiedEllipsoidalHeight(metres: (m['heightMetres'] as num).toDouble(), source: 'reference site'),
    );

final ObjectId _id = ObjectId.parse('1FXT000000001');

SmallBodyOrbitInput _orbit(
  ConicElements elements, {
  required double epochJd,
  SmallBodyKind kind = SmallBodyKind.asteroid,
  int? conditionCode = 0,
  int? dataArcDays,
  SmallBodyPhotometry? photometry,
  String source = 'jpl-sbdb',
  int schemaVersion = 1,
}) =>
    SmallBodyOrbitInput(
      objectId: _id,
      source: source,
      solutionId: 'test',
      schemaVersion: schemaVersion,
      epoch: _fromJd(epochJd),
      fetchedAt: DateTime.utc(2026, 12, 19),
      kind: kind,
      elements: elements,
      conditionCode: conditionCode,
      dataArcDays: dataArcDays,
      photometry: photometry,
    );

ConicElements _elements(Map<String, dynamic> m) => ConicElements(
      perihelionDistanceAu: (m['q'] as num).toDouble(),
      eccentricity: (m['e'] as num).toDouble(),
      inclinationDegrees: (m['i'] as num).toDouble(),
      ascendingNodeDegrees: (m['om'] as num).toDouble(),
      argumentOfPerihelionDegrees: (m['w'] as num).toDouble(),
      perihelionTimeJdTdb: (m['tp'] as num).toDouble(),
    );

SmallBodyPropagator _propagator(ConicElements e) => SmallBodyPropagator(
      perihelionDistanceAu: e.perihelionDistanceAu,
      eccentricity: e.eccentricity,
      inclinationDegrees: e.inclinationDegrees,
      ascendingNodeDegrees: e.ascendingNodeDegrees,
      argumentOfPerihelionDegrees: e.argumentOfPerihelionDegrees,
      perihelionTdbSeconds: (e.perihelionTimeJdTdb - _j2000) * 86400,
    );

const Provenance _catalogue = Provenance(provider: 'test-catalogue', schemaVersion: 1);

/// One small body in the catalogue.
class _OneSmallBody extends Fake implements ICatalogLookup {
  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => CatalogResolved(
        provenance: _catalogue,
        object: CatalogObject(
          id: _id,
          family: ObjectFamily.smallBody,
          displayName: 'Test body',
          recordVersion: 1,
          capabilities: ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
            for (final ObjectCapability c in ObjectCapability.values)
              c: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
          }),
        ),
      );
}

/// Planetary operations that must never be reached.
class _NoPositions extends Fake implements IQualifiedAstroEngine {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Map<String, dynamic> fixture = jsonDecode(File(_fixturePath).readAsStringSync()) as Map<String, dynamic>;
  final Map<String, dynamic> limits = fixture['tolerance'] as Map<String, dynamic>;
  final Map<String, Map<String, dynamic>> synthetic = <String, Map<String, dynamic>>{
    for (final dynamic orbit in fixture['orbits'] as List<dynamic>)
      (orbit as Map<String, dynamic>)['name'] as String: orbit,
  };
  const double epochJd = 2461000.5;

  late JplObservingEphemeris ephemeris;
  late SmallBodyObserving model;
  late CatalogueObservingImpl sut;

  setUpAll(() async {
    tzdata.initializeTimeZones();
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    ephemeris = JplObservingEphemeris(loadKernel: () async => kernel);
    model = SmallBodyObserving(ephemeris: ephemeris, loadKernel: () async => kernel);
    sut = CatalogueObservingImpl(
        lookup: _OneSmallBody(), events: ephemeris, positions: _NoPositions(), smallBodies: model);
  });

  final Map<String, dynamic> greenwich = <String, dynamic>{
    'latitude': 51.4779,
    'longitude': -0.0015,
    'heightMetres': 46.0,
    'timeZone': 'Europe/London',
  };

  CatalogueObservationRequest request(DateTime instant, OrbitInput? orbit, {AstronomyObserverSite? site}) =>
      CatalogueObservationRequest(objectId: _id, site: site ?? _site(greenwich), instant: instant, orbit: orbit);

  T computed<T>(CatalogueObservation<T> answer) {
    expect(answer, isA<CatalogueObservationComputed<T>>(),
        reason: answer is CatalogueObservationUnsupported<T> ? '${answer.cause}: ${answer.detail}' : '$answer');
    return answer.computation as T;
  }

  Matcher refused(CatalogueUnsupportedCause cause) => isA<CatalogueObservationUnsupported<Object?>>()
      .having((CatalogueObservationUnsupported<Object?> o) => o.cause, 'cause', cause)
      .having((CatalogueObservationUnsupported<Object?> o) => o.detail, 'detail', isNotEmpty)
      .having((CatalogueObservationUnsupported<Object?> o) => o.computation, 'computation', isNull);

  group('CSPICE two-body states', () {
    test('every conic agrees at negative and positive offsets', () {
      final double tolerance = (limits['stateRelative'] as num).toDouble();
      double worst = 0;
      final Set<String> seen = <String>{};
      for (final dynamic raw in fixture['states'] as List<dynamic>) {
        final Map<String, dynamic> expected = raw as Map<String, dynamic>;
        final String name = expected['orbit'] as String;
        final Map<String, dynamic> orbit = synthetic[name]!;
        final double days = (expected['daysFromPerihelion'] as num).toDouble();
        final SmallBodyState state =
            _propagator(_elements(orbit)).stateAt(((orbit['tp'] as num) + days - _j2000) * 86400);
        for (final (List<double> actual, String key) in <(List<double>, String)>[
          (state.positionKm, 'positionKm'),
          (state.velocityKmPerSecond, 'velocityKmPerSecond'),
        ]) {
          final List<double> wanted = <double>[
            for (final dynamic v in expected[key] as List<dynamic>) (v as num) + 0.0
          ];
          double difference = 0;
          double size = 0;
          for (int i = 0; i < 3; i++) {
            difference += math.pow(actual[i] - wanted[i], 2);
            size += wanted[i] * wanted[i];
          }
          final double relative = math.sqrt(difference / size);
          worst = math.max(worst, relative);
          expect(relative, lessThanOrEqualTo(tolerance), reason: '$name at $days d: $key');
        }
        seen.add(name);
      }
      expect(seen, containsAll(synthetic.keys));
      expect(synthetic.keys,
          containsAll(<String>['near-parabolic-below', 'parabolic', 'near-parabolic-above', 'hyperbolic']));
      // ignore: avoid_print
      print('CSPICE states: largest relative difference ${worst.toStringAsExponential(1)}');
    });
  });

  group('the bounded solver far from perihelion', () {
    SmallBodyPropagator conic(double q, double e) => SmallBodyPropagator(
          perihelionDistanceAu: q,
          eccentricity: e,
          inclinationDegrees: 40,
          ascendingNodeDegrees: 50,
          argumentOfPerihelionDegrees: 60,
          perihelionTdbSeconds: 0,
        );

    test('keeps the orbit energy and angular momentum of every conic', () {
      const double year = 365.25 * 86400;
      for (final double e in <double>[0, 0.5, 0.999999, 1, 1.000001, 6, 50]) {
        for (final double q in <double>[0.1, 1, 30]) {
          final double km = q * kilometresPerAu;
          for (final double years in <double>[-30, -1, -1e-6, 1e-6, 1, 30]) {
            final SmallBodyState state = conic(q, e).stateAt(years * year);
            final List<double> r = state.positionKm, v = state.velocityKmPerSecond;
            final double radius = math.sqrt(r[0] * r[0] + r[1] * r[1] + r[2] * r[2]);
            final double speed2 = v[0] * v[0] + v[1] * v[1] + v[2] * v[2];
            final List<double> h = <double>[
              r[1] * v[2] - r[2] * v[1],
              r[2] * v[0] - r[0] * v[2],
              r[0] * v[1] - r[1] * v[0],
            ];
            final String reason = 'q $q, e $e, $years years';
            // Relative to the perihelion potential, the scale of both terms.
            expect((speed2 / 2 - sunGmKm3PerSecond2 / radius - sunGmKm3PerSecond2 * (e - 1) / (2 * km)).abs(),
                lessThan(1e-9 * (1 + e) * sunGmKm3PerSecond2 / km),
                reason: reason);
            expect(
                math.sqrt(h[0] * h[0] + h[1] * h[1] + h[2] * h[2]),
                closeTo(
                    math.sqrt(sunGmKm3PerSecond2 * km * (1 + e)), 1e-9 * math.sqrt(sunGmKm3PerSecond2 * km * (1 + e))),
                reason: reason);
          }
        }
      }
    });

    test('refuses elements that describe no orbit', () {
      for (final (double q, double e) in <(double, double)>[(0, 0.5), (-1, 0.5), (1, -0.1), (1, double.nan)]) {
        expect(() => conic(q, e), throwsArgumentError, reason: 'q $q, e $e');
      }
    });
  });

  group('synthetic orbits through the adapter against CSPICE', () {
    test('topocentric directions', () async {
      double worst = 0;
      for (final dynamic raw in fixture['topocentric'] as List<dynamic>) {
        final Map<String, dynamic> day = raw as Map<String, dynamic>;
        final SmallBodyOrbitInput orbit = _orbit(_elements(synthetic[day['orbit']]!), epochJd: epochJd);
        for (final dynamic s in day['samples'] as List<dynamic>) {
          final Map<String, dynamic> wanted = s as Map<String, dynamic>;
          final CelestialPosition seen = computed(await sut
              .position(request(DateTime.parse(wanted['utc'] as String), orbit, site: _site(day, zone: 'UTC'))));
          final double arcsec = 3600 *
              _separation(seen.altitude, seen.azimuth, (wanted['altitudeDegrees'] as num).toDouble(),
                  (wanted['azimuthDegrees'] as num).toDouble());
          worst = math.max(worst, arcsec);
          expect(arcsec, lessThanOrEqualTo((limits['separationArcsec'] as num).toDouble()),
              reason: '${day['orbit']} ${wanted['utc']}');
          expect(seen.magnitude, isNaN, reason: 'a position carries no brightness');
          expect(seen.provenance!.targetIdentity, AstronomyTargetIdentity.bodyCentre);
          expect(seen.provenance!.targetNaifId, isNull);
        }
      }
      // ignore: avoid_print
      print('CSPICE directions: largest separation ${worst.toStringAsFixed(1)} arcsec');
    });

    test('rise and set, and days with neither', () async {
      final Duration tolerance = Duration(seconds: (limits['eventSeconds'] as num).round());
      Duration worst = Duration.zero;
      for (final dynamic raw in fixture['topocentric'] as List<dynamic>) {
        final Map<String, dynamic> day = raw as Map<String, dynamic>;
        final SmallBodyOrbitInput orbit = _orbit(_elements(synthetic[day['orbit']]!), epochJd: epochJd);
        final DailyAstronomyEvents events = computed(await sut
            .dailyEvents(request(DateTime.parse('${day['day']}T12:00:00Z'), orbit, site: _site(day, zone: 'UTC'))));
        final List<dynamic> wanted = day['events'] as List<dynamic>;
        expect(events.isComplete, isTrue, reason: '${day['orbit']}');
        expect(events.crossings.map((AstronomyCrossing c) => c.kind.name),
            wanted.map((dynamic e) => (e as Map<String, dynamic>)['kind']),
            reason: '${day['orbit']}');
        for (int i = 0; i < wanted.length; i++) {
          final DateTime at = DateTime.parse((wanted[i] as Map<String, dynamic>)['utc'] as String);
          final Duration difference = events.crossings[i].utc.difference(at).abs();
          if (difference > worst) worst = difference;
          expect(difference, lessThanOrEqualTo(tolerance), reason: '${day['orbit']}');
        }
        if (wanted.isEmpty) {
          expect(
              events.wholeDayState,
              (day['minimumAltitude'] as num) > 0
                  ? AstronomyHorizonState.alwaysAbove
                  : AstronomyHorizonState.alwaysBelow);
        }
      }
      // ignore: avoid_print
      print('CSPICE events: largest difference ${worst.inMilliseconds / 1000} s');
    });
  });

  group('limits fail closed', () {
    final ConicElements elliptic = _elements(synthetic['elliptic']!);
    final DateTime at = _fromJd(epochJd + 1);

    Future<void> allRefused(SmallBodyOrbitInput orbit, CatalogueUnsupportedCause cause, {DateTime? instant}) async {
      final CatalogueObservationRequest asked = request(instant ?? at, orbit);
      expect(await sut.position(asked), refused(cause));
      expect(await sut.dailyEvents(asked), refused(cause));
      expect(await sut.estimatedMagnitude(asked), refused(cause));
    }

    test('the class follows the eccentricity, then the kind', () {
      SmallBodyClass of(String name, SmallBodyKind kind) =>
          SmallBodyObserving.classOf(_orbit(_elements(synthetic[name]!), epochJd: epochJd, kind: kind));
      expect(of('elliptic', SmallBodyKind.asteroid), SmallBodyClass.asteroid);
      expect(of('elliptic', SmallBodyKind.comet), SmallBodyClass.comet);
      for (final String name in <String>['eccentric', 'near-parabolic-below', 'parabolic', 'near-parabolic-above']) {
        expect(of(name, SmallBodyKind.comet), SmallBodyClass.nearParabolic, reason: name);
      }
      expect(of('hyperbolic', SmallBodyKind.comet), SmallBodyClass.hyperbolic);
    });

    test('every class has a window, and nothing is computed past either end of it', () async {
      for (final (String name, SmallBodyKind kind) in <(String, SmallBodyKind)>[
        ('elliptic', SmallBodyKind.asteroid),
        ('elliptic', SmallBodyKind.comet),
        ('near-parabolic-above', SmallBodyKind.comet),
        ('hyperbolic', SmallBodyKind.comet),
      ]) {
        // Noon, so the day at either edge is only partly inside the window.
        final SmallBodyOrbitInput orbit = _orbit(_elements(synthetic[name]!), epochJd: 2461101, kind: kind);
        final int? days = SmallBodyObserving.windowDays[SmallBodyObserving.classOf(orbit)];
        expect(days, isNotNull, reason: '$name $kind');
        final DateTime epoch = _fromJd(2461101);
        // Inside the window the answer depends on the sky, never on the age.
        for (final int sign in <int>[-1, 1]) {
          final DateTime inside = epoch.add(Duration(days: sign * days!));
          // The earlier of the two coverage ends, read from the constants.
          final DateTime coverageEnd = JplOperationCoverage.rotationEndUtc.isBefore(LeapSeconds.verifiedUntil)
              ? JplOperationCoverage.rotationEndUtc
              : LeapSeconds.verifiedUntil;
          if (inside.isBefore(coverageEnd)) {
            expect(await sut.position(request(inside, orbit)), isA<CatalogueObservationComputed<CelestialPosition>>(),
                reason: '$name $kind $inside');
          } else {
            // At or past the end the date itself is refused, never computed.
            expect(await sut.position(request(inside, orbit)), isNot(isA<CatalogueObservationComputed<CelestialPosition>>()),
                reason: '$name $kind $inside is not before $coverageEnd');
          }
          final DateTime outside = epoch.add(Duration(days: sign * days, seconds: sign * 60));
          expect(await sut.position(request(outside, orbit)), refused(CatalogueUnsupportedCause.orbitOutsideValidity),
              reason: '$name $kind $outside');
          // A day that only partly lies inside the window claims no events.
          expect(await sut.dailyEvents(request(epoch.add(Duration(days: sign * days)), orbit)),
              refused(CatalogueUnsupportedCause.orbitOutsideValidity),
              reason: '$name $kind day at the edge');
        }
      }
    });

    test('a fetch date never extends or shortens the window', () async {
      final SmallBodyOrbitInput old = SmallBodyOrbitInput(
        objectId: _id,
        source: 'jpl-sbdb',
        solutionId: 'test',
        schemaVersion: 1,
        epoch: _fromJd(epochJd),
        fetchedAt: DateTime.utc(2000),
        kind: SmallBodyKind.asteroid,
        elements: elliptic,
        conditionCode: 0,
      );
      computed(await sut.position(request(at, old)));
    });

    test('a solution the model does not accept', () async {
      for (final SmallBodyOrbitInput orbit in <SmallBodyOrbitInput>[
        _orbit(elliptic, epochJd: epochJd, source: 'elsewhere'),
        _orbit(elliptic, epochJd: epochJd, schemaVersion: 2),
        _orbit(elliptic, epochJd: epochJd, conditionCode: 10),
        for (final ConicElements bad in <ConicElements>[
          const ConicElements(
              perihelionDistanceAu: 0,
              eccentricity: 0.2,
              inclinationDegrees: 1,
              ascendingNodeDegrees: 1,
              argumentOfPerihelionDegrees: 1,
              perihelionTimeJdTdb: epochJd),
          const ConicElements(
              perihelionDistanceAu: 1,
              eccentricity: -0.1,
              inclinationDegrees: 1,
              ascendingNodeDegrees: 1,
              argumentOfPerihelionDegrees: 1,
              perihelionTimeJdTdb: epochJd),
          const ConicElements(
              perihelionDistanceAu: 1,
              eccentricity: 0.2,
              inclinationDegrees: double.nan,
              ascendingNodeDegrees: 1,
              argumentOfPerihelionDegrees: 1,
              perihelionTimeJdTdb: epochJd),
        ])
          _orbit(bad, epochJd: epochJd),
      ]) {
        await allRefused(orbit, CatalogueUnsupportedCause.orbitSolutionRejected);
      }
    });

    test('a sungrazing orbit', () async {
      await allRefused(
        _orbit(
            const ConicElements(
                perihelionDistanceAu: 0.09,
                eccentricity: 0.99,
                inclinationDegrees: 1,
                ascendingNodeDegrees: 1,
                argumentOfPerihelionDegrees: 1,
                perihelionTimeJdTdb: epochJd),
            epochJd: epochJd),
        CatalogueUnsupportedCause.orbitOutsideModel,
      );
    });

    test('a poorly determined orbit', () async {
      await allRefused(_orbit(elliptic, epochJd: epochJd, conditionCode: 6, dataArcDays: 9000),
          CatalogueUnsupportedCause.orbitQualityInsufficient);
      await allRefused(_orbit(elliptic, epochJd: epochJd, conditionCode: null, dataArcDays: 29),
          CatalogueUnsupportedCause.orbitQualityInsufficient);
      await allRefused(
          _orbit(elliptic, epochJd: epochJd, conditionCode: null), CatalogueUnsupportedCause.orbitQualityInsufficient);
      computed(
          await sut.position(request(at, _orbit(elliptic, epochJd: epochJd, conditionCode: null, dataArcDays: 30))));
      computed(await sut.position(request(at, _orbit(elliptic, epochJd: epochJd, conditionCode: 5))));
    });

    test('an orbit that comes close to the Earth', () async {
      // The Earth's own orbit, two days behind: about 0.035 au away.
      await allRefused(
        _orbit(
            const ConicElements(
                perihelionDistanceAu: 0.9833,
                eccentricity: 0.0167,
                inclinationDegrees: 0,
                ascendingNodeDegrees: 0,
                argumentOfPerihelionDegrees: 102.94,
                perihelionTimeJdTdb: 2461045.5),
            epochJd: epochJd),
        CatalogueUnsupportedCause.orbitOutsideModel,
      );
    });

    test('no solution, or a solution for something without this model', () async {
      final CatalogueObservationRequest none = request(at, null);
      expect(await sut.position(none), refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      expect(await sut.dailyEvents(none), refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      expect(
          await sut.position(request(
              at,
              SatelliteOrbitInput(
                  objectId: _id,
                  source: 'celestrak',
                  solutionId: 's',
                  schemaVersion: 1,
                  epoch: at,
                  fetchedAt: at,
                  elements: const SatelliteMeanElements(
                      meanMotionRevolutionsPerDay: 15.5,
                      eccentricity: 0.001,
                      inclinationDegrees: 51.6,
                      ascendingNodeDegrees: 1,
                      argumentOfPericenterDegrees: 1,
                      meanAnomalyDegrees: 1,
                      bstar: 0)))),
          refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(await sut.geometricPasses(request(at, _orbit(elliptic, epochJd: epochJd))),
          refused(CatalogueUnsupportedCause.operationNotOffered));
    });

    test('the date and height limits of the site operations still apply', () async {
      final SmallBodyOrbitInput late = _orbit(elliptic, epochJd: 2462502.5);
      final CatalogueObservation<CelestialPosition> dated = await sut.position(request(DateTime.utc(2030, 1, 2), late));
      expect((dated as CatalogueObservationNotComputed<CelestialPosition>).outcome,
          isA<AstronomyDateUnsupported<CelestialPosition>>());
      final CatalogueObservation<DailyAstronomyEvents> height = await sut.dailyEvents(request(
          at, _orbit(elliptic, epochJd: epochJd),
          site: const AstronomyObserverSite(
              latitudeDegrees: 51.4779, longitudeDegrees: -0.0015, timeZoneId: 'Europe/London', isGroundSite: false)));
      expect((height as CatalogueObservationNotComputed<DailyAstronomyEvents>).outcome,
          isA<AstronomyVerifiedHeightRequired<DailyAstronomyEvents>>());
    });

    test('a kernel that does not load is a failure, not a position', () async {
      final SmallBodyObserving broken = SmallBodyObserving(
          ephemeris: ephemeris, loadKernel: () async => throw const FileSystemException('unreadable'));
      final CatalogueObservation<CelestialPosition> answer = await broken.position(
          request(at, _orbit(elliptic, epochJd: epochJd)), _orbit(elliptic, epochJd: epochJd),
          name: 'x', identity: _catalogue);
      expect(
          ((answer as CatalogueObservationNotComputed<CelestialPosition>).outcome
                  as AstronomyFailure<CelestialPosition>)
              .kind,
          AstronomyFailureKind.kernelLoad);
      expect(answer.computation, isNull);
    });
  });

  group('the direction error withholds uncertain events', () {
    /// A very distant target at a fixed ICRF declination.
    HeliocentricTarget fixed(double declination) {
      final double d = declination * math.pi / 180;
      return (double _) => <double>[1e13 * math.cos(d), 0, 1e13 * math.sin(d)];
    }

    Future<DailyAstronomyEvents> events(double declination, {double latitude = 51.4779, double error = 0.5}) async {
      final AstronomyOutcome<DailyAstronomyEvents> outcome = await ephemeris.heliocentricDailyEvents(
        target: fixed(declination),
        instant: DateTime.utc(2025, 12, 1, 12),
        site: _site(<String, dynamic>{...greenwich, 'latitude': latitude, 'timeZone': 'Europe/London'}),
        directionErrorDegrees: error,
      );
      return (outcome as AstronomyComputed<DailyAstronomyEvents>).value;
    }

    test('steep crossings are published', () async {
      final DailyAstronomyEvents day = await events(0);
      expect(day.isComplete, isTrue);
      expect(day.rise, isA<AstronomyEventCrossings>());
      expect(day.set, isA<AstronomyEventCrossings>());
    });

    test('a day that grazes the horizon claims no absent event', () async {
      // Lowest altitude about 0.3 degrees above the event altitude.
      const double grazing = 38.5221 - 34 / 60 + 0.3;
      final DailyAstronomyEvents exact = await events(grazing, error: 0);
      expect(exact.wholeDayState, AstronomyHorizonState.alwaysAbove);
      final DailyAstronomyEvents unsure = await events(grazing);
      expect(unsure.wholeDayState, isNull);
      expect(unsure.isComplete, isFalse);
      expect((unsure.rise as AstronomyEventIndeterminate).cause, AstronomyEventUncertainty.modelSensitivity);
      expect(unsure.set, isA<AstronomyEventIndeterminate>());
      expect((await events(45)).wholeDayState, AstronomyHorizonState.alwaysAbove);
    });

    test('a slow crossing is indeterminate', () async {
      // At 70 degrees north no crossing climbs 0.1 degrees a minute.
      final DailyAstronomyEvents exact = await events(0, latitude: 70, error: 0);
      expect(exact.crossings, hasLength(2));
      final DailyAstronomyEvents unsure = await events(0, latitude: 70);
      expect(unsure.crossings, isEmpty);
      expect(unsure.rise, isA<AstronomyEventIndeterminate>());
      expect(unsure.set, isA<AstronomyEventIndeterminate>());
      expect(unsure.wholeDayState, isNull);
    });
  });

  group('estimated brightness', () {
    final ConicElements elliptic = _elements(synthetic['elliptic']!);
    final DateTime at = _fromJd(epochJd + 1);

    test('a comet law is evaluated at the computed distances and labelled', () async {
      final SmallBodyOrbitInput orbit = _orbit(elliptic,
          epochJd: epochJd, kind: SmallBodyKind.comet, photometry: const CometPhotometry(totalMagnitude: 10, slope: 8));
      final EstimatedMagnitude estimate = computed(await sut.estimatedMagnitude(request(at, orbit)));
      final double range = computed(await sut.position(request(at, orbit))).distance;
      final List<double> r = _propagator(elliptic).stateAt((epochJd + 1 - _j2000) * 86400).positionKm;
      final double sun = math.sqrt(r[0] * r[0] + r[1] * r[1] + r[2] * r[2]) / kilometresPerAu;
      expect(estimate.value, closeTo(10 + 5 * math.log(range) / math.ln10 + 8 * math.log(sun) / math.ln10, 1e-3));
      expect(estimate.model, startsWith('Estimate'));
    });

    test('missing, mismatched or non-finite parameters stay unknown', () async {
      for (final (SmallBodyKind kind, SmallBodyPhotometry? law) in <(SmallBodyKind, SmallBodyPhotometry?)>[
        (SmallBodyKind.asteroid, null),
        (SmallBodyKind.comet, null),
        (SmallBodyKind.comet, const AsteroidPhotometry(absoluteMagnitude: 10, slope: 0.15)),
        (SmallBodyKind.asteroid, const CometPhotometry(totalMagnitude: 10, slope: 8)),
        (SmallBodyKind.asteroid, const AsteroidPhotometry(absoluteMagnitude: double.nan, slope: 0.15)),
      ]) {
        final CatalogueObservation<EstimatedMagnitude> answer =
            await sut.estimatedMagnitude(request(at, _orbit(elliptic, epochJd: epochJd, kind: kind, photometry: law)));
        expect(answer, refused(CatalogueUnsupportedCause.operationNotOffered), reason: '$kind $law');
        expect((answer as CatalogueObservationUnsupported<EstimatedMagnitude>).reason,
            CapabilityAbsenceReason.noPhotometry);
      }
    });
  });

  final File localFile = File(_localPath);
  final String? localSkip = localFile.existsSync() ? null : 'No local Horizons dataset at $_localPath';
  final Map<String, dynamic> local = localFile.existsSync()
      ? jsonDecode(localFile.readAsStringSync()) as Map<String, dynamic>
      : <String, dynamic>{'cases': <dynamic>[]};
  final List<Map<String, dynamic>> cases = (local['cases'] as List<dynamic>).cast<Map<String, dynamic>>();

  SmallBodyKind kindOf(Map<String, dynamic> c) => (c['sbdb'] as Map<String, dynamic>)['kind'].toString().startsWith('c')
      ? SmallBodyKind.comet
      : SmallBodyKind.asteroid;

  SmallBodyPhotometry? lawOf(Map<String, dynamic> sbdb) {
    final num? h = sbdb['H'] as num?;
    final num? g = sbdb['G'] as num?;
    final num? m1 = sbdb['M1'] as num?;
    final num? k1 = sbdb['K1'] as num?;
    if (m1 != null && k1 != null) return CometPhotometry(totalMagnitude: m1.toDouble(), slope: k1.toDouble());
    if (h != null && g != null) return AsteroidPhotometry(absoluteMagnitude: h.toDouble(), slope: g.toDouble());
    return null;
  }

  /// The solution as the product would hold it, at one of the three element
  /// epochs. At the SBDB epoch the elements are SBDB's own.
  SmallBodyOrbitInput solution(Map<String, dynamic> c, Map<String, dynamic> elements) {
    final Map<String, dynamic> sbdb = c['sbdb'] as Map<String, dynamic>;
    final double epoch = (elements['epochJdTdb'] as num).toDouble();
    final bool own = (epoch - (sbdb['epochJdTdb'] as num)).abs() < 1e-6;
    return _orbit(
      _elements(own ? sbdb : elements),
      epochJd: epoch,
      kind: kindOf(c),
      conditionCode: sbdb['conditionCode'] as int?,
      dataArcDays: sbdb['dataArcDays'] as int?,
      photometry: lawOf(sbdb),
    );
  }

  double ageDays(Map<String, dynamic> sample, SmallBodyOrbitInput orbit) =>
      DateTime.parse(sample['utc'] as String).difference(orbit.epoch).inSeconds / Duration.secondsPerDay;

  group('real objects against JPL Horizons (local dataset)', skip: localSkip, () {
    test('each class window is the one the predeclared rule gives', () async {
      final Map<SmallBodyClass, Map<int, double>> worst = <SmallBodyClass, Map<int, double>>{};
      final List<String> table = <String>[];
      for (final Map<String, dynamic> c in cases) {
        final AstronomyObserverSite site = _site(c);
        for (final dynamic e in c['elements'] as List<dynamic>) {
          final SmallBodyOrbitInput orbit = solution(c, e as Map<String, dynamic>);
          final SmallBodyPropagator p = _propagator(orbit.elements);
          final SmallBodyClass group = SmallBodyObserving.classOf(orbit);
          expect(group.name, c['class'], reason: '${c['id']}');
          final Map<int, double> row = <int, double>{};
          for (final dynamic raw in c['samples'] as List<dynamic>) {
            final Map<String, dynamic> wanted = raw as Map<String, dynamic>;
            // Within the offset a sample was taken at, allowing for TDB - UTC.
            final double age = ageDays(wanted, orbit).abs();
            final Iterable<int> within = _candidateDays.where((int d) => age <= d + 0.01);
            if (within.isEmpty) continue;
            final AstronomyOutcome<AstronomyHeliocentricSighting> outcome = await ephemeris.heliocentricSighting(
              target: (double tdb) => p.stateAt(tdb).positionKm,
              instant: DateTime.parse(wanted['utc'] as String),
              site: site,
            );
            final AstronomyHeliocentricSighting seen =
                (outcome as AstronomyComputed<AstronomyHeliocentricSighting>).value;
            final double error = _separation(seen.altitudeDegrees, seen.azimuthDegrees,
                (wanted['altitudeDegrees'] as num).toDouble(), (wanted['azimuthDegrees'] as num).toDouble());
            for (final int d in within) {
              row[d] = math.max(row[d] ?? 0, error);
              final Map<int, double> all = worst.putIfAbsent(group, () => <int, double>{});
              all[d] = math.max(all[d] ?? 0, error);
            }
          }
          table.add('${c['id']} epoch ${orbit.epoch.toIso8601String().substring(0, 10)}: '
              '${_candidateDays.map((int d) => '$d=${row[d]?.toStringAsFixed(4)}').join(' ')}');
        }
      }
      // ignore: avoid_print
      print(<String>[
        'Largest direction error, degrees, within N days of the element epoch',
        ...table,
        for (final MapEntry<SmallBodyClass, Map<int, double>> m in worst.entries)
          '${m.key.name}: ${_candidateDays.map((int d) => '$d=${m.value[d]?.toStringAsFixed(4)}').join(' ')}',
      ].join('\n'));
      final Map<SmallBodyClass, int> byRule = <SmallBodyClass, int>{
        for (final MapEntry<SmallBodyClass, Map<int, double>> m in worst.entries)
          if (_candidateDays.takeWhile((int d) => m.value[d]! <= _windowErrorDegrees).isNotEmpty)
            m.key: _candidateDays.takeWhile((int d) => m.value[d]! <= _windowErrorDegrees).last,
      };
      expect(worst.keys, containsAll(SmallBodyClass.values));
      expect(SmallBodyObserving.windowDays, byRule);
    });

    /// True for the one refusal the real cases produce: 3I/ATLAS passes within
    /// 1 au of Jupiter in spring 2026, and the predeclared rule refuses any
    /// interval that crosses the passage.
    bool nearJupiter<T>(Map<String, dynamic> c, CatalogueObservation<T> answer) {
      if (answer is! CatalogueObservationUnsupported<T>) return false;
      expect('${c['id']}', '3i');
      expect(answer.cause, CatalogueUnsupportedCause.orbitOutsideModel);
      expect(answer.computation, isNull);
      return true;
    }

    test('inside its window the adapter meets the 0.5 degree bar', () async {
      int compared = 0;
      int refusedSamples = 0;
      final Set<String> covered = <String>{};
      double worst = 0;
      for (final Map<String, dynamic> c in cases) {
        for (final dynamic e in c['elements'] as List<dynamic>) {
          final SmallBodyOrbitInput orbit = solution(c, e as Map<String, dynamic>);
          final int days = SmallBodyObserving.windowDays[SmallBodyObserving.classOf(orbit)]!;
          for (final dynamic raw in c['samples'] as List<dynamic>) {
            final Map<String, dynamic> wanted = raw as Map<String, dynamic>;
            if (ageDays(wanted, orbit).abs() > days - 0.01) continue;
            final CatalogueObservation<CelestialPosition> answer =
                await sut.position(request(DateTime.parse(wanted['utc'] as String), orbit, site: _site(c)));
            if (nearJupiter(c, answer)) {
              refusedSamples++;
              continue;
            }
            final CelestialPosition seen = computed(answer);
            final double error = _separation(seen.altitude, seen.azimuth, (wanted['altitudeDegrees'] as num).toDouble(),
                (wanted['azimuthDegrees'] as num).toDouble());
            worst = math.max(worst, error);
            expect(error, lessThanOrEqualTo(_barDegrees), reason: '${c['id']} ${wanted['utc']}');
            compared++;
            covered.add(c['id'] as String);
          }
        }
      }
      expect(covered, cases.map((Map<String, dynamic> c) => c['id']).toSet());
      // ignore: avoid_print
      print('$compared positions inside the windows, largest error ${worst.toStringAsFixed(4)} degrees; '
          '$refusedSamples refused near Jupiter');
    });

    test('rise and set on 2026-03-03', () async {
      final List<String> lines = <String>[];
      for (final Map<String, dynamic> c in cases) {
        final Map<String, dynamic> day = c['day'] as Map<String, dynamic>;
        final DateTime middle = DateTime.parse(day['startUtc'] as String).add(const Duration(hours: 12));
        // The element epoch of 2026-02-01, about 30 days before.
        final Map<String, dynamic> elements = (c['elements'] as List<dynamic>)
            .cast<Map<String, dynamic>>()
            .firstWhere((Map<String, dynamic> e) => (e['epochJdTdb'] as num) == 2461072.5);
        final SmallBodyOrbitInput orbit = solution(c, elements);
        final CatalogueObservation<DailyAstronomyEvents> answer =
            await sut.dailyEvents(request(middle, orbit, site: _site(c)));
        final DailyAstronomyEvents events;
        if (nearJupiter(c, answer)) {
          // The product refuses; the model is still compared underneath.
          final SmallBodyPropagator p = _propagator(orbit.elements);
          events = ((await ephemeris.heliocentricDailyEvents(
            target: (double tdb) => p.stateAt(tdb).positionKm,
            instant: middle,
            site: _site(c),
            directionErrorDegrees: SmallBodyObserving.directionErrorDegrees,
          )) as AstronomyComputed<DailyAstronomyEvents>)
              .value;
          lines.add('${c['id']}: refused by the product; model comparison follows');
        } else {
          events = computed(answer);
        }
        final List<Map<String, dynamic>> wanted = (day['events'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(events.isComplete, isTrue, reason: '${c['id']}');
        expect(events.crossings.map((AstronomyCrossing x) => x.kind.name),
            wanted.map((Map<String, dynamic> e) => e['kind']),
            reason: '${c['id']}');
        final List<String> differences = <String>[];
        for (int i = 0; i < wanted.length; i++) {
          final Duration difference = events.crossings[i].utc.difference(DateTime.parse(wanted[i]['utc'] as String));
          expect(difference.abs(), lessThanOrEqualTo(_eventTolerance), reason: '${c['id']}');
          differences.add('${wanted[i]['kind']} ${difference.inMilliseconds / 1000} s');
        }
        if (wanted.isEmpty) {
          expect(
              events.wholeDayState,
              (day['minimumAltitude'] as num) > 0
                  ? AstronomyHorizonState.alwaysAbove
                  : AstronomyHorizonState.alwaysBelow);
          differences.add('no crossing, ${events.wholeDayState!.name}');
        }
        lines.add('${c['id']}: ${differences.join(', ')}');
      }
      // ignore: avoid_print
      print(lines.join('\n'));
    });

    test('estimated magnitudes', () async {
      final List<String> lines = <String>[];
      for (final Map<String, dynamic> c in cases) {
        double worst = 0;
        int compared = 0;
        for (final dynamic e in c['elements'] as List<dynamic>) {
          final SmallBodyOrbitInput orbit = solution(c, e as Map<String, dynamic>);
          final int days = SmallBodyObserving.windowDays[SmallBodyObserving.classOf(orbit)]!;
          for (final dynamic raw in c['samples'] as List<dynamic>) {
            final Map<String, dynamic> wanted = raw as Map<String, dynamic>;
            final num? reference = wanted['magnitude'] as num?;
            if (reference == null || ageDays(wanted, orbit).abs() > days - 0.01) continue;
            final CatalogueObservation<EstimatedMagnitude> answer =
                await sut.estimatedMagnitude(request(DateTime.parse(wanted['utc'] as String), orbit, site: _site(c)));
            if (nearJupiter(c, answer)) continue;
            final EstimatedMagnitude estimate = computed(answer);
            final double difference = (estimate.value - reference).abs();
            worst = math.max(worst, difference);
            expect(difference, lessThanOrEqualTo(_magnitudeTolerance), reason: '${c['id']} ${wanted['utc']}');
            compared++;
          }
        }
        expect(compared, greaterThan(0), reason: '${c['id']}');
        lines.add('${c['id']}: $compared magnitudes, largest difference ${worst.toStringAsFixed(3)}');
      }
      // ignore: avoid_print
      print(lines.join('\n'));
    });

    test('a close Earth approach defeats two-body motion and is refused', () async {
      final Map<String, dynamic> stress = local['stress'] as Map<String, dynamic>;
      final Map<String, dynamic> elements = (stress['elements'] as List<dynamic>).single as Map<String, dynamic>;
      final SmallBodyOrbitInput orbit = _orbit(_elements(elements), epochJd: (elements['epochJdTdb'] as num) + 0.0);
      final SmallBodyPropagator p = _propagator(orbit.elements);
      final List<String> lines = <String>[];
      double worst = 0;
      for (final dynamic raw in stress['samples'] as List<dynamic>) {
        final Map<String, dynamic> wanted = raw as Map<String, dynamic>;
        final DateTime at = DateTime.parse(wanted['utc'] as String);
        final AstronomyHeliocentricSighting seen = ((await ephemeris.heliocentricSighting(
                target: (double tdb) => p.stateAt(tdb).positionKm,
                instant: at,
                site: _site(stress))) as AstronomyComputed<AstronomyHeliocentricSighting>)
            .value;
        final double error = _separation(seen.altitudeDegrees, seen.azimuthDegrees,
            (wanted['altitudeDegrees'] as num).toDouble(), (wanted['azimuthDegrees'] as num).toDouble());
        worst = math.max(worst, error);
        final CatalogueObservation<CelestialPosition> answer =
            await sut.position(request(at, orbit, site: _site(stress)));
        if (error > _barDegrees) expect(answer.computation, isNull, reason: '$at error $error');
        lines.add('$at: two-body error ${error.toStringAsFixed(3)} degrees, '
            '${answer is CatalogueObservationUnsupported<CelestialPosition> ? answer.cause.name : 'computed'}');
      }
      expect(worst, greaterThan(_barDegrees), reason: 'the case no longer stresses the model');
      // ignore: avoid_print
      print(lines.join('\n'));
    });
  });
}
