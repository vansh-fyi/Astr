// Qualified visibility trajectories (18-16, D-12, D-14, D-15; T-18-16). The
// adapter asks the qualified observing service for the geometry of one selected
// night and exposes it only when it is for that site and night. Every ephemeris
// here is a recording double and every provider payload is made up; nothing
// opens a connection and no JPL or CelesTrak server is contacted.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/fixed_sky_astrometry.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/data/services/catalogue_visibility_trajectories.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/data/services/small_body_observing.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const AstronomyObserverSite _greenwich = AstronomyObserverSite(
  latitudeDegrees: 51.4779,
  longitudeDegrees: -0.0015,
  timeZoneId: 'Europe/London',
  verifiedHeight: VerifiedEllipsoidalHeight(metres: 46, source: 'reference site'),
);

const AstronomyObserverSite _elsewhere = AstronomyObserverSite(
  latitudeDegrees: -33.8688,
  longitudeDegrees: 151.2093,
  timeZoneId: 'Australia/Sydney',
  verifiedHeight: VerifiedEllipsoidalHeight(metres: 20, source: 'reference site'),
);

final DateTime _start = DateTime.utc(2026, 12, 20, 18);
final DateTime _end = DateTime.utc(2026, 12, 21, 6);

/// The elements' epoch: the night sits a day after it.
const double _epochJd = 2461394.5;

const AstronomyProvenance _provenance = AstronomyProvenance(
    kernelSha256: 'scripted',
    timeSource: 'scripted',
    frame: 'scripted',
    targetIdentity: AstronomyTargetIdentity.bodyCentre);

final ObjectId _asteroidId = ObjectId.parse('1FXT000000001');
final ObjectId _marsId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'mars')!;
final ObjectId _moonOfMarsId = ObjectId.parse('1FZ5MDJ3QNQR7');
final ObjectId _satelliteId = ObjectId.parse('1FXT000000002');
final ObjectId _starId = ObjectId.parse('1FXT000000003');

DateTime _fromJd(double jd) =>
    DateTime.utc(2000, 1, 1, 12).add(Duration(microseconds: ((jd - 2451545) * Duration.microsecondsPerDay).round()));

/// Samples from [start] every [step], the last exactly at [end].
AstronomyTrajectory _curve(DateTime start, DateTime end, Duration step, {double Function(int)? altitude}) {
  final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
  int i = 0;
  for (DateTime at = start;; at = at.add(step), i++) {
    if (!at.isBefore(end)) at = end;
    samples.add((utc: at, altitudeDegrees: altitude?.call(i) ?? 10.0 + i * 0.01));
    if (!at.isBefore(end)) break;
  }
  return AstronomyTrajectory(startUtc: start, endUtc: end, step: step, samples: samples);
}

/// The qualified ephemeris, recording which operation was asked and with what.
class _Ephemeris extends Fake implements IQualifiedObservingEphemeris {
  final List<String> calls = <String>[];
  final List<Map<String, Object?>> arguments = <Map<String, Object?>>[];
  AstronomyOutcome<AstronomyTrajectory>? outcome;
  Error? thrown;

  Future<AstronomyOutcome<AstronomyTrajectory>> _answer(String name, DateTime start, DateTime end, Map<String, Object?> args) async {
    calls.add(name);
    arguments.add(args);
    if (thrown != null) throw thrown!;
    return outcome ?? AstronomyComputed<AstronomyTrajectory>(_curve(start, end, const Duration(minutes: 15)), _provenance);
  }

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) =>
      _answer('fixedTrajectory', start, end, <String, Object?>{'ra': ra, 'dec': dec, 'start': start, 'end': end, 'site': site});

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) =>
      _answer('altitudeTrajectory', start, end, <String, Object?>{'body': body, 'start': start, 'end': end, 'site': site});
}

