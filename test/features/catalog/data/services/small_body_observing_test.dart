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
import 'package:astr/core/engine/ephemeris/small_body_propagation.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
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
const List<int> _candidateDays = <int>[7, 15, 30, 60, 90, 180, 365];

const double _j2000 = 2451545;

DateTime _fromJd(double jd) =>
    DateTime.utc(2000, 1, 1, 12).add(Duration(microseconds: ((jd - _j2000) * Duration.microsecondsPerDay).round()));

/// Angle between two horizontal directions, degrees.
double _separation(double altitude1, double azimuth1, double altitude2, double azimuth2) {
  List<double> unit(double altitude, double azimuth) {
    final double a = altitude * math.pi / 180, z = azimuth * math.pi / 180;
    return <double>[math.cos(a) * math.cos(z), math.cos(a) * math.sin(z), math.sin(a)];
  }

  final List<double> u = unit(altitude1, azimuth1), v = unit(altitude2, azimuth2);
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
          double difference = 0, size = 0;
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
      printOnFailure('worst relative difference $worst');
    });
  });

  final List<Map<String, dynamic>> asteroidDays = (fixture['topocentric'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> d) => d['orbit'] == 'elliptic')
      .toList();

  group('synthetic orbits through the adapter against CSPICE', () {
    test('topocentric directions', () async {
      for (final Map<String, dynamic> day in asteroidDays) {
        final SmallBodyOrbitInput orbit = _orbit(_elements(synthetic[day['orbit']]!), epochJd: epochJd);
        for (final dynamic s in day['samples'] as List<dynamic>) {
          final Map<String, dynamic> wanted = s as Map<String, dynamic>;
          final CelestialPosition seen = computed(await sut
              .position(request(DateTime.parse(wanted['utc'] as String), orbit, site: _site(day, zone: 'UTC'))));
          expect(
            _separation(seen.altitude, seen.azimuth, (wanted['altitudeDegrees'] as num).toDouble(),
                    (wanted['azimuthDegrees'] as num).toDouble()) *
                3600,
            lessThanOrEqualTo((limits['separationArcsec'] as num).toDouble()),
            reason: '${day['orbit']} ${wanted['utc']}',
          );
          expect(seen.magnitude, isNaN, reason: 'a position carries no brightness');
          expect(seen.provenance!.targetIdentity, AstronomyTargetIdentity.bodyCentre);
          expect(seen.provenance!.targetNaifId, isNull);
        }
      }
    });

    test('rise and set, and days with neither', () async {
      final Duration tolerance = Duration(seconds: (limits['eventSeconds'] as num).round());
      for (final Map<String, dynamic> day in asteroidDays) {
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
          expect(events.crossings[i].utc.difference(at).abs(), lessThanOrEqualTo(tolerance), reason: '${day['orbit']}');
        }
        if (wanted.isEmpty) {
          expect(
              events.wholeDayState,
              (day['minimumAltitude'] as num) > 0
                  ? AstronomyHorizonState.alwaysAbove
                  : AstronomyHorizonState.alwaysBelow);
        }
      }
    });
  });

  group('limits fail closed', () {
    final ConicElements elliptic = _elements(synthetic['elliptic']!);
    final DateTime at = _fromJd(epochJd + 1);

    Future<void> allRefused(SmallBodyOrbitInput orbit, CatalogueUnsupportedCause cause, {DateTime? instant}) async {
      final CatalogueObservationRequest asked = request(instant ?? at, orbit);
      expect(await sut.position(asked), refused(cause));
      expect(await sut.dailyEvents(asked), refused(cause));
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

    test('an asteroid has a window, and nothing is computed past either end of it', () async {
      for (final (String name, SmallBodyKind kind) in <(String, SmallBodyKind)>[
        ('elliptic', SmallBodyKind.asteroid),
      ]) {
        // Noon, so the day at either edge is only partly inside the window.
        final SmallBodyOrbitInput orbit = _orbit(_elements(synthetic[name]!), epochJd: 2461101, kind: kind);
        final int? days = SmallBodyObserving.windowDays[SmallBodyObserving.classOf(orbit)];
        expect(days, isNotNull, reason: '$name $kind');
        final DateTime epoch = _fromJd(2461101);
        // Inside the window the answer depends on the sky, never on the age.
        for (final int sign in <int>[-1, 1]) {
          final DateTime inside = epoch.add(Duration(days: sign * days!));
          if (inside.isBefore(DateTime.utc(2027, 2, 27))) {
            expect(await sut.position(request(inside, orbit)), isA<CatalogueObservationComputed<CelestialPosition>>(),
                reason: '$name $kind $inside');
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
                  objectId: _id, source: 'celestrak', solutionId: 's', schemaVersion: 1, epoch: at, fetchedAt: at))),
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

  final File localFile = File(_localPath);
  final String? localSkip = localFile.existsSync() ? null : 'No local Horizons dataset at $_localPath';
  final Map<String, dynamic> local = localFile.existsSync()
      ? jsonDecode(localFile.readAsStringSync()) as Map<String, dynamic>
      : <String, dynamic>{'cases': <dynamic>[]};
  final List<Map<String, dynamic>> cases = (local['cases'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((Map<String, dynamic> c) => c['id'] == 'vesta')
      .toList();

  SmallBodyKind kindOf(Map<String, dynamic> c) => (c['sbdb'] as Map<String, dynamic>)['kind'].toString().startsWith('c')
      ? SmallBodyKind.comet
      : SmallBodyKind.asteroid;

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
      expect(worst.keys, <SmallBodyClass>[SmallBodyClass.asteroid]);
      expect(SmallBodyObserving.windowDays, byRule);
    });

    test('inside its window the adapter meets the 0.5 degree bar', () async {
      int compared = 0;
      final Set<String> covered = <String>{};
      double worst = 0;
      for (final Map<String, dynamic> c in cases) {
        for (final dynamic e in c['elements'] as List<dynamic>) {
          final SmallBodyOrbitInput orbit = solution(c, e as Map<String, dynamic>);
          final int days = SmallBodyObserving.windowDays[SmallBodyObserving.classOf(orbit)]!;
          for (final dynamic raw in c['samples'] as List<dynamic>) {
            final Map<String, dynamic> wanted = raw as Map<String, dynamic>;
            if (ageDays(wanted, orbit).abs() > days - 0.01) continue;
            final CelestialPosition seen =
                computed(await sut.position(request(DateTime.parse(wanted['utc'] as String), orbit, site: _site(c))));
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
      print('$compared positions inside the window, largest error ${worst.toStringAsFixed(4)} degrees');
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
        final DailyAstronomyEvents events = computed(await sut.dailyEvents(request(middle, orbit, site: _site(c))));
        final List<Map<String, dynamic>> wanted = (day['events'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(events.isComplete, isTrue, reason: '${c['id']}');
        expect(events.crossings.map((AstronomyCrossing x) => x.kind.name), wanted.map((dynamic e) => e['kind']),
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
  });
}
