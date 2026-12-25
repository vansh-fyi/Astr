// The orbit path end to end (Phase 16, D-03, D-04, D-08, D-09): the production
// provider composition, real Hive boxes closed and reopened, and both provider
// clients over a fake transport and clock. Nothing here opens a connection and
// every provider payload is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_orbit_client.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/hive/hive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

final DateTime _start = DateTime.utc(2026, 12, 20, 12);
const String _spk = '20999999';

class _Clock {
  DateTime time = _start;

  DateTime call() => time;

  void advance(Duration by) => time = time.add(by);
}

/// Answers from a queue. An unexpected request fails the test.
class _FakeTransport implements IOrbitProviderTransport {
  final List<Object> answers = <Object>[];
  final List<Uri> asked = <Uri>[];
  bool supported = true;

  /// While set, answers wait for it.
  Completer<void>? gate;

  @override
  bool get isSupported => supported;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    await (gate?.future ?? Future<void>.value());
    if (answers.isEmpty) fail('unexpected request to ${uri.host}');
    final Object answer = answers.removeAt(0);
    if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
    return answer as OrbitHttpResponse;
  }

  void body(String text) => answers.add(OrbitHttpResponse(200, body: utf8.encode(text)));

  void status(int code) => answers.add(OrbitHttpResponse(code));
}

class _Redirects implements IRedirectTable {
  final Map<ObjectId, IdentityRedirect> links = <ObjectId, IdentityRedirect>{};

  @override
  IdentityRedirect? redirectFor(ObjectId id) => links[id];
}

/// An installed catalogue that lists nothing, or cannot be read.
class _Installed implements ICatalogLookup {
  bool readable = true;

  CatalogLookup get _answer => readable
      ? CatalogNotFound(
          CoverageScope(sourceReleases: const <String>{'test'}, mode: QueryMode.exact, complete: false))
      : const CatalogUnavailable(FailureReason.malformedResponse);

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async => _answer;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async => _answer;
}

/// A made-up SBDB response in the documented shape.
String _sbdb({
  String spkid = _spk,
  String kind = 'an',
  String orbitId = '7',
  String epoch = '2461393.5',
  String e = '.15',
  String q = '2.1',
}) =>
    jsonEncode(<String, Object?>{
      'signature': <String, Object?>{'version': '1.3', 'source': 'NASA/JPL Small-Body Database (SBDB) API'},
      'object': <String, Object?>{
        'spkid': spkid,
        'des': '999999',
        'fullname': '999999 Testoid',
        'kind': kind,
        'prefix': null,
        'orbit_id': orbitId,
      },
      'orbit': <String, Object?>{
        'orbit_id': orbitId,
        'epoch': epoch,
        'equinox': 'J2000',
        'condition_code': '0',
        'data_arc': '4000',
        'not_valid_before': null,
        'not_valid_after': null,
        'model_pars': <Object?>[],
        'elements': <Object?>[
          for (final (String name, String value, String? units) in <(String, String, String?)>[
            ('e', e, null),
            ('q', q, 'au'),
            ('i', '7.25', 'deg'),
            ('om', '80.5', 'deg'),
            ('w', '73.25', 'deg'),
            ('tp', '2461500.25', 'TDB'),
          ])
            <String, Object?>{'name': name, 'value': value, 'units': units},
        ],
      },
    });

NamespacedAlias _alias(String namespace, String id) =>
    NamespacedAlias.tryCreate(namespaceWire: namespace, text: id, key: id, normaliserVersion: 'alias-1')!;

final NamespacedAlias _asteroid = _alias('sbdb', _spk);
const String _catnr = '999999001';
final NamespacedAlias _satellite = _alias('norad', _catnr);
final NamespacedAlias _otherSatellite = _alias('norad', '999999002');

/// A made-up element set in CelesTrak's CSV shape.
String _gp({String number = _catnr, String epoch = '2026-12-20T06:00:00.000000'}) => _csv(<String, String>{
      'OBJECT_NAME': 'TESTSAT 1',
      'OBJECT_ID': '2099-001A',
      'EPOCH': epoch,
      'MEAN_MOTION': '14.20000000',
      'ECCENTRICITY': '.00100000',
      'INCLINATION': '51.6000',
      'RA_OF_ASC_NODE': '100.0000',
      'ARG_OF_PERICENTER': '90.0000',
      'MEAN_ANOMALY': '270.0000',
      'EPHEMERIS_TYPE': '0',
      'NORAD_CAT_ID': number,
      'BSTAR': '.10000000E-3',
    });

String _satcat({String number = _catnr, String decay = ''}) => _csv(<String, String>{
      'OBJECT_NAME': 'TESTSAT 1',
      'OBJECT_ID': '2099-001A',
      'NORAD_CAT_ID': number,
      'DECAY_DATE': decay,
    });

String _csv(Map<String, String> row) => '${row.keys.join(',')}\r\n${row.values.join(',')}\r\n';

