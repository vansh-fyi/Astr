// What this tests: JPL SBDB discovery for Small bodies (docs/catalogue-spec.md
// section 5, docs/orbit-provider-contracts.md, plan 18-06): one exact designation
// and an explicit name search, both through the provider gate, and the one queue
// and wait record they share with the orbit client. Every answer is a synthetic
// fixture written from the documented JSON of SBDB API 1.3 and read through a
// fake transport and the real gate. Nothing here touches the network, the disk
// or a real timer, and no fixture is a recorded JPL answer.
//
// The designations in the fixtures are grammar vectors. A fixture row for
// `C/2025 R3` carries the designation and a made-up name only: whether that comet
// exists at JPL, and what a real PANSTARRS search returns, are owner-gated live
// checks that this file does not make and does not claim.
//
// It proves that a recognised designation is sent in JPL's own syntax and only
// confirms the object whose designation was sent, that a list stays a list of
// separate candidates and starts no request per row, that one tapped candidate
// is followed with one request, that nothing the person can type reaches JPL
// unvalidated or unbounded, that an uncleared operation sends nothing, and that
// discovery and the orbit client are one client of JPL.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/repositories/catalogue_name_hold.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_discovery.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_orbit_client.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const String _agent = 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

const Map<String, String> _signature = <String, String>{
  'version': '1.3',
  'source': 'NASA/JPL Small-Body Database (SBDB) API',
};

/// A single-object answer: the identity block, an orbit block this adapter never reads
/// and physical parameters that must never become a magnitude.
String _object({
  required String spkid,
  required String des,
  required String fullname,
  required String kind,
  String? prefix,
}) =>
    jsonEncode(<String, Object?>{
      'signature': _signature,
      'object': <String, Object?>{
        'spkid': spkid,
        'des': des,
        'fullname': fullname,
        'kind': kind,
        if (prefix != null) 'prefix': prefix,
        'orbit_id': '1',
      },
      'orbit': <String, Object?>{'orbit_id': '1', 'epoch': '2461000.5'},
      'phys_par': <Object?>[
        <String, Object?>{'name': 'H', 'value': '11.2'},
        <String, Object?>{'name': 'M1', 'value': '8.0'},
      ],
    });

String _list(List<(String, String)> entries, {Map<String, Object?> extra = const <String, Object?>{}}) => jsonEncode(<String, Object?>{
      'signature': _signature,
      'code': 300,
      'message': 'specified query matched more than one object',
      'list': <Object?>[
        for (final (String pdes, String name) in entries) <String, Object?>{'pdes': pdes, 'name': name, ...extra},
      ],
    });

String _notFound() => jsonEncode(<String, Object?>{'signature': _signature, 'message': 'specified object was not found'});

// Made-up objects. The spk ids are not JPL's.
String _asteroid({String des = '90001', String name = '90001 Synthetic (2099 AA)'}) =>
    _object(spkid: '9000001', des: des, fullname: name, kind: 'an');

String _unnumberedComet({String des = '2025 R3', String name = 'C/2025 R3 (synthetic)'}) =>
    _object(spkid: '9000002', des: des, fullname: name, kind: 'cu', prefix: 'C');

String _fragment({String des = '73P-B', String name = '73P-B/Synthetic fragment'}) =>
    _object(spkid: '9000003', des: des, fullname: name, kind: 'cn');

final List<(String, String)> _panstarrs = <(String, String)>[
  ('C/2099 A1', 'C/2099 A1 (PANSTARRS synthetic)'),
  ('C/2099 B2', 'C/2099 B2 (PANSTARRS synthetic)'),
  ('P/2098 C3', 'P/2098 C3 (PANSTARRS synthetic)'),
];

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

/// A discovery transport answering from a handler, recording every request.
final class _Transport implements IDiscoveryProviderTransport {
  _Transport([_Probe? probe]) : probe = probe ?? _Probe();

  final _Probe probe;
  final List<Uri> asked = <Uri>[];
  final List<int> limits = <int>[];

  /// How many exchanges were aborted while their handler was still pending.
  int aborted = 0;

  /// Answers a request; a throw is a transport failure.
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
    void Function(int status, [Duration? retryAfter])? onStatus,
  }) async {
    asked.add(uri);
    limits.add(maxBytes);
    probe.enter();
    bool settled = false;
    try {
      final Future<OrbitHttpResponse> Function(Uri)? run = handler;
      if (run == null) return OrbitHttpResponse(200, body: _bytes(_notFound()));
      final OrbitHttpResponse answer = await Future.any<OrbitHttpResponse>(<Future<OrbitHttpResponse>>[
        run(uri),
        abortTrigger.then<OrbitHttpResponse>((_) {
          if (!settled) aborted++;
          throw const DiscoveryCancelled();
        }),
      ]);
      onStatus?.call(answer.status);
      return answer;
    } finally {
      settled = true;
      probe.leave();
    }
  }
}

/// The orbit client's transport, recording what it is asked.
final class _OrbitTransport implements IOrbitProviderTransport {
  _OrbitTransport([_Probe? probe]) : probe = probe ?? _Probe();

  final _Probe probe;
  final List<Uri> asked = <Uri>[];
  Future<OrbitHttpResponse> Function(Uri uri)? handler;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri, {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    probe.enter();
    try {
      final Future<OrbitHttpResponse> Function(Uri)? run = handler;
      return run == null ? OrbitHttpResponse(200, body: _bytes('{}')) : await run(uri);
    } finally {
      probe.leave();
    }
  }
}

OrbitHttpResponse _ok(String body) => OrbitHttpResponse(200, body: _bytes(body));

OrbitHttpResponse _listed(String body) => OrbitHttpResponse(300, body: _bytes(body));

/// A local source that decides the exact identity, like the installed lookup.
final class _Local extends CatalogueLocalSource {
  _Local({this.hit = false});

  final bool hit;

  @override
  String get id => 'exact_lookup';

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  bool decidesExact(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  String? get releaseKey => 'rel-1';

  CatalogueSearchSourceResult _answer(CatalogueSearchQuery query, {required bool done}) {
    if (!query.isExplicitDesignation) return catalogueSourceStatus(id, query, CatalogueSourceState.noMatch);
    if (!done) return catalogueSourceStatus(id, query, CatalogueSourceState.pending);
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: hit ? CatalogueSourceState.match : CatalogueSourceState.noMatch,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: 'rel-1',
      complete: true,
      candidates: hit
          ? <CatalogueSearchCandidate>[
              CatalogueSearchCandidate(
                identityKey: 'LOCALID000001',
                displayName: 'Local object',
                family: ObjectFamily.smallBody,
                kind: CatalogueMatchKind.exact,
                sourceId: id,
              ),
            ]
          : const <CatalogueSearchCandidate>[],
    );
  }

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) => _answer(query, done: false);

  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async =>
      _answer(query, done: true);
}

const Set<String> _bothJpl = <String>{'jpl_sbdb_exact', 'jpl_sbdb_name'};

CatalogueSearchProviderRegistry _registry(
  IDiscoveryProviderTransport transport, {
  Iterable<String> cleared = _bothJpl,
  DateTime Function()? now,
}) =>
    CatalogueSearchProviderRegistry(
      transport: transport,
      clearance: CatalogueSearchClearance.of(cleared),
      userAgent: _agent,
      now: now,
    );

CatalogueSearchRepository _repository(
  CatalogueSearchProviderRegistry registry, {
  _Local? local,
  Duration remoteTimeout = const Duration(seconds: 25),
}) =>
    CatalogueSearchRepository(
      locals: <CatalogueLocalSource>[local ?? _Local()],
      remotes: smallBodyDiscoverySources(registry),
      remoteTimeout: remoteTimeout,
    );

Future<CatalogueSearchSnapshot> _search(CatalogueSearchRepository repository, CatalogueSearchQuery query) async {
  final CatalogueSearchSnapshot? snapshot = await repository.search(query, isCurrent: () => true);
  expect(snapshot, isNotNull);
  return snapshot!;
}

