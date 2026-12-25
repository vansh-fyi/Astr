// What this tests: CelesTrak SATCAT discovery for satellites (docs/catalogue-spec.md
// section 5, docs/orbit-provider-contracts.md, plan 18-07): one explicit NORAD or
// SATCAT number and an explicit name search, both through the provider gate, and the
// one queue, one cadence and one durable stop they share with the orbit client; then
// the read-only reuse of the Sky Map's saved active group. Every answer is a
// synthetic fixture written from the documented SATCAT CSV columns and read through
// a fake transport, an in-memory policy record and the real gate. Nothing here
// touches the network, the disk or a real timer, and no fixture is a recorded
// CelesTrak answer.
//
// The numbers and names in the fixtures are made up (the 99999xxxx range), except
// the station's 25544, which only proves that the station keeps its own Astr ID.
//
// It proves that a SATCAT record is an identity whether or not it has elements,
// that no GP request is ever made for a candidate, that a received non-200 stops
// every CelesTrak request of the app across a restart (queued ones, the orbit
// client and the search alike) and is shown as a pause without a Retry, that the
// same status counts when the exchange is cancelled, that a catalogue number is
// asked for once in 12 hours across restarts, and that an uncleared operation sends
// nothing.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssObjectId;
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/satcat_discovery.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:flutter_test/flutter_test.dart';

const String _agent = 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)';
final OrbitProviderAccess _cleared = OrbitProviderAccess.from(sourceApproved: true, userAgent: _agent);
final DateTime _start = DateTime.utc(2026, 12, 25, 12);

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

const List<String> _columns = <String>[
  'OBJECT_NAME',
  'OBJECT_ID',
  'NORAD_CAT_ID',
  'OBJECT_TYPE',
  'OPS_STATUS_CODE',
  'OWNER',
  'LAUNCH_DATE',
  'LAUNCH_SITE',
  'DECAY_DATE',
  'PERIOD',
  'INCLINATION',
  'APOGEE',
  'PERIGEE',
  'RCS',
  'DATA_STATUS_CODE',
  'ORBIT_CENTER',
  'ORBIT_TYPE',
];

List<String> _row(String number, {String name = 'TESTSAT', String designator = '2099-001A', String decay = ''}) => <String>[
      name,
      designator,
      number,
      'PAY',
      '+',
      'TEST',
      '2099-01-01',
      'TEST',
      decay,
      '',
      '',
      '',
      '',
      '',
      '',
      'EA',
      'ORB',
    ];

String _csv(List<List<String>> rows, {List<String> header = _columns}) =>
    <String>[header.join(','), for (final List<String> row in rows) row.join(',')].map((String line) => '$line\r\n').join();

String _one(String number, {String name = 'TESTSAT', String decay = ''}) => _csv(<List<String>>[_row(number, name: name, decay: decay)]);

String _many(int count, {int from = 99990001, String prefix = 'TESTSAT'}) =>
    _csv(<List<String>>[for (int i = 0; i < count; i++) _row('${from + i}', name: '$prefix ${i + 1}')]);

const String _emptyText = 'No SATCAT records found';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

/// How many requests are open across every transport that shares the probe.
final class _Probe {
  int open = 0;
  int most = 0;

  void enter() {
    open++;
    if (open > most) most = open;
  }

  void leave() => open--;
}

/// The discovery transport, recording every request.
final class _Discovery implements IDiscoveryProviderTransport {
  _Discovery(this.probe);

  final _Probe probe;
  final List<Uri> asked = <Uri>[];

  /// Answers a request; a throw is a transport failure. Defaults to an empty 200.
  Future<OrbitHttpResponse> Function(Uri uri)? handler;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> discover(
    Uri uri, {
    required String userAgent,
    required Duration timeout,
    required int maxBytes,
    required Future<void> abortTrigger,
    void Function(int status)? onStatus,
  }) async {
    asked.add(uri);
    probe.enter();
    try {
      final Future<OrbitHttpResponse> Function(Uri)? run = handler;
      final OrbitHttpResponse answer = run == null
          ? OrbitHttpResponse(200, body: _bytes(_emptyText))
          : await Future.any<OrbitHttpResponse>(<Future<OrbitHttpResponse>>[
              run(uri),
              abortTrigger.then<OrbitHttpResponse>((_) => throw const DiscoveryCancelled()),
            ]);
      onStatus?.call(answer.status);
      return answer;
    } finally {
      probe.leave();
    }
  }
}

/// The orbit client's transport.
final class _Orbit implements IOrbitProviderTransport {
  _Orbit(this.probe);