/// Lets satellites compute inside a test-only element age.
final Override _testAge = satelliteObservingProvider.overrideWithValue(SatelliteObserving.withElementAge(
    <SatelliteOrbitClass, Duration>{SatelliteOrbitClass.nearEarth: const Duration(days: 2)}));

const AstronomyObserverSite _greenwich = AstronomyObserverSite(
  latitudeDegrees: 51.4779,
  longitudeDegrees: -0.0015,
  timeZoneId: 'Europe/London',
  verifiedHeight: VerifiedEllipsoidalHeight(metres: 46, source: 'reference site'),
);

const String _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// A distinct hosted ID for filling Recents.
ObjectId _other(int n) => ObjectId.parse('1${'0' * 10}${_alphabet[(n ~/ 32) % 32]}${_alphabet[n % 32]}');

/// One run of the app over the boxes in the test's directory.
class _App {
  _App(this.container)
      : observing = container.read(catalogueObservingProvider),
        store = container.read(catalogueRecentsStoreProvider)!,
        heldNotes = container.read(catalogueIdentityNotesProvider);

  final ProviderContainer container;
  final CatalogueDeviceObserving observing;
  final CatalogueRecentsStore store;
  final CatalogueIdentityNotes? heldNotes;

  CatalogueIdentityNotes get notes => heldNotes!;

  Future<OrbitLookup> look(NamespacedAlias alias, {bool Function()? inputsCurrent}) =>
      observing.resolveExactProviderOrbit(alias, inputsCurrent: inputsCurrent);

  Future<OrbitSolutionFound> found(NamespacedAlias alias) async {
    final OrbitLookup answer = await look(alias);
    expect(answer, isA<OrbitSolutionFound>(), reason: '$answer');
    return answer as OrbitSolutionFound;
  }

  Future<OwnershipToken> visit(ObjectId id) async {
    await store.visit(id, sequence: store.nextVisitSequence());
    return store.tokenFor(id)!;
  }

  /// Opens 40 other objects, which evicts every earlier recent.
  Future<void> fill() async {
    for (int i = 0; i < 40; i++) {
      await visit(_other(i));
    }
  }

  Future<void> close() async {
    await store.flush();
    await heldNotes?.flush();
    container.dispose();
    await Hive.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late _FakeTransport transport;
  late _Clock clock;
  late _App app;

  setUpAll(tzdata.initializeTimeZones);

  Future<_App> start([List<Override> overrides = const <Override>[]]) async {
    Hive.init(directory.path);
    await openCatalogueOwnedBoxes();
    await openOrbitProviderPolicyBox();
    return _App(ProviderContainer(overrides: <Override>[
      catalogueRootResolverProvider.overrideWithValue(() async => directory),
      orbitProviderTransportProvider.overrideWithValue(transport),
      orbitClockProvider.overrideWithValue(clock.call),
      orbitAppVersionProvider.overrideWithValue(() async => '1.0.0'),
      ...overrides,
    ]));
  }

  /// A new process over the same boxes.
  Future<void> restart([List<Override> overrides = const <Override>[]]) async {
    await app.close();
    app = await start(overrides);
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('astr-orbit-test-');
    transport = _FakeTransport();
    clock = _Clock();
    app = await start();
  });

  tearDown(() async {
    await app.close();
    await directory.delete(recursive: true);
  });

  CatalogueObservationRequest request(ObjectId id, [OrbitInput? orbit, DateTime? instant]) =>
      CatalogueObservationRequest(objectId: id, site: _greenwich, instant: instant ?? _start, orbit: orbit);

  Future<CelestialPosition> position(ObjectId id, OrbitInput orbit) async {
    final CatalogueObservation<CelestialPosition> answer = await app.observing.position(request(id, orbit));
    expect(answer, isA<CatalogueObservationComputed<CelestialPosition>>(),
        reason: answer is CatalogueObservationUnsupported<CelestialPosition>
            ? '${answer.cause}: ${answer.detail}'
            : '$answer');
    return answer.computation!;
  }

  Box<String> box(String name) => Hive.box<String>(name);

  /// Looks [alias] up, opens its object and keeps the solution.
  Future<OrbitSolutionFound> keep(NamespacedAlias alias) async {
    final OrbitSolutionFound found = await app.found(alias);
    final OwnershipToken token = await app.visit(found.objectId);
    expect(await app.observing.retainOrbit(token, found), RetainOutcome.retained);
    return found;
  }