class _FixedSky extends Fake implements IFixedSkyObservingEphemeris {
  final List<String> calls = <String>[];
  FixedSkyInput? input;

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedSkyTrajectory({
    required FixedSkyInput input,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async {
    calls.add('fixedSkyTrajectory');
    this.input = input;
    return AstronomyComputed<AstronomyTrajectory>(_curve(start, end, const Duration(minutes: 15)), _provenance);
  }
}

/// The Sun-referenced ephemeris of the small-body model, counting every sighting.
class _Helio extends Fake implements IHeliocentricObservingEphemeris {
  final List<DateTime> sightings = <DateTime>[];
  AstronomyOutcome<AstronomyHeliocentricSighting> Function(int index, DateTime instant)? script;

  @override
  Future<AstronomyOutcome<AstronomyHeliocentricSighting>> heliocentricSighting({
    required HeliocentricTarget target,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    sightings.add(instant);
    final int index = sightings.length - 1;
    return script?.call(index, instant) ??
        AstronomyComputed<AstronomyHeliocentricSighting>((
          utc: instant,
          altitudeDegrees: 20.0 + index * 0.01,
          azimuthDegrees: 100,
          rangeKm: 3e8,
          targetSunKm: 4e8,
          observerSunKm: 1.5e8,
        ), _provenance);
  }
}

class _NoPositions extends Fake implements IQualifiedAstroEngine {}

const Provenance _catalogue = Provenance(provider: 'test-catalogue', schemaVersion: 1);

/// Answers every identity with one family, so the typed service routes by it.
class _Lookup extends Fake implements ICatalogLookup {
  _Lookup(this.family);

  ObjectFamily family;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => CatalogResolved(
        provenance: _catalogue,
        object: CatalogObject(
          id: id,
          family: family,
          displayName: 'Test object',
          recordVersion: 1,
          capabilities: ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
            for (final ObjectCapability c in ObjectCapability.values)
              c: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
          }),
        ),
      );
}

SmallBodyOrbitInput _orbit({
  double epochJd = _epochJd,
  SmallBodyKind kind = SmallBodyKind.asteroid,
  double perihelion = 2.125,
  double eccentricity = 0.15,
  int? conditionCode = 0,
  String source = 'jpl-sbdb',
  int schemaVersion = 1,
  String solutionId = 'solution-a',
  DateTime? notValidBefore,
  DateTime? notValidAfter,
  ObjectId? id,
}) =>
    SmallBodyOrbitInput(
      objectId: id ?? _asteroidId,
      source: source,
      solutionId: solutionId,
      schemaVersion: schemaVersion,
      epoch: _fromJd(epochJd),
      fetchedAt: DateTime.utc(2026, 12, 19),
      kind: kind,
      elements: ConicElements(
        perihelionDistanceAu: perihelion,
        eccentricity: eccentricity,
        inclinationDegrees: 10,
        ascendingNodeDegrees: 80,
        argumentOfPerihelionDegrees: 60,
        perihelionTimeJdTdb: epochJd,
      ),
      conditionCode: conditionCode,
      notValidBefore: notValidBefore,
      notValidAfter: notValidAfter,
    );

// ---- the provider side, for the one test that reads a real repository ----

class _Clock {
  DateTime time = DateTime.utc(2026, 12, 20, 12);
  DateTime call() => time;
}

class _FakeTransport implements IOrbitProviderTransport {
  final List<String> bodies = <String>[];
  final List<Uri> asked = <Uri>[];

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    if (bodies.isEmpty) fail('unexpected request to ${uri.host}');
    return OrbitHttpResponse(200, body: utf8.encode(bodies.removeAt(0)));
  }
}

String _sbdb(String spkid, {String orbitId = '7'}) => jsonEncode(<String, Object?>{
      'signature': <String, Object?>{'version': '1.3', 'source': 'NASA/JPL Small-Body Database (SBDB) API'},
      'object': <String, Object?>{
        'spkid': spkid,
        'des': spkid,
        'fullname': '$spkid Testoid',
        'kind': 'an',
        'prefix': null,
        'orbit_id': orbitId,
      },
      'orbit': <String, Object?>{
        'orbit_id': orbitId,
        'epoch': '$_epochJd',
        'equinox': 'J2000',
        'condition_code': '0',
        'data_arc': '4000',
        'not_valid_before': null,
        'not_valid_after': null,
        'model_pars': <Object?>[],
        'elements': <Object?>[
          for (final (String name, String value, String? units) in <(String, String, String?)>[
            ('e', '.15', null),
            ('q', '2.125', 'au'),
            ('i', '7.25', 'deg'),
            ('om', '80.5', 'deg'),
            ('w', '73.25', 'deg'),
            ('tp', '$_epochJd', 'TDB'),
          ])
            <String, Object?>{'name': name, 'value': value, 'units': units},
        ],
      },
    });