CatalogueSearchSourceResult _source(CatalogueSearchSnapshot snapshot, String id) =>
    snapshot.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == id);

CatalogueSearchQuery _exact(String text) => CatalogueSearchQuery.parse(text);

CatalogueSearchQuery _named(String text) => CatalogueSearchQuery.parse(text).withFamily(ObjectFamily.smallBody);

Future<CatalogueSearchSourceResult> _ask(SbdbDiscovery source, CatalogueSearchQuery query, {CatalogueCancelToken? cancel, String? cursor}) =>
    source.search(query, cancel: cancel ?? CatalogueCancelToken(), cursorToken: cursor);

void main() {
  group('the SBDB answer', () {
    SbdbEnvelope read(String body, {int status = 200}) => parseSbdbDiscovery(_bytes(body), status: status);

    test('one asteroid: its SPK id, primary designation and full name, and nothing of the orbit', () {
      final SbdbEnvelope envelope = read(_asteroid());
      expect(envelope.kind, SbdbEnvelopeKind.object);
      expect(envelope.object!.spkId, '9000001');
      expect(envelope.object!.designation, '90001');
      expect(envelope.object!.fullName, '90001 Synthetic (2099 AA)');
    });

    test('an unnumbered comet gets the letter JPL leaves off its designation', () {
      expect(read(_unnumberedComet()).object!.designation, 'C/2025 R3');
      // A numbered comet and a fragment keep their own designation.
      expect(read(_fragment()).object!.designation, '73P-B');
    });

    test('a list keeps JPL designation and full name for each entry, in order, and ignores other fields', () {
      final SbdbEnvelope envelope = read(_list(_panstarrs, extra: <String, Object?>{'q': '1.2', 'class': 'COM'}), status: 300);
      expect(envelope.kind, SbdbEnvelopeKind.list);
      expect(envelope.entries.map((SbdbListEntry e) => e.designation), <String>['C/2099 A1', 'C/2099 B2', 'P/2098 C3']);
      expect(envelope.entries.first.name, 'C/2099 A1 (PANSTARRS synthetic)');
    });

    test('a list is read at status 200 as well, as the NEO form answers', () {
      expect(read(_list(_panstarrs)).kind, SbdbEnvelopeKind.list);
    });

    test('the live "not found" reply has no signature block and is still an empty answer', () {
      // Captured from ssd-api.jpl.nasa.gov for a misspelt name, 2026-12-27.
      final String live = jsonEncode(<String, Object?>{
        'message': 'specified object was not found',
        'code': '200',
        'moreInfo': 'https://ssd-api.jpl.nasa.gov/doc/sbdb.html',
      });
      expect(read(live).kind, SbdbEnvelopeKind.notFound);
      // Any other bare document is still unreadable, never an empty answer.
      expect(read(jsonEncode(<String, Object?>{'message': 'specified object was not found'})).kind, SbdbEnvelopeKind.malformed);
    });

    test('"specified object was not found" is an empty answer', () {
      expect(read(_notFound()).kind, SbdbEnvelopeKind.notFound);
    });

    test('HTTP 200 carrying another message or an error code is a service error, never an empty answer', () {
      expect(read(jsonEncode(<String, Object?>{'signature': _signature, 'message': 'database is not available'})).kind,
          SbdbEnvelopeKind.serviceError);
      expect(read(jsonEncode(<String, Object?>{'signature': _signature, 'code': '500'})).kind, SbdbEnvelopeKind.serviceError);
      expect(read(jsonEncode(<String, Object?>{'signature': _signature, 'error': 'busy'})).kind, SbdbEnvelopeKind.serviceError);
      // The not-found text beside an orbit is not the not-found answer.
      expect(
          read(jsonEncode(<String, Object?>{'signature': _signature, 'message': 'specified object was not found', 'orbit': <String, Object?>{}}))
              .kind,
          SbdbEnvelopeKind.serviceError);
    });

    test('another version or source, non-JSON and an unknown shape are malformed', () {
      expect(read(jsonEncode(<String, Object?>{'signature': <String, String>{..._signature, 'version': '1.4'}, 'message': _notFound()})).kind,
          SbdbEnvelopeKind.malformed);
      expect(read(jsonEncode(<String, Object?>{'signature': <String, String>{..._signature, 'source': 'elsewhere'}, 'list': <Object?>[]})).kind,
          SbdbEnvelopeKind.malformed);
      expect(read(jsonEncode(<String, Object?>{'message': 'specified object was not found'})).kind, SbdbEnvelopeKind.malformed);
      expect(read('not json').kind, SbdbEnvelopeKind.malformed);
      expect(read('[1]').kind, SbdbEnvelopeKind.malformed);
      expect(read('').kind, SbdbEnvelopeKind.malformed);
      expect(parseSbdbDiscovery(Uint8List.fromList(<int>[0xff, 0xfe]), status: 200).kind, SbdbEnvelopeKind.malformed);
      expect(read(jsonEncode(<String, Object?>{'signature': _signature, 'unexpected': true})).kind, SbdbEnvelopeKind.malformed);
    });

    test('an object with no usable identity is malformed', () {
      expect(read(_object(spkid: 'abc', des: '1', fullname: 'x', kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '', des: '1', fullname: 'x', kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '1234567890', des: '1', fullname: 'x', kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '9000001', des: '', fullname: 'x', kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '9000001', des: '1', fullname: '   ', kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '9000001', des: '1', fullname: 'x' * 201, kind: 'an')).kind, SbdbEnvelopeKind.malformed);
      expect(read(_object(spkid: '9000001', des: '1', fullname: 'x', kind: 'zz')).kind, SbdbEnvelopeKind.malformed);
      expect(
          read(jsonEncode(<String, Object?>{'signature': _signature, 'object': 'x'})).kind, SbdbEnvelopeKind.malformed);
    });

    test('an empty list, a list beside an object, a doubled designation and a bad entry are malformed', () {
      expect(read(_list(const <(String, String)>[]), status: 300).kind, SbdbEnvelopeKind.malformed);
      expect(
          read(jsonEncode(<String, Object?>{
            'signature': _signature,
            'object': <String, Object?>{},
            'list': <Object?>[
              <String, Object?>{'pdes': '1', 'name': 'x'}
            ],
          })).kind,
          SbdbEnvelopeKind.malformed);
      expect(read(_list(<(String, String)>[('C/2099 A1', 'a'), ('C/2099A1', 'b')]), status: 300).kind, SbdbEnvelopeKind.malformed);
      expect(read(_list(<(String, String)>[('', 'a')]), status: 300).kind, SbdbEnvelopeKind.malformed);
      expect(read(_list(<(String, String)>[('C/2099 A1', '')]), status: 300).kind, SbdbEnvelopeKind.malformed);
      expect(read(jsonEncode(<String, Object?>{'signature': _signature, 'list': <Object?>['x']}), status: 300).kind,
          SbdbEnvelopeKind.malformed);
    });

    test('a status 300 that carries no list is malformed', () {
      expect(read(_notFound(), status: 300).kind, SbdbEnvelopeKind.malformed);
      expect(read(_asteroid(), status: 300).kind, SbdbEnvelopeKind.malformed);
    });

    test('a list past the entry bound is malformed', () {
      final List<(String, String)> many = <(String, String)>[for (int i = 0; i < kSbdbMaxListEntries + 1; i++) ('${1000 + i}P', 'n$i')];
      expect(read(_list(many), status: 300).kind, SbdbEnvelopeKind.malformed);
    });
  });

  group('the designation sent', () {
    test('is JPL syntax, and an interstellar object is sent by its number', () {
      expect(sbdbProviderDesignation('C/2025 R3'), 'C/2025 R3');
      expect(sbdbProviderDesignation('73P-B'), '73P-B');
      expect(sbdbProviderDesignation('73P'), '73P');
      expect(sbdbProviderDesignation('3I/ATLAS'), '3I');
      expect(sbdbProviderDesignation('2004 MN4'), '2004 MN4');
      expect(sbdbProviderDesignation('433'), '433');
      expect(sbdbProviderDesignation('P/2010 A2'), 'P/2010 A2');
    });

    test('is null where the exact client would refuse it', () {
      expect(sbdbProviderDesignation('A/2017 U1'), isNull); // the orbit client's own grammar excludes it
      expect(sbdbProviderDesignation('Eros'), isNull);
      expect(sbdbProviderDesignation('C/2025 R3; DROP'), isNull);
      expect(sbdbProviderDesignation(''), isNull);
      expect(sbdbProviderDesignation('0'), isNull);
    });
  });

  group('exact designations', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    SbdbDiscovery sut({Iterable<String> cleared = _bothJpl}) => SbdbDiscovery(registry: _registry(transport, cleared: cleared));

    test('a recognised comet designation sends one exact request in JPL syntax, with no physical parameters', () async {
      transport.handler = (Uri _) async => _ok(_unnumberedComet());
      final CatalogueSearchQuery query = _exact('c/2025r3');
      expect(query.designation, 'C/2025 R3');

      final CatalogueSearchSourceResult result = await _ask(sut(), query);

      expect(transport.asked, hasLength(1));
      final Uri sent = transport.asked.single;
      expect('${sent.scheme}://${sent.host}${sent.path}', 'https://ssd-api.jpl.nasa.gov/sbdb.api');
      expect(sent.queryParameters, <String, String>{'des': 'C/2025 R3'});
      // No H or M1 is requested, and none becomes a magnitude on the row.
      expect(sent.queryParameters.containsKey('phys-par'), isFalse);
      expect(result.state, CatalogueSourceState.match);
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.kind, CatalogueMatchKind.exact);
      expect(row.identityKey, 'sbdb:C/2025R3');
      expect(row.matchedText, 'C/2025 R3');
      expect(row.displayName, 'C/2025 R3 (synthetic)');
      expect(row.family, ObjectFamily.smallBody);
      expect(row.namespace, AliasNamespace.sbdb);
      expect(row.sourceId, 'jpl_sbdb');
      expect(row.provenance, 'JPL Small-Body Database');
      // Not a complete scope: JPL has no release.
      expect(result.release, isNull);
      expect(result.complete, isFalse);
    });

    test('a comet fragment and its parent are two designations, each exact for itself', () async {
      transport.handler = (Uri uri) async => _ok(uri.queryParameters['des'] == '73P-B'
          ? _fragment()
          : _object(spkid: '9000004', des: '73P', fullname: '73P/Synthetic', kind: 'cn'));
      final CatalogueSearchSourceResult fragment = await _ask(sut(), _exact('73P-B'));
      final CatalogueSearchSourceResult parent = await _ask(sut(), _exact('73P'));
      expect(transport.asked.map((Uri u) => u.queryParameters['des']), <String>['73P-B', '73P']);
      expect(fragment.candidates.single.identityKey, 'sbdb:73P-B');
      expect(parent.candidates.single.identityKey, 'sbdb:73P');
      expect(fragment.candidates.single.kind, CatalogueMatchKind.exact);
      expect(parent.candidates.single.kind, CatalogueMatchKind.exact);
    });

    test('an interstellar name is sent as its number and confirmed by the number JPL states', () async {
      transport.handler = (Uri _) async => _ok(_object(spkid: '9000005', des: '3I', fullname: '3I/SYNTHETIC', kind: 'cn'));
      final CatalogueSearchQuery query = _exact('3I/ATLAS');
      expect(query.designation, '3I/ATLAS');
      final CatalogueSearchSourceResult result = await _ask(sut(), query);
      expect(transport.asked.single.queryParameters, <String, String>{'des': '3I'});
      expect(result.candidates.single.identityKey, 'sbdb:3I');
      expect(result.candidates.single.kind, CatalogueMatchKind.exact);
    });

    test('an asteroid number and a provisional designation are sent as JPL writes them', () async {
      transport.handler = (Uri uri) async => _ok(_asteroid(des: uri.queryParameters['des']!));
      await _ask(sut(), _exact('MPC90001'));
      await _ask(sut(), _exact('(90001) Synthetic'));
      await _ask(sut(), _exact('2099aa'));
      expect(transport.asked.map((Uri u) => u.queryParameters['des']), <String>['90001', '90001', '2099 AA']);
    });

    test('an object with another primary designation is a possible match to select, never the exact identity', () async {
      // JPL resolved the designation to another primary designation (an alias).
      transport.handler = (Uri _) async => _ok(_asteroid(des: '90002', name: '90002 Synthetic two'));
      final CatalogueSearchSourceResult result = await _ask(sut(), _exact('2099 AA'));
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.kind, CatalogueMatchKind.typo);
      expect(row.identityKey, 'sbdb:90002'); // its own identity, never the typed text
      expect(row.matchedText, '90002');
    });

    test('a list answer to an exact request keeps every candidate and chooses none', () async {
      transport.handler = (Uri _) async => _listed(_list(<(String, String)>[('141P', '141P/Synthetic'), ('141P-A', '141P-A/Synthetic')]));
      final CatalogueSearchSourceResult result = await _ask(sut(), _exact('141P'));
      expect(result.state, CatalogueSourceState.match);
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.kind), everyElement(CatalogueMatchKind.prefix));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.identityKey), <String>['sbdb:141P', 'sbdb:141P-A']);
      expect(transport.asked, hasLength(1)); // no request per row
    });

    test('"not found" is an answer with no release, so it can never confirm that an object does not exist', () async {
      transport.handler = (Uri _) async => _ok(_notFound());
      final CatalogueSearchQuery query = _exact('C/2099 Z9');
      final CatalogueSearchSourceResult result = await _ask(sut(), query);
      expect(result.state, CatalogueSourceState.noMatch);
      expect(result.candidates, isEmpty);
      expect(result.release, isNull);
      expect(result.complete, isFalse);
      expect(result.isConfirmedMissFor(query), isFalse);
    });

    test('an unreadable answer, another API version and a service error never read as a miss', () async {
      transport.handler = (Uri _) async => _ok('<html>maintenance</html>');
      CatalogueSearchSourceResult result = await _ask(sut(), _exact('73P'));
      expect((result.state, result.reason), (CatalogueSourceState.invalidResponse, FailureReason.malformedResponse));

      transport.handler = (Uri _) async => _ok(jsonEncode(<String, Object?>{'signature': <String, String>{..._signature, 'version': '2.0'}, 'message': _notFound()}));
      result = await _ask(sut(), _exact('73P'));
      expect(result.state, CatalogueSourceState.invalidResponse);

      transport.handler = (Uri _) async => _ok(jsonEncode(<String, Object?>{'signature': _signature, 'message': 'database is not available'}));
      result = await _ask(sut(), _exact('73P'));
      expect((result.state, result.reason), (CatalogueSourceState.unavailable, FailureReason.providerUnavailable));
    });

    test('HTTP 429 reads as rate limited, then nothing is sent while JPL asks for a wait', () async {
      final DateTime start = DateTime.utc(2026, 12, 25, 12);
      DateTime now = start;
      final _Transport t = _Transport();
      final CatalogueSearchProviderRegistry registry = _registry(t, now: () => now);
      final SbdbDiscovery source = SbdbDiscovery(registry: registry);
      t.handler = (Uri _) async => const OrbitHttpResponse(429, retryAfter: Duration(seconds: 90));

      CatalogueSearchSourceResult result = await _ask(source, _exact('73P'));
      expect((result.state, result.reason), (CatalogueSourceState.rateLimited, FailureReason.rateLimited));
      expect(registry.blockedUntilOf('jpl_sbdb'), start.add(const Duration(seconds: 90)));

      // 61 seconds is past the generic 1 minute step and still inside the 90 seconds JPL stated.
      now = start.add(const Duration(seconds: 61));
      result = await _ask(source, _exact('73P-B'));
      expect(result.state, CatalogueSourceState.rateLimited);
      expect(t.asked, hasLength(1)); // the second search sent nothing

      now = start.add(const Duration(seconds: 91));
      t.handler = (Uri _) async => _ok(_fragment());
      result = await _ask(source, _exact('73P-B'));
      expect(result.state, CatalogueSourceState.match);
      expect(t.asked, hasLength(2));
    });

    test('a Retry-After of an hour, read by the real transport, holds JPL for the hour (CR-02)', () async {
      final DateTime start = DateTime.utc(2026, 12, 25, 12);
      DateTime now = start;
      final List<Uri> sent = <Uri>[];
      int status = 429;
      final HttpOrbitProviderTransport transport = HttpOrbitProviderTransport(
        now: () => now,
        createClient: () => MockClient.streaming((http.BaseRequest request, _) async {
          sent.add(request.url);
          return http.StreamedResponse(
            Stream<List<int>>.fromIterable(<List<int>>[if (status == 200) utf8.encode(_notFound())]),
            status,
            headers: status == 429 ? <String, String>{'retry-after': '3600'} : const <String, String>{},
          );
        }),
      );
      final SbdbDiscovery source =
          SbdbDiscovery(registry: _registry(transport, cleared: const <String>{'jpl_sbdb_name'}, now: () => now));

      CatalogueSearchSourceResult result = await _ask(source, _named('panstarrs'));
      expect((result.state, result.reason), (CatalogueSourceState.rateLimited, FailureReason.rateLimited));
      expect(sent, hasLength(1));

      now = start.add(const Duration(seconds: 61));
      result = await _ask(source, _named('panstarrs'));
      expect(result.state, CatalogueSourceState.rateLimited);
      expect(sent, hasLength(1), reason: 'JPL asked for an hour; the generic minute must not apply');

      now = start.add(const Duration(minutes: 59));
      expect((await _ask(source, _named('panstarrs'))).state, CatalogueSourceState.rateLimited);
      expect(sent, hasLength(1));

      status = 200;
      now = start.add(const Duration(seconds: 3601));
      result = await _ask(source, _named('panstarrs'));
      expect(sent, hasLength(2));
      expect(result.state, isNot(CatalogueSourceState.rateLimited));
    });

    test('a Retry-After given as an HTTP date is honoured through the real transport', () async {
      final DateTime start = DateTime.utc(2026, 10, 21, 7, 26);
      DateTime now = start;
      final List<Uri> sent = <Uri>[];
      final HttpOrbitProviderTransport transport = HttpOrbitProviderTransport(
        now: () => now,
        createClient: () => MockClient.streaming((http.BaseRequest request, _) async {
          sent.add(request.url);
          return http.StreamedResponse(const Stream<List<int>>.empty(), 503,
              headers: <String, String>{'retry-after': 'Wed, 21 Oct 2026 07:36:00 GMT'});
        }),
      );
      final SbdbDiscovery source =
          SbdbDiscovery(registry: _registry(transport, cleared: const <String>{'jpl_sbdb_name'}, now: () => now));

      await _ask(source, _named('panstarrs'));
      now = start.add(const Duration(minutes: 9));
      expect((await _ask(source, _named('panstarrs'))).state, CatalogueSourceState.rateLimited);
      expect(sent, hasLength(1));
      now = start.add(const Duration(minutes: 10, seconds: 1));
      await _ask(source, _named('panstarrs'));
      expect(sent, hasLength(2));
    });

    test('a 500, a timeout and no connection are visible failures, never a miss', () async {
      transport.handler = (Uri _) async => const OrbitHttpResponse(500);
      expect((await _ask(sut(), _exact('73P'))).state, CatalogueSourceState.unavailable);

      for (final (OrbitTransportFault fault, CatalogueSourceState state) in <(OrbitTransportFault, CatalogueSourceState)>[
        (OrbitTransportFault.timeout, CatalogueSourceState.timeout),
        (OrbitTransportFault.offline, CatalogueSourceState.unavailable),
        (OrbitTransportFault.interrupted, CatalogueSourceState.unavailable),
      ]) {
        final _Transport t = _Transport()..handler = (Uri _) async => throw OrbitTransportException(fault);
        final CatalogueSearchSourceResult result = await _ask(SbdbDiscovery(registry: _registry(t)), _exact('73P'));
        expect(result.state, state, reason: fault.name);
        expect(result.candidates, isEmpty);
      }
    });

    test('HTTP 400 and 405 mean JPL will not answer this form of request', () async {
      for (final int status in <int>[400, 405]) {
        final _Transport t = _Transport()..handler = (Uri _) async => OrbitHttpResponse(status);
        final CatalogueSearchSourceResult result = await _ask(SbdbDiscovery(registry: _registry(t)), _exact('73P'));
        expect((result.state, result.reason), (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest), reason: '$status');
      }
    });

    test('an uncleared operation sends nothing and is visibly unavailable, not a miss', () async {
      final CatalogueSearchSourceResult result = await _ask(sut(cleared: const <String>[]), _exact('73P'));
      expect(transport.asked, isEmpty);
      expect((result.state, result.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
      // The name operation's clearance says nothing about the exact one.
      final CatalogueSearchSourceResult onlyName = await _ask(sut(cleared: const <String>['jpl_sbdb_name']), _exact('73P'));
      expect(transport.asked, isEmpty);
      expect(onlyName.reason, FailureReason.denied);
    });

    test('a designation the grammar recognises but JPL syntax does not send is unsupported and sends nothing', () async {
      final CatalogueSearchSourceResult result = await _ask(sut(), _exact('A/2017 U1'));
      expect((result.state, result.reason), (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest));
      expect(transport.asked, isEmpty);
    });

    test('a search cancelled before it starts sends nothing, and one cancelled on the wire is aborted', () async {
      final CatalogueCancelToken early = CatalogueCancelToken()..cancel();
      final CatalogueSearchSourceResult before = await _ask(sut(), _exact('73P'), cancel: early);
      expect(before.state, CatalogueSourceState.pending);
      expect(transport.asked, isEmpty);

      final Completer<OrbitHttpResponse> never = Completer<OrbitHttpResponse>();
      transport.handler = (Uri _) => never.future;
      final CatalogueCancelToken token = CatalogueCancelToken();
      final Future<CatalogueSearchSourceResult> pending = _ask(sut(), _exact('73P'), cancel: token);
      await pumpEventQueue();
      expect(transport.asked, hasLength(1));
      token.cancel();
      final CatalogueSearchSourceResult result = await pending;
      expect(result.state, CatalogueSourceState.pending);
      expect(result.candidates, isEmpty);
    });

    test('a cursor is never issued, so one is unsupported and sends nothing', () async {
      final CatalogueSearchSourceResult result = await _ask(sut(), _exact('73P'), cursor: 'abc');
      expect(result.state, CatalogueSourceState.unsupported);
      expect(transport.asked, isEmpty);
    });

    test('only an explicit small-body designation, or a name with Small bodies chosen, is handled', () {
      final SbdbDiscovery source = sut();
      expect(source.handles(_exact('73P')), isTrue);
      expect(source.handles(_exact('C/2025 R3')), isTrue);
      expect(source.handles(_exact('3I/ATLAS')), isTrue);
      expect(source.handles(_exact('panstarrs')), isFalse); // a bare name routes to no one
      expect(source.handles(_exact('25544')), isFalse); // a bare number asks for a namespace
      expect(source.handles(_exact('NGC 224')), isFalse);
      expect(source.handles(_exact('NORAD 25544')), isFalse);
      expect(source.handles(_exact('panstarrs').withFamily(ObjectFamily.star)), isFalse);
      expect(source.handles(_exact('panstarrs').withFamily(ObjectFamily.smallBody)), isTrue);
    });
  });

  group('exact designations in the repository', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    test('one exact answer resolves the identity', () async {
      transport.handler = (Uri _) async => _ok(_unnumberedComet());
      final CatalogueSearchSnapshot snapshot = await _search(_repository(_registry(transport)), _exact('C/2025 R3'));
      expect(snapshot.exactState, CatalogueExactState.resolved);
      expect(snapshot.rows.where((CatalogueSearchRow r) => r.kind == CatalogueMatchKind.exact).single.identityKey, 'sbdb:C/2025R3');
    });

    test('"not found" leaves the identity unresolved: neither a miss nor a suggestion of another digit', () async {
      transport.handler = (Uri _) async => _ok(_notFound());
      final CatalogueSearchSnapshot snapshot = await _search(_repository(_registry(transport)), _exact('C/2099 Z9'));
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.isConfirmedMiss, isFalse);
      expect(_source(snapshot, 'jpl_sbdb').state, CatalogueSourceState.noMatch);
    });

    test('an uncleared JPL reads not available and sends nothing', () async {
      final CatalogueSearchSnapshot snapshot =
          await _search(_repository(_registry(transport, cleared: const <String>[])), _exact('73P'));
      expect(transport.asked, isEmpty);
      final CatalogueSearchSourceResult source = _source(snapshot, 'jpl_sbdb');
      expect((source.state, source.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
      expect(snapshot.exactState, CatalogueExactState.unresolved);
    });

    test('a local exact answer has priority: JPL is not asked', () async {
      final CatalogueSearchSnapshot snapshot =
          await _search(_repository(_registry(transport), local: _Local(hit: true)), _exact('73P'));
      expect(transport.asked, isEmpty);
      expect(snapshot.exactState, CatalogueExactState.resolved);
    });

    test('a name search with Small bodies chosen is sent even when a local row exists', () async {
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      final CatalogueSearchSnapshot snapshot =
          await _search(_repository(_registry(transport), local: _Local(hit: true)), _named('panstarrs'));
      expect(transport.asked, hasLength(1));
      expect(snapshot.rows.where((CatalogueSearchRow r) => r.sourceIds.contains('jpl_sbdb')), hasLength(3));
    });

    test('without a chosen family a name reaches no provider', () async {
      final CatalogueSearchSnapshot snapshot = await _search(_repository(_registry(transport)), _exact('panstarrs'));
      expect(transport.asked, isEmpty);
      expect(snapshot.sources.where((CatalogueSearchSourceResult r) => r.sourceId == 'jpl_sbdb'), isEmpty);
    });
  });

  group('a source the repository gave up on is cancelled in the gate (WR-01)', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    test('a name search queued behind another JPL request is removed when the repository times out, and is never dispatched', () async {
      final CatalogueSearchProviderRegistry registry = _registry(transport);
      final Completer<void> hold = Completer<void>();
      // Stands in for an orbit refresh that holds the JPL service.
      final Future<void> holder = registry.runExclusive<void>(CatalogueSearchProviderRegistry.jplSbdbName, () => hold.future);
      await pumpEventQueue();

      final CatalogueSearchSnapshot snapshot =
          await _search(_repository(registry, remoteTimeout: const Duration(milliseconds: 30)), _named('panstarrs'));
      expect(_source(snapshot, 'jpl_sbdb').state, CatalogueSourceState.timeout);
      expect(transport.asked, isEmpty);

      hold.complete();
      await holder;
      await pumpEventQueue();
      expect(transport.asked, isEmpty, reason: 'the request the repository gave up on must never be sent');
    });

    test('an exchange already on the wire is aborted by the timeout, and the service is free for the next search', () async {
      final CatalogueSearchProviderRegistry registry = _registry(transport);
      final Completer<OrbitHttpResponse> never = Completer<OrbitHttpResponse>();
      transport.handler = (Uri _) => never.future;

      final CatalogueSearchSnapshot snapshot =
          await _search(_repository(registry, remoteTimeout: const Duration(milliseconds: 30)), _named('panstarrs'));
      expect(_source(snapshot, 'jpl_sbdb').state, CatalogueSourceState.timeout);
      expect(transport.asked, hasLength(1));
      await pumpEventQueue();
      expect(transport.aborted, 1);

      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      final CatalogueSearchSnapshot next = await _search(_repository(registry), _named('panstarrs'));
      expect(transport.asked, hasLength(2));
      expect(next.rows.where((CatalogueSearchRow r) => r.sourceIds.contains('jpl_sbdb')), hasLength(3));
    });
  });

  group('name search among Small bodies', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    SbdbDiscovery sut({Iterable<String> cleared = _bothJpl}) => SbdbDiscovery(registry: _registry(transport, cleared: cleared));

    test("one object is JPL's own resolution of the text, sent as sstr with no other parameter", () async {
      transport.handler = (Uri _) async => _ok(_asteroid());
      final CatalogueSearchSourceResult result = await _ask(sut(), _named('  synthetic  '));
      expect(transport.asked, hasLength(1));
      expect(transport.asked.single.queryParameters, <String, String>{'sstr': 'synthetic'});
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.kind, CatalogueMatchKind.exact);
      expect(row.identityKey, 'sbdb:90001');
      expect(row.matchedText, '90001');
      expect(row.provenance, 'JPL Small-Body Database');
      expect(result.complete, isFalse);
      expect(result.release, isNull);
    });

    test('several objects stay several candidates, separate and never exact', () async {
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      final CatalogueSearchQuery query = _named('panstarrs');
      final CatalogueSearchSourceResult result = await _ask(sut(), query);

      expect(transport.asked, hasLength(1)); // the list starts no request per row
      expect(result.state, CatalogueSourceState.match);
      expect(result.candidates, hasLength(3));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.identityKey), <String>['sbdb:C/2099A1', 'sbdb:C/2099B2', 'sbdb:P/2098C3']);
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.matchedText), <String>['C/2099 A1', 'C/2099 B2', 'P/2098 C3']);
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.displayName), contains('C/2099 A1 (PANSTARRS synthetic)'));
      expect(result.candidates.every((CatalogueSearchCandidate c) => c.kind == CatalogueMatchKind.prefix), isTrue);
      expect(result.candidates.every((CatalogueSearchCandidate c) => c.family == ObjectFamily.smallBody), isTrue);
      expect(result.complete, isFalse);
      expect(result.truncated, isFalse);
      expect(result.cursor, isNull);
    });

    test('the list is read from HTTP 300 and the answer counts as a success for the service', () async {
      final DateTime now = DateTime.utc(2026, 12, 25, 12);
      final _Transport t = _Transport()..handler = (Uri _) async => _listed(_list(_panstarrs));
      final SbdbDiscovery source = SbdbDiscovery(registry: _registry(t, now: () => now));
      expect((await _ask(source, _named('panstarrs'))).state, CatalogueSourceState.match);
      // No wait follows an ordinary 300: the next search is sent at once.
      expect((await _ask(source, _named('panstarrs two'))).state, CatalogueSourceState.match);
      expect(t.asked, hasLength(2));
    });

    test('the same list at HTTP 200 is read too', () async {
      transport.handler = (Uri _) async => _ok(_list(_panstarrs));
      expect((await _ask(sut(), _named('panstarrs'))).candidates, hasLength(3));
    });

    test("a comet's fragments are candidates of their own, kept distinct from the parent", () async {
      transport.handler = (Uri _) async =>
          _listed(_list(<(String, String)>[('73P', '73P/Synthetic'), ('73P-B', '73P-B/Synthetic'), ('73P-C', '73P-C/Synthetic')]));
      final CatalogueSearchSourceResult result = await _ask(sut(), _named('synthetic'));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.matchedText), <String>['73P', '73P-B', '73P-C']);
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.identityKey).toSet(), hasLength(3));
    });

    test('a list longer than the row bound is cut, marked truncated and has no continuation', () async {
      final List<(String, String)> many = <(String, String)>[for (int i = 1; i <= kSbdbMaxListRows + 7; i++) ('${100 + i}P', 'Synthetic $i')];
      transport.handler = (Uri _) async => _listed(_list(many));
      final CatalogueSearchSourceResult result = await _ask(sut(), _named('synthetic'));
      expect(result.candidates, hasLength(kSbdbMaxListRows));
      expect(result.truncated, isTrue);
      expect(result.complete, isFalse);
      expect(result.cursor, isNull);
    });

    test('an entry whose designation cannot be sent back is withheld and the answer is marked truncated', () async {
      transport.handler = (Uri _) async =>
          _listed(_list(<(String, String)>[('C/2099 A1', 'a'), ('C/-146 P1', 'ancient'), ('C/2099 B2', 'b')]));
      final CatalogueSearchSourceResult result = await _ask(sut(), _named('synthetic'));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.matchedText), <String>['C/2099 A1', 'C/2099 B2']);
      expect(result.truncated, isTrue);

      transport.handler = (Uri _) async => _listed(_list(<(String, String)>[('C/-146 P1', 'ancient')]));
      final CatalogueSearchSourceResult none = await _ask(sut(), _named('ancient'));
      expect((none.state, none.truncated), (CatalogueSourceState.unsupported, true));
    });

    test('an answer past the byte bound asks for a refinement instead of reading a part', () async {
      transport.handler = (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.tooLarge);
      final CatalogueSearchSourceResult result = await _ask(sut(), _named('a name'));
      expect((result.state, result.reason, result.truncated), (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest, true));
      expect(result.candidates, isEmpty);
      // The request itself was bounded to the search's own limit.
      expect(transport.limits.single, kCatalogueDiscoveryResponseMaxBytes);
    });

    test('"not found" is an empty answer that proves nothing', () async {
      transport.handler = (Uri _) async => _ok(_notFound());
      final CatalogueSearchQuery query = _named('nosuchthing');
      final CatalogueSearchSourceResult result = await _ask(sut(), query);
      expect(result.state, CatalogueSourceState.noMatch);
      expect(result.complete, isFalse);
      expect(result.isConfirmedMissFor(query), isFalse);
    });

    test('HTTP 200 carrying a service error is unavailable, and an unreadable answer is invalid', () async {
      transport.handler = (Uri _) async => _ok(jsonEncode(<String, Object?>{'signature': _signature, 'message': 'busy'}));
      expect((await _ask(sut(), _named('halley'))).state, CatalogueSourceState.unavailable);
      transport.handler = (Uri _) async => _ok('{"signature":');
      expect((await _ask(sut(), _named('halley'))).state, CatalogueSourceState.invalidResponse);
      transport.handler = (Uri _) async => OrbitHttpResponse(300, body: _bytes(_notFound()));
      expect((await _ask(sut(), _named('halley'))).state, CatalogueSourceState.invalidResponse);
    });

    test('a name past what JPL can search once is unsupported and sends nothing', () async {
      for (final String text in <String>['a', 'pan*', 'pan?starrs', '100%', 'x' * (kSbdbMaxNameChars + 1), r'back\slash', 'tilde~']) {
        final CatalogueSearchSourceResult result = await _ask(sut(), _named(text));
        expect((result.state, result.reason), (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest), reason: text);
      }
      expect(transport.asked, isEmpty);
    });

    test('an uncleared name operation sends nothing and is visibly unavailable', () async {
      final CatalogueSearchSourceResult result = await _ask(sut(cleared: const <String>['jpl_sbdb_exact']), _named('panstarrs'));
      expect(transport.asked, isEmpty);
      expect((result.state, result.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
    });

    test('a newer search cancels the older one: nothing more is sent for it and its answer is dropped', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      transport.handler = (Uri _) => gate.future;
      final CatalogueCancelToken first = CatalogueCancelToken();
      final SbdbDiscovery source = sut();
      final Future<CatalogueSearchSourceResult> older = _ask(source, _named('panstarrs'), cancel: first);
      final CatalogueCancelToken second = CatalogueCancelToken();
      final Future<CatalogueSearchSourceResult> newer = _ask(source, _named('panstarrs two'), cancel: second);
      await pumpEventQueue();
      expect(transport.asked, hasLength(1)); // one request open at a time
      first.cancel();
      expect((await older).state, CatalogueSourceState.pending);
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      gate.complete(OrbitHttpResponse(300, body: _bytes(_list(_panstarrs))));
      await newer;
    });
  });

  group('a name answer is held for a short time (WR-06)', () {
    final DateTime start = DateTime.utc(2026, 12, 25, 12);
    late _Transport transport;
    late DateTime now;
    late SbdbDiscovery source;

    SbdbDiscovery build() => SbdbDiscovery(registry: _registry(transport, now: () => now), now: () => now);

    setUp(() {
      transport = _Transport();
      now = start;
      source = build();
    });

    test('the same name inside 5 minutes sends one request, repeats the answer with zero bytes, and asks again after', () async {
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      final CatalogueSearchSourceResult first = await _ask(source, _named('panstarrs'));
      expect(first.bytes, greaterThan(0));
      now = start.add(const Duration(minutes: 4, seconds: 59));
      final CatalogueSearchSourceResult second = await _ask(source, _named('  PanSTARRS  '));
      expect(transport.asked, hasLength(1));
      expect(second.state, CatalogueSourceState.match);
      expect(second.candidates, first.candidates);
      expect(second.bytes, 0, reason: 'nothing was transferred, so the 100 KB accounting does not grow');
      expect(second.cursor, isNull);

      now = start.add(const Duration(minutes: 5, seconds: 1));
      await _ask(source, _named('panstarrs'));
      expect(transport.asked, hasLength(2));
    });

    test('a clean no match is held too, and a different text asks', () async {
      transport.handler = (Uri _) async => _ok(_notFound());
      expect((await _ask(source, _named('nosuchthing'))).state, CatalogueSourceState.noMatch);
      expect((await _ask(source, _named('nosuchthing'))).state, CatalogueSourceState.noMatch);
      expect(transport.asked, hasLength(1));
      await _ask(source, _named('another thing'));
      expect(transport.asked, hasLength(2));
    });

    test('an outage, a rate limit, a timeout, no connection, an unreadable or unsupported answer is never held', () async {
      final Map<String, Future<OrbitHttpResponse> Function(Uri)> failures = <String, Future<OrbitHttpResponse> Function(Uri)>{
        '429': (Uri _) async => const OrbitHttpResponse(429),
        '500': (Uri _) async => const OrbitHttpResponse(500),
        'timeout': (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.timeout),
        'offline': (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.offline),
        'unreadable': (Uri _) async => _ok('{"signature":'),
        'service error': (Uri _) async => _ok(jsonEncode(<String, Object?>{'signature': _signature, 'message': 'busy'})),
        'unsupported 400': (Uri _) async => const OrbitHttpResponse(400),
        'too large': (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.tooLarge),
      };
      for (final MapEntry<String, Future<OrbitHttpResponse> Function(Uri)> failure in failures.entries) {
        transport = _Transport();
        now = start;
        source = build();
        transport.handler = failure.value;
        final CatalogueSearchSourceResult failed = await _ask(source, _named('panstarrs'));
        expect(failed.isUsable, isFalse, reason: failure.key);
        // Past the service's own wait, inside the hold: it asks again and is answered.
        now = start.add(const Duration(minutes: 3));
        transport.handler = (Uri _) async => _listed(_list(_panstarrs));
        final CatalogueSearchSourceResult answered = await _ask(source, _named('panstarrs'));
        expect(transport.asked, hasLength(2), reason: failure.key);
        expect(answered.state, CatalogueSourceState.match, reason: failure.key);
      }
    });

    test('a search cancelled before it left is never held', () async {
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      final CatalogueCancelToken cancel = CatalogueCancelToken()..cancel();
      expect((await _ask(source, _named('panstarrs'), cancel: cancel)).state, CatalogueSourceState.pending);
      expect(transport.asked, isEmpty);
      expect((await _ask(source, _named('panstarrs'))).state, CatalogueSourceState.match);
      expect(transport.asked, hasLength(1));
    });

    test('an exact designation is never held, and a followed candidate sends one exact request each time', () async {
      transport.handler = (Uri _) async => _ok(_fragment());
      await _ask(source, _exact('73P-B'));
      await _ask(source, _exact('73P-B'));
      expect(transport.asked, hasLength(2));

      transport = _Transport();
      source = build();
      transport.handler = (Uri uri) async => uri.queryParameters.containsKey('sstr')
          ? _listed(_list(_panstarrs))
          : _ok(_object(spkid: '9000010', des: '2099 B2', fullname: 'C/2099 B2 (PANSTARRS synthetic)', kind: 'cu', prefix: 'C'));
      final CatalogueSearchSourceResult list = await _ask(source, _named('panstarrs'));
      expect(transport.asked, hasLength(1));
      await source.follow(list.candidates[1], cancel: CatalogueCancelToken());
      await source.follow(list.candidates[1], cancel: CatalogueCancelToken());
      expect(transport.asked, hasLength(3), reason: 'one request per follow, none held');
      expect(transport.asked.skip(1).map((Uri u) => u.queryParameters.keys.single), everyElement('des'));
      // The name is still held after the follows.
      await _ask(source, _named('panstarrs'));
      expect(transport.asked, hasLength(3));
    });

    test('at most 16 names are held, the oldest dropped', () async {
      transport.handler = (Uri _) async => _listed(_list(_panstarrs));
      for (int i = 0; i < kCatalogueNameHoldEntries + 1; i++) {
        await _ask(source, _named('boundname $i'));
      }
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 1));
      // The 17th evicted the first, which is asked again; the newest is still held.
      await _ask(source, _named('boundname 0'));
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 2));
      await _ask(source, _named('boundname $kCatalogueNameHoldEntries'));
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 2));
    });
  });

  group('the name hold itself', () {
    final DateTime start = DateTime.utc(2026, 12, 25, 12);
    final CatalogueSearchQuery query = _named('panstarrs');
    CatalogueSearchSourceResult answer(CatalogueSearchQuery q, {CatalogueSourceState state = CatalogueSourceState.match, CatalogueSearchCursor? cursor}) =>
        CatalogueSearchSourceResult(
          sourceId: 'jpl_sbdb',
          state: state,
          mode: q.mode,
          queryKey: q.aliasKey,
          cursor: cursor,
          bytes: 900,
        );

    test('keys join the operation, the family and the collapsed lowercase text', () {
      expect(CatalogueNameHold.keyFor('jpl_sbdb_name', ObjectFamily.smallBody, '  PanSTARRS   Two '), 'jpl_sbdb_name|smallBody|panstarrs two');
      expect(CatalogueNameHold.keyFor('sesame_name', null, 'x y'), 'sesame_name|none|x y');
      expect(CatalogueNameHold.keyFor('sesame_name', ObjectFamily.star, 'sirius'),
          isNot(CatalogueNameHold.keyFor('sesame_name', ObjectFamily.deepSky, 'sirius')));
    });

    test('a held answer is never reused for another query key or mode, and a clock set back does not extend it', () {
      DateTime now = start;
      final CatalogueNameHold hold = CatalogueNameHold(now: () => now)..keep('k', answer(query));
      expect(hold.read('k', _named('panstarrs two')), isNull, reason: 'another query key');
      hold.keep('k', answer(query));
      expect(hold.read('k', CatalogueSearchQuery.parse('73P-B')), isNull, reason: 'another key and mode');
      hold.keep('k', answer(query));
      expect(hold.read('k', query), isNotNull);
      now = start.subtract(const Duration(minutes: 6));
      expect(hold.read('k', query), isNull, reason: 'six minutes away on either side is past the hold');
    });

    test('only a match or a clean no match without a cursor is kept', () {
      final CatalogueNameHold hold = CatalogueNameHold(now: () => start);
      final CatalogueSearchCursor cursor = CatalogueSearchCursor(
        scope: CatalogueSearchScopeKey(queryKey: query.aliasKey, release: 'r', mode: query.mode, namespace: '', normaliserVersion: 'n'),
        sourceId: 'jpl_sbdb',
        position: '1',
      );
      hold
        ..keep('cursor', answer(query, cursor: cursor))
        ..keep('unavailable', answer(query, state: CatalogueSourceState.unavailable))
        ..keep('rate', answer(query, state: CatalogueSourceState.rateLimited))
        ..keep('pending', answer(query, state: CatalogueSourceState.pending))
        ..keep('match', answer(query))
        ..keep('none', answer(query, state: CatalogueSourceState.noMatch));
      expect(hold.read('cursor', query), isNull);
      expect(hold.read('unavailable', query), isNull);
      expect(hold.read('rate', query), isNull);
      expect(hold.read('pending', query), isNull);
      expect(hold.read('match', query)?.bytes, 0);
      expect(hold.read('none', query)?.state, CatalogueSourceState.noMatch);
    });
  });

  group('the selected designation', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    SbdbDiscovery sut() => SbdbDiscovery(registry: _registry(transport));

    test('is followed with one exact request for that designation only', () async {
      transport.handler = (Uri uri) async {
        if (uri.queryParameters.containsKey('sstr')) return _listed(_list(_panstarrs));
        return _ok(_object(spkid: '9000010', des: 'C/2099 B2'.substring(2), fullname: 'C/2099 B2 (PANSTARRS synthetic)', kind: 'cu', prefix: 'C'));
      };
      final SbdbDiscovery source = sut();
      final CatalogueSearchSourceResult list = await _ask(source, _named('panstarrs'));
      expect(transport.asked, hasLength(1));

      final CatalogueSearchCandidate tapped = list.candidates[1];
      final CatalogueSearchSourceResult followed = await source.follow(tapped, cancel: CatalogueCancelToken());

      expect(transport.asked, hasLength(2));
      expect(transport.asked.last.queryParameters, <String, String>{'des': 'C/2099 B2'});
      final CatalogueSearchCandidate row = followed.candidates.single;
      expect(row.kind, CatalogueMatchKind.exact);
      expect(row.identityKey, tapped.identityKey); // the same identity, now validated
      expect(row.displayName, 'C/2099 B2 (PANSTARRS synthetic)');
    });

    test('works for a numbered asteroid, which the grammar writes MPC<number>', () async {
      transport.handler = (Uri _) async => _ok(_asteroid());
      final SbdbDiscovery source = sut();
      const CatalogueSearchCandidate tapped = CatalogueSearchCandidate(
        identityKey: 'sbdb:90001',
        displayName: '90001 Synthetic',
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: 'jpl_sbdb',
        matchedText: '90001',
        namespace: AliasNamespace.sbdb,
      );
      final CatalogueSearchSourceResult followed = await source.follow(tapped, cancel: CatalogueCancelToken());
      expect(transport.asked.single.queryParameters, <String, String>{'des': '90001'});
      expect(followed.candidates.single.identityKey, 'sbdb:90001');
    });

    test('a candidate from another source, or without a sendable designation, sends nothing', () async {
      final SbdbDiscovery source = sut();
      const CatalogueSearchCandidate foreign = CatalogueSearchCandidate(
        identityKey: 'sbdb:73P',
        displayName: 'x',
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: 'sesame',
        matchedText: '73P',
        namespace: AliasNamespace.sbdb,
      );
      const CatalogueSearchCandidate noText = CatalogueSearchCandidate(
        identityKey: 'sbdb:73P',
        displayName: 'x',
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: 'jpl_sbdb',
        namespace: AliasNamespace.sbdb,
      );
      const CatalogueSearchCandidate wild = CatalogueSearchCandidate(
        identityKey: 'sbdb:x',
        displayName: 'x',
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: 'jpl_sbdb',
        matchedText: '73P*',
        namespace: AliasNamespace.sbdb,
      );
      const CatalogueSearchCandidate wrongNamespace = CatalogueSearchCandidate(
        identityKey: 'ngc:224',
        displayName: 'x',
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: 'jpl_sbdb',
        matchedText: '73P',
        namespace: AliasNamespace.ngc,
      );
      for (final CatalogueSearchCandidate candidate in <CatalogueSearchCandidate>[foreign, noText, wild, wrongNamespace]) {
        final CatalogueSearchSourceResult result = await source.follow(candidate, cancel: CatalogueCancelToken());
        expect((result.state, result.reason), (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest), reason: candidate.identityKey);
      }
      expect(transport.asked, isEmpty);
    });
  });

  group('one queue and one wait with the orbit client', () {
    late _Probe probe;
    late _Transport discovery;
    late _OrbitTransport orbitTransport;
    late DateTime now;
    late CatalogueSearchProviderRegistry registry;
    late SbdbOrbitClient orbit;
    late SbdbDiscovery source;
    final SbdbTarget target = SbdbTarget.designation('73P')!;

    setUp(() {
      probe = _Probe();
      discovery = _Transport(probe);
      orbitTransport = _OrbitTransport(probe);
      now = DateTime.utc(2026, 12, 25, 12);
      registry = _registry(discovery, now: () => now);
      orbit = SbdbOrbitClient(
        transport: orbitTransport,
        access: OrbitProviderAccess.from(sourceApproved: true, userAgent: _agent),
        now: () => now,
        sharedWith: registry,
      );
      source = SbdbDiscovery(registry: registry);
    });

    test('an orbit request in flight holds a search back until it has finished', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      orbitTransport.handler = (Uri _) => gate.future;
      discovery.handler = (Uri _) async => _ok(_fragment());

      final Future<OrbitFetchResult> refresh = orbit.fetch(target);
      final Future<CatalogueSearchSourceResult> search = _ask(source, _exact('73P-B'));
      await pumpEventQueue();
      expect(orbitTransport.asked, hasLength(1));
      expect(discovery.asked, isEmpty); // one JPL request at a time, whoever asked

      gate.complete(_ok('{}'));
      await refresh;
      expect((await search).state, CatalogueSourceState.match);
      expect(discovery.asked, hasLength(1));
      expect(probe.most, 1);
    });

    test('a search in flight holds an orbit request back until it has finished', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      discovery.handler = (Uri _) => gate.future;
      orbitTransport.handler = (Uri _) async => _ok('{}');

      final Future<CatalogueSearchSourceResult> search = _ask(source, _exact('73P-B'));
      final Future<OrbitFetchResult> refresh = orbit.fetch(target);
      await pumpEventQueue();
      expect(discovery.asked, hasLength(1));
      expect(orbitTransport.asked, isEmpty);

      gate.complete(_ok(_fragment()));
      await search;
      expect(await refresh, isA<OrbitNotFetched>()); // the fixture body is not an orbit; the request was made
      expect(orbitTransport.asked, hasLength(1));
      expect(probe.most, 1);
    });

    test('many callers of both kinds are never open together', () async {
      discovery.handler = (Uri _) async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        return _ok(_fragment());
      };
      orbitTransport.handler = (Uri _) async {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        return _ok('{}');
      };
      final List<Future<Object?>> all = <Future<Object?>>[
        for (int i = 0; i < 3; i++) ...<Future<Object?>>[
          _ask(source, _exact('73P-B')),
          orbit.fetch(SbdbTarget.designation('${i + 1}P')!),
        ],
      ];
      await Future.wait(all);
      expect(discovery.asked, hasLength(3));
      expect(orbitTransport.asked, hasLength(3));
      expect(probe.most, 1);
    });

    test('a rate limit a search saw holds the orbit client back without a request', () async {
      discovery.handler = (Uri _) async => const OrbitHttpResponse(429, retryAfter: Duration(minutes: 5));
      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.rateLimited);

      final OrbitFetchResult result = await orbit.fetch(target);
      expect(result, isA<OrbitNotFetched>());
      expect((result as OrbitNotFetched).failure, OrbitFetchFailure.backingOff);
      expect(result.retryAt, isNotNull);
      expect(orbitTransport.asked, isEmpty);

      now = now.add(const Duration(minutes: 6));
      final OrbitFetchResult later = await orbit.fetch(target);
      expect(orbitTransport.asked, hasLength(1));
      expect((later as OrbitNotFetched).failure, isNot(OrbitFetchFailure.backingOff));
    });

    test('a server error the orbit client saw holds a search back without a request', () async {
      orbitTransport.handler = (Uri _) async => const OrbitHttpResponse(503);
      final OrbitFetchResult refresh = await orbit.fetch(target);
      expect((refresh as OrbitNotFetched).failure, OrbitFetchFailure.providerError);

      final CatalogueSearchSourceResult result = await _ask(source, _exact('73P-B'));
      expect((result.state, result.reason), (CatalogueSourceState.rateLimited, FailureReason.rateLimited));
      expect(discovery.asked, isEmpty);

      now = now.add(const Duration(minutes: 2));
      discovery.handler = (Uri _) async => _ok(_fragment());
      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.match);
    });

    test('an outage the orbit client saw holds a search back for the same short wait', () async {
      orbitTransport.handler = (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.offline);
      expect(((await orbit.fetch(target)) as OrbitNotFetched).failure, OrbitFetchFailure.offline);

      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.rateLimited);
      expect(discovery.asked, isEmpty);

      now = now.add(const Duration(seconds: 6));
      discovery.handler = (Uri _) async => _ok(_fragment());
      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.match);
    });

    test('an outage a search saw holds the orbit client back for the same short wait', () async {
      discovery.handler = (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.timeout);
      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.timeout);

      expect(((await orbit.fetch(target)) as OrbitNotFetched).failure, OrbitFetchFailure.backingOff);
      expect(orbitTransport.asked, isEmpty);
    });

    test('a turn that throws still releases the queue and hands the error to its caller', () async {
      await expectLater(
        registry.runExclusive<int>(CatalogueSearchProviderRegistry.jplSbdbExact, () async => throw StateError('boom')),
        throwsStateError,
      );
      expect(await registry.runExclusive<int>(CatalogueSearchProviderRegistry.jplSbdbExact, () async => 7), 7);
      discovery.handler = (Uri _) async => _ok(_fragment());
      expect((await _ask(source, _exact('73P-B'))).state, CatalogueSourceState.match);
    });

    test('an orbit client built without the registry keeps its own queue and wait', () async {
      final SbdbOrbitClient alone = SbdbOrbitClient(
        transport: orbitTransport,
        access: OrbitProviderAccess.from(sourceApproved: true, userAgent: _agent),
        now: () => now,
      );
      discovery.handler = (Uri _) async => const OrbitHttpResponse(429);
      await _ask(source, _exact('73P-B'));
      await alone.fetch(target);
      expect(orbitTransport.asked, hasLength(1)); // not held back by a wait it does not share
    });

    test("the orbit client's own clearance is not the search's: it needs none of the operations", () async {
      final CatalogueSearchProviderRegistry uncleared = _registry(discovery, cleared: const <String>[], now: () => now);
      final SbdbOrbitClient client = SbdbOrbitClient(
        transport: orbitTransport,
        access: OrbitProviderAccess.from(sourceApproved: true, userAgent: _agent),
        now: () => now,
        sharedWith: uncleared,
      );
      await client.fetch(target);
      expect(orbitTransport.asked, hasLength(1));
    });
  });
}
