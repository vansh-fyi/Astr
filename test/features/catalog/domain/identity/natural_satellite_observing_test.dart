// Natural-satellite identity and observing dispatch (Phase 16, D-01): a moon of
// another planet resolves as itself and computes nothing; the Sun, the Moon and
// the planets keep the qualified planetary operations.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/data/jpl_astro_engine.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/repositories/i_astro_engine.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/catalog/data/legacy/natural_satellite_data.dart';
import 'package:astr/features/catalog/data/legacy/natural_satellite_lookup.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/identity/source_record.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/repositories/i_natural_satellite_directory.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../../../../scripts/ephemeris/validate_phase11_topocentric.dart' show positionErrorArcsec;

/// Permanent IDs from docs/data/natural-satellite-directory.json.
const String kIoId = '0NH6Y97EFK3NJ';

const SatelliteMeanElements _anySatelliteElements = SatelliteMeanElements(
  meanMotionRevolutionsPerDay: 15.5,
  eccentricity: 0.001,
  inclinationDegrees: 51.6,
  ascendingNodeDegrees: 1,
  argumentOfPericenterDegrees: 1,
  meanAnomalyDegrees: 1,
  bstar: 0,
);

const ConicElements _anyElements = ConicElements(
  perihelionDistanceAu: 2,
  eccentricity: 0.1,
  inclinationDegrees: 5,
  ascendingNodeDegrees: 80,
  argumentOfPerihelionDegrees: 70,
  perihelionTimeJdTdb: 2461000.5,
);

/// Planetary operations that must never be reached.
class _NoEvents extends Fake implements IQualifiedObservingEphemeris {}

class _NoPositions extends Fake implements IQualifiedAstroEngine {}

NamespacedAlias _name(String text, {String namespace = 'name'}) => NamespacedAlias.tryCreate(
      namespaceWire: namespace,
      text: text,
      key: text.toLowerCase(),
      normaliserVersion: 'alias-1',
    )!;

ObjectId _bodyId(CelestialBody body) => ObjectId.parse(_bodyIds[body]!);

/// The genesis ledger's IDs for the named bodies.
final Map<CelestialBody, String> _bodyIds = <CelestialBody, String>{
  for (final Object? line in File('docs/data/catalogue-id-ledger.jsonl')
      .readAsLinesSync()
      .where((String l) => l.isNotEmpty)
      .map(jsonDecode))
    if (line
        case <String, dynamic>{'kind': 'mint', 'ns': 'legacy_seed', 'key': final String key, 'id': final String id})
      if (CelestialBody.values.asNameMap()[key] case final CelestialBody body) body: id,
};

const AstronomyObserverSite _site =
    AstronomyObserverSite(latitudeDegrees: 51.4779, longitudeDegrees: -0.0015, timeZoneId: 'Europe/London');

final DateTime _instant = DateTime.utc(2026, 10, 1, 21);

CatalogueObservationRequest _request(ObjectId id,
        {AstronomyObserverSite site = _site, DateTime? instant, DateTime? until, OrbitInput? orbit}) =>
    CatalogueObservationRequest(objectId: id, site: site, instant: instant ?? _instant, until: until, orbit: orbit);

/// A lookup that knows one object.
class _OneObject extends Fake implements ICatalogLookup {
  _OneObject(this.object);

  final CatalogObject object;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async =>
      CatalogResolved(object: object, provenance: const Provenance(provider: 'synthetic', schemaVersion: 1));
}

/// A lookup that gives one answer to everything.
class _Always extends Fake implements ICatalogLookup {
  _Always(this.answer);

  final CatalogLookup answer;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => answer;

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async => answer;
}

CatalogObject _synthetic(String id, String name, ObjectFamily family) => CatalogObject(
      id: ObjectId.parse(id),
      family: family,
      displayName: name,
      recordVersion: 1,
      capabilities: _none,
    );

CatalogResolved _answer(CatalogObject object) =>
    CatalogResolved(object: object, provenance: const Provenance(provider: 'synthetic', schemaVersion: 1));