  final _Probe probe;
  final List<Uri> asked = <Uri>[];
  final List<Object> answers = <Object>[];
  Completer<void>? gate;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri, {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    probe.enter();
    try {
      await (gate?.future ?? Future<void>.value());
      expect(answers, isNotEmpty, reason: 'unexpected orbit request $uri');
      final Object answer = answers.removeAt(0);
      if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
      return answer as OrbitHttpResponse;
    } finally {
      probe.leave();
    }
  }
}

final class _MemoryStore implements IProviderPolicyStore {
  String? value;
  bool readFails = false;
  bool writeFails = false;

  @override
  Future<String?> read() async => readFails ? throw StateError('unreadable') : value;

  @override
  Future<void> write(String next) async {
    if (writeFails) throw StateError('full');
    value = next;
  }
}

final class _Clock {
  DateTime time = _start;

  DateTime call() => time;

  void advance(Duration by) => time = time.add(by);
}

/// A local source that decides the exact identity, like the installed lookup.
final class _Local extends CatalogueLocalSource {
  @override
  String get id => 'exact_lookup';

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  bool decidesExact(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  String? get releaseKey => 'rel-1';

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) => catalogueSourceStatus(id, query, CatalogueSourceState.pending);

  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async =>
      CatalogueSearchSourceResult(
        sourceId: id,
        state: CatalogueSourceState.noMatch,
        mode: query.mode,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        release: 'rel-1',
        complete: true,
      );
}

const Set<String> _bothSatcat = <String>{'celestrak_satcat_exact', 'celestrak_satcat_name'};

/// The app's composition of the CelesTrak parts: one registry with the orbit
/// client's record behind it, the client sharing the registry, and the adapter.
/// [restart] builds them again over the same record, as after a restart.
final class _World {
  _World({this.cleared = _bothSatcat, this.recovery = CelestrakRecoveryPolicy.investigationOnly}) {
    build();
  }

  final Set<String> cleared;
  final CelestrakRecoveryPolicy recovery;
  final _Probe probe = _Probe();
  final _Clock clock = _Clock();
  final _MemoryStore store = _MemoryStore();
  late _Discovery discovery;
  late _Orbit orbit;
  late CatalogueSearchProviderRegistry registry;
  late CelestrakOrbitClient client;
  late SatcatDiscovery sut;

  void build() {
    discovery = _Discovery(probe);
    orbit = _Orbit(probe);
    registry = CatalogueSearchProviderRegistry(
      transport: discovery,
      clearance: CatalogueSearchClearance.of(cleared),
      userAgent: _agent,
      now: clock.call,
      policies: <String, ICatalogueServicePolicy>{
        kSatcatSourceId: DeferredCatalogueServicePolicy(() async => client),
      },
    );
    client = CelestrakOrbitClient(
      transport: orbit,
      access: _cleared,
      store: store,
      now: clock.call,
      recovery: recovery,
      sharedWith: registry,
    );
    sut = SatcatDiscovery(registry: registry, now: clock.call);
  }

  void restart() => build();

  /// The record as the next run would read it.
  CelestrakOrbitClient get fresh =>
      CelestrakOrbitClient(transport: orbit, access: _cleared, store: store, now: clock.call, recovery: recovery);

  void answer(String body, {int status = 200}) =>
      discovery.handler = (Uri uri) async => OrbitHttpResponse(status, body: status == 200 ? _bytes(body) : null);

  /// Answers every number asked for with its own one-row record.
  void answerEveryNumber() => discovery.handler = (Uri uri) async => OrbitHttpResponse(200, body: _bytes(_one(uri.queryParameters['CATNR']!)));
}

CatalogueSearchQuery _exact(String text) => CatalogueSearchQuery.parse(text);

CatalogueSearchQuery _named(String text) => CatalogueSearchQuery.parse(text).withFamily(ObjectFamily.artificialSatellite);

Future<CatalogueSearchSourceResult> _ask(SatcatDiscovery source, CatalogueSearchQuery query, {CatalogueCancelToken? cancel, String? cursor}) =>
    source.search(query, cancel: cancel ?? CatalogueCancelToken(), cursorToken: cursor);

CatalogueSearchRepository _repository(_World world) => CatalogueSearchRepository(
      locals: <CatalogueLocalSource>[_Local()],
      remotes: satelliteDiscoverySources(world.registry),
      remoteTimeout: const Duration(seconds: 25),
    );

Future<CatalogueSearchSnapshot> _search(CatalogueSearchRepository repository, CatalogueSearchQuery query) async {
  final CatalogueSearchSnapshot? snapshot = await repository.search(query, isCurrent: () => true);
  expect(snapshot, isNotNull);
  return snapshot!;
}

CatalogueSearchSourceResult _source(CatalogueSearchSnapshot snapshot, String id) =>
    snapshot.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == id);