NamespacedAlias _alias(String id) =>
    NamespacedAlias.tryCreate(namespaceWire: 'sbdb', text: id, key: id, normaliserVersion: 'alias-1')!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SpkType2 kernel;
  int kernelLoads = 0;

  setUpAll(() async {
    tzdata.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });

  late _Ephemeris ephemeris;
  late _FixedSky fixedSky;
  late _Helio helio;
  late _Lookup lookup;
  late SmallBodyObserving model;
  late CatalogueObservingImpl service;
  late CatalogueVisibilityTrajectories sut;
  int resolverCalls = 0;
  ExactOrbitResolver? resolver;

  setUp(() {
    ephemeris = _Ephemeris();
    fixedSky = _FixedSky();
    helio = _Helio();
    lookup = _Lookup(ObjectFamily.smallBody);
    kernelLoads = 0;
    resolverCalls = 0;
    resolver = null;
    model = SmallBodyObserving(
      ephemeris: helio,
      loadKernel: () async {
        kernelLoads++;
        return kernel;
      },
    );
    service = CatalogueObservingImpl(
      lookup: lookup,
      events: ephemeris,
      positions: _NoPositions(),
      smallBodies: model,
      satellites: SatelliteObserving(),
    );
    sut = CatalogueVisibilityTrajectories(
      ephemeris: ephemeris,
      observing: service,
      fixedSky: fixedSky,
      resolveOrbit: (NamespacedAlias alias, {bool Function()? inputsCurrent}) {
        resolverCalls++;
        return resolver!(alias, inputsCurrent: inputsCurrent);
      },
    );
  });

  CatalogueTrajectory computed(CatalogueObservation<CatalogueTrajectory>? answer) {
    expect(answer, isA<CatalogueObservationComputed<CatalogueTrajectory>>(),
        reason: switch (answer) {
          CatalogueObservationUnsupported<CatalogueTrajectory>(:final CatalogueUnsupportedCause cause, :final String detail) => '$cause: $detail',
          CatalogueObservationNotComputed<CatalogueTrajectory>(:final AstronomyOutcome<CatalogueTrajectory> outcome) => '$outcome',
          _ => '$answer',
        });
    return answer!.computation!;
  }

  Matcher refused(CatalogueUnsupportedCause cause) => isA<CatalogueObservationUnsupported<CatalogueTrajectory>>()
      .having((CatalogueObservationUnsupported<CatalogueTrajectory> o) => o.cause, 'cause', cause)
      .having((CatalogueObservationUnsupported<CatalogueTrajectory> o) => o.detail, 'detail', isNotEmpty)
      .having((CatalogueObservationUnsupported<CatalogueTrajectory> o) => o.computation, 'computation', isNull);

  Matcher notComputed<T extends AstronomyOutcome<CatalogueTrajectory>>() =>
      isA<CatalogueObservationNotComputed<CatalogueTrajectory>>()
          .having((CatalogueObservationNotComputed<CatalogueTrajectory> o) => o.outcome, 'outcome', isA<T>())
          .having((CatalogueObservationNotComputed<CatalogueTrajectory> o) => o.computation, 'computation', isNull);

  group('stored directions and catalogue records', () {
    test('a stored J2000 direction asks fixedTrajectory for the selected night and nothing else', () async {
      final CatalogueTrajectory t =
          computed(await sut.fixedDirection(objectId: _starId, ra: 279.23, dec: 38.78, site: _greenwich, start: _start, end: _end));
      expect(ephemeris.calls, <String>['fixedTrajectory']);
      expect(fixedSky.calls, isEmpty);
      expect(ephemeris.arguments.single['ra'], 279.23);
      expect(ephemeris.arguments.single['dec'], 38.78);
      expect(ephemeris.arguments.single['site'], _greenwich);
      expect(ephemeris.arguments.single['start'], _start);
      expect(ephemeris.arguments.single['end'], _end);
      expect(t.method, CatalogueTrajectoryMethod.fixedTrajectory);
      expect(t.objectId, _starId);
      expect(t.step, const Duration(minutes: 15));
      expect(t.samples.first.utc, _start);
      expect(t.samples.last.utc, _end);
      expect(t.samples, hasLength(49));
      expect(t.orbit, isNull);
      expect(t.astronomy, same(_provenance));
    });

    test('the site, the height authority and the interval travel with the samples; a wrong one does not answer', () async {
      final CatalogueTrajectory t =
          computed(await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end));
      expect(t.site, _greenwich);
      expect(t.height, const VerifiedEllipsoidalHeight(metres: 46, source: 'reference site'));
      expect(t.answers(forSite: _greenwich, start: _start, end: _end), isTrue);
      expect(t.answers(forSite: _elsewhere, start: _start, end: _end), isFalse, reason: 'another site');
      expect(t.answers(forSite: _greenwich, start: _start.add(const Duration(days: 1)), end: _end), isFalse);
      expect(t.answers(forSite: _greenwich, start: _start, end: _end.add(const Duration(hours: 1))), isFalse);
    });

    test('a sample is read at its exact instant, never from a neighbour', () async {
      final CatalogueTrajectory t =
          computed(await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end));
      expect(t.altitudeAt(_start), 10.0);
      expect(t.altitudeAt(_start.add(const Duration(minutes: 15))), 10.01);
      expect(t.altitudeAt(_start.add(const Duration(minutes: 7))), isNull);
      expect(t.altitudeAt(_end.add(const Duration(minutes: 15))), isNull);
    });

    test('a record with proper motion asks fixedSkyTrajectory with its record, not the stored direction', () async {
      const FixedSkyInput record = FixedSkyInput(
        sourceId: 'HIP 91262',
        source: 'Hipparcos',
        raDegrees: 279.23,
        decDegrees: 38.78,
        epochJulianYear: 1991.25,
        properMotion: ProperMotion(raCosDecMasPerYear: 200.9, decMasPerYear: 286.2),
      );
      final CatalogueTrajectory t =
          computed(await sut.fixedSkyRecord(objectId: _starId, input: record, site: _greenwich, start: _start, end: _end));
      expect(fixedSky.calls, <String>['fixedSkyTrajectory']);
      expect(fixedSky.input, same(record));
      expect(ephemeris.calls, isEmpty, reason: 'the stored-direction operation is not used for a record with motion');
      expect(t.method, CatalogueTrajectoryMethod.fixedSkyTrajectory);
    });

    test('without the proper-motion service a record is refused with a typed limit, never read as a stored direction', () async {
      final CatalogueVisibilityTrajectories plain = CatalogueVisibilityTrajectories(ephemeris: ephemeris, observing: service);
      final CatalogueObservation<CatalogueTrajectory> answer = await plain.fixedSkyRecord(
          objectId: _starId,
          input: const FixedSkyInput.stationary(raDegrees: 1, decDegrees: 2),
          site: _greenwich,
          start: _start,
          end: _end);
      expect(answer, refused(CatalogueUnsupportedCause.operationNotOffered));
      expect(ephemeris.calls, isEmpty);
    });

    test('an unsupported date, a height requirement and a failure each keep their own typed outcome', () async {
      ephemeris.outcome = const AstronomyDateUnsupported<AstronomyTrajectory>(AstronomyCoverageLimit.earthRotation);
      expect(await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end),
          notComputed<AstronomyDateUnsupported<CatalogueTrajectory>>());
      ephemeris.outcome = const AstronomyVerifiedHeightRequired<AstronomyTrajectory>();
      expect(await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end),
          notComputed<AstronomyVerifiedHeightRequired<CatalogueTrajectory>>());
      ephemeris.outcome = const AstronomyFailure<AstronomyTrajectory>(AstronomyFailureKind.calculation, recoverable: true);
      final CatalogueObservation<CatalogueTrajectory> failed =
          await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end);
      expect(failed, notComputed<AstronomyFailure<CatalogueTrajectory>>());
      expect(((failed as CatalogueObservationNotComputed<CatalogueTrajectory>).outcome as AstronomyFailure<CatalogueTrajectory>).recoverable,
          isTrue);
      ephemeris
        ..outcome = null
        ..thrown = StateError('kernel exploded');
      expect(await sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'a thrown error is a failure, not a missing night');
    });
  });

  group('refusals before exposure (T-18-16)', () {
    Future<CatalogueObservation<CatalogueTrajectory>> askWith(AstronomyTrajectory curve, {AstronomyProvenance? provenance}) {
      ephemeris.outcome = AstronomyComputed<AstronomyTrajectory>(curve, provenance ?? _provenance);
      return sut.fixedDirection(objectId: _starId, ra: 1, dec: 2, site: _greenwich, start: _start, end: _end);
    }

    test('another night, a short curve, a wrong step, a gap and a non finite sample are calculation failures', () async {
      const Duration quarter = Duration(minutes: 15);
      expect(await askWith(_curve(_start.add(const Duration(days: 1)), _end.add(const Duration(days: 1)), quarter)),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'wrong night');
      expect(await askWith(_curve(_start, _end.subtract(const Duration(hours: 1)), quarter)),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'does not reach the end');
      expect(await askWith(AstronomyTrajectory(startUtc: _start, endUtc: _end, step: quarter, samples: <AstronomyAltitudeSample>[])),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'no samples');
      final AstronomyTrajectory full = _curve(_start, _end, quarter);
      expect(
          await askWith(AstronomyTrajectory(
              startUtc: _start,
              endUtc: _end,
              step: quarter,
              samples: <AstronomyAltitudeSample>[...full.samples.take(10), ...full.samples.skip(12)])),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'a missing sample is a hole, never bridged');
      expect(await askWith(_curve(_start, _end, quarter, altitude: (int i) => i == 5 ? double.nan : 10)),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'a non finite altitude');
      expect(await askWith(_curve(_start, _end, quarter, altitude: (int i) => i == 5 ? 95 : 10)),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'an altitude above the zenith');
      expect(await askWith(_curve(_start, _end, const Duration(minutes: 30))),
          notComputed<AstronomyFailure<CatalogueTrajectory>>(),
          reason: 'not the qualified step');
    });

    test('a trajectory the engine names for another site is not exposed', () async {
      final CatalogueObservation<CatalogueTrajectory> answer = await askWith(
        _curve(_start, _end, const Duration(minutes: 15)),
        provenance: const AstronomyProvenance(
            kernelSha256: 'scripted',
            timeSource: 'scripted',
            frame: 'scripted',
            targetIdentity: AstronomyTargetIdentity.fixedDirection,
            site: _elsewhere),
      );
      expect(answer, notComputed<AstronomyFailure<CatalogueTrajectory>>());
    });

    test('an orbit solution of another object is refused before any call', () async {
      final CatalogueObservation<CatalogueTrajectory> answer = await sut.bodyOrService(
          objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(id: _marsId));
      expect(answer, refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(helio.sightings, isEmpty);
      expect(kernelLoads, 0);
    });
  });

  group('solar-system bodies and objects with no model, through the typed service', () {
    test('a named body asks altitudeTrajectory for exactly its body, site and night', () async {
      final CatalogueTrajectory t = computed(await sut.bodyOrService(objectId: _marsId, site: _greenwich, start: _start, end: _end));
      expect(ephemeris.calls, <String>['altitudeTrajectory']);
      expect(ephemeris.arguments.single['body'], CelestialBody.mars);
      expect(ephemeris.arguments.single['site'], _greenwich);
      expect(ephemeris.arguments.single['start'], _start);
      expect(ephemeris.arguments.single['end'], _end);
      expect(t.method, CatalogueTrajectoryMethod.altitudeTrajectory);
      expect(t.step, const Duration(minutes: 15));
      expect(helio.sightings, isEmpty);
    });

    test('a moon of another planet has no model: unsupported kernel, nothing sampled, never its parent', () async {
      lookup.family = ObjectFamily.solarSystem;
      final CatalogueObservation<CatalogueTrajectory> answer =
          await sut.bodyOrService(objectId: _moonOfMarsId, site: _greenwich, start: _start, end: _end);
      expect(answer, refused(CatalogueUnsupportedCause.unsupportedKernel));
      expect(ephemeris.calls, isEmpty);
      expect(helio.sightings, isEmpty);
    });

    test('a satellite is not given a trajectory, with or without an element set', () async {
      lookup.family = ObjectFamily.artificialSatellite;
      expect(await sut.bodyOrService(objectId: _satelliteId, site: _greenwich, start: _start, end: _end),
          refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      final SatelliteOrbitInput elements = SatelliteOrbitInput(
        objectId: _satelliteId,
        source: 'celestrak',
        solutionId: 'gp-1',
        schemaVersion: 1,
        epoch: DateTime.utc(2026, 12, 20),
        fetchedAt: DateTime.utc(2026, 12, 20, 1),
        elements: const SatelliteMeanElements(
          meanMotionRevolutionsPerDay: 15.5,
          eccentricity: 0.001,
          inclinationDegrees: 51.6,
          ascendingNodeDegrees: 100,
          argumentOfPericenterDegrees: 90,
          meanAnomalyDegrees: 270,
          bstar: 1e-4,
        ),
      );
      expect(await sut.bodyOrService(objectId: _satelliteId, site: _greenwich, start: _start, end: _end, orbit: elements),
          refused(CatalogueUnsupportedCause.operationNotOffered));
      expect(ephemeris.calls, isEmpty);
      expect(helio.sightings, isEmpty);
    });

    test('a request with no end is not a trajectory', () async {
      final CatalogueObservation<AstronomyTrajectory> answer = await service
          .altitudeTrajectory(CatalogueObservationRequest(objectId: _marsId, site: _greenwich, instant: _start));
      expect(answer, isA<CatalogueObservationUnsupported<AstronomyTrajectory>>());
      expect((answer as CatalogueObservationUnsupported<AstronomyTrajectory>).cause, CatalogueUnsupportedCause.operationNotOffered);
      expect(ephemeris.calls, isEmpty);
    });
  });

  group('comets and asteroids inside one orbit solution', () {
    test('one qualification covers the night; five minute samples run strictly within it, with no ephemeris curve call', () async {
      final CatalogueTrajectory t =
          computed(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit()));
      expect(kernelLoads, 1, reason: 'the orbit is qualified once for the whole interval, not per sample');
      expect(helio.sightings, hasLength(145));
      expect(ephemeris.calls, isEmpty);
      expect(t.method, CatalogueTrajectoryMethod.smallBodySampling);
      expect(t.step, const Duration(minutes: 5));
      expect(t.samples.first.utc, _start);
      expect(t.samples.last.utc, _end);
      expect(<DateTime>[for (final AstronomyAltitudeSample s in t.samples) s.utc], helio.sightings);
      expect(t.samples.every((AstronomyAltitudeSample s) => !s.utc.isBefore(_start) && !s.utc.isAfter(_end)), isTrue);
      expect(t.astronomy, same(_provenance));
    });

    test('the solution it stands on is kept: provider, schema, solution, epoch, validity and family scope', () async {
      final CatalogueTrajectory t = computed(await sut.bodyOrService(
          objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(solutionId: 'sbdb-7')));
      final CatalogueOrbitBasis basis = t.orbit!;
      expect(basis.source, 'jpl-sbdb');
      expect(basis.schemaVersion, 1);
      expect(basis.solutionId, 'sbdb-7');
      expect(basis.epoch, _fromJd(_epochJd));
      expect(basis.validFrom, _fromJd(_epochJd).subtract(const Duration(days: 365)));
      expect(basis.validUntil, _fromJd(_epochJd).add(const Duration(days: 365)));
      expect(basis.familyScope, SmallBodyClass.asteroid);
    });

    test('the interval is exact: a night ending off the grid keeps its end and no later sample', () async {
      final DateTime end = DateTime.utc(2026, 12, 21, 6, 2);
      final CatalogueTrajectory t =
          computed(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: end, orbit: _orbit()));
      expect(t.samples.last.utc, end);
      expect(t.endUtc, end);
      expect(t.samples[t.samples.length - 2].utc, DateTime.utc(2026, 12, 21, 6));
      expect(helio.sightings, hasLength(146));
    });

    test('a night at exactly the edge of the window is allowed and one second past it is refused whole', () async {
      final DateTime epoch = _end.subtract(const Duration(days: 365));
      final double jd = 2451545 + epoch.difference(DateTime.utc(2000, 1, 1, 12)).inMicroseconds / Duration.microsecondsPerDay;
      computed(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(epochJd: jd)));
      helio.sightings.clear();
      final CatalogueObservation<CatalogueTrajectory> past = await sut.bodyOrService(
          objectId: _asteroidId,
          site: _greenwich,
          start: _start,
          end: _end.add(const Duration(seconds: 1)),
          orbit: _orbit(epochJd: jd));
      expect(past, refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(helio.sightings, isEmpty, reason: 'nothing is sampled from a solution that expires inside the night');
    });

    test('a validity the source states cuts the window and a night leaving it is refused, not shortened', () async {
      final DateTime stated = DateTime.utc(2026, 12, 21);
      final CatalogueObservation<CatalogueTrajectory> answer = await sut.bodyOrService(
          objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(notValidAfter: stated));
      expect(answer, refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(helio.sightings, isEmpty);
      final CatalogueTrajectory inside = computed(await sut.bodyOrService(
          objectId: _asteroidId,
          site: _greenwich,
          start: _start,
          end: _end,
          orbit: _orbit(notValidBefore: DateTime.utc(2026, 12, 20), notValidAfter: DateTime.utc(2026, 12, 22))));
      expect(inside.orbit!.validFrom, DateTime.utc(2026, 12, 20));
      expect(inside.orbit!.validUntil, DateTime.utc(2026, 12, 22));
    });

    test('an orbit older than its window is refused without a sample or a request', () async {
      final CatalogueObservation<CatalogueTrajectory> stale = await sut.bodyOrService(
          objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(epochJd: _epochJd - 400));
      expect(stale, refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(helio.sightings, isEmpty);
    });

    test('a rejected solution produces its typed limitation and no sample', () async {
      expect(
          await sut.bodyOrService(
              objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(source: 'other-provider')),
          refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(
          await sut.bodyOrService(
              objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(schemaVersion: 2)),
          refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(
          await sut.bodyOrService(
              objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(conditionCode: 8)),
          refused(CatalogueUnsupportedCause.orbitQualityInsufficient));
      expect(
          await sut.bodyOrService(
              objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit(perihelion: 0.05)),
          refused(CatalogueUnsupportedCause.orbitOutsideModel));
      expect(helio.sightings, isEmpty);
    });

    test('a hyperbolic comet keeps its own family scope', () async {
      final CatalogueTrajectory t = computed(await sut.bodyOrService(
          objectId: _asteroidId,
          site: _greenwich,
          start: _start,
          end: _end,
          orbit: _orbit(kind: SmallBodyKind.comet, eccentricity: 1.5, perihelion: 2.5)));
      expect(t.orbit!.familyScope, SmallBodyClass.hyperbolic);
    });

    test('one sample the ephemeris cannot give fails the whole trajectory and stops there', () async {
      helio.script = (int i, DateTime at) => i == 2
          ? const AstronomyDateUnsupported<AstronomyHeliocentricSighting>(AstronomyCoverageLimit.earthRotation)
          : AstronomyComputed<AstronomyHeliocentricSighting>(
              (utc: at, altitudeDegrees: 5, azimuthDegrees: 1, rangeKm: 3e8, targetSunKm: 4e8, observerSunKm: 1.5e8), _provenance);
      expect(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit()),
          notComputed<AstronomyDateUnsupported<CatalogueTrajectory>>());
      expect(helio.sightings, hasLength(3), reason: 'no further sample is asked after the first refusal');
    });

    test('a height the site does not have and a non finite sample are typed failures, never filled', () async {
      helio.script = (int i, DateTime at) => const AstronomyVerifiedHeightRequired<AstronomyHeliocentricSighting>();
      expect(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit()),
          notComputed<AstronomyVerifiedHeightRequired<CatalogueTrajectory>>());
      helio
        ..sightings.clear()
        ..script = (int i, DateTime at) => AstronomyComputed<AstronomyHeliocentricSighting>(
            (utc: at, altitudeDegrees: double.nan, azimuthDegrees: 1, rangeKm: 3e8, targetSunKm: 4e8, observerSunKm: 1.5e8),
            _provenance);
      expect(await sut.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit()),
          notComputed<AstronomyFailure<CatalogueTrajectory>>());
    });

    test('an unreadable kernel is a typed failure and nothing is sampled', () async {
      final CatalogueVisibilityTrajectories broken = CatalogueVisibilityTrajectories(
        ephemeris: ephemeris,
        observing: CatalogueObservingImpl(
          lookup: lookup,
          events: ephemeris,
          positions: _NoPositions(),
          smallBodies: SmallBodyObserving(ephemeris: helio, loadKernel: () async => throw const FileSystemException('unreadable')),
        ),
      );
      expect(await broken.bodyOrService(objectId: _asteroidId, site: _greenwich, start: _start, end: _end, orbit: _orbit()),
          notComputed<AstronomyFailure<CatalogueTrajectory>>());
      expect(helio.sightings, isEmpty);
    });

    test('a trajectory longer than the bound is not offered', () async {
      final CatalogueObservation<CatalogueTrajectory> answer = await sut.bodyOrService(
          objectId: _asteroidId, site: _greenwich, start: _start, end: _start.add(const Duration(hours: 37)), orbit: _orbit());
      expect(answer, refused(CatalogueUnsupportedCause.operationNotOffered));
      expect(helio.sightings, isEmpty);
      expect(kernelLoads, 0);
    });

    test('a trajectory that leaves the solution is refused even if the service answered', () async {
      // A service double that does not check validity: the adapter still compares the night with the solution.
      final CatalogueVisibilityTrajectories lax = CatalogueVisibilityTrajectories(
        ephemeris: ephemeris,
        observing: _Lax(),
      );
      final CatalogueObservation<CatalogueTrajectory> answer = await lax.bodyOrService(
          objectId: _asteroidId,
          site: _greenwich,
          start: _start,
          end: _end,
          orbit: _orbit(notValidAfter: DateTime.utc(2026, 12, 21)));
      expect(answer, notComputed<AstronomyFailure<CatalogueTrajectory>>());
    });
  });

  group('one exact orbit solution read per selected identity', () {
    late Directory directory;
    late _FakeTransport transport;
    late _Clock clock;
    late ProviderContainer container;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('astr-trajectory-test-');
      transport = _FakeTransport();
      clock = _Clock();
      Hive.init(directory.path);
      await openCatalogueOwnedBoxes();
      await openOrbitProviderPolicyBox();
      container = ProviderContainer(overrides: <Override>[
        catalogueRootResolverProvider.overrideWithValue(() async => directory),
        orbitProviderTransportProvider.overrideWithValue(transport),
        orbitClockProvider.overrideWithValue(clock.call),
        orbitAppVersionProvider.overrideWithValue(() async => '1.0.0'),
      ]);
      final CatalogueDeviceObserving device = container.read(catalogueObservingProvider);
      resolver = device.resolveExactProviderOrbit;
      // The typed service routes by family only; it answers for whichever identity the repository minted.
      lookup.family = ObjectFamily.smallBody;
    });

    tearDown(() async {
      container.dispose();
      await Hive.close();
      await directory.delete(recursive: true);
    });

    ObjectId minted(CatalogueObservation<CatalogueTrajectory>? answer) => answer!.request.objectId;

    test('a solution minted for another object than the selected one is refused and nothing is sampled', () async {
      transport.bodies.add(_sbdb('20999999'));
      final CatalogueObservation<CatalogueTrajectory>? answer = await sut.smallBody(
          objectId: _asteroidId, alias: _alias('20999999'), site: _greenwich, start: _start, end: _end);
      expect(answer, refused(CatalogueUnsupportedCause.orbitSolutionRejected));
      expect(resolverCalls, 1);
      expect(transport.asked, hasLength(1));
      expect(helio.sightings, isEmpty);
    });

    test('one exact read of the selected identity, one qualification and 145 samples; none per sample', () async {
      // The first body names the object (the identity the screen is bound to); the second is the one read the
      // trajectory makes. No request follows for any of the 145 samples.
      transport.bodies..add(_sbdb('20999999'))..add(_sbdb('20999999'));
      final OrbitSolutionFound first = await resolver!(_alias('20999999')) as OrbitSolutionFound;
      resolverCalls = 0;
      transport.asked.clear();
      final CatalogueObservation<CatalogueTrajectory>? answer = await sut.smallBody(
          objectId: first.objectId, alias: _alias('20999999'), site: _greenwich, start: _start, end: _end);
      final CatalogueTrajectory t = computed(answer);
      expect(minted(answer), first.objectId);
      expect(resolverCalls, 1, reason: 'one exact read for the one selected identity');
      expect(transport.asked, hasLength(1), reason: 'that one read; nothing is asked for the sampling');
      expect(transport.bodies, isEmpty);
      expect(helio.sightings, hasLength(145));
      expect(kernelLoads, 1);
      expect(t.orbit!.source, 'jpl-sbdb');
      expect(t.orbit!.solutionId, (first.input as SmallBodyOrbitInput).solutionId);
      expect(t.orbit!.familyScope, SmallBodyClass.asteroid);
      expect(t.method, CatalogueTrajectoryMethod.smallBodySampling);
      expect(t.objectId, first.objectId);
    });

    test('two exact identities, such as two fragments, each read their own solution and are never merged', () async {
      transport.bodies
        ..add(_sbdb('20999990', orbitId: '11'))
        ..add(_sbdb('20999991', orbitId: '12'))
        ..add(_sbdb('20999990', orbitId: '11'))
        ..add(_sbdb('20999991', orbitId: '12'));
      final OrbitSolutionFound a = await resolver!(_alias('20999990')) as OrbitSolutionFound;
      final OrbitSolutionFound b = await resolver!(_alias('20999991')) as OrbitSolutionFound;
      expect(a.objectId, isNot(b.objectId));
      resolverCalls = 0;
      transport.asked.clear();
      final CatalogueTrajectory ta =
          computed(await sut.smallBody(objectId: a.objectId, alias: _alias('20999990'), site: _greenwich, start: _start, end: _end));
      final CatalogueTrajectory tb =
          computed(await sut.smallBody(objectId: b.objectId, alias: _alias('20999991'), site: _greenwich, start: _start, end: _end));
      expect(resolverCalls, 2);
      expect(transport.asked, hasLength(2), reason: 'one read for each exact identity');
      expect(ta.objectId, a.objectId);
      expect(tb.objectId, b.objectId);
      expect(ta.orbit!.solutionId, isNot(tb.orbit!.solutionId));
    });

    test('an answer for inputs that changed while it was read is dropped, not exposed', () async {
      transport.bodies..add(_sbdb('20999999'))..add(_sbdb('20999999'));
      final OrbitSolutionFound found = await resolver!(_alias('20999999')) as OrbitSolutionFound;
      transport.asked.clear();
      helio.sightings.clear();
      final CatalogueObservation<CatalogueTrajectory>? answer = await sut.smallBody(
          objectId: found.objectId,
          alias: _alias('20999999'),
          site: _greenwich,
          start: _start,
          end: _end,
          inputsCurrent: () => false);
      expect(answer, isNull);
      expect(helio.sightings, isEmpty);
    });

    test('an identifier that names no object gives a typed limitation and no sample', () async {
      final CatalogueObservation<CatalogueTrajectory>? answer = await sut.smallBody(
          objectId: _asteroidId,
          alias: NamespacedAlias.tryCreate(namespaceWire: 'sbdb', text: 'not-a-number', key: 'not-a-number', normaliserVersion: 'alias-1')!,
          site: _greenwich,
          start: _start,
          end: _end);
      expect(answer, refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      expect(transport.asked, isEmpty, reason: 'no network admission for an invalid identifier');
      expect(helio.sightings, isEmpty);
    });

    test('with no orbit source configured a small body is refused with a typed limitation', () async {
      final CatalogueVisibilityTrajectories none = CatalogueVisibilityTrajectories(ephemeris: ephemeris, observing: service);
      expect(await none.smallBody(objectId: _asteroidId, alias: _alias('20999999'), site: _greenwich, start: _start, end: _end),
          refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      expect(transport.asked, isEmpty);
    });
  });
}

/// A service that answers a full trajectory without checking any limit.
class _Lax extends Fake implements ICatalogueObserving {
  @override
  Future<CatalogueObservation<AstronomyTrajectory>> altitudeTrajectory(CatalogueObservationRequest request) async =>
      CatalogueObservationComputed<AstronomyTrajectory>(
        request,
        _curve(request.instant, request.until!, const Duration(minutes: 5)),
        identity: _catalogue,
        astronomy: _provenance,
      );
}