/// Every capability unsupported, as for an identity with no data.
final ObjectCapabilities _none = ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
  for (final ObjectCapability c in ObjectCapability.values)
    c: const CapabilityUnsupported(reason: CapabilityAbsenceReason.sourceLacksField),
});

Matcher _unsupported(CatalogueUnsupportedCause cause, CapabilityAbsenceReason? reason) =>
    isA<CatalogueObservationUnsupported<Object?>>()
        .having((CatalogueObservationUnsupported<Object?> o) => o.cause, 'cause', cause)
        .having((CatalogueObservationUnsupported<Object?> o) => o.reason, 'reason', reason)
        .having((CatalogueObservationUnsupported<Object?> o) => o.computation, 'computation', isNull);

CatalogObject _resolved(CatalogLookup lookup) => (lookup as CatalogResolved).object;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late JplObservingEphemeris events;
  late JplAstroEngine positions;
  late ProviderContainer container;
  late ICatalogLookup lookup;

  setUpAll(() async {
    tzdata.initializeTimeZones();
    final SpkType2 kernel = await BundledKernel.load(rootBundle);
    events = JplObservingEphemeris(loadKernel: () async => kernel);
    positions = JplAstroEngine(loadKernel: () async => kernel);
  });

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    lookup = container.read(catalogLookupProvider);
  });

  CatalogueObservingImpl untouchable([ICatalogLookup? inner]) =>
      CatalogueObservingImpl(lookup: inner ?? lookup, events: _NoEvents(), positions: _NoPositions());

  CatalogueObservingImpl planetary() => CatalogueObservingImpl(lookup: lookup, events: events, positions: positions);

  group('one real moon', () {
    test('Io resolves by its own ID and exact alias as itself, not as Jupiter', () async {
      final CatalogLookup byId = await lookup.resolveId(ObjectId.parse(kIoId));
      final CatalogLookup byName = await lookup.resolveAlias(_name('Io'));
      final CatalogLookup byNumeral = await lookup.resolveAlias(_name('  jupiter   I '));

      expect(byName, byId);
      expect(byNumeral, byId);
      final CatalogObject io = _resolved(byId);
      expect(io.id.value, kIoId);
      expect(io.id, isNot(_bodyId(CelestialBody.jupiter)));
      expect(io.displayName, 'Io');
      expect(io.family, ObjectFamily.solarSystem);
      expect(io.subtype, 'naturalSatellite');
      expect(io.sources.map((SourceRecord s) => s.upstreamId), <String>['501', '501']);
      for (final ObjectCapability capability in <ObjectCapability>[ObjectCapability.position, ObjectCapability.riseSet]) {
        expect((io.capabilities.statusOf(capability) as CapabilityUnsupported).reason,
            CapabilityAbsenceReason.noEphemeris);
      }
    });

    test('position and events report an unsupported kernel and reach no planetary operation', () async {
      final CatalogueObservingImpl sut = untouchable();
      // The answer does not depend on the date or the site.
      for (final CatalogueObservationRequest request in <CatalogueObservationRequest>[
        _request(ObjectId.parse(kIoId)),
        _request(ObjectId.parse(kIoId),
            instant: DateTime.utc(2100),
            site: const AstronomyObserverSite(
                latitudeDegrees: 0, longitudeDegrees: 0, timeZoneId: 'UTC', isGroundSite: false)),
      ]) {
        final Matcher kernel =
            _unsupported(CatalogueUnsupportedCause.unsupportedKernel, CapabilityAbsenceReason.noEphemeris);
        expect(await sut.position(request), kernel);
        expect(await sut.dailyEvents(request), kernel);
        expect(await sut.estimatedMagnitude(request),
            _unsupported(CatalogueUnsupportedCause.operationNotOffered, CapabilityAbsenceReason.noPhotometry));
        expect(await sut.geometricPasses(request),
            _unsupported(CatalogueUnsupportedCause.operationNotOffered, CapabilityAbsenceReason.familyUnsupported));
      }
    });
  });

  group('existing bodies keep the planetary operations', () {
    T right<T>(Either<Failure, T> result) => result.fold((Failure f) => throw StateError(f.message), (T v) => v);

    test('the Moon and Jupiter answer as the direct operations do', () async {
      for (final CelestialBody body in <CelestialBody>[CelestialBody.moon, CelestialBody.jupiter]) {
        final CatalogueObservationRequest request = _request(_bodyId(body));
        final CelestialPosition direct =
            right(await positions.getPositionForSite(body: body, time: _instant, site: _site));
        final CelestialPosition routed =
            (await planetary().position(request) as CatalogueObservationComputed<CelestialPosition>).value;
        expect(routed.body, body);
        expect(<double>[routed.altitude, routed.azimuth, routed.distance, routed.magnitude],
            <double>[direct.altitude, direct.azimuth, direct.distance, direct.magnitude]);
        expect(routed.provenance!.targetNaifId, JplObservingEphemeris.naifId(body));

        final DailyAstronomyEvents directDay = (await events.dailyEvents(body: body, instant: _instant, site: _site)
                as AstronomyComputed<DailyAstronomyEvents>)
            .value;
        final CatalogueObservationComputed<DailyAstronomyEvents> routedDay =
            await planetary().dailyEvents(request) as CatalogueObservationComputed<DailyAstronomyEvents>;
        expect(routedDay.value.crossings.map((AstronomyCrossing c) => c.utc),
            directDay.crossings.map((AstronomyCrossing c) => c.utc));
        expect(routedDay.astronomy!.targetNaifId, JplObservingEphemeris.naifId(body));
        expect((await planetary().estimatedMagnitude(request)).computation!.value, direct.magnitude);
      }
    });

    test('Jupiter keeps its barycentre mapping and matches the Phase 11 reference', () async {
      final Map<String, dynamic> fixture =
          jsonDecode(File('test/fixtures/ephemeris/phase11_topocentric_reference.json').readAsStringSync())
              as Map<String, dynamic>;
      final Map<String, dynamic> reference = (fixture['cases'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .lastWhere((Map<String, dynamic> c) => c['target'] == 5 && c['site'] == 'Greenwich');
      final CelestialPosition position = (await planetary().position(_request(
        _bodyId(CelestialBody.jupiter),
        instant: DateTime.parse(reference['utc'] as String),
        site: AstronomyObserverSite(
          latitudeDegrees: (reference['latitude'] as num).toDouble(),
          longitudeDegrees: (reference['longitude'] as num).toDouble(),
          timeZoneId: 'Europe/London',
          verifiedHeight: VerifiedEllipsoidalHeight(
              metres: (reference['heightMetres'] as num).toDouble(), source: 'Phase 11 reference'),
        ),
      )) as CatalogueObservationComputed<CelestialPosition>)
          .value;
      final Map<String, dynamic> tolerance = fixture['tolerance'] as Map<String, dynamic>;
      expect(positionErrorArcsec(reference, position.altitude, position.azimuth),
          lessThanOrEqualTo((tolerance['utcVerifiedHeightArcsec'] as num).toDouble()));
      expect(position.provenance!.targetIdentity, AstronomyTargetIdentity.systemBarycentre);
    });

    test('Pluto is a named body although the seed list holds no record of it', () async {
      final CatalogueObservation<CelestialPosition> answer =
          await planetary().position(_request(_bodyId(CelestialBody.pluto)));
      expect(answer.computation!.body, CelestialBody.pluto);
    });

    test('an unsupported date or a required height stays the engine’s own outcome', () async {
      final ObjectId jupiter = _bodyId(CelestialBody.jupiter);
      final CatalogueObservation<CelestialPosition> late =
          await planetary().position(_request(jupiter, instant: DateTime.utc(2100)));
      final CatalogueObservation<DailyAstronomyEvents> lateDay =
          await planetary().dailyEvents(_request(jupiter, instant: DateTime.utc(2100)));
      final CatalogueObservation<CelestialPosition> aloft = await planetary().position(_request(jupiter,
          site: const AstronomyObserverSite(
              latitudeDegrees: 0, longitudeDegrees: 0, timeZoneId: 'UTC', isGroundSite: false)));

      expect((late as CatalogueObservationNotComputed<CelestialPosition>).outcome,
          isA<AstronomyDateUnsupported<CelestialPosition>>());
      expect((lateDay as CatalogueObservationNotComputed<DailyAstronomyEvents>).outcome,
          isA<AstronomyDateUnsupported<DailyAstronomyEvents>>());
      expect((aloft as CatalogueObservationNotComputed<CelestialPosition>).outcome,
          isA<AstronomyVerifiedHeightRequired<CelestialPosition>>());
      expect(late.computation, isNull);
    });
  });

  group('objects without a model are never given a substitute', () {
    ICatalogLookup only(ObjectId id, ObjectFamily family) => _OneObject(CatalogObject(
          id: id,
          family: family,
          displayName: 'Synthetic ${family.name}',
          recordVersion: 1,
          capabilities: _none,
        ));

    test('an orbit input of either variant waits for its propagator', () async {
      final ObjectId id = ObjectId.parse('1FXT000000001');
      final List<(ObjectFamily, OrbitInput)> cases = <(ObjectFamily, OrbitInput)>[
        (
          ObjectFamily.smallBody,
          SmallBodyOrbitInput(
              objectId: id,
              source: 'synthetic',
              solutionId: 's-1',
              schemaVersion: 1,
              epoch: DateTime.utc(2026),
              fetchedAt: DateTime.utc(2026, 10),
              kind: SmallBodyKind.asteroid,
              elements: _anyElements),
        ),
        (
          ObjectFamily.artificialSatellite,
          SatelliteOrbitInput(
              objectId: id,
              source: 'synthetic',
              solutionId: 's-2',
              schemaVersion: 1,
              epoch: DateTime.utc(2026),
              fetchedAt: DateTime.utc(2026, 10),
              elements: _anySatelliteElements),
        ),
      ];
      expect(cases.map(((ObjectFamily, OrbitInput) c) => c.$2.epochScale),
          <OrbitTimeScale>[OrbitTimeScale.tdb, OrbitTimeScale.utc]);
      for (final (ObjectFamily family, OrbitInput orbit) in cases) {
        final CatalogueObservingImpl sut = untouchable(only(id, family));
        final CatalogueObservationRequest request =
            _request(id, orbit: orbit, until: _instant.add(const Duration(days: 1)));
        final Matcher waiting =
            _unsupported(CatalogueUnsupportedCause.orbitModelUnavailable, CapabilityAbsenceReason.notModelledYet);
        expect(await sut.position(request), waiting);
        expect(await sut.dailyEvents(request), waiting);
        expect(await sut.geometricPasses(request), waiting);
      }
    });

    test('an orbit input never sends a named body to the planetary engine', () async {
      final ObjectId jupiter = _bodyId(CelestialBody.jupiter);
      expect(
        await untouchable().position(_request(jupiter,
            orbit: SmallBodyOrbitInput(
                objectId: jupiter,
                source: 'synthetic',
                solutionId: 's-3',
                schemaVersion: 1,
                epoch: DateTime.utc(2026),
                fetchedAt: DateTime.utc(2026),
                kind: SmallBodyKind.asteroid,
                elements: _anyElements))),
        _unsupported(CatalogueUnsupportedCause.orbitModelUnavailable, CapabilityAbsenceReason.notModelledYet),
      );
    });

    test('a solution of another object and an empty interval are refused', () {
      final ObjectId id = ObjectId.parse(kIoId);
      final OrbitInput other = SatelliteOrbitInput(
          objectId: ObjectId.parse('1FXT000000001'),
          source: 'synthetic',
          solutionId: 's-4',
          schemaVersion: 1,
          epoch: DateTime.utc(2026),
          fetchedAt: DateTime.utc(2026),
          elements: _anySatelliteElements);
      expect(() => _request(id, orbit: other), throwsArgumentError);
      expect(() => _request(id, until: _instant), throwsArgumentError);
    });

    test('an unknown identity computes nothing and keeps the lookup answer', () async {
      final CatalogueObservation<CelestialPosition> answer =
          await untouchable().position(_request(ObjectId.parse('1FXT000000002')));
      expect((answer as CatalogueObservationUnidentified<CelestialPosition>).lookup, isA<CatalogNotFound>());
      expect(answer.computation, isNull);
    });
  });

  group('the listing', () {
    late INaturalSatelliteDirectory directory;

    setUp(() => directory = container.read(naturalSatelliteDirectoryProvider));

    List<NaturalSatellite> listed() => (directory.list() as NaturalSatellitesListed).satellites;

    test('holds the 460 moons of the pinned snapshot in its order, and Earth’s Moon is not one', () {
      final NaturalSatellitesListed listing = directory.list() as NaturalSatellitesListed;
      final List<Object?> snapshot = (jsonDecode(
              File('docs/data/natural-satellite-directory.json').readAsStringSync()) as Map<String, dynamic>)['satellites']
          as List<Object?>;

      expect(listing.satellites.map((NaturalSatellite m) => m.object.id.value),
          snapshot.map((Object? m) => (m! as Map<String, dynamic>)['id']));
      expect(directory.list(), listing);
      expect(listing.scope.complete, isFalse);
      expect(listing.provenance.release, '2026-12-19');

      final Map<String, int> perParent = <String, int>{};
      for (final NaturalSatellite moon in listing.satellites) {
        perParent[moon.parentName] = (perParent[moon.parentName] ?? 0) + 1;
      }
      expect(perParent,
          <String, int>{'Mars': 2, 'Jupiter': 115, 'Saturn': 293, 'Uranus': 29, 'Neptune': 16, 'Pluto': 5});
      expect(listing.satellites.where((NaturalSatellite m) => m.naifCode == null).map((NaturalSatellite m) {
        return m.object.displayName;
      }), <String>['S/2009 S1']);
      expect(listing.satellites.map((NaturalSatellite m) => m.object.id), isNot(contains(_bodyId(CelestialBody.moon))));
    });

    test('every moon resolves by its ID and each alias as itself, never as its parent', () async {
      final Set<ObjectId> ids = <ObjectId>{};
      for (final NaturalSatellite moon in listed()) {
        final CatalogObject object = moon.object;
        expect(ids.add(object.id), isTrue);
        expect(object.id.scope, ObjectIdScope.hosted);
        expect(moon.parentId,
            _bodyId(CelestialBody.values.byName(moon.parentName.toLowerCase())));
        expect(object.id, isNot(moon.parentId));
        expect(object.capabilities.statusOf(ObjectCapability.position), isA<CapabilityUnsupported>());
        expect(_resolved(await lookup.resolveId(object.id)), object);
        for (final NamespacedAlias alias in object.aliases) {
          expect(_resolved(directory.findByName(alias.text)), object, reason: alias.text);
        }
      }
    });

    test('name search folds case and space, takes whole names only and reads no bare number', () async {
      String found(String query) => _resolved(directory.findByName(query)).displayName;

      expect(found('  iO '), 'Io');
      expect(found('pluto   i'), 'Charon');
      expect(found('S/1975 J1'), 'Themisto');
      expect(found('s/2000 j1'), 'Themisto');
      expect(found('S/2009 S1'), 'S/2009 S1');

      for (final String query in <String>['I', 'Gany', 'Jupiter', 'Moon', '501', 'S/2000J1', '']) {
        final CatalogLookup answer = directory.findByName(query);
        expect(answer, isA<CatalogNotFound>(), reason: query);
        expect((answer as CatalogNotFound).isConfirmedMiss, isFalse, reason: query);
      }
      expect(await lookup.resolveAlias(_name('Io', namespace: 'legacy_seed')), isA<CatalogNotFound>());
      expect(await lookup.resolveAlias(_name('501', namespace: 'hip')), isA<CatalogNotFound>());
    });

    test('Earth’s Moon still resolves from the seed with a computed position', () async {
      final CatalogObject moon = _resolved(await lookup.resolveAlias(_name('moon', namespace: 'legacy_seed')));
      expect(moon.id, _bodyId(CelestialBody.moon));
      expect(moon.capabilities.statusOf(ObjectCapability.position), isA<CapabilitySupported>());
    });

    test('a name two moons share is ambiguous and neither is chosen', () async {
      final NaturalSatelliteLookup twins =
          NaturalSatelliteLookup(_Always(const CatalogUnavailable(FailureReason.offline)),
              records: const <NaturalSatelliteData>[
            NaturalSatelliteData('1FXT0000000S1', 'jupiter', null, 'Twin', <String>[], null),
            NaturalSatelliteData('1FXT0000000S2', 'saturn', null, 'Twin', <String>[], null),
          ]);

      final CatalogAmbiguous byName = twins.findByName('twin') as CatalogAmbiguous;
      expect(byName.reason, AmbiguityReason.sharedCommonName);
      expect(byName.candidates.map((CatalogCandidate c) => c.id.value), <String>['1FXT0000000S1', '1FXT0000000S2']);
      final CatalogAmbiguous byAlias = await twins.resolveAlias(_name('Twin')) as CatalogAmbiguous;
      expect(byAlias.reason, AmbiguityReason.aliasCollision);
      expect(byAlias.candidates, hasLength(2));
    });

    test('a name another catalogue object holds is ambiguous, not overridden', () async {
      // Atlas is both a moon of Saturn and a star of the Pleiades.
      final CatalogObject star = _synthetic('1FXT000000003', 'Atlas', ObjectFamily.star);
      final CatalogObject moon = _resolved(directory.findByName('Atlas'));

      final CatalogAmbiguous both =
          await NaturalSatelliteLookup(_Always(_answer(star))).resolveAlias(_name('Atlas')) as CatalogAmbiguous;
      expect(both.reason, AmbiguityReason.aliasCollision);
      expect(both.candidates.map((CatalogCandidate c) => c.id), <ObjectId>[star.id, moon.id]);

      final CatalogAmbiguous already = CatalogAmbiguous(
        candidates: <CatalogCandidate>[
          CatalogCandidate(id: star.id, displayName: 'Atlas', family: ObjectFamily.star),
          CatalogCandidate(id: ObjectId.parse('1FXT000000004'), displayName: 'Atlas', family: ObjectFamily.deepSky),
        ],
        reason: AmbiguityReason.sharedCommonName,
      );
      final CatalogAmbiguous three =
          await NaturalSatelliteLookup(_Always(already)).resolveAlias(_name('Atlas')) as CatalogAmbiguous;
      expect(three.reason, AmbiguityReason.sharedCommonName);
      expect(three.candidates, hasLength(3));
      expect(three.candidates.last.id, moon.id);
    });

    test('an outage behind the listing neither hides a moon nor becomes a miss', () async {
      final NaturalSatelliteLookup offline =
          NaturalSatelliteLookup(_Always(const CatalogUnavailable(FailureReason.offline)));
      expect(_resolved(await offline.resolveId(ObjectId.parse(kIoId))).displayName, 'Io');
      expect(_resolved(await offline.resolveAlias(_name('Io'))).displayName, 'Io');
      expect(await offline.resolveAlias(_name('Atlantis')), isA<CatalogUnavailable>());
      expect(await offline.resolveId(ObjectId.parse('1FXT000000005')), isA<CatalogUnavailable>());
    });

    test('a listing that is not there is unresolved, never an empty success', () async {
      for (final List<NaturalSatelliteData>? records in <List<NaturalSatelliteData>?>[
        null,
        const <NaturalSatelliteData>[]
      ]) {
        final NaturalSatelliteLookup missing =
            NaturalSatelliteLookup(_Always(const CatalogUnavailable(FailureReason.offline)), records: records);
        expect(missing.list(), const NaturalSatellitesUnresolved(FailureReason.providerUnavailable));
        expect(missing.findByName('Io'), isA<CatalogUnavailable>());
        expect(await missing.resolveAlias(_name('Io')), isA<CatalogUnavailable>());
        expect(await missing.resolveId(ObjectId.parse(kIoId)), isA<CatalogUnavailable>());
      }
    });

    test('an unsupported operation leaves the identity as it was', () async {
      final CatalogLookup before = await lookup.resolveId(ObjectId.parse(kIoId));
      await untouchable().position(_request(ObjectId.parse(kIoId)));
      expect(await lookup.resolveId(ObjectId.parse(kIoId)), before);
    });
  });
}