void main() {
  group('the SATCAT answer', () {
    List<CelestrakCatalogueRecord> read(String body) => CelestrakParser.satcatRecords(_bytes(body));

    test('one row is one identity: number, name, designator and no decay date', () {
      final CelestrakCatalogueRecord record = read(_one('99990001', name: 'TESTSAT A')).single;
      expect(record.number.value, '99990001');
      expect(record.name, 'TESTSAT A');
      expect(record.designator, '2099-001A');
      expect(record.decayedOn, isNull);
    });

    test('a decay date is read as a UTC calendar date, and a nameless object is named by its number', () {
      final CelestrakCatalogueRecord record = read(_one('99990002', name: '', decay: '2099-05-04')).single;
      expect(record.decayedOn, DateTime.utc(2099, 5, 4));
      expect(record.name, 'NORAD 99990002');
    });

    test('the documented empty text, or a header without rows, is no records', () {
      expect(read(_emptyText), isEmpty);
      expect(read('$_emptyText\r\n'), isEmpty);
      expect(read(_csv(const <List<String>>[])), isEmpty);
    });

    test('anything it cannot read exactly refuses the whole answer', () {
      for (final String body in <String>[
        '', // nothing at all
        'No GP data found', // another service text
        _csv(<List<String>>[_row('99990001'), _row('99990001')]), // a repeated number
        _csv(<List<String>>[_row('0')]), // not a catalogue number
        _csv(<List<String>>[_row('1234567890')]), // ten digits
        _csv(<List<String>>[_row('99990001', decay: '2099-13-40')]), // a day that does not exist
        _csv(<List<String>>[_row('99990001', name: 'N' * 201)]), // a name past its bound
        _csv(<List<String>>[_row('99990001', designator: 'D' * 17)]), // a designator past its bound
        _csv(<List<String>>[<String>[..._row('99990001'), 'extra']]), // a row with more columns than the header
        _csv(<List<String>>[_row('99990001')], header: _columns.where((String c) => c != 'DECAY_DATE').toList()),
        _csv(<List<String>>[_row('99990001')], header: <String>[..._columns, 'OBJECT_NAME']), // a repeated column
        'OBJECT_NAME,OBJECT_ID\r\n"unterminated',
      ]) {
        expect(() => read(body), throwsFormatException, reason: body);
      }
    });
  });

  group('exact numbers', () {
    late _World world;

    setUp(() => world = _World());

    test('NORAD and SATCAT send CATNR and FORMAT and nothing else, to the registered path', () async {
      world.answer(_one('99990001'));
      await _ask(world.sut, _exact('NORAD 99990001'));
      world.clock.advance(const Duration(hours: 13));
      await _ask(world.sut, _exact('SATCAT 99990001'));
      expect(world.discovery.asked, hasLength(2));
      for (final Uri uri in world.discovery.asked) {
        expect(uri.toString(), 'https://celestrak.org/satcat/records.php?CATNR=99990001&FORMAT=CSV');
      }
      expect(world.orbit.asked, isEmpty, reason: 'no GP request for an identity');
    });

    test('the one record is an exact row with its identity, whether or not the object has elements', () async {
      world.answer(_one('99990001', name: 'TESTSAT A'));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990001'));
      expect(result.state, CatalogueSourceState.match);
      expect(result.namespace, AliasNamespace.norad);
      expect(result.complete, isFalse, reason: 'no release or scope is claimed');
      expect(result.release, isNull);
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.kind, CatalogueMatchKind.exact);
      expect(row.displayName, 'TESTSAT A');
      expect(row.family, ObjectFamily.artificialSatellite);
      expect(row.identityKey, 'norad:99990001');
      expect(row.matchedText, 'NORAD 99990001');
      expect(row.provenance, 'CelesTrak SATCAT');
      expect(world.orbit.asked, isEmpty);
    });

    test('a decayed object keeps its identity and says so; it is not a miss', () async {
      world.answer(_one('99990002', name: 'OLDSAT', decay: '2099-05-04'));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('SATCAT 99990002'));
      expect(result.state, CatalogueSourceState.match);
      expect(result.namespace, AliasNamespace.satcat);
      expect(result.candidates.single.displayName, 'OLDSAT');
      expect(result.candidates.single.provenance, 'CelesTrak SATCAT, decayed 2099-05-04');
    });

    test('the station keeps its own Astr ID and merges with the known identity', () async {
      world.answer(_one('25544', name: 'ISS (ZARYA)'));
      final CatalogueSearchCandidate row = (await _ask(world.sut, _exact('NORAD 25544'))).candidates.single;
      expect(row.identityKey, kIssObjectId);
      expect(row.id!.value, kIssObjectId);
    });

    test('the documented empty text is an empty answer with no release, so never a confirmed miss', () async {
      world.answer(_emptyText);
      final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990003'));
      expect(result.state, CatalogueSourceState.noMatch);
      expect(result.release, isNull);
      expect(result.complete, isFalse);
      expect(result.isConfirmedMissFor(_exact('NORAD 99990003')), isFalse);
    });

    test('another number, several rows or an unreadable answer is invalid, never a candidate or a miss', () async {
      for (final String body in <String>[
        _one('99990009'),
        _csv(<List<String>>[_row('99990004'), _row('99990005')]),
        'garbage',
        '<html>',
      ]) {
        world = _World()..answer(body);
        final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990004'));
        expect(result.state, CatalogueSourceState.invalidResponse, reason: body);
        expect(result.reason, FailureReason.malformedResponse);
        expect(result.candidates, isEmpty);
      }
    });

    test('a bare number, a name and a cursor are never sent as an exact request', () async {
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _exact('99990001'))).state, CatalogueSourceState.unsupported);
      expect((await _ask(world.sut, _exact('NORAD 99990001'), cursor: 'next')).state, CatalogueSourceState.unsupported);
      expect(world.sut.handles(_exact('99990001')), isFalse);
      expect(world.sut.handles(_exact('starlink')), isFalse, reason: 'a name needs the family choice');
      expect(world.sut.handles(_exact('NORAD 99990001')), isTrue);
      expect(world.sut.handles(_exact('NORAD 0')), isFalse, reason: 'out of range');
      expect(world.discovery.asked, isEmpty);
    });

    test('an explicit number yields to a local exact answer; a name never does', () {
      expect(world.sut.yieldsToLocalExact(_exact('NORAD 25544')), isTrue);
      expect(world.sut.yieldsToLocalExact(_named('iss')), isFalse);
    });

    test('a local exact answer keeps the network quiet in the repository', () async {
      final CatalogueSearchRepository repository = CatalogueSearchRepository(
        locals: <CatalogueLocalSource>[_LocalHit()],
        remotes: satelliteDiscoverySources(world.registry),
      );
      await _search(repository, _exact('NORAD 25544'));
      expect(world.discovery.asked, isEmpty);
    });

    test('an uncleared operation sends nothing and reads as visibly unavailable, never a miss', () async {
      world = _World(cleared: const <String>{});
      final CatalogueSearchSnapshot snapshot = await _search(_repository(world), _exact('NORAD 99990001'));
      final CatalogueSearchSourceResult shown = _source(snapshot, kSatcatSourceId);
      expect((shown.state, shown.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(world.discovery.asked, isEmpty);
      // Clearing the exact operation clears no name search.
      world = _World(cleared: const <String>{'celestrak_satcat_exact'});
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _named('testsat'))).reason, FailureReason.denied);
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.match);
    });
  });

  group('name search among satellites', () {
    late _World world;

    setUp(() => world = _World());

    test('sends NAME, FORMAT and MAX and nothing else, only once the family is chosen', () async {
      world.answer(_many(3));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _named('  testsat   one '));
      expect(world.discovery.asked.single.toString(), 'https://celestrak.org/satcat/records.php?NAME=testsat+one&FORMAT=CSV&MAX=50');
      expect(result.state, CatalogueSourceState.match);
      expect(world.sut.handles(_exact('testsat')), isFalse);
      expect(world.sut.handles(_named('testsat')), isTrue);
      expect(world.sut.handles(CatalogueSearchQuery.parse('testsat').withFamily(ObjectFamily.smallBody)), isFalse);
    });

    test('rows are separate candidates, never exact, in the provider order, and ask for no GP set', () async {
      world.answer(_csv(<List<String>>[
        _row('99990011', name: 'TESTSAT B', decay: '2099-01-02'),
        _row('99990010', name: 'TESTSAT A'),
      ]));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _named('testsat'));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.displayName), <String>['TESTSAT B', 'TESTSAT A']);
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.kind), everyElement(CatalogueMatchKind.prefix));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.identityKey), <String>['norad:99990011', 'norad:99990010']);
      expect(result.candidates.first.provenance, 'CelesTrak SATCAT, decayed 2099-01-02');
      expect(result.truncated, isFalse);
      expect(result.cursor, isNull);
      expect(world.discovery.asked, hasLength(1), reason: 'one request, none per row');
      expect(world.orbit.asked, isEmpty, reason: 'no GP request for a candidate');
    });

    test('the list is cut at the search bound even when the provider ignores MAX, and marked truncated', () async {
      world.answer(_many(57));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _named('testsat'));
      expect(result.candidates, hasLength(kSatcatMaxRows));
      expect(result.truncated, isTrue);
      expect(result.candidates.last.identityKey, 'norad:${99990001 + kSatcatMaxRows - 1}');
    });

    test('a list that fills the bound is truncated, one under it is not', () async {
      world.answer(_many(kSatcatMaxRows));
      expect((await _ask(world.sut, _named('testsat'))).truncated, isTrue);
      world = _World()..answer(_many(kSatcatMaxRows - 1));
      expect((await _ask(world.sut, _named('testsat'))).truncated, isFalse);
    });

    test('an empty answer is no release and never a confirmed miss', () async {
      world.answer(_emptyText);
      final CatalogueSearchSourceResult result = await _ask(world.sut, _named('nothing'));
      expect((result.state, result.release, result.complete), (CatalogueSourceState.noMatch, null, false));
    });

    test('a repeated number or an unreadable answer is invalid', () async {
      world.answer(_csv(<List<String>>[_row('99990001'), _row('99990001')]));
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.invalidResponse);
      world = _World()..answer('garbage');
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.invalidResponse);
    });

    test('a name under two or over 64 characters, and a cursor, send nothing', () async {
      world.answer(_many(1));
      expect((await _ask(world.sut, _named('t'))).state, CatalogueSourceState.unsupported);
      expect((await _ask(world.sut, _named('t' * 65))).state, CatalogueSourceState.unsupported);
      expect((await _ask(world.sut, _named('testsat'), cursor: 'next')).state, CatalogueSourceState.unsupported);
      expect(world.discovery.asked, isEmpty);
      expect((await _ask(world.sut, _named('t' * 64))).state, CatalogueSourceState.match);
    });

    test('an oversize answer asks for a refinement and reads no part of it', () async {
      world.discovery.handler = (Uri uri) async => throw const OrbitTransportException(OrbitTransportFault.tooLarge);
      final CatalogueSearchSourceResult result = await _ask(world.sut, _named('testsat'));
      expect((result.state, result.truncated), (CatalogueSourceState.unsupported, true));
      expect(result.candidates, isEmpty);
    });

    test('the same name inside 12 hours is repeated without a request, and again after', () async {
      world.answer(_many(2));
      final CatalogueSearchSourceResult first = await _ask(world.sut, _named('testsat'));
      world.clock.advance(const Duration(hours: 11));
      final CatalogueSearchSourceResult second = await _ask(world.sut, _named('TESTSAT'));
      expect(world.discovery.asked, hasLength(1));
      expect(second.candidates, first.candidates);
      expect(second.bytes, 0, reason: 'nothing was transferred');
      world.clock.advance(const Duration(hours: 2));
      await _ask(world.sut, _named('testsat'));
      expect(world.discovery.asked, hasLength(2));
    });
  });

  group('one stop, one queue and one cadence with the orbit client', () {
    late _World world;

    setUp(() => world = _World());

    test('any status but 200 stops the search, shown as a pause with no Retry, and is written down', () async {
      for (final int status in <int>[204, 301, 403, 404, 429, 500, 503]) {
        world = _World();
        world.answer('', status: status);
        final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990001'));
        expect((result.state, result.reason), (CatalogueSourceState.rateLimited, FailureReason.rateLimited), reason: '$status');
        expect(catalogueSourceRetryable(result), isFalse, reason: 'no Retry for a pause: $status');
        final CelestrakStop stop = (await world.fresh.currentStop())!;
        expect(stop.status, status);
        expect(stop.dataset, CelestrakDataset.satcat);
        expect(stop.retryFrom, isNull, reason: 'nothing resumes by itself');
        expect(stop.app, isNull);
        // Everything after it is refused without a request, by name and by number.
        final CatalogueSearchSourceResult next = await _ask(world.sut, _named('testsat'));
        expect(next.state, CatalogueSourceState.rateLimited, reason: '$status');
        expect(world.discovery.asked, hasLength(1), reason: '$status');
      }
    });

    test('the stop survives a restart and holds for the search, the orbit client and the map alike', () async {
      world.answer('', status: 503);
      await _ask(world.sut, _exact('NORAD 99990001'));
      world.clock.advance(const Duration(days: 30));
      world.restart();
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.rateLimited);
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.rateLimited);
      expect(await world.client.fetch(NoradCatalogNumber.tryParse('99990001')!), isA<OrbitNotFetched>().having(
          (OrbitNotFetched r) => r.failure, 'failure', OrbitFetchFailure.providerStopped));
      expect((await world.client.activeGroup()).failure!.failure, OrbitFetchFailure.providerStopped);
      expect(world.discovery.asked, isEmpty);
      expect(world.orbit.asked, isEmpty);
      // The restarted gate learned the stop and says so before any exchange.
      expect(world.registry.stoppedStatusOf(kSatcatSourceId), 503);
    });

    test('a stop made by an element request stops the search, queued exchanges included', () async {
      world.orbit
        ..gate = Completer<void>()
        ..answers.add(const OrbitHttpResponse(503));
      world.answer(_one('99990001'));
      final Future<OrbitFetchResult> element = world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      await pumpEventQueue();
      final Future<CatalogueSearchSourceResult> queued = _ask(world.sut, _exact('NORAD 99990001'));
      final Future<CatalogueSearchSourceResult> queuedName = _ask(world.sut, _named('testsat'));
      await pumpEventQueue();
      expect(world.discovery.asked, isEmpty, reason: 'waiting behind the open element request');
      world.orbit.gate!.complete();
      expect((await element as OrbitNotFetched).httpStatus, 503);
      expect(world.registry.stoppedStatusOf(kSatcatSourceId), 503, reason: 'the gate learns the stop from the element client');
      expect((await queued).state, CatalogueSourceState.rateLimited);
      expect((await queuedName).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, isEmpty);
    });

    test('a stop made by a search stops the element request that was queued behind it', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      world.discovery.handler = (Uri uri) => gate.future;
      final Future<CatalogueSearchSourceResult> search = _ask(world.sut, _exact('NORAD 99990001'));
      await pumpEventQueue();
      final Future<OrbitFetchResult> element = world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      await pumpEventQueue();
      gate.complete(const OrbitHttpResponse(500));
      expect((await search).state, CatalogueSourceState.rateLimited);
      expect((await element as OrbitNotFetched).failure, OrbitFetchFailure.providerStopped);
      expect(world.orbit.asked, isEmpty);
    });

    test('a status seen before a cancel still stops the service', () async {
      final CatalogueCancelToken cancel = CatalogueCancelToken();
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      world.discovery.handler = (Uri uri) => gate.future;
      final Future<CatalogueSearchSourceResult> search = _ask(world.sut, _exact('NORAD 99990001'), cancel: cancel);
      await pumpEventQueue();
      cancel.cancel();
      await search;
      expect(world.registry.stoppedStatusOf(kSatcatSourceId), isNull, reason: 'cancelled before any status');

      // The transport saw 503 and the exchange was then cancelled: the status still counts, durably.
      world = _World();
      final CatalogueCancelToken second = CatalogueCancelToken();
      world.discovery.handler = (Uri uri) async => throw const DiscoveryCancelled(observedStatus: 503);
      world.sut.search(_exact('NORAD 99990001'), cancel: second);
      await pumpEventQueue();
      expect((await world.fresh.currentStop())!.status, 503);
      expect(world.registry.stoppedStatusOf(kSatcatSourceId), 503);
    });

    test('a request cancelled while queued is never sent and counts for nothing', () async {
      final CatalogueCancelToken cancel = CatalogueCancelToken();
      world.orbit
        ..gate = Completer<void>()
        ..answers.add(OrbitHttpResponse(200, body: _bytes(_csv(<List<String>>[]))));
      final Future<OrbitFetchResult> element = world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      await pumpEventQueue();
      final Future<CatalogueSearchSourceResult> queued = _ask(world.sut, _exact('NORAD 99990001'), cancel: cancel);
      await pumpEventQueue();
      cancel.cancel();
      world.orbit.gate!.complete();
      await queued;
      await element;
      expect(world.discovery.asked, isEmpty);
      expect(await world.fresh.currentStop(), isNull);
    });

    test('a record that cannot be read or written sends nothing, and is unavailable, not a miss', () async {
      world.store.readFails = true;
      world.answer(_one('99990001'));
      CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990001'));
      expect((result.state, result.reason), (CatalogueSourceState.unavailable, FailureReason.providerUnavailable));
      expect(world.discovery.asked, isEmpty);

      world = _World();
      world.store.writeFails = true;
      world.answer(_one('99990001'));
      result = await _ask(world.sut, _exact('NORAD 99990001'));
      expect(result.state, CatalogueSourceState.unavailable);
      expect(world.discovery.asked, isEmpty, reason: 'a request that cannot be counted does not leave');
    });

    test('a stop that cannot be written is held in memory and written at the next call that can', () async {
      world.store.writeFails = true;
      world.discovery.handler = (Uri uri) async => const OrbitHttpResponse(503);
      // The request could not be counted, so nothing left; use a name search, which counts nothing.
      await _ask(world.sut, _named('testsat'));
      expect(world.discovery.asked, hasLength(1));
      expect((await world.client.currentStop())!.status, 503);
      world.store.writeFails = false;
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, hasLength(1));
      // The element client's next call writes it, as for any stop it could not write.
      expect(await world.client.fetch(NoradCatalogNumber.tryParse('99990001')!), isA<OrbitNotFetched>());
      expect((await world.fresh.currentStop())!.status, 503, reason: 'written by the next call that can');
      expect(world.orbit.asked, isEmpty);
    });

    test('the automatic recovery of the test policy is never taken by discovery', () async {
      world = _World(recovery: CelestrakRecoveryPolicy.automatic);
      world.answer('', status: 503);
      await _ask(world.sut, _named('testsat'));
      world.clock.advance(const Duration(days: 3));
      world.restart();
      world.answer(_many(1));
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, isEmpty, reason: 'the attempt belongs to an element request');
    });

    test('a catalogue number is asked for once in 12 hours, across a restart, shared with the element client', () async {
      world.answerEveryNumber();
      await _ask(world.sut, _exact('NORAD 99990001'));
      expect(world.discovery.asked, hasLength(1));
      // Inside the interval the answer is repeated from memory.
      world.clock.advance(const Duration(hours: 11));
      expect((await _ask(world.sut, _exact('SATCAT 99990001'))).state, CatalogueSourceState.match);
      expect(world.discovery.asked, hasLength(1));
      // After a restart there is no answer to repeat: the record says wait, and nothing leaves.
      world.restart();
      world.answerEveryNumber();
      final CatalogueSearchSourceResult waiting = await _ask(world.sut, _exact('NORAD 99990001'));
      expect((waiting.state, waiting.reason), (CatalogueSourceState.rateLimited, FailureReason.rateLimited));
      expect(world.discovery.asked, isEmpty);
      // Another number is its own interval.
      expect((await _ask(world.sut, _exact('NORAD 99990002'))).state, CatalogueSourceState.match);
      expect(world.discovery.asked, hasLength(1));
      // 12 hours after the request it may be asked again.
      world.clock.advance(const Duration(hours: 1, minutes: 1));
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.match);
      expect(world.discovery.asked, hasLength(2));
    });

    test('a number the element client asked the catalogue for inside the interval is not asked again', () async {
      world.orbit
        ..answers.add(OrbitHttpResponse(200, body: _bytes(CelestrakParser.noGpData)))
        ..answers.add(OrbitHttpResponse(200, body: _bytes(_one('99990001', decay: '2099-01-01'))));
      await world.client.fetch(NoradCatalogNumber.tryParse('99990001')!);
      expect(world.orbit.asked.map((Uri u) => u.path), <String>['/NORAD/elements/gp.php', '/satcat/records.php']);
      world.restart();
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, isEmpty);
    });

    test('a number a search asked for is not asked again by the element client inside the interval', () async {
      world.answer(_one('99990001'));
      await _ask(world.sut, _exact('NORAD 99990001'));
      world.orbit.answers.add(OrbitHttpResponse(200, body: _bytes(CelestrakParser.noGpData)));
      final OrbitFetchResult result = await world.client.fetch(NoradCatalogNumber.tryParse('99990001')!);
      // The element query is its own interval and went out; the catalogue detail is not asked twice.
      expect(world.orbit.asked.map((Uri u) => u.path), <String>['/NORAD/elements/gp.php']);
      expect((result as OrbitNotFetched).failure, OrbitFetchFailure.noCurrentElements);
    });

    test('offline before any answer is not counted; a timeout is, and both wait for everyone', () async {
      world.discovery.handler = (Uri uri) async => throw const OrbitTransportException(OrbitTransportFault.offline);
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).reason, FailureReason.offline);
      // Not counted: another request may leave as soon as the wait ends.
      world.clock.advance(const Duration(seconds: 6));
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.match);

      world = _World();
      world.discovery.handler = (Uri uri) async => throw const OrbitTransportException(OrbitTransportFault.timeout);
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.timeout);
      // A timeout may have reached the server, so it counts, and the wait holds the element client back too.
      world.clock.advance(const Duration(seconds: 6));
      world.answer(_one('99990001'));
      expect((await _ask(world.sut, _exact('NORAD 99990001'))).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, hasLength(1));
    });

    test('a wait the search started holds the element client back, and the reverse', () async {
      world.discovery.handler = (Uri uri) async => throw const OrbitTransportException(OrbitTransportFault.interrupted);
      await _ask(world.sut, _named('testsat'));
      final OrbitFetchResult held = await world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      expect((held as OrbitNotFetched).failure, OrbitFetchFailure.backingOff);
      expect(world.orbit.asked, isEmpty);
      expect(world.registry.availabilityOf(CatalogueSearchProviderRegistry.celestrakSatcatName), CatalogueSearchAvailability.backingOff);

      world = _World();
      world.orbit.answers.add(OrbitTransportFault.timeout);
      await world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      // The gate sees the client's wait before any exchange, not only through the record.
      expect(world.registry.availabilityOf(CatalogueSearchProviderRegistry.celestrakSatcatName), CatalogueSearchAvailability.backingOff);
      world.answer(_many(1));
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.rateLimited);
      expect(world.discovery.asked, isEmpty);
      world.clock.advance(const Duration(seconds: 6));
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.match);
    });

    test('one CelesTrak request is open at a time, whoever asked', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      world.discovery.handler = (Uri uri) => gate.future;
      world.orbit.answers.add(OrbitHttpResponse(200, body: _bytes(_csv(<List<String>>[]))));
      final Future<CatalogueSearchSourceResult> search = _ask(world.sut, _named('testsat'));
      await pumpEventQueue();
      final Future<OrbitFetchResult> element = world.client.fetch(NoradCatalogNumber.tryParse('99990002')!);
      final Future<CelestrakResponse> group = world.client.activeGroup();
      await pumpEventQueue();
      expect(world.orbit.asked, isEmpty, reason: 'the element request waits for the search');
      gate.complete(OrbitHttpResponse(200, body: _bytes(_many(1))));
      await search;
      world.orbit.answers.add(OrbitHttpResponse(200, body: _bytes(_one('99990002'))));
      await element;
      world.orbit.answers.add(OrbitHttpResponse(200, body: _bytes(_one('99990003'))));
      await group;
      expect(world.probe.most, 1);
    });

    test('a written finding lifts the stop for the search too', () async {
      world.answer('', status: 503);
      await _ask(world.sut, _named('testsat'));
      world.clock.advance(const Duration(minutes: 16));
      expect(await world.client.resumeAfterInvestigation('CelesTrak confirmed the outage'), isTrue);
      world.answer(_many(1));
      expect((await _ask(world.sut, _named('testsat'))).state, CatalogueSourceState.match);
    });

    test('the text of a failure holds no query, address or payload', () async {
      world.answer(_one('99990001'));
      final CatalogueSearchSourceResult result = await _ask(world.sut, _exact('NORAD 99990001'));
      expect(result.toString(), isNot(contains('celestrak.org')));
      world.discovery.handler = (Uri uri) async => throw StateError('https://celestrak.org/satcat/records.php?NAME=secret');
      world.clock.advance(const Duration(days: 2));
      final CatalogueSearchSourceResult failed = await _ask(world.sut, _named('secret'));
      expect(failed.state, CatalogueSourceState.unavailable);
      expect(failed.toString(), isNot(contains('celestrak.org')));
      expect(failed.toString(), isNot(contains('records.php')));
    });
  });

  group('the repository with the SATCAT group', () {
    test('an explicit number is unresolved while pending and resolved by the record', () async {
      final _World world = _World()..answer(_one('99990001', name: 'TESTSAT A'));
      final CatalogueSearchRepository repository = _repository(world);
      final CatalogueSearchQuery query = _exact('NORAD 99990001');
      expect(repository.project(query).exactState, CatalogueExactState.unresolved);
      final CatalogueSearchSnapshot snapshot = await _search(repository, query);
      expect(snapshot.exactState, CatalogueExactState.resolved);
      expect(snapshot.rows.single.displayName, 'TESTSAT A');
      expect(snapshot.rows.single.family, ObjectFamily.artificialSatellite);
    });

    test('an empty answer leaves the identity unresolved, so no digit change is ever suggested', () async {
      final _World world = _World()..answer(_emptyText);
      final CatalogueSearchSnapshot snapshot = await _search(_repository(world), _exact('NORAD 99990001'));
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.isConfirmedMiss, isFalse);
    });

    test('a name reaches SATCAT only after the person chose Satellites', () async {
      final _World world = _World()..answer(_many(2));
      final CatalogueSearchRepository repository = _repository(world);
      await _search(repository, CatalogueSearchQuery.parse('testsat'));
      expect(world.discovery.asked, isEmpty);
      final CatalogueSearchSnapshot snapshot = await _search(repository, _named('testsat'));
      expect(snapshot.rows, hasLength(2));
      expect(world.discovery.asked, hasLength(1));
    });
  });
}

/// A local source that already holds the exact number.
final class _LocalHit extends _Local {
  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async =>
      CatalogueSearchSourceResult(
        sourceId: id,
        state: CatalogueSourceState.match,
        mode: query.mode,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        release: 'rel-1',
        complete: true,
        candidates: <CatalogueSearchCandidate>[
          CatalogueSearchCandidate(
            identityKey: kIssObjectId,
            displayName: 'International Space Station',
            family: ObjectFamily.artificialSatellite,
            kind: CatalogueMatchKind.exact,
            sourceId: id,
          ),
        ],
      );
}