  /// Waits for the [count]th request to leave.
  Future<void> asked(int count) async {
    while (transport.asked.length < count) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  List<String> payloadOwners() => <String>[
        for (final dynamic key in box('catalogueRecentPayloads').keys) (key as String).split('@').first,
      ];

  Matcher unavailable(OrbitFetchFailure failure) =>
      isA<OrbitSolutionUnavailable>().having((OrbitSolutionUnavailable u) => u.failure, 'failure', failure);

  Matcher unresolved(OrbitIdentityProblem problem) =>
      isA<OrbitIdentityUnresolved>().having((OrbitIdentityUnresolved u) => u.problem, 'problem', problem);

  Matcher refused(CatalogueUnsupportedCause cause) => isA<CatalogueObservationUnsupported<Object?>>()
      .having((CatalogueObservationUnsupported<Object?> o) => o.cause, 'cause', cause)
      .having((CatalogueObservationUnsupported<Object?> o) => o.computation, 'computation', isNull);

  group('a lookup, a visit and a restart', () {
    test('a lookup writes one identity note and nothing else', () async {
      transport.body(_sbdb());
      final List<OrbitLookup> answers = await Future.wait(<Future<OrbitLookup>>[app.look(_asteroid), app.look(_asteroid)]);
      final OrbitSolutionFound first = answers.first as OrbitSolutionFound;
      expect((answers.last as OrbitSolutionFound).objectId, first.objectId);
      expect(transport.asked, hasLength(1), reason: 'equal lookups share one request');
      expect(first.reopened, isFalse);
      expect(first.retention, isNull);
      expect(first.fetchedAt, _start);
      expect(first.objectId.scope, ObjectIdScope.device);
      expect(app.notes.writeOrder, <ObjectId>[first.objectId]);
      expect(app.notes.read(first.objectId)!.toJson(), <String, Object?>{
        'v': 1,
        'id': first.objectId.value,
        'family': 'smallBody',
        'name': '999999 Testoid',
        'aliases': <Map<String, Object?>>[
          <String, Object?>{'ns': 'sbdb', 'text': _spk},
        ],
      });
      expect(app.store.recents, isEmpty, reason: 'a lookup is not a visit');
      expect(box('catalogueRecentPayloads').keys, isEmpty);
      expect(box('catalogueOwnedCalculations').keys, isEmpty);
      await position(first.objectId, first.input);
    });

    test('a visited object reopens offline with its identity, output and fetch time', () async {
      transport.body(_sbdb());
      final OrbitSolutionFound fetched = await app.found(_asteroid);
      final OwnershipToken token = await app.visit(fetched.objectId);
      expect(await app.observing.retainOrbit(token, fetched), RetainOutcome.retained);
      expect(box('catalogueRecentPayloads').keys, hasLength(1));
      final CelestialPosition before = await position(fetched.objectId, fetched.input);

      clock.advance(const Duration(hours: 6));
      await restart();
      transport.answers.clear();
      final OrbitSolutionFound reopened = await app.found(_asteroid);

      expect(transport.asked, hasLength(1), reason: 'only the first fetch');
      expect(reopened.reopened, isTrue);
      expect(reopened.objectId, fetched.objectId);
      expect(reopened.name, '999999 Testoid');
      expect(reopened.fetchedAt, _start);
      expect(reopened.input, fetched.input);
      final CelestialPosition after = await position(reopened.objectId, reopened.input);
      expect(<double>[after.altitude, after.azimuth, after.distance],
          <double>[before.altitude, before.azimuth, before.distance]);
    });

    test('after eviction and a restart the alias leads to the same identity, without a visit', () async {
      transport.body(_sbdb());
      final OrbitSolutionFound fetched = await app.found(_asteroid);
      await app.observing.retainOrbit(await app.visit(fetched.objectId), fetched);
      await app.fill();
      expect(app.store.recents, isNot(contains(fetched.objectId)));
      expect(box('catalogueRecentPayloads').keys, isEmpty);

      await restart();
      transport.body(_sbdb(orbitId: '8'));
      final OrbitSolutionFound again = await app.found(_asteroid);

      expect(again.objectId, fetched.objectId);
      expect(again.reopened, isFalse);
      expect(again.orbit.solutionId, '8');
      expect(transport.asked, hasLength(2));
      expect(app.store.recents, hasLength(40));
      expect(app.store.recents, isNot(contains(fetched.objectId)));
      expect(box('catalogueRecentPayloads').keys, isEmpty);
    });
  });

  group('artificial satellites', () {
    setUp(() => restart(<Override>[_testAge]));

    test('a kept element set computes offline after a restart and past its refresh interval', () async {
      transport.body(_gp());
      final OrbitSolutionFound fetched = await keep(_satellite);
      expect(app.notes.read(fetched.objectId)!.family, ObjectFamily.artificialSatellite);
      final CelestialPosition before = await position(fetched.objectId, fetched.input);

      await restart(<Override>[_testAge]);
      final OrbitSolutionFound reopened = await app.found(_satellite);
      expect(reopened.reopened, isTrue);
      expect(reopened.refreshFailure, isNull);
      expect(reopened.fetchedAt, _start);
      expect(transport.asked, hasLength(1));
      expect((await position(reopened.objectId, reopened.input)).altitude, before.altitude);

      clock.advance(const Duration(hours: 3));
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitSolutionFound offline = await app.found(_satellite);
      expect(offline.reopened, isTrue);
      expect(offline.refreshFailure, OrbitFetchFailure.offline);
      expect(offline.fetchedAt, _start);
      expect((await position(offline.objectId, offline.input)).altitude, before.altitude);

      expect(
          await app.observing.position(request(offline.objectId, offline.input, _start.add(const Duration(days: 3)))),
          refused(CatalogueUnsupportedCause.orbitOutsideValidity));
    });

    test('the product computes nothing for a satellite that is not the station: no class age is measured', () async {
      await restart();
      transport.body(_gp());
      final OrbitSolutionFound fetched = await app.found(_satellite);
      expect(await app.observing.position(request(fetched.objectId, fetched.input)),
          refused(CatalogueUnsupportedCause.orbitAgeUnqualified));
    });

    test('a decayed satellite keeps its identity and gives no position', () async {
      transport
        ..body('No GP data found')
        ..body(_satcat(decay: '2026-12-01'));
      final OrbitSolutionUnavailable answer = await app.look(_satellite) as OrbitSolutionUnavailable;
      expect(answer.failure, OrbitFetchFailure.decayed);
      expect(answer.decayedOn, DateTime.utc(2026, 12));
      expect(answer.name, 'TESTSAT 1');
      expect(app.notes.writeOrder, <ObjectId>[answer.objectId!]);
      expect(box('catalogueRecentPayloads').keys, isEmpty);
      expect(await app.observing.position(request(answer.objectId!)),
          refused(CatalogueUnsupportedCause.orbitSolutionMissing));
    });

    test('a decay statement drops the kept element set, also offline', () async {
      transport.body(_gp());
      final OrbitSolutionFound fetched = await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      transport
        ..body('No GP data found')
        ..body(_satcat(decay: '2026-12-20'));
      expect(await app.look(_satellite), unavailable(OrbitFetchFailure.decayed));

      clock.advance(const Duration(hours: 3));
      await restart(<Override>[_testAge]);
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitLookup offline = await app.look(_satellite);
      expect(offline, unavailable(OrbitFetchFailure.offline));
      expect((offline as OrbitSolutionUnavailable).objectId, fetched.objectId);
    });

    test('a withdrawn element set is not served when the catalogue request fails', () async {
      transport.body(_gp());
      await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      transport
        ..body('No GP data found')
        ..answers.add(OrbitTransportFault.timeout);
      expect(await app.look(_satellite), unavailable(OrbitFetchFailure.noCurrentElements));

      clock.advance(const Duration(hours: 3));
      transport.answers.add(OrbitTransportFault.offline);
      expect(await app.look(_satellite), unavailable(OrbitFetchFailure.offline));
    });

    test('a provider stop keeps the retained set usable and stops every other request', () async {
      transport.body(_gp());
      await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      transport.status(403);
      final OrbitSolutionFound stopped = await app.found(_satellite);
      expect(stopped.refreshFailure, OrbitFetchFailure.providerStopped);
      expect((await position(stopped.objectId, stopped.input)).altitude, isNot(isNaN));

      expect(await app.look(_otherSatellite), unavailable(OrbitFetchFailure.providerStopped));
      await restart(<Override>[_testAge]);
      expect(await app.look(_otherSatellite), unavailable(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(2), reason: 'nothing leaves after the stop');
      expect(app.notes.writeOrder, hasLength(1), reason: 'an unanswered lookup names nothing');
    });

    test('a catalogued object without elements is named and holds no solution', () async {
      transport
        ..body('No GP data found')
        ..body(_satcat());
      final OrbitSolutionUnavailable answer = await app.look(_satellite) as OrbitSolutionUnavailable;
      expect(answer.failure, OrbitFetchFailure.noCurrentElements);
      expect(app.notes.read(answer.objectId!)!.name, 'TESTSAT 1');
    });
  });

  // The app never retries a refusal; the policy that does is injected here.
  group('a refused element set', () {
    /// The app's clients with the test recovery policy, at [version].
    Override timedRecovery(String version) => orbitProviderClientsProvider.overrideWith((Ref ref) async {
          final OrbitProviderAccess access = OrbitProviderAccess.from(
              sourceApproved: true, userAgent: OrbitProviderAccess.userAgentFor(version));
          return OrbitProviderClients(
            sbdb: SbdbOrbitClient(transport: transport, access: access, now: clock.call),
            celestrak: CelestrakOrbitClient(
              transport: transport,
              access: access,
              store: HiveProviderPolicyStore(orbitProviderPolicyBox!),
              now: clock.call,
              recovery: CelestrakRecoveryPolicy.automatic,
            ),
          );
        });

    for (final int status in <int>[301, 403, 404, 500, 503]) {
      test("gets no further request from the app's own composition after a $status", () async {
        await restart(<Override>[_testAge]);
        transport.body(_gp());
        final OrbitSolutionFound fetched = await keep(_satellite);
        clock.advance(const Duration(hours: 3));
        transport.status(status);
        await app.found(_satellite);

        clock.advance(const Duration(days: 30));
        await restart(<Override>[_testAge]);
        final OrbitSolutionFound held = await app.found(_satellite);
        expect((held.refreshFailure, held.retryAt), (OrbitFetchFailure.providerStopped, null));
        expect(held.fetchedAt, _start);
        expect(held.input, fetched.input);
        expect(await app.look(_otherSatellite), unavailable(OrbitFetchFailure.providerStopped));
        expect(transport.asked, hasLength(2));
      });
    }

    test('keeps its saved set through a server error, its wait and the attempt', () async {
      await restart(<Override>[_testAge, timedRecovery('1.0.0')]);
      transport.body(_gp());
      final OrbitSolutionFound fetched = await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      final DateTime refusedAt = clock.time;
      transport.status(503);
      final OrbitSolutionFound stopped = await app.found(_satellite);
      expect(stopped.refreshFailure, OrbitFetchFailure.providerStopped);
      expect(stopped.retryAt, refusedAt.add(const Duration(hours: 24)));
      expect(stopped.fetchedAt, _start);
      expect(stopped.input, fetched.input);
      await position(stopped.objectId, stopped.input);

      clock.advance(const Duration(hours: 23, minutes: 59));
      await restart(<Override>[_testAge, timedRecovery('1.0.0')]);
      expect((await app.found(_satellite)).fetchedAt, _start);
      expect(transport.asked, hasLength(2), reason: 'inside the wait');

      // The attempt finds no connection: still the saved set, another day.
      clock.advance(const Duration(minutes: 1));
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitSolutionFound offline = await app.found(_satellite);
      expect(offline.refreshFailure, OrbitFetchFailure.offline);
      expect(offline.input, fetched.input);
      clock.advance(const Duration(hours: 1));
      expect((await app.found(_satellite)).refreshFailure, OrbitFetchFailure.providerStopped);
      expect(transport.asked, hasLength(3));

      clock.advance(const Duration(hours: 23));
      transport.body(_gp(epoch: '2026-12-22T06:00:00.000000'));
      final List<OrbitSolutionFound> both =
          await Future.wait(<Future<OrbitSolutionFound>>[app.found(_satellite), app.found(_satellite)]);
      expect(transport.asked, hasLength(4), reason: 'one attempt for both');
      for (final OrbitSolutionFound recovered in both) {
        expect(recovered.reopened, isFalse);
        expect(recovered.fetchedAt, clock.time);
        expect(recovered.input.epoch, DateTime.utc(2026, 12, 22, 6));
      }
    });

    test('keeps the element age apart from the stop', () async {
      await restart(<Override>[_testAge, timedRecovery('1.0.0')]);
      transport.body(_gp());
      await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      transport.status(403);
      await app.found(_satellite);

      clock.advance(const Duration(days: 3));
      final OrbitSolutionFound old = await app.found(_satellite);
      expect(old.refreshFailure, OrbitFetchFailure.providerStopped);
      expect(old.fetchedAt, _start);
      expect(await app.observing.position(request(old.objectId, old.input, clock.time)),
          refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      expect(transport.asked, hasLength(2));
    });

    test('asks again after another status only once the app is updated', () async {
      await restart(<Override>[_testAge, timedRecovery('1.0.0')]);
      transport.body(_gp());
      await keep(_satellite);
      clock.advance(const Duration(hours: 3));
      transport.status(404);
      await app.found(_satellite);

      clock.advance(const Duration(days: 1));
      await restart(<Override>[_testAge, timedRecovery('1.0.0')]);
      expect((await app.found(_satellite)).refreshFailure, OrbitFetchFailure.providerStopped);
      expect(transport.asked, hasLength(2));

      await restart(<Override>[_testAge, timedRecovery('1.0.1')]);
      transport.body(_gp(epoch: '2026-12-21T06:00:00.000000'));
      final OrbitSolutionFound recovered = await app.found(_satellite);
      expect(recovered.reopened, isFalse);
      expect(recovered.refreshFailure, isNull);
      expect(transport.asked, hasLength(3));
    });
  });

  group('comets and asteroids', () {
    test('a comet far from its epoch keeps its identity and computes nothing', () async {
      transport.body(_sbdb(kind: 'cn', epoch: '2459000.5'));
      final OrbitSolutionFound found = await app.found(_asteroid);
      final CatalogueObservationRequest asked = request(found.objectId, found.input);
      for (final CatalogueObservation<Object?> answer in <CatalogueObservation<Object?>>[
        await app.observing.position(asked),
        await app.observing.dailyEvents(asked),
        await app.observing.estimatedMagnitude(asked),
      ]) {
        expect(answer, refused(CatalogueUnsupportedCause.orbitOutsideValidity));
      }
      expect(app.notes.read(found.objectId)!.name, '999999 Testoid');
    });

    test('a known identity with nothing held says which object it is', () async {
      transport.body(_sbdb());
      final ObjectId id = (await app.found(_asteroid)).objectId;
      await restart();
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitSolutionUnavailable answer = await app.look(_asteroid) as OrbitSolutionUnavailable;
      expect(answer.failure, OrbitFetchFailure.offline);
      expect(answer.objectId, id);
      expect(answer.name, '999999 Testoid');
      expect(await app.observing.position(request(id)), refused(CatalogueUnsupportedCause.orbitSolutionMissing));
      expect(box('catalogueRecentPayloads').keys, isEmpty);
    });

    test('a kept solution stands in while JPL is unreachable or unreadable', () async {
      transport.body(_sbdb());
      final OrbitSolutionFound fetched = await keep(_asteroid);
      clock.advance(const Duration(days: 2));
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitSolutionFound offline = await app.found(_asteroid);
      expect(offline.refreshFailure, OrbitFetchFailure.offline);
      expect(offline.fetchedAt, _start);
      await position(offline.objectId, offline.input);

      clock.advance(const Duration(minutes: 1));
      transport.body('{"signature":');
      final OrbitSolutionFound unreadable = await app.found(_asteroid);
      expect(unreadable.refreshFailure, OrbitFetchFailure.malformed);
      expect(unreadable.input, fetched.input);
    });

    test('an unreadable first answer names nothing', () async {
      transport.body('{"signature":');
      final OrbitSolutionUnavailable answer = await app.look(_asteroid) as OrbitSolutionUnavailable;
      expect(answer.failure, OrbitFetchFailure.malformed);
      expect(answer.objectId, isNull);
      expect(app.notes.writeOrder, isEmpty);
    });

    test('a newer answer replaces the kept solution and carries its own fetch time', () async {
      transport.body(_sbdb());
      await keep(_asteroid);
      clock.advance(const Duration(days: 2));
      transport.body(_sbdb(orbitId: '8'));
      final OrbitSolutionFound newer = await app.found(_asteroid);
      expect(newer.retention, RetainOutcome.retained);
      await restart();
      final OrbitSolutionFound reopened = await app.found(_asteroid);
      expect(reopened.orbit.solutionId, '8');
      expect(reopened.fetchedAt, _start.add(const Duration(days: 2)));
    });

    test('a copy stamped by a fast clock is replaced once the clock is corrected', () async {
      clock.advance(const Duration(days: 30));
      transport.body(_sbdb());
      await keep(_asteroid);
      clock.time = _start;

      transport.body(_sbdb(orbitId: '8'));
      final OrbitSolutionFound corrected = await app.found(_asteroid);
      expect(corrected.retention, RetainOutcome.retained);

      final OrbitSolutionFound reopened = await app.found(_asteroid);
      expect(reopened.reopened, isTrue);
      expect(reopened.orbit.solutionId, '8');
      expect(transport.asked, hasLength(2));
    });

    test('altered stored bytes are not offered', () async {
      transport.body(_sbdb());
      await keep(_asteroid);
      final Box<String> payloads = box('catalogueRecentPayloads');
      final dynamic key = payloads.keys.single;
      final Map<String, dynamic> record = jsonDecode(payloads.get(key)!) as Map<String, dynamic>;
      final Map<String, dynamic> entry = (record['e'] as List<dynamic>).single as Map<String, dynamic>;
      final Map<String, dynamic> data = jsonDecode(entry['d'] as String) as Map<String, dynamic>;
      data['payload'] = base64Encode(utf8.encode(_sbdb(q: '2.2')));
      entry['d'] = jsonEncode(data);
      await payloads.put(key, jsonEncode(record));

      transport.body(_sbdb());
      expect((await app.found(_asteroid)).reopened, isFalse);
      expect(transport.asked, hasLength(2));
    });
  });

  group('no request is made', () {
    test('for a source that is not approved', () async {
      await restart(<Override>[orbitSourceApprovalProvider.overrideWithValue((sbdb: false, celestrak: false))]);
      expect(await app.look(_asteroid), unavailable(OrbitFetchFailure.notApproved));
      expect(await app.look(_satellite), unavailable(OrbitFetchFailure.notApproved));
      expect(transport.asked, isEmpty);
      expect(app.notes.writeOrder, isEmpty);
    });

    test('where live access does not exist, as on the web', () async {
      transport.supported = false;
      expect(await app.look(_asteroid), unavailable(OrbitFetchFailure.unsupportedPlatform));
      expect(await app.look(_satellite), unavailable(OrbitFetchFailure.unsupportedPlatform));
      expect(transport.asked, isEmpty);
    });

    test('for anything but an exact SPK ID or catalogue number', () async {
      for (final NamespacedAlias alias in <NamespacedAlias>[
        _alias('sbdb', '433'),
        _alias('norad', '0'),
        _alias('messier', 'M31'),
      ]) {
        expect(await app.look(alias), unresolved(OrbitIdentityProblem.invalidAlias));
      }
      expect(transport.asked, isEmpty);
    });

    test('when the identity could not be kept', () async {
      await restart(<Override>[catalogueIdentityNotesProvider.overrideWithValue(null)]);
      final CatalogueDeviceObserving observing = app.observing;
      expect(await observing.resolveExactProviderOrbit(_asteroid), unresolved(OrbitIdentityProblem.notKept));
      expect(transport.asked, isEmpty);
    });
  });

  group('a catalogue that cannot be read', () {
    late _Installed installed;

    setUp(() async {
      installed = _Installed();
      await restart(<Override>[catalogLookupProvider.overrideWithValue(installed)]);
    });

    test('mints no identity and asks no provider', () async {
      installed.readable = false;
      expect(await app.look(_asteroid), unresolved(OrbitIdentityProblem.catalogueUnavailable));
      expect(transport.asked, isEmpty);
      expect(app.notes.writeOrder, isEmpty);
    });

    test('answers with the identity already noted', () async {
      transport.body(_sbdb());
      final OrbitSolutionFound first = await app.found(_asteroid);

      installed.readable = false;
      transport.body(_sbdb(orbitId: '8'));
      final OrbitSolutionFound during = await app.found(_asteroid);
      expect(during.objectId, first.objectId);
      expect(app.notes.writeOrder, <ObjectId>[first.objectId]);
    });
  });

  group('redirects of a noted identity', () {
    late _Redirects redirects;

    Future<ObjectId> noted() async {
      redirects = _Redirects();
      await restart(<Override>[catalogueRedirectTableProvider.overrideWithValue(redirects)]);
      transport.body(_sbdb());
      return (await app.found(_asteroid)).objectId;
    }

    test('a merge answers as the survivor', () async {
      final ObjectId old = await noted();
      redirects.links[old] = MergedInto(_other(1));
      transport.body(_sbdb());
      final OrbitSolutionFound found = await app.found(_asteroid);
      expect(found.objectId, _other(1));
      await position(found.objectId, found.input);
    });

    test('a split, a retirement and a broken chain are kept apart and not fetched', () async {
      final ObjectId old = await noted();
      redirects.links[old] = SplitInto(<ObjectId>[_other(1), _other(2)]);
      final OrbitIdentityUnresolved split = await app.look(_asteroid) as OrbitIdentityUnresolved;
      expect(split.problem, OrbitIdentityProblem.split);
      expect(split.choices, <ObjectId>[_other(1), _other(2)]);
      redirects.links[old] = const Retired('source states: does not exist');
      expect(await app.look(_asteroid), unresolved(OrbitIdentityProblem.retired));
      redirects.links[old] = MergedInto(old);
      expect(await app.look(_asteroid), unresolved(OrbitIdentityProblem.unreadable));
      expect(transport.asked, hasLength(1));
    });
  });

  group('late completion', () {
    late OrbitSolutionFound kept;
    late Completer<void> gate;

    /// A kept solution and a refresh that has left and not yet answered.
    Future<Future<OrbitLookup>> refreshing({bool Function()? inputsCurrent}) async {
      transport.body(_sbdb());
      kept = await keep(_asteroid);
      clock.advance(const Duration(days: 2));
      transport
        ..body(_sbdb(orbitId: '8'))
        ..gate = gate = Completer<void>();
      final Future<OrbitLookup> pending = app.look(_asteroid, inputsCurrent: inputsCurrent);
      await asked(2);
      return pending;
    }

    test('after the 41st distinct visit writes nothing', () async {
      final Future<OrbitLookup> pending = await refreshing();
      await app.fill();
      gate.complete();
      expect((await pending as OrbitSolutionFound).retention, RetainOutcome.notOwner);
      expect(payloadOwners(), isEmpty);
    });

    test('that fails after the eviction offers no evicted bytes', () async {
      transport.body(_sbdb());
      await keep(_asteroid);
      clock.advance(const Duration(days: 2));
      transport
        ..answers.add(OrbitTransportFault.offline)
        ..gate = gate = Completer<void>();
      final Future<OrbitLookup> pending = app.look(_asteroid);
      await asked(2);
      await app.fill();
      gate.complete();
      expect(await pending, unavailable(OrbitFetchFailure.offline));
    });

    test('for an object evicted and opened again writes nothing under either owner', () async {
      final Future<OrbitLookup> pending = await refreshing();
      await app.fill();
      final OwnershipToken reopened = await app.visit(kept.objectId);
      gate.complete();
      expect((await pending as OrbitSolutionFound).retention, RetainOutcome.notOwner);
      expect(app.store.isCurrent(reopened), isTrue);
      expect(payloadOwners(), isEmpty);
    });

    test('after a merge writes nothing for the old or the survivor', () async {
      final Future<OrbitLookup> pending = await refreshing();
      await app.store.applyRedirects(IdentityRedirectResolver(_Redirects()..links[kept.objectId] = MergedInto(_other(1))));
      gate.complete();
      expect((await pending as OrbitSolutionFound).retention, RetainOutcome.notOwner);
      expect(payloadOwners(), isEmpty);
    });

    test('after the observer changed is dropped and writes nothing', () async {
      bool current = true;
      final Future<OrbitLookup> pending = await refreshing(inputsCurrent: () => current);
      current = false;
      gate.complete();
      expect(await pending, isA<OrbitLookupSuperseded>());
      transport.gate = null;
      await restart();
      transport.answers
        ..clear()
        ..add(OrbitTransportFault.offline);
      final OrbitSolutionFound held = await app.found(_asteroid);
      expect(held.orbit.solutionId, '7');
      expect(held.fetchedAt, _start);
    });

    test('a first lookup superseded while it was open notes no identity', () async {
      bool current = true;
      transport
        ..body(_sbdb())
        ..gate = gate = Completer<void>();
      final Future<OrbitLookup> pending = app.look(_asteroid, inputsCurrent: () => current);
      await asked(1);
      current = false;
      gate.complete();
      expect(await pending, isA<OrbitLookupSuperseded>());
      expect(app.notes.writeOrder, isEmpty);
    });

    test('a superseded caller does not stop a current one noting the shared answer', () async {
      bool current = true;
      transport
        ..body(_sbdb())
        ..gate = gate = Completer<void>();
      final Future<OrbitLookup> dropped = app.look(_asteroid, inputsCurrent: () => current);
      final Future<OrbitLookup> wanted = app.look(_asteroid);
      await asked(1);
      current = false;
      gate.complete();
      expect(await dropped, isA<OrbitLookupSuperseded>());
      final OrbitSolutionFound found = await wanted as OrbitSolutionFound;
      expect(app.notes.writeOrder, <ObjectId>[found.objectId]);
      expect(transport.asked, hasLength(1));
    });

    test('an older answer or a stale request cannot overwrite what is kept', () async {
      transport.body(_sbdb());
      final OrbitSolutionFound older = await keep(_asteroid);
      clock.advance(const Duration(days: 2));
      transport.body(_sbdb(orbitId: '8'));
      final OrbitSolutionFound newer = await app.found(_asteroid);
      final OwnershipToken token = app.store.tokenFor(older.objectId)!;
      expect(await app.observing.retainOrbit(token, older), RetainOutcome.inputsChanged);
      expect(await app.observing.retainOrbit(token, newer, inputsCurrent: () => false), RetainOutcome.inputsChanged);
      expect((await app.found(_asteroid)).orbit.solutionId, '8');

      final OwnershipToken stranger = await app.visit(_other(1));
      expect(await app.observing.retainOrbit(stranger, newer), RetainOutcome.invalid);
    });
  });

  group('bounds', () {
    test('only the newest 40 opened objects hold a solution', () async {
      final List<ObjectId> ids = <ObjectId>[];
      for (int i = 0; i < 41; i++) {
        final String spk = '${20000100 + i}';
        transport.body(_sbdb(spkid: spk));
        ids.add((await keep(_alias('sbdb', spk))).objectId);
      }
      expect(payloadOwners(), unorderedEquals(<String>[for (final ObjectId id in ids.skip(1)) id.value]));
      expect(app.notes.writeOrder, ids, reason: 'identity notes outlive eviction');
    });

    test('one alias binds once, and a note that cannot be written binds nothing', () async {
      final Box<String> notes = await Hive.openBox<String>('bindingNotes');
      final Set<ObjectId> protect = <ObjectId>{};
      final CatalogueIdentityNotes sut = CatalogueIdentityNotes.open(box: notes, protectedIds: () => protect, cap: 1);
      IdentityAlias alias(String id) => IdentityAlias(namespaceWire: 'norad', text: id);
      IdentityRecord record(int n, String id) => IdentityRecord.tryCreate(
          id: _other(n), family: ObjectFamily.artificialSatellite, name: 'Sat', aliases: <IdentityAlias>[alias(id)])!;

      final List<({IdentityRecord? record, NoteWriteOutcome outcome})> both = await Future.wait(
        <Future<({IdentityRecord? record, NoteWriteOutcome outcome})>>[
          sut.readOrBind(alias: alias('1'), create: () => record(1, '1')),
          sut.readOrBind(alias: alias('1'), create: () => record(2, '1')),
        ],
      );
      expect(both.map((({IdentityRecord? record, NoteWriteOutcome outcome}) r) => r.record!.id), <ObjectId>[
        _other(1),
        _other(1),
      ]);

      protect.add(_other(1));
      final ({IdentityRecord? record, NoteWriteOutcome outcome}) full =
          await sut.readOrBind(alias: alias('2'), create: () => record(3, '2'));
      expect(full.outcome, NoteWriteOutcome.overflow);
      expect(full.record, isNull);
      expect(sut.readByAlias(alias('2')), isNull);

      protect.clear();
      await notes.close();
      final ({IdentityRecord? record, NoteWriteOutcome outcome}) failed =
          await sut.readOrBind(alias: alias('2'), create: () => record(3, '2'));
      expect(failed.outcome, NoteWriteOutcome.failed);
      expect(failed.record, isNull);
    });
  });
}
