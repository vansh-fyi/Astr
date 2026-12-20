// The orbit path end to end (Phase 16, D-03, D-04, D-08, D-09): the production
// provider composition, real Hive boxes closed and reopened, and both provider
// clients over a fake transport and clock. Nothing here opens a connection and
// every provider payload is made up.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/orbit_solution_repository.dart';
import 'package:astr/features/catalog/data/services/catalogue_observing_impl.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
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
        notes = container.read(catalogueIdentityNotesProvider)!;

  final ProviderContainer container;
  final CatalogueDeviceObserving observing;
  final CatalogueRecentsStore store;
  final CatalogueIdentityNotes notes;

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
    await notes.flush();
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
}
