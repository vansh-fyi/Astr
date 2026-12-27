// The two live orbit providers (Phase 16, D-09), checked with fake transports
// and a fake clock; nothing here opens a connection. Every payload below is
// made up: provider payloads are live-only and are never committed. The
// local-only groups read real captures from the git-ignored cache and are skipped where
// it is absent.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_orbit_client.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/data/services/small_body_observing.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const String _agent = 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)';
final OrbitProviderAccess _cleared = OrbitProviderAccess.from(sourceApproved: true, userAgent: _agent);
final ObjectId _id = ObjectId.parse('5FXT000000001');
final DateTime _start = DateTime.utc(2026, 12, 19, 12);

class _Clock {
  DateTime time = _start;

  DateTime call() => time;

  void advance(Duration by) => time = time.add(by);
}

/// Answers from a queue and records what it was asked.
class _FakeTransport implements IOrbitProviderTransport {
  final List<Object> answers = <Object>[];
  final List<Uri> asked = <Uri>[];
  final List<String> agents = <String>[];
  final List<int> limits = <int>[];
  bool supported = true;

  /// While set, answers wait for it.
  Completer<void>? gate;
  int open = 0;
  int mostOpen = 0;

  @override
  bool get isSupported => supported;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked.add(uri);
    agents.add(userAgent);
    limits.add(maxBytes);
    mostOpen = ++open > mostOpen ? open : mostOpen;
    try {
      await (gate?.future ?? Future<void>.value());
      expect(answers, isNotEmpty, reason: 'unexpected request $uri');
      final Object answer = answers.removeAt(0);
      if (answer is OrbitTransportFault) throw OrbitTransportException(answer);
      return answer as OrbitHttpResponse;
    } finally {
      open--;
    }
  }

  void body(String text) => answers.add(OrbitHttpResponse(200, body: utf8.encode(text)));

  void status(int code, {Duration? retryAfter}) => answers.add(OrbitHttpResponse(code, retryAfter: retryAfter));
}

/// A made-up SBDB response in the documented shape.
Map<String, dynamic> _sbdb({
  String spkid = '20999999',
  String des = '999999',
  String fullname = '999999 Testoid',
  String kind = 'an',
  String? prefix,
}) =>
    <String, dynamic>{
      'signature': <String, dynamic>{'version': '1.3', 'source': 'NASA/JPL Small-Body Database (SBDB) API'},
      'object': <String, dynamic>{
        'spkid': spkid,
        'des': des,
        'fullname': fullname,
        'kind': kind,
        'prefix': prefix,
        'orbit_id': '7',
      },
      'orbit': <String, dynamic>{
        'orbit_id': '7',
        'epoch': '2461393.5',
        'equinox': 'J2000',
        'source': 'JPL',
        'producer': 'Nobody',
        'condition_code': '0',
        'data_arc': '4000',
        'first_obs': '2001-??-??',
        'last_obs': '2026-12-01',
        'soln_date': '2026-12-02 01:02:03',
        'not_valid_before': null,
        'not_valid_after': null,
        'model_pars': <dynamic>[
          <String, dynamic>{'name': 'A2', 'value': '1.0E-12'},
        ],
        'elements': <dynamic>[
          for (final (String name, String value, String? units) in <(String, String, String?)>[
            ('e', '.15', null),
            ('q', '2.1', 'au'),
            ('i', '7.25', 'deg'),
            ('om', '80.5', 'deg'),
            ('w', '73.25', 'deg'),
            ('tp', '2461500.25', 'TDB'),
            ('ma', '1.0', 'deg'),
          ])
            <String, dynamic>{'name': name, 'value': value, 'units': units},
        ],
      },
      'phys_par': <dynamic>[
        <String, dynamic>{'name': 'H', 'value': '9.5'},
        <String, dynamic>{'name': 'G', 'value': '0.15'},
      ],
    };

Map<String, dynamic> _part(Map<String, dynamic> response, String name) => response[name] as Map<String, dynamic>;

Map<String, dynamic> _element(Map<String, dynamic> response, String name) =>
    (_part(response, 'orbit')['elements'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .singleWhere((Map<String, dynamic> e) => e['name'] == name);

final SbdbTarget _asteroid = SbdbTarget.designation('999999')!;

SbdbSolution _solution(OrbitFetchResult result) {
  expect(result, isA<OrbitFetched>(), reason: '$result');
  return (result as OrbitFetched).orbit as SbdbSolution;
}

Matcher _not(OrbitFetchFailure failure) =>
    isA<OrbitNotFetched>().having((OrbitNotFetched r) => r.failure, 'failure', failure);

/// A policy store that can be made to fail.
class _MemoryStore implements IProviderPolicyStore {
  String? value;
  bool readFails = false;
  bool writeFails = false;
  int writes = 0;

  @override
  Future<String?> read() async => readFails ? throw const FileSystemException('unreadable') : value;

  @override
  Future<void> write(String next) async {
    writes++;
    if (writeFails) throw const FileSystemException('full');
    value = next;
  }
}

/// A made-up element set in CelesTrak's CSV shape.
Map<String, String> _gp([Map<String, String> changes = const <String, String>{}]) => <String, String>{
      'OBJECT_NAME': 'TESTSAT 1',
      'OBJECT_ID': '2099-001A',
      'EPOCH': '2026-12-19T06:00:00.123456',
      'MEAN_MOTION': '14.20000000',
      'ECCENTRICITY': '.00100000',
      'INCLINATION': '51.6000',
      'RA_OF_ASC_NODE': '100.0000',
      'ARG_OF_PERICENTER': '90.0000',
      'MEAN_ANOMALY': '270.0000',
      'EPHEMERIS_TYPE': '0',
      'CLASSIFICATION_TYPE': 'U',
      'NORAD_CAT_ID': '999999001',
      'ELEMENT_SET_NO': '999',
      'REV_AT_EPOCH': '100',
      'BSTAR': '.10000000E-3',
      'MEAN_MOTION_DOT': '.1E-5',
      'MEAN_MOTION_DDOT': '0',
      ...changes,
    };

Map<String, String> _catalogueRow({String number = '999999001', String decay = ''}) => <String, String>{
      'OBJECT_NAME': 'TESTSAT 1',
      'OBJECT_ID': '2099-001A',
      'NORAD_CAT_ID': number,
      'OBJECT_TYPE': 'PAY',
      'OPS_STATUS_CODE': '',
      'OWNER': 'TEST',
      'LAUNCH_DATE': '2099-01-01',
      'LAUNCH_SITE': 'TEST',
      'DECAY_DATE': decay,
      'PERIOD': '',
      'INCLINATION': '',
      'APOGEE': '',
      'PERIGEE': '',
      'RCS': '',
      'DATA_STATUS_CODE': 'NCE',
      'ORBIT_CENTER': 'EA',
      'ORBIT_TYPE': 'ORB',
    };

String _csv(Map<String, String> row) => '${row.keys.join(',')}\r\n${row.values.join(',')}\r\n';

final NoradCatalogNumber _satellite = NoradCatalogNumber.tryParse('999999001')!;
final NoradCatalogNumber _second = NoradCatalogNumber.tryParse('999999002')!;

CelestrakSolution _elementSet(OrbitFetchResult result) {
  expect(result, isA<OrbitFetched>(), reason: '$result');
  return (result as OrbitFetched).orbit as CelestrakSolution;
}

/// A discovery transport that records what it is asked and answers from a handler.
class _FakeDiscovery implements IDiscoveryProviderTransport {
  bool supported = true;
  final List<Uri> asked = <Uri>[];
  final List<String> agents = <String>[];
  int open = 0;
  int mostOpen = 0;

  /// Answers a request. Defaults to an empty 200.
  Future<OrbitHttpResponse> Function(Uri uri, void Function(int status, [Duration? retryAfter]) onStatus, Future<void> abort)? handler;

  @override
  bool get isSupported => supported;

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
    agents.add(userAgent);
    open++;
    if (open > mostOpen) mostOpen = open;
    try {
      final Future<OrbitHttpResponse> Function(Uri, void Function(int, [Duration?]), Future<void>)? run = handler;
      if (run == null) return OrbitHttpResponse(200, body: Uint8List.fromList(<int>[111, 107]));
      return await run(uri, onStatus ?? (int _, [Duration? __]) {}, abortTrigger);
    } finally {
      open--;
    }
  }
}

/// Waits for [gate], or throws [DiscoveryCancelled] when [abort] completes first.
Future<OrbitHttpResponse> _waitOrAbort(Completer<OrbitHttpResponse> gate, Future<void> abort, {int? seen}) =>
    Future.any<OrbitHttpResponse>(<Future<OrbitHttpResponse>>[
      gate.future,
      abort.then<OrbitHttpResponse>((_) => throw DiscoveryCancelled(observedStatus: seen)),
    ]);

/// A service policy record that decides what it is told to and remembers what it was asked.
class _FakePolicy implements ICatalogueServicePolicy {
  CatalogueServiceAdmission admission = CatalogueServiceAdmission.proceed;
  bool throwing = false;
  void Function()? onAdmit;
  final List<Map<String, String>> admitted = <Map<String, String>>[];
  final List<int> statuses = <int>[];
  final List<OrbitTransportFault> noAnswer = <OrbitTransportFault>[];
  final List<Map<String, String>> notSent = <Map<String, String>>[];

  @override
  Future<CatalogueServiceAdmission> admit(CatalogueSearchOperation operation, Map<String, String> parameters) async {
    if (throwing) throw StateError('unreadable');
    admitted.add(parameters);
    onAdmit?.call();
    return admission;
  }

  @override
  Future<void> reportStatus(CatalogueSearchOperation operation, Map<String, String> parameters, int status) async {
    // A slow write: the exchange must still wait for it.
    await Future<void>.delayed(Duration.zero);
    statuses.add(status);
  }

  @override
  Future<void> reportNoAnswer(CatalogueSearchOperation operation, Map<String, String> parameters, OrbitTransportFault fault) async =>
      noAnswer.add(fault);

  @override
  Future<void> reportNotSent(CatalogueSearchOperation operation, Map<String, String> parameters) async => notSent.add(parameters);
}

/// A client that records its requests and whether it was closed.
class _RecordingClient extends http.BaseClient {
  _RecordingClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  final List<http.BaseRequest> sent = <http.BaseRequest>[];
  bool closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    sent.add(request);
    return handler(request);
  }

  @override
  void close() => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('access', () {
    test('only the approved product, version and project address is a contact', () {
      expect(OrbitProviderAccess.userAgentFor('1.0.0'), _agent);
      expect(_cleared.userAgent, _agent);
      for (final String other in <String>[
        '',
        'Astr/1.0.0',
        'Astr/1.0 (https://github.com/vansh-fyi/Astr)',
        'Astr/1.0.0 (someone@example.com)',
        '$_agent someone@example.com',
        'Astr/1.0.0 (https://github.com/someone/Astr)',
        'Astr/1.0.0\r\nX: y (https://github.com/vansh-fyi/Astr)',
      ]) {
        expect(OrbitProviderAccess.from(sourceApproved: true, userAgent: other).userAgent, isNull, reason: other);
      }
      expect(OrbitProviderAccess.from(sourceApproved: false, userAgent: _agent).userAgent, isNull);
    });
  });

  group('SBDB target', () {
    test('takes exact identifiers only', () {
      for (final String des in <String>[
        '4',
        '999999',
        '10P',
        '73P-C',
        '1I',
        'C/2025 N1',
        'C/2019 Y4-B',
        'P/2010 B2',
        '2009 FD',
        '2024 YR4',
        '6743 P-L',
      ]) {
        expect(SbdbTarget.designation(des)?.value, des, reason: des);
      }
      expect(SbdbTarget.spkId('20000433')?.parameter, 'spk');
      for (final String other in <String>['', 'Eros', '10P*', '4&phys-par=1', ' 4', '04', 'C/2025', '2025 N1']) {
        expect(SbdbTarget.designation(other), isNull, reason: other);
      }
      for (final String other in <String>['', '433', '20000433x', '-2000433', '02000433']) {
        expect(SbdbTarget.spkId(other), isNull, reason: other);
      }
    });
  });

  group('SBDB client', () {
    late _FakeTransport transport;
    late _Clock clock;
    late SbdbOrbitClient sut;

    setUp(() {
      transport = _FakeTransport();
      clock = _Clock();
      sut = SbdbOrbitClient(transport: transport, access: _cleared, now: clock.call);
    });

    test('asks for one object at the fixed address with full precision', () async {
      transport.body(jsonEncode(_sbdb()));

      await sut.fetch(_asteroid);

      expect(transport.asked.single.toString(),
          'https://ssd-api.jpl.nasa.gov/sbdb.api?des=999999&full-prec=true&phys-par=true&nv-fmt=jd');
      expect(transport.agents.single, _agent);
      expect(transport.limits.single, SbdbOrbitClient.maxBytes);
    });

    test('gives the identity and the solution of the object asked for', () async {
      final String body = jsonEncode(_sbdb());
      transport.body(body);

      final SbdbSolution solution = _solution(await sut.fetch(_asteroid));

      expect(
          solution.identity,
          const ProviderIdentity(
            namespace: AliasNamespace.sbdb,
            providerId: '20999999',
            name: '999999 Testoid',
            family: ObjectFamily.smallBody,
            designation: '999999',
          ));
      expect(solution.solutionId, '7');
      expect(solution.fetchedAt, _start);
      expect(utf8.decode(solution.payload), body);
      expect(solution.payloadSha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(solution.lastObservation, '2026-12-01');
      expect(solution.authority, 'JPL');
      expect(solution.modelParameters, <String>['A2']);

      final SmallBodyOrbitInput input = solution.inputFor(_id);
      expect(input.objectId, _id);
      expect(input.source, SmallBodyObserving.source);
      expect(input.schemaVersion, SmallBodyObserving.schemaVersion);
      expect(input.solutionId, '7');
      expect(input.kind, SmallBodyKind.asteroid);
      expect(input.epoch, DateTime.utc(2026, 12, 19));
      expect(input.epochScale, OrbitTimeScale.tdb);
      expect(input.fetchedAt, _start);
      expect(
          input.elements,
          const ConicElements(
            perihelionDistanceAu: 2.1,
            eccentricity: 0.15,
            inclinationDegrees: 7.25,
            ascendingNodeDegrees: 80.5,
            argumentOfPerihelionDegrees: 73.25,
            perihelionTimeJdTdb: 2461500.25,
          ));
      expect(input.conditionCode, 0);
      expect(input.dataArcDays, 4000);
      expect(input.photometry, const AsteroidPhotometry(absoluteMagnitude: 9.5, slope: 0.15));
      expect(input.notValidBefore, isNull);
      expect(input.notValidAfter, isNull);
    });

    test('keeps a fragment of an unnumbered comet as its own object', () async {
      final Map<String, dynamic> response = _sbdb(
          spkid: '1009999', des: '2099 Z1-B', fullname: 'C/2099 Z1-B (Test)', kind: 'cu', prefix: 'C');
      response['phys_par'] = <dynamic>[
        <String, dynamic>{'name': 'M1', 'value': '8.1'},
        <String, dynamic>{'name': 'K1', 'value': '7.5'},
      ];
      transport.body(jsonEncode(response));

      final SbdbSolution solution = _solution(await sut.fetch(SbdbTarget.designation('C/2099 Z1-B')!));

      expect(solution.identity.designation, 'C/2099 Z1-B');
      expect(solution.identity.fragment, 'B');
      expect(solution.kind, SmallBodyKind.comet);
      expect(solution.photometry, const CometPhotometry(totalMagnitude: 8.1, slope: 7.5));
    });

    test('leaves brightness unknown when a parameter is missing or unreadable', () async {
      final Map<String, dynamic> response = _sbdb();
      response['phys_par'] = <dynamic>[
        <String, dynamic>{'name': 'H', 'value': '9.5'},
        <String, dynamic>{'name': 'G', 'value': 'NaN'},
      ];
      transport.body(jsonEncode(response));

      expect(_solution(await sut.fetch(_asteroid)).photometry, isNull);
    });

    test('rejects an answer for anything but the object and solution asked', () async {
      final List<(SbdbTarget, Map<String, dynamic>)> cases = <(SbdbTarget, Map<String, dynamic>)>[
        (_asteroid, _sbdb(des: '999998')),
        (SbdbTarget.spkId('2999999')!, _sbdb()),
        // A comet's designation must not be answered by an asteroid, or the reverse.
        (SbdbTarget.designation('C/2099 Z1')!, _sbdb(des: '2099 Z1')),
        (SbdbTarget.designation('2099 ZA1')!, _sbdb(des: '2099 ZA1', kind: 'cu', prefix: 'C')),
        (SbdbTarget.designation('73P')!, _sbdb(des: '73P-C', kind: 'cn', prefix: 'P')),
        (_asteroid, _sbdb()..update('orbit', (dynamic o) => <String, dynamic>{...o as Map<String, dynamic>, 'orbit_id': '8'})),
      ];
      for (final (SbdbTarget target, Map<String, dynamic> response) in cases) {
        transport.body(jsonEncode(response));

        expect(await sut.fetch(target), _not(OrbitFetchFailure.identityMismatch), reason: '$target');
      }
    });

    test('rejects what it cannot read exactly', () async {
      String change(void Function(Map<String, dynamic> response) apply) {
        final Map<String, dynamic> response = _sbdb();
        apply(response);
        return jsonEncode(response);
      }

      final Map<OrbitFetchFailure, List<String>> cases = <OrbitFetchFailure, List<String>>{
        OrbitFetchFailure.unsupportedVersion: <String>[
          change((Map<String, dynamic> r) => _part(r, 'signature')['version'] = '1.4'),
        ],
        OrbitFetchFailure.unsupportedSolution: <String>[
          change((Map<String, dynamic> r) => _part(r, 'orbit')['equinox'] = 'B1950'),
          change((Map<String, dynamic> r) => _element(r, 'q')['units'] = 'km'),
          change((Map<String, dynamic> r) => _element(r, 'tp')['units'] = 'UTC'),
          change((Map<String, dynamic> r) => _element(r, 'i')['units'] = 'rad'),
        ],
        OrbitFetchFailure.malformed: <String>[
          '',
          'not json',
          '[]',
          '{}',
          change((Map<String, dynamic> r) => r.remove('signature')),
          change((Map<String, dynamic> r) => r.remove('orbit')),
          change((Map<String, dynamic> r) => _part(r, 'object')['kind'] = 'xx'),
          change((Map<String, dynamic> r) => _part(r, 'object')['spkid'] = 20999999),
          change((Map<String, dynamic> r) => _part(r, 'object')['fullname'] = 'x' * 201),
          change((Map<String, dynamic> r) => _element(r, 'e')['value'] = 'NaN'),
          change((Map<String, dynamic> r) => _element(r, 'e')['value'] = '-0.1'),
          change((Map<String, dynamic> r) => _element(r, 'i')['value'] = '181'),
          change((Map<String, dynamic> r) => _element(r, 'q')['value'] = '0'),
          change((Map<String, dynamic> r) => _element(r, 'ma')['name'] = 'e'),
          change((Map<String, dynamic> r) => (_part(r, 'orbit')['elements'] as List<dynamic>).removeAt(1)),
          change((Map<String, dynamic> r) => _part(r, 'orbit')['epoch'] = '61393.0'),
          change((Map<String, dynamic> r) => _part(r, 'orbit')['condition_code'] = '10'),
          change((Map<String, dynamic> r) => _part(r, 'orbit')['data_arc'] = '-1'),
          change((Map<String, dynamic> r) => _part(r, 'orbit')['not_valid_after'] = '2027-Jan-01'),
          // A message that is not the documented one proves nothing.
          jsonEncode(<String, dynamic>{'signature': _sbdb()['signature'], 'message': 'database offline'}),
        ],
        OrbitFetchFailure.ambiguous: <String>[
          jsonEncode(<String, dynamic>{'signature': _sbdb()['signature'], 'code': 300, 'list': <dynamic>[]}),
        ],
        OrbitFetchFailure.noRecord: <String>[
          jsonEncode(
              <String, dynamic>{'signature': _sbdb()['signature'], 'message': 'specified object was not found'}),
        ],
      };
      for (final MapEntry<OrbitFetchFailure, List<String>> entry in cases.entries) {
        for (final String body in entry.value) {
          expect(SbdbOrbitParser.parse(utf8.encode(body), _asteroid, fetchedAt: _start), _not(entry.key),
              reason: body);
        }
      }
      expect(SbdbOrbitParser.parse(Uint8List.fromList(<int>[0xff, 0xfe]), _asteroid, fetchedAt: _start),
          _not(OrbitFetchFailure.malformed));
    });

    test('makes no request from a browser or without clearance', () async {
      transport.supported = false;
      expect(await sut.fetch(_asteroid), _not(OrbitFetchFailure.unsupportedPlatform));

      transport.supported = true;
      final SbdbOrbitClient uncleared =
          SbdbOrbitClient(transport: transport, access: const OrbitProviderAccess.denied(), now: clock.call);
      expect(await uncleared.fetch(_asteroid), _not(OrbitFetchFailure.notApproved));

      final SbdbOrbitClient browser =
          SbdbOrbitClient(transport: createOrbitProviderTransport(isWeb: true), access: _cleared);
      expect(await browser.fetch(_asteroid), _not(OrbitFetchFailure.unsupportedPlatform));
      expect(createOrbitProviderTransport(isWeb: false), isA<HttpOrbitProviderTransport>());
      expect(transport.asked, isEmpty);
    });

    test('shares one answer between equal requests and opens one request at a time', () async {
      transport
        ..gate = Completer<void>()
        ..body(jsonEncode(_sbdb()))
        ..body(jsonEncode(_sbdb(des: '999998')));

      final Future<OrbitFetchResult> first = sut.fetch(_asteroid);
      final Future<OrbitFetchResult> same = sut.fetch(SbdbTarget.designation('999999')!);
      final Future<OrbitFetchResult> other = sut.fetch(SbdbTarget.designation('999998')!);
      await pumpEventQueue();
      expect(transport.asked, hasLength(1));
      transport.gate!.complete();

      expect(identical(await first, await same), isTrue);
      expect(_solution(await other).identity.designation, '999998');
      expect(transport.asked, hasLength(2));
      expect(transport.mostOpen, 1);
    });

    test('waits after a server failure, longer each time, and never retries itself', () async {
      transport.status(503);
      final OrbitFetchResult failed = await sut.fetch(_asteroid);
      expect(failed, _not(OrbitFetchFailure.providerError));
      expect((failed as OrbitNotFetched).httpStatus, 503);
      expect(failed.retryAt, _start.add(const Duration(minutes: 1)));
      expect(transport.asked, hasLength(1));

      // The wait is for the provider, so another object waits too.
      expect(await sut.fetch(SbdbTarget.designation('999998')!), _not(OrbitFetchFailure.backingOff));
      expect(transport.asked, hasLength(1));

      clock.advance(const Duration(minutes: 1));
      transport.status(500);
      expect((await sut.fetch(_asteroid) as OrbitNotFetched).retryAt, clock.time.add(const Duration(minutes: 2)));

      clock.advance(const Duration(minutes: 2));
      transport.status(429, retryAfter: const Duration(hours: 3));
      expect((await sut.fetch(_asteroid) as OrbitNotFetched).retryAt, clock.time.add(const Duration(hours: 3)));

      clock.advance(const Duration(hours: 3));
      transport.status(403);
      expect((await sut.fetch(_asteroid) as OrbitNotFetched).retryAt, clock.time.add(const Duration(hours: 1)));

      clock.advance(const Duration(hours: 1));
      transport.body(jsonEncode(_sbdb()));
      _solution(await sut.fetch(_asteroid));
      transport.status(503);
      expect((await sut.fetch(_asteroid) as OrbitNotFetched).retryAt, clock.time.add(const Duration(minutes: 1)),
          reason: 'a success resets the wait');
    });

    test('treats a redirect as a failure and follows nothing', () async {
      transport.status(301);

      final OrbitFetchResult result = await sut.fetch(_asteroid);

      expect(result, _not(OrbitFetchFailure.providerError));
      expect(transport.asked, hasLength(1));
    });

    test('backs off shortly after an outage', () async {
      transport.answers.add(OrbitTransportFault.offline);
      expect(await sut.fetch(_asteroid), _not(OrbitFetchFailure.offline));
      expect(await sut.fetch(_asteroid), _not(OrbitFetchFailure.backingOff));

      clock.advance(const Duration(seconds: 5));
      transport.answers.add(OrbitTransportFault.timeout);
      final OrbitNotFetched slow = await sut.fetch(_asteroid) as OrbitNotFetched;
      expect(slow.failure, OrbitFetchFailure.timeout);
      expect(slow.retryAt, clock.time.add(const Duration(seconds: 10)));
      expect(transport.asked, hasLength(2));
    });

    test('does not ask again for an hour what will not change', () async {
      final Map<OrbitFetchFailure, void Function()> answers = <OrbitFetchFailure, void Function()>{
        OrbitFetchFailure.ambiguous: () => transport.status(300),
        OrbitFetchFailure.rejected: () => transport.status(400),
        OrbitFetchFailure.tooLarge: () => transport.answers.add(OrbitTransportFault.tooLarge),
        OrbitFetchFailure.malformed: () => transport.body('{'),
      };
      for (final MapEntry<OrbitFetchFailure, void Function()> entry in answers.entries) {
        final SbdbOrbitClient client = SbdbOrbitClient(transport: transport, access: _cleared, now: clock.call);
        transport.asked.clear();
        entry.value();

        expect(await client.fetch(_asteroid), _not(entry.key));
        expect(await client.fetch(_asteroid), _not(entry.key));
        expect(transport.asked, hasLength(1), reason: entry.key.name);

        clock.advance(const Duration(hours: 1));
        transport.body(jsonEncode(_sbdb()));
        _solution(await client.fetch(_asteroid));
      }
    });

    test('a changed API version stops requests for every object for a while', () async {
      transport.body(jsonEncode(_sbdb()..update('signature', (dynamic o) => <String, dynamic>{...o as Map<String, dynamic>, 'version': '2.0'})));
      expect(await sut.fetch(_asteroid), _not(OrbitFetchFailure.unsupportedVersion));

      expect(await sut.fetch(SbdbTarget.designation('999998')!), _not(OrbitFetchFailure.backingOff));
      expect(transport.asked, hasLength(1));
    });

    test('keeps elements, payload and contact out of its text', () async {
      transport.body(jsonEncode(_sbdb()));
      expect('${await sut.fetch(_asteroid)}', 'OrbitFetched');
      transport.status(503);
      expect('${await sut.fetch(SbdbTarget.designation('999998')!)}', 'OrbitNotFetched(providerError, HTTP 503)');
      expect('${const OrbitTransportException(OrbitTransportFault.offline)}', 'OrbitTransportException: offline');
    });
  });

  group('the computed result', () {
    late JplObservingEphemeris ephemeris;
    late SmallBodyObserving model;

    setUpAll(() async {
      tzdata.initializeTimeZones();
      final SpkType2 kernel = await BundledKernel.load(rootBundle);
      ephemeris = JplObservingEphemeris(loadKernel: () async => kernel);
      model = SmallBodyObserving(ephemeris: ephemeris, loadKernel: () async => kernel);
    });

    Future<CatalogueObservation<CelestialPosition>> look(Map<String, dynamic> response) {
      final SbdbSolution solution =
          _solution(SbdbOrbitParser.parse(utf8.encode(jsonEncode(response)), _asteroid, fetchedAt: _start));
      final SmallBodyOrbitInput orbit = solution.inputFor(_id);
      return model.position(
        CatalogueObservationRequest(
          objectId: _id,
          site: const AstronomyObserverSite(latitudeDegrees: 51.5, longitudeDegrees: 0, timeZoneId: 'UTC'),
          instant: DateTime.utc(2026, 12, 21),
          orbit: orbit,
        ),
        orbit,
        name: solution.identity.name,
        identity: const Provenance(provider: 'jpl-sbdb', schemaVersion: 1),
      );
    }

    test('a fetched solution passes the model gates and gives a position', () async {
      expect(await look(_sbdb()), isA<CatalogueObservationComputed<CelestialPosition>>());
    });

    test("is refused outside the source's own validity limits", () async {
      for (final (String key, String julian) in <(String, String)>[
        ('not_valid_before', '2461396.5'),
        ('not_valid_after', '2461394.5'),
      ]) {
        final CatalogueObservation<CelestialPosition> answer = await look(_sbdb()..update('orbit', (dynamic o) => <String, dynamic>{...o as Map<String, dynamic>, key: julian}));

        expect((answer as CatalogueObservationUnsupported<CelestialPosition>).cause,
            CatalogueUnsupportedCause.orbitOutsideValidity,
            reason: key);
      }
    });
  });

  group('parseRetryAfter', () {
    final DateTime now = DateTime.utc(2026, 10, 21, 7, 26);

    Duration? parse(String? text, {DateTime? at}) => parseRetryAfter(text, now: at ?? now);

    test('reads whole seconds, ignoring surrounding space', () {
      expect(parse('120'), const Duration(seconds: 120));
      expect(parse(' 30 '), const Duration(seconds: 30));
      expect(parse('0000000045'), const Duration(seconds: 45));
    });

    test('reads the HTTP date form as the time from now', () {
      expect(parse('Wed, 21 Oct 2026 07:28:00 GMT'), const Duration(seconds: 120));
      expect(parse('Wed, 21 Oct 2026 07:28:00 GMT', at: DateTime.utc(2026, 10, 21, 7, 28)), isNull);
      expect(parse('Wed, 21 Oct 2026 07:28:00 GMT', at: DateTime.utc(2026, 10, 21, 7, 29)), isNull);
    });

    test('a zero, a signed, fractional, exponent or listed value and garbage are no wait', () {
      for (final String? text in <String?>[
        null,
        '',
        '   ',
        '0',
        '00',
        '-5',
        '+5',
        '5.5',
        '1e3',
        '0x10',
        'soon',
        '120, 120',
        '120 seconds',
        '0000000000000',
      ]) {
        expect(parse(text), isNull, reason: '"$text"');
      }
    });

    test('an obsolete, two digit year, rolled-over or malformed date is no wait', () {
      for (final String text in <String>[
        'Wednesday, 21-Oct-26 07:28:00 GMT',
        'Wed Oct 21 07:28:00 2026',
        'Wed, 21 Oct 26 07:28:00 GMT',
        'Wed, 32 Oct 2026 07:28:00 GMT',
        'Wed, 31 Nov 2026 07:28:00 GMT',
        'Wed, 21 Oct 2026 25:28:00 GMT',
        'Wed, 21 Oct 2026 07:61:00 GMT',
        'Wed, 21 Oct 2026 07:28:60 GMT',
        'Wed, 21 Oct 2026 07:28:00 UTC',
        'Wed, 21 Oct 2026 07:28:00',
        'Xyz, 21 Oct 2026 07:28:00 GMT',
        'Wed, 21 Foo 2026 07:28:00 GMT',
        'Wed, 21 Oct 2026 07:28:00 GMT, Wed, 21 Oct 2026 07:28:00 GMT',
      ]) {
        expect(parse(text), isNull, reason: text);
      }
    });

    test('a huge value is clamped to 7 days, never negative and never an overflow', () {
      expect(parse('999999999999'), const Duration(days: 7));
      expect(parse('9' * 400), const Duration(days: 7), reason: 'too long to parse as a number, still a very long wait');
      expect(parse('9999999999'), const Duration(days: 7));
      expect(parse('604801'), const Duration(days: 7));
      expect(parse('604800'), const Duration(days: 7));
      expect(parse('604799'), const Duration(seconds: 604799));
      expect(parse('Fri, 31 Dec 9999 23:59:59 GMT'), const Duration(days: 7));
      for (final String text in <String>['1', '9999999999', 'Wed, 21 Oct 2026 07:28:00 GMT', 'Wed, 21 Oct 2020 07:28:00 GMT']) {
        final Duration? wait = parse(text);
        expect(wait == null || wait > Duration.zero, isTrue, reason: text);
      }
    });
  });

  group('HTTP transport', () {
    final Uri target = _asteroid.uri;

    HttpOrbitProviderTransport transport(
            Future<http.StreamedResponse> Function(http.BaseRequest request) answer) =>
        HttpOrbitProviderTransport(
            createClient: () => MockClient.streaming((http.BaseRequest request, _) => answer(request)));

    Future<OrbitHttpResponse> get(HttpOrbitProviderTransport sut,
            {Uri? uri, int maxBytes = 8, Duration timeout = const Duration(seconds: 5)}) =>
        sut.get(uri ?? target, userAgent: _agent, timeout: timeout, maxBytes: maxBytes);

    Matcher fault(OrbitTransportFault expected) => throwsA(
        isA<OrbitTransportException>().having((OrbitTransportException e) => e.fault, 'fault', expected));

    http.StreamedResponse chunks(int status, List<String> parts, {Map<String, String>? headers, int? length}) =>
        http.StreamedResponse(Stream<List<int>>.fromIterable(parts.map(utf8.encode)), status,
            headers: headers ?? const <String, String>{}, contentLength: length);

    test('sends one GET with the contact and no redirect following', () async {
      final List<http.BaseRequest> sent = <http.BaseRequest>[];
      final OrbitHttpResponse response = await get(transport((http.BaseRequest request) async {
        sent.add(request);
        return chunks(200, <String>['ab', 'cd']);
      }));

      expect(utf8.decode(response.body!), 'abcd');
      expect(sent.single.method, 'GET');
      expect(sent.single.url, target);
      expect(sent.single.followRedirects, isFalse);
      expect(sent.single.headers, <String, String>{'User-Agent': _agent});
    });

    test('drops the body of any other status and reads the stated wait', () async {
      for (final int status in <int>[301, 403, 404, 500, 503]) {
        final OrbitHttpResponse response = await get(transport(
            (_) async => chunks(status, <String>['x' * 100], headers: <String, String>{'retry-after': '30'})));

        expect(response.status, status);
        expect(response.body, isNull);
        expect(response.retryAfter, const Duration(seconds: 30));
      }
    });

    test('stops at the byte limit, whether declared or streamed', () async {
      await expectLater(
          get(transport((_) async => chunks(200, <String>['abcde', 'fghi']))), fault(OrbitTransportFault.tooLarge));
      await expectLater(get(transport((_) async => chunks(200, <String>['a'], length: 9))),
          fault(OrbitTransportFault.tooLarge));
    });

    test('tells a timeout, an outage and a broken answer apart', () async {
      await expectLater(
          get(transport((_) => Completer<http.StreamedResponse>().future), timeout: const Duration(milliseconds: 20)),
          fault(OrbitTransportFault.timeout));
      await expectLater(get(transport((_) async => throw http.ClientException('unreachable'))),
          fault(OrbitTransportFault.offline));
      await expectLater(
          get(transport((_) async => http.StreamedResponse(
              Stream<List<int>>.error(http.ClientException('reset')), 200))),
          fault(OrbitTransportFault.interrupted));
    });

    test('refuses any address but the two providers over HTTPS', () async {
      int sent = 0;
      final HttpOrbitProviderTransport sut = transport((_) async {
        sent++;
        return chunks(200, <String>[]);
      });
      for (final String address in <String>[
        'http://ssd-api.jpl.nasa.gov/sbdb.api',
        'https://celestrak.com/NORAD/elements/gp.php',
        'https://celestrak.org.example.com/',
        'https://user@celestrak.org/',
        'https://celestrak.org:8443/',
      ]) {
        await expectLater(get(sut, uri: Uri.parse(address)), fault(OrbitTransportFault.unsupported));
      }
      expect(sent, 0);
    });
  });

  group('catalogue discovery operations', () {
    final CatalogueSearchQuery satQuery = CatalogueSearchQuery.parse('NORAD 25544');
    final DateTime t0 = DateTime.utc(2026, 12, 25, 12);
    late _FakeDiscovery transport;
    DateTime clock = t0;

    setUp(() {
      transport = _FakeDiscovery();
      clock = t0;
    });

    CatalogueSearchProviderRegistry registry({
      Iterable<String> cleared = const <String>[],
      String? userAgent = _agent,
    }) =>
        CatalogueSearchProviderRegistry(
          transport: transport,
          clearance: CatalogueSearchClearance.of(cleared),
          userAgent: userAgent,
          now: () => clock,
        );

    final Iterable<String> every = CatalogueSearchProviderRegistry.operations.map((CatalogueSearchOperation o) => o.id);
    CatalogueSearchCancellation fresh() => CatalogueSearchCancellation();

    Map<String, String> sample(CatalogueSearchOperation op) => <String, String>{
          for (final String key in op.requiredParameters.isEmpty ? <String>{op.allowedParameters.first} : op.requiredParameters)
            key: 'x',
        };

    test('registers only fixed HTTPS hosts, paths and parameters', () {
      final Set<String> ids = <String>{};
      for (final CatalogueSearchOperation op in CatalogueSearchProviderRegistry.operations) {
        expect(ids.add(op.id), isTrue, reason: 'unique id ${op.id}');
        expect(HttpOrbitProviderTransport.discoveryHosts, contains(op.host), reason: op.id);
        expect(op.path, startsWith('/'), reason: op.id);
        expect(op.port, 443);
        expect(op.allowedParameters, containsAll(op.requiredParameters), reason: op.id);
        expect(op.allowedParameters, isNotEmpty, reason: op.id);
        final Uri uri = op.uriFor(sample(op))!;
        expect(uri.scheme, 'https');
        expect(uri.host, op.host);
        expect(uri.port, 443);
        expect(uri.path, op.path);
        expect(uri.userInfo, isEmpty);
      }
      // Every source a declared exact group names has an operation behind it.
      final Set<String> sources = <String>{
        for (final CatalogueSearchOperation op in CatalogueSearchProviderRegistry.operations) op.sourceId,
      };
      for (final List<Set<String>> groups in kCatalogueDeclaredExactRemotes.values) {
        for (final Set<String> group in groups) {
          expect(sources, containsAll(group));
        }
      }
      expect(CatalogueSearchProviderRegistry.operation('jpl_sbdb_name'), CatalogueSearchProviderRegistry.jplSbdbName);
      expect(CatalogueSearchProviderRegistry.operation('nothing'), isNull);
    });

    test('nothing is cleared by default: refused, visibly unavailable, no connection', () async {
      final CatalogueSearchProviderRegistry sut = registry();
      for (final CatalogueSearchOperation op in CatalogueSearchProviderRegistry.operations) {
        final CatalogueSearchExchange answer = await sut.exchange(op, sample(op), cancellation: fresh());
        expect(answer.outcome, CatalogueSearchExchangeOutcome.notCleared, reason: op.id);
        expect(answer.dispatched, isFalse);
        expect(sut.availabilityOf(op), CatalogueSearchAvailability.notCleared);
        final CatalogueSearchSourceResult shown = sut.unavailableResult(op, satQuery)!;
        expect((shown.state, shown.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
        expect(shown.isConfirmedMissFor(satQuery), isFalse);
        expect(answer.statusResult(op.sourceId, satQuery), shown);
      }
      expect(transport.asked, isEmpty);
    });

    test('clearing one operation clears no other, not even one of the same service', () async {
      final CatalogueSearchProviderRegistry sut = registry(cleared: <String>['sesame_name']);

      expect(sut.availabilityOf(CatalogueSearchProviderRegistry.sesameName), CatalogueSearchAvailability.available);
      expect(sut.availabilityOf(CatalogueSearchProviderRegistry.sesameDesignation), CatalogueSearchAvailability.notCleared);
      expect(sut.availabilityOf(CatalogueSearchProviderRegistry.jplSbdbName), CatalogueSearchAvailability.notCleared);
      expect((await sut.exchange(CatalogueSearchProviderRegistry.sesameDesignation, <String, String>{'text': 'NGC 224'}, cancellation: fresh())).outcome,
          CatalogueSearchExchangeOutcome.notCleared);
      expect(transport.asked, isEmpty);
    });

    test('a missing or malformed contact string clears nothing', () async {
      for (final String? agent in <String?>[null, '', 'Astr/1.0.0 (mailto:someone@example.com)']) {
        final CatalogueSearchProviderRegistry sut = registry(cleared: every, userAgent: agent);
        final CatalogueSearchExchange answer =
            await sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'halley'}, cancellation: fresh());
        expect(answer.outcome, CatalogueSearchExchangeOutcome.notCleared, reason: '$agent');
      }
      expect(transport.asked, isEmpty);
    });

    test('a cleared operation sends its fixed address with the contact and nothing else', () async {
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      final CatalogueSearchExchange named = await sut.exchange(
          CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'C/2025 R3'}, cancellation: fresh());
      await sut.exchange(CatalogueSearchProviderRegistry.sesameName, <String, String>{'text': 'M31'}, cancellation: fresh());

      expect(named.outcome, CatalogueSearchExchangeOutcome.answered);
      expect(named.dispatched, isTrue);
      expect(named.statusResult('jpl_sbdb', satQuery), isNull);
      expect(transport.asked[0], Uri.https('ssd-api.jpl.nasa.gov', '/sbdb.api', <String, String>{'sstr': 'C/2025 R3'}));
      expect(transport.asked[1].toString(), 'https://cds.unistra.fr/cgi-bin/nph-sesame/-oI/SNV?M31');
      expect(transport.agents, <String>[_agent, _agent]);
    });

    test('an unlisted parameter, a missing one, a bad value or a forged operation dispatches zero', () async {
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      const CatalogueSearchOperation forged = CatalogueSearchOperation(
        id: 'jpl_sbdb_name',
        sourceId: 'jpl_sbdb',
        label: 'JPL',
        host: 'evil.example',
        path: '/sbdb.api',
        families: <ObjectFamily>{ObjectFamily.smallBody},
        allowedParameters: <String>{'sstr'},
      );
      final List<(CatalogueSearchOperation, Map<String, String>)> bad = <(CatalogueSearchOperation, Map<String, String>)>[
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a', 'callback': 'x'}),
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'full-prec': 'true'}),
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': ''}),
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a\nb'}),
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a' * (kCatalogueDiscoveryValueMaxChars + 1)}),
        (CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{}),
        (CatalogueSearchProviderRegistry.sesameName, <String, String>{'sstr': 'M31'}),
        (forged, <String, String>{'sstr': 'halley'}),
      ];
      for (final (CatalogueSearchOperation op, Map<String, String> parameters) in bad) {
        final CatalogueSearchExchange answer = await sut.exchange(op, parameters, cancellation: fresh());
        expect(answer.outcome, CatalogueSearchExchangeOutcome.invalidRequest, reason: '${op.host} $parameters');
        expect(answer.dispatched, isFalse);
      }
      expect(transport.asked, isEmpty);
    });

    test('a platform without live access refuses before any connection', () async {
      transport.supported = false;
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      final CatalogueSearchExchange answer =
          await sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'halley'}, cancellation: fresh());

      expect(answer.outcome, CatalogueSearchExchangeOutcome.unsupportedPlatform);
      expect(answer.dispatched, isFalse);
      expect(answer.statusResult('jpl_sbdb', satQuery)!.state, CatalogueSourceState.unsupported);
      expect(transport.asked, isEmpty);
    });

    test('a cancellation before the call, or while queued, sends nothing; one request is open per service', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) => uri.queryParameters['sstr'] == 'first'
          ? _waitOrAbort(gate, abort)
          : Future<OrbitHttpResponse>.value(const OrbitHttpResponse(200));
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      final CatalogueSearchCancellation queued = fresh();
      final CatalogueSearchCancellation before = fresh()..cancel();

      final Future<CatalogueSearchExchange> first =
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'first'}, cancellation: fresh());
      final Future<CatalogueSearchExchange> second =
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'second'}, cancellation: queued);
      final Future<CatalogueSearchExchange> third =
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'third'}, cancellation: fresh());
      final CatalogueSearchExchange never =
          await sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'never'}, cancellation: before);
      await Future<void>.delayed(Duration.zero);
      expect(transport.asked.map((Uri u) => u.queryParameters['sstr']), <String?>['first']);

      queued.cancel();
      final CatalogueSearchExchange cancelled = await second;
      gate.complete(const OrbitHttpResponse(200));
      expect((await first).outcome, CatalogueSearchExchangeOutcome.answered);
      expect((await third).outcome, CatalogueSearchExchangeOutcome.answered);

      expect((cancelled.outcome, cancelled.dispatched), (CatalogueSearchExchangeOutcome.cancelled, false));
      expect((never.outcome, never.dispatched), (CatalogueSearchExchangeOutcome.cancelled, false));
      expect(transport.asked.map((Uri u) => u.queryParameters['sstr']), <String?>['first', 'third']);
      expect(transport.mostOpen, 1);
    });

    test('aborting the active exchange ends only its own; another service carries on', () async {
      final Completer<OrbitHttpResponse> jpl = Completer<OrbitHttpResponse>();
      final Completer<OrbitHttpResponse> celestrak = Completer<OrbitHttpResponse>();
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) =>
          _waitOrAbort(uri.host == 'celestrak.org' ? celestrak : jpl, abort);
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      final CatalogueSearchCancellation owner = fresh();

      final Future<CatalogueSearchExchange> aborted =
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a'}, cancellation: owner);
      final Future<CatalogueSearchExchange> other = sut.exchange(
          CatalogueSearchProviderRegistry.celestrakSatcatName, <String, String>{'NAME': 'ISS', 'FORMAT': 'CSV'},
          cancellation: fresh());
      await Future<void>.delayed(Duration.zero);
      expect(transport.mostOpen, 2);

      owner.cancel();
      final CatalogueSearchExchange result = await aborted;
      expect((result.outcome, result.dispatched), (CatalogueSearchExchangeOutcome.cancelled, true));
      expect(transport.open, 1);
      celestrak.complete(const OrbitHttpResponse(200));
      expect((await other).outcome, CatalogueSearchExchangeOutcome.answered);
    });

    test('a status that was seen counts for the stop even when the exchange is then cancelled', () async {
      final Completer<OrbitHttpResponse> gate = Completer<OrbitHttpResponse>();
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) {
        onStatus(503);
        return _waitOrAbort(gate, abort, seen: 503);
      };
      final List<String> seen = <String>[];
      final CatalogueSearchProviderRegistry sut = CatalogueSearchProviderRegistry(
        transport: transport,
        clearance: CatalogueSearchClearance.of(every),
        userAgent: _agent,
        now: () => clock,
        onStatus: (String source, int status) => seen.add('$source $status'),
      );
      final CatalogueSearchCancellation owner = fresh();
      final Future<CatalogueSearchExchange> first = sut.exchange(
          CatalogueSearchProviderRegistry.celestrakSatcatExact, <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'},
          cancellation: owner);
      final Future<CatalogueSearchExchange> queued = sut.exchange(
          CatalogueSearchProviderRegistry.celestrakSatcatName, <String, String>{'NAME': 'ISS', 'FORMAT': 'CSV'},
          cancellation: fresh());
      await Future<void>.delayed(Duration.zero);

      owner.cancel();
      final CatalogueSearchExchange cancelled = await first;
      // The one behind it never leaves: the stop applies to every request, queued ones included.
      final CatalogueSearchExchange behind = await queued;

      expect((cancelled.outcome, cancelled.status, cancelled.dispatched), (CatalogueSearchExchangeOutcome.cancelled, 503, true));
      expect((behind.outcome, behind.dispatched), (CatalogueSearchExchangeOutcome.stopped, false));
      expect(transport.asked, hasLength(1));
      expect(seen, <String>['celestrak_satcat 503']);
      expect(sut.stoppedStatusOf('celestrak_satcat'), 503);
      expect(sut.availabilityOf(CatalogueSearchProviderRegistry.celestrakSatcatExact), CatalogueSearchAvailability.stopped);
      // No time lifts it, and it shows as limited with no Retry state.
      clock = clock.add(const Duration(days: 3));
      expect(sut.availabilityOf(CatalogueSearchProviderRegistry.celestrakSatcatName), CatalogueSearchAvailability.stopped);
      expect(sut.unavailableResult(CatalogueSearchProviderRegistry.celestrakSatcatName, satQuery)!.state,
          CatalogueSourceState.rateLimited);
    });

    test('a status carried only by the cancellation still counts', () async {
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) =>
          throw const DiscoveryCancelled(observedStatus: 503);
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);

      final CatalogueSearchExchange answer = await sut.exchange(
          CatalogueSearchProviderRegistry.celestrakSatcatExact, <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'},
          cancellation: fresh());

      expect((answer.outcome, answer.status), (CatalogueSearchExchangeOutcome.cancelled, 503));
      expect(sut.stoppedStatusOf('celestrak_satcat'), 503);
    });

    group('a stated Retry-After (CR-02)', () {
      const CatalogueSearchOperation jpl = CatalogueSearchProviderRegistry.jplSbdbName;
      const Map<String, String> params = <String, String>{'sstr': 'halley'};

      CatalogueSearchProviderRegistry watching(List<String> seen) => CatalogueSearchProviderRegistry(
            transport: transport,
            clearance: CatalogueSearchClearance.of(every),
            userAgent: _agent,
            now: () => clock,
            onStatus: (String source, int status) => seen.add('$source $status'),
          );

      test('a wait carried by the status callback holds the service, also when the exchange is then cancelled', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429, const Duration(hours: 1));
          throw const DiscoveryCancelled(observedStatus: 429);
        };
        final List<String> seen = <String>[];
        final CatalogueSearchProviderRegistry sut = watching(seen);

        final CatalogueSearchExchange answer = await sut.exchange(jpl, params, cancellation: fresh());

        expect((answer.outcome, answer.status), (CatalogueSearchExchangeOutcome.cancelled, 429));
        expect(sut.blockedUntilOf('jpl_sbdb'), t0.add(const Duration(hours: 1)));
        expect(seen, <String>['jpl_sbdb 429'], reason: 'the status was recorded once');

        // One increment of the generic ladder: the next 429 that states nothing waits 2 minutes, not 4.
        clock = t0.add(const Duration(hours: 1, seconds: 1));
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429);
          return const OrbitHttpResponse(429);
        };
        await sut.exchange(jpl, params, cancellation: fresh());
        expect(sut.blockedUntilOf('jpl_sbdb'), clock.add(const Duration(minutes: 2)));
      });

      test('a wait stated only on the response replaces the generic step, with one notification and one increment', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429);
          return const OrbitHttpResponse(429, retryAfter: Duration(seconds: 90));
        };
        final List<String> seen = <String>[];
        final CatalogueSearchProviderRegistry sut = watching(seen);

        await sut.exchange(jpl, params, cancellation: fresh());

        expect(sut.blockedUntilOf('jpl_sbdb'), t0.add(const Duration(seconds: 90)));
        expect(seen, <String>['jpl_sbdb 429']);
        clock = t0.add(const Duration(seconds: 91));
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429);
          return const OrbitHttpResponse(429);
        };
        await sut.exchange(jpl, params, cancellation: fresh());
        expect(sut.blockedUntilOf('jpl_sbdb'), clock.add(const Duration(minutes: 2)));
      });

      test('a stated wait is capped at 24 hours', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(503, const Duration(days: 7));
          return const OrbitHttpResponse(503, retryAfter: Duration(days: 7));
        };
        final CatalogueSearchProviderRegistry sut = registry(cleared: every);
        await sut.exchange(jpl, params, cancellation: fresh());
        expect(sut.blockedUntilOf('jpl_sbdb'), t0.add(const Duration(hours: 24)));
      });

      test('a stated zero is not a wait: the generic 1 minute step applies', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429, Duration.zero);
          return const OrbitHttpResponse(429, retryAfter: Duration.zero);
        };
        final CatalogueSearchProviderRegistry sut = registry(cleared: every);
        await sut.exchange(jpl, params, cancellation: fresh());
        expect(sut.blockedUntilOf('jpl_sbdb'), t0.add(const Duration(minutes: 1)));
      });

      test('a service that stops on any other status than 200 takes no wait from a stated one', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(429, const Duration(hours: 1));
          return const OrbitHttpResponse(429, retryAfter: Duration(hours: 1));
        };
        final CatalogueSearchProviderRegistry sut = registry(cleared: every);
        await sut.exchange(CatalogueSearchProviderRegistry.celestrakSatcatExact, <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'},
            cancellation: fresh());
        expect(sut.stoppedStatusOf('celestrak_satcat'), 429);
        expect(sut.blockedUntilOf('celestrak_satcat'), isNull);
      });

      test('a status that is an answer of the operation starts no wait, whatever the header says', () async {
        transport.handler = (Uri uri, void Function(int, [Duration?]) onStatus, Future<void> abort) async {
          onStatus(300);
          return const OrbitHttpResponse(300, retryAfter: Duration(hours: 1));
        };
        final CatalogueSearchProviderRegistry sut = registry(cleared: every);
        await sut.exchange(jpl, params, cancellation: fresh());
        expect(sut.blockedUntilOf('jpl_sbdb'), isNull);
      });
    });

    test('a status on another service starts a wait of 1, 2, 4 minutes; a 200 ends it', () async {
      int status = 429;
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) async {
        onStatus(status);
        return OrbitHttpResponse(status);
      };
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      Future<CatalogueSearchExchange> ask() =>
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a'}, cancellation: fresh());

      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.answered);
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.backingOff);
      expect(transport.asked, hasLength(1));
      clock = clock.add(const Duration(seconds: 61));
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.answered);
      clock = clock.add(const Duration(seconds: 61));
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.backingOff, reason: 'the second wait is 2 minutes');
      clock = clock.add(const Duration(minutes: 2));
      status = 200;
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.answered);
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.answered);
      expect(sut.stoppedStatusOf('jpl_sbdb'), isNull);
    });

    test('a failure with no status waits 5 seconds, then 10, and says what happened', () async {
      transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) =>
          throw const OrbitTransportException(OrbitTransportFault.offline);
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      Future<CatalogueSearchExchange> ask() =>
          sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'a'}, cancellation: fresh());

      final CatalogueSearchExchange first = await ask();
      expect(first.outcome, CatalogueSearchExchangeOutcome.offline);
      expect(first.statusResult('jpl_sbdb', satQuery)!.reason, FailureReason.offline);
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.backingOff);
      clock = clock.add(const Duration(seconds: 5));
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.offline);
      clock = clock.add(const Duration(seconds: 6));
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.backingOff, reason: 'the second wait is 10 seconds');
      clock = clock.add(const Duration(seconds: 5));
      expect((await ask()).outcome, CatalogueSearchExchangeOutcome.offline);
    });

    test('maps every failure to a state that is never a miss, and its text holds no address', () async {
      final CatalogueSearchProviderRegistry sut = registry(cleared: every);
      for (final (OrbitTransportFault, CatalogueSourceState) pair in <(OrbitTransportFault, CatalogueSourceState)>[
        (OrbitTransportFault.timeout, CatalogueSourceState.timeout),
        (OrbitTransportFault.offline, CatalogueSourceState.unavailable),
        (OrbitTransportFault.interrupted, CatalogueSourceState.unavailable),
        (OrbitTransportFault.tooLarge, CatalogueSourceState.invalidResponse),
      ]) {
        clock = clock.add(const Duration(hours: 2));
        transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) => throw OrbitTransportException(pair.$1);
        final CatalogueSearchExchange answer = await sut.exchange(
            CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'secret name'}, cancellation: fresh());
        final CatalogueSearchSourceResult shown = answer.statusResult('jpl_sbdb', satQuery)!;

        expect(shown.state, pair.$2, reason: pair.$1.name);
        expect(shown.isConfirmedMissFor(satQuery), isFalse);
        expect('$answer', isNot(contains('ssd-api')));
        expect('$answer', isNot(contains('secret')));
      }
    });

    group('a service policy record', () {
      final CatalogueSearchOperation op = CatalogueSearchProviderRegistry.celestrakSatcatExact;
      final Map<String, String> params = <String, String>{'CATNR': '999999001', 'FORMAT': 'CSV'};

      CatalogueSearchProviderRegistry withPolicy(_FakePolicy policy) => CatalogueSearchProviderRegistry(
            transport: transport,
            clearance: CatalogueSearchClearance.of(every),
            userAgent: _agent,
            now: () => clock,
            policies: <String, ICatalogueServicePolicy>{'celestrak_satcat': policy},
          );

      test('decides before any connection opens: each refusal is its own outcome and opens none', () async {
        for (final (CatalogueServiceAdmission, CatalogueSearchExchangeOutcome, CatalogueSourceState) row in <(
          CatalogueServiceAdmission,
          CatalogueSearchExchangeOutcome,
          CatalogueSourceState
        )>[
          (const CatalogueServiceAdmission.stopped(503), CatalogueSearchExchangeOutcome.stopped, CatalogueSourceState.rateLimited),
          (CatalogueServiceAdmission.backingOff, CatalogueSearchExchangeOutcome.backingOff, CatalogueSourceState.rateLimited),
          (CatalogueServiceAdmission.cadenceWait, CatalogueSearchExchangeOutcome.cadenceWait, CatalogueSourceState.rateLimited),
          (CatalogueServiceAdmission.policyUnavailable, CatalogueSearchExchangeOutcome.policyUnavailable, CatalogueSourceState.unavailable),
        ]) {
          transport.asked.clear();
          final CatalogueSearchProviderRegistry sut = withPolicy(_FakePolicy()..admission = row.$1);
          final CatalogueSearchExchange answer = await sut.exchange(op, params, cancellation: fresh());
          expect(answer.outcome, row.$2);
          expect(answer.dispatched, isFalse);
          expect(answer.statusResult('celestrak_satcat', satQuery)!.state, row.$3);
          expect(transport.asked, isEmpty);
          if (row.$2 == CatalogueSearchExchangeOutcome.stopped) {
            // A stop made before this run holds for the rest of it.
            expect(sut.stoppedStatusOf('celestrak_satcat'), 503);
          }
        }
      });

      test('a policy that throws is an unreadable record, so nothing is sent', () async {
        final CatalogueSearchProviderRegistry sut = withPolicy(_FakePolicy()..throwing = true);
        expect((await sut.exchange(op, params, cancellation: fresh())).outcome, CatalogueSearchExchangeOutcome.policyUnavailable);
        expect(transport.asked, isEmpty);
      });

      test('a service with no record keeps its waits in memory and is asked nothing', () async {
        final _FakePolicy policy = _FakePolicy();
        final CatalogueSearchProviderRegistry sut = withPolicy(policy);
        expect((await sut.exchange(CatalogueSearchProviderRegistry.jplSbdbName, <String, String>{'sstr': 'halley'}, cancellation: fresh())).outcome,
            CatalogueSearchExchangeOutcome.answered);
        expect(policy.admitted, isEmpty);
      });

      test('is told the status that was seen, even when the exchange is then cancelled, before the exchange settles', () async {
        final _FakePolicy policy = _FakePolicy();
        final CatalogueSearchProviderRegistry sut = withPolicy(policy);
        transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) async {
          onStatus(503);
          throw const DiscoveryCancelled(observedStatus: 503);
        };
        final CatalogueSearchExchange answer = await sut.exchange(op, params, cancellation: fresh());
        expect((answer.outcome, answer.status), (CatalogueSearchExchangeOutcome.cancelled, 503));
        expect(policy.statuses, <int>[503], reason: 'told once, and done before the exchange returned');
        expect(policy.admitted.single, params);
      });

      test('is told a request that got no answer, and never one that did', () async {
        final _FakePolicy policy = _FakePolicy();
        final CatalogueSearchProviderRegistry sut = withPolicy(policy);
        transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) => throw const OrbitTransportException(OrbitTransportFault.timeout);
        await sut.exchange(op, params, cancellation: fresh());
        expect(policy.noAnswer, <OrbitTransportFault>[OrbitTransportFault.timeout]);
        expect(policy.statuses, isEmpty);
        // A status that arrived before the break is a status, not a missing answer.
        policy.noAnswer.clear();
        clock = clock.add(const Duration(hours: 1));
        transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) {
          onStatus(200);
          throw const OrbitTransportException(OrbitTransportFault.interrupted);
        };
        await sut.exchange(op, params, cancellation: fresh());
        expect(policy.noAnswer, isEmpty);
        expect(policy.statuses, <int>[200]);
      });

      test('forgets a request that was counted and then cancelled before it left', () async {
        final _FakePolicy policy = _FakePolicy();
        final CatalogueSearchProviderRegistry sut = withPolicy(policy);
        final CatalogueSearchCancellation cancel = fresh();
        policy.onAdmit = cancel.cancel;
        final CatalogueSearchExchange answer = await sut.exchange(op, params, cancellation: cancel);
        expect((answer.outcome, answer.dispatched), (CatalogueSearchExchangeOutcome.cancelled, false));
        expect(transport.asked, isEmpty);
        // Never sent is no evidence about the network: it is not reported as an offline answer.
        expect(policy.notSent, <Map<String, String>>[params]);
        expect(policy.noAnswer, isEmpty);
        expect(policy.statuses, isEmpty);
      });

      test('a stop is lifted only by liftStop', () async {
        final CatalogueSearchProviderRegistry sut = withPolicy(_FakePolicy());
        transport.handler = (Uri uri, void Function(int) onStatus, Future<void> abort) async => const OrbitHttpResponse(503);
        await sut.exchange(op, params, cancellation: fresh());
        expect(sut.stoppedStatusOf('celestrak_satcat'), 503);
        sut.liftStop('celestrak_satcat');
        expect(sut.stoppedStatusOf('celestrak_satcat'), isNull);
        expect(sut.availabilityOf(op), CatalogueSearchAvailability.available);
      });
    });
  });

  group('discovery transport', () {
    final Uri target = Uri.https('ssd-api.jpl.nasa.gov', '/sbdb.api', <String, String>{'sstr': 'halley'});

    HttpOrbitProviderTransport transportOf(_RecordingClient client, [List<_RecordingClient>? made]) =>
        HttpOrbitProviderTransport(createClient: () {
          made?.add(client);
          return client;
        });

    Future<OrbitHttpResponse> discover(HttpOrbitProviderTransport sut,
            {Uri? uri,
            int maxBytes = 8,
            Duration timeout = const Duration(seconds: 5),
            Future<void>? abort,
            void Function(int)? onStatus}) =>
        sut.discover(uri ?? target,
            userAgent: _agent,
            timeout: timeout,
            maxBytes: maxBytes,
            abortTrigger: abort ?? Completer<void>().future,
            onStatus: onStatus == null ? null : (int status, [Duration? _]) => onStatus(status));

    Matcher fault(OrbitTransportFault expected) => throwsA(
        isA<OrbitTransportException>().having((OrbitTransportException e) => e.fault, 'fault', expected));

    http.StreamedResponse chunks(int status, List<String> parts, {Map<String, String>? headers, int? length}) =>
        http.StreamedResponse(Stream<List<int>>.fromIterable(parts.map(utf8.encode)), status,
            headers: headers ?? const <String, String>{}, contentLength: length);

    test('sends one abortable GET with the contact, no redirect, and reports the status', () async {
      final _RecordingClient client = _RecordingClient((_) async => chunks(200, <String>['ab', 'cd']));
      final List<int> statuses = <int>[];

      final OrbitHttpResponse response = await discover(transportOf(client), onStatus: statuses.add);

      expect(utf8.decode(response.body!), 'abcd');
      expect(statuses, <int>[200]);
      expect(client.sent.single, isA<http.Abortable>());
      expect(client.sent.single.followRedirects, isFalse);
      expect(client.sent.single.url, target);
      expect(client.sent.single.headers, <String, String>{'User-Agent': _agent});
      expect(client.closed, isTrue);
    });

    test('drops the body of any other status, never follows a redirect, and keeps the stated wait', () async {
      for (final int status in <int>[301, 403, 429, 503]) {
        final List<int> statuses = <int>[];
        final _RecordingClient client = _RecordingClient(
            (_) async => chunks(status, <String>['x' * 100], headers: <String, String>{'retry-after': '30'}));

        final OrbitHttpResponse response = await discover(transportOf(client), onStatus: statuses.add);

        expect((response.status, response.body, response.retryAfter), (status, null, const Duration(seconds: 30)));
        expect(statuses, <int>[status]);
      }
    });

    test('passes the stated wait to the status callback, for seconds and for an HTTP date, before the body is read', () async {
      final DateTime now = DateTime.utc(2026, 10, 21, 7, 26);
      for (final (String header, Duration expected) in <(String, Duration)>[
        ('90', const Duration(seconds: 90)),
        ('Wed, 21 Oct 2026 07:28:00 GMT', const Duration(seconds: 120)),
      ]) {
        for (final int status in <int>[429, 503]) {
          final List<(int, Duration?)> calls = <(int, Duration?)>[];
          final _RecordingClient client =
              _RecordingClient((_) async => chunks(status, <String>['x'], headers: <String, String>{'retry-after': header}));
          final HttpOrbitProviderTransport sut = HttpOrbitProviderTransport(createClient: () => client, now: () => now);

          final OrbitHttpResponse response = await sut.discover(target,
              userAgent: _agent,
              timeout: const Duration(seconds: 5),
              maxBytes: 8,
              abortTrigger: Completer<void>().future,
              onStatus: (int s, [Duration? wait]) => calls.add((s, wait)));

          expect(calls, <(int, Duration?)>[(status, expected)], reason: '$header $status');
          expect(response.retryAfter, expected);
        }
      }
    });

    test('the callback runs before the body is read, with the wait of a 300 that carries a header', () async {
      final StreamController<List<int>> body = StreamController<List<int>>();
      final _RecordingClient client =
          _RecordingClient((_) async => http.StreamedResponse(body.stream, 300, headers: <String, String>{'retry-after': '5'}));
      final List<(int, Duration?)> calls = <(int, Duration?)>[];
      final HttpOrbitProviderTransport sut = HttpOrbitProviderTransport(createClient: () => client);

      final Future<OrbitHttpResponse> pending = sut.discover(target,
          userAgent: _agent,
          timeout: const Duration(seconds: 5),
          maxBytes: 8,
          abortTrigger: Completer<void>().future,
          onStatus: (int s, [Duration? wait]) => calls.add((s, wait)));
      await Future<void>.delayed(Duration.zero);
      expect(calls, <(int, Duration?)>[(300, const Duration(seconds: 5))], reason: 'before any body byte');
      body.add(utf8.encode('ab'));
      await body.close();
      expect((await pending).status, 300);
    });

    test('an interrupted 300 body preserves a failure status wait and backs off for an ordinary answer', () async {
      const CatalogueSearchOperation sesame = CatalogueSearchProviderRegistry.sesameName;
      const CatalogueSearchOperation jpl = CatalogueSearchProviderRegistry.jplSbdbName;
      for (final (CatalogueSearchOperation operation, String? retryAfter, Duration expected) in [
        (sesame, '120', const Duration(minutes: 2)),
        (sesame, null, const Duration(minutes: 1)),
        (jpl, '120', const Duration(seconds: 5)),
      ]) {
        final DateTime firstRequest = DateTime.utc(2026, 12, 26);
        DateTime clock = firstRequest;
        final _RecordingClient client = _RecordingClient((_) async => http.StreamedResponse(
            Stream<List<int>>.error(http.ClientException('response closed')), 300,
            headers: <String, String>{if (retryAfter != null) 'retry-after': retryAfter}));
        final CatalogueSearchProviderRegistry registry = CatalogueSearchProviderRegistry(
            transport: transportOf(client),
            clearance: CatalogueSearchClearance.of({operation.id}),
            userAgent: _agent,
            now: () => clock);
        Future<CatalogueSearchExchange> ask() => registry.exchange(
            operation, {if (operation == sesame) 'text': 'M31' else 'sstr': 'halley'},
            cancellation: CatalogueSearchCancellation());

        final CatalogueSearchExchange failed = await ask();
        expect((failed.outcome, failed.status), (CatalogueSearchExchangeOutcome.interrupted, 300));
        expect(registry.blockedUntilOf(operation.sourceId), firstRequest.add(expected));
        clock = firstRequest.add(expected - const Duration(seconds: 1));
        expect((await ask()).outcome, CatalogueSearchExchangeOutcome.backingOff);
        expect(client.sent, hasLength(1));
      }
    });

    test('a stated zero, a signed value and garbage reach the callback as no wait', () async {
      for (final String header in <String>['0', '-5', '+5', '5.5', 'soon', '']) {
        final List<(int, Duration?)> calls = <(int, Duration?)>[];
        final _RecordingClient client =
            _RecordingClient((_) async => chunks(429, <String>[], headers: <String, String>{'retry-after': header}));
        final HttpOrbitProviderTransport sut = HttpOrbitProviderTransport(createClient: () => client);

        final OrbitHttpResponse response = await sut.discover(target,
            userAgent: _agent,
            timeout: const Duration(seconds: 5),
            maxBytes: 8,
            abortTrigger: Completer<void>().future,
            onStatus: (int s, [Duration? wait]) => calls.add((s, wait)));

        expect(calls, <(int, Duration?)>[(429, null)], reason: '"$header"');
        expect(response.retryAfter, isNull);
      }
    });

    test('an orbit request reads the same two forms with the same parser', () async {
      final DateTime now = DateTime.utc(2026, 10, 21, 7, 26);
      final Uri orbit = Uri.https('celestrak.org', '/NORAD/elements/gp.php', <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'});
      for (final (String header, Duration? expected) in <(String, Duration?)>[
        ('45', const Duration(seconds: 45)),
        ('Wed, 21 Oct 2026 07:28:00 GMT', const Duration(seconds: 120)),
        ('0', null),
        ('-5', null),
      ]) {
        final HttpOrbitProviderTransport sut = HttpOrbitProviderTransport(
            createClient: () => _RecordingClient((_) async => chunks(503, <String>[], headers: <String, String>{'retry-after': header})),
            now: () => now);
        final OrbitHttpResponse response = await sut.get(orbit, userAgent: _agent, timeout: const Duration(seconds: 5), maxBytes: 8);
        expect(response.retryAfter, expected, reason: header);
      }
    });

    test('reads the body of HTTP 300, which JPL answers with the list of the objects a search matched', () async {
      final List<int> statuses = <int>[];
      final _RecordingClient client = _RecordingClient((_) async => chunks(300, <String>['ab', 'cd']));

      final OrbitHttpResponse response = await discover(transportOf(client), onStatus: statuses.add);

      expect((response.status, utf8.decode(response.body!)), (300, 'abcd'));
      expect(statuses, <int>[300]);
      // The byte limit holds for it as for a 200.
      await expectLater(
          discover(transportOf(_RecordingClient((_) async => chunks(300, <String>['abcde', 'fghi'])))),
          fault(OrbitTransportFault.tooLarge));
    });

    test('stops at the byte limit, whether declared or streamed', () async {
      await expectLater(
          discover(transportOf(_RecordingClient((_) async => chunks(200, <String>['abcde', 'fghi'])))),
          fault(OrbitTransportFault.tooLarge));
      await expectLater(discover(transportOf(_RecordingClient((_) async => chunks(200, <String>['a'], length: 9)))),
          fault(OrbitTransportFault.tooLarge));
    });

    test('distinguishes a timeout, a confirmed offline failure and an interrupted request without leaking the address', () async {
      await expectLater(
          discover(transportOf(_RecordingClient((_) => Completer<http.StreamedResponse>().future)),
              timeout: const Duration(milliseconds: 20)),
          fault(OrbitTransportFault.timeout));
      await expectLater(
          discover(HttpOrbitProviderTransport(createClient: () => throw StateError('unreachable ${target.host}'))),
          fault(OrbitTransportFault.offline));
      await expectLater(
          discover(transportOf(_RecordingClient((_) async => throw http.ClientException('reset at ${target.host}')))),
          throwsA(isA<OrbitTransportException>()
              .having((OrbitTransportException e) => e.fault, 'fault', OrbitTransportFault.interrupted)
              .having((OrbitTransportException e) => e.observedStatus, 'status', isNull)
              .having((OrbitTransportException e) => '$e', 'text', 'OrbitTransportException: interrupted')));
      await expectLater(
          discover(transportOf(_RecordingClient((_) async =>
              http.StreamedResponse(Stream<List<int>>.error(http.ClientException('reset')), 200)))),
          throwsA(isA<OrbitTransportException>()
              .having((OrbitTransportException e) => e.fault, 'fault', OrbitTransportFault.interrupted)
              .having((OrbitTransportException e) => e.observedStatus, 'status', 200)
              .having((OrbitTransportException e) => '$e', 'text', 'OrbitTransportException: interrupted')));
    });

    test('refuses any address but https, port 443, no user information and a discovery host', () async {
      final List<_RecordingClient> made = <_RecordingClient>[];
      final HttpOrbitProviderTransport sut = transportOf(_RecordingClient((_) async => chunks(200, <String>[])), made);
      for (final String address in <String>[
        'http://ssd-api.jpl.nasa.gov/sbdb.api',
        'https://ssd-api.jpl.nasa.gov.example.com/sbdb.api',
        'https://example.com/',
        'https://user@celestrak.org/satcat/records.php',
        'https://celestrak.org:8443/satcat/records.php',
        'https://cds.unistra.fr:80/cgi-bin/nph-sesame/-oI/SNV?M31',
      ]) {
        await expectLater(discover(sut, uri: Uri.parse(address)), fault(OrbitTransportFault.unsupported), reason: address);
      }
      expect(made, isEmpty);
    });

    test('an abort closes its own connection and carries no body', () async {
      final Completer<void> abort = Completer<void>();
      final _RecordingClient client = _RecordingClient((_) => Completer<http.StreamedResponse>().future);

      final Future<OrbitHttpResponse> pending = discover(transportOf(client), abort: abort.future);
      await Future<void>.delayed(Duration.zero);
      abort.complete();

      await expectLater(pending, throwsA(isA<DiscoveryCancelled>().having((DiscoveryCancelled e) => e.observedStatus, 'status', isNull)));
      expect(client.closed, isTrue);
    });

    test('an abort after the status was seen still carries that status', () async {
      final Completer<void> abort = Completer<void>();
      final StreamController<List<int>> body = StreamController<List<int>>();
      final _RecordingClient client = _RecordingClient((_) async => http.StreamedResponse(body.stream, 200));
      final List<int> statuses = <int>[];

      final Future<OrbitHttpResponse> pending = discover(transportOf(client), abort: abort.future, onStatus: statuses.add);
      await Future<void>.delayed(Duration.zero);
      body.add(<int>[1, 2]);
      await Future<void>.delayed(Duration.zero);
      abort.complete();

      await expectLater(pending, throwsA(isA<DiscoveryCancelled>().having((DiscoveryCancelled e) => e.observedStatus, 'status', 200)));
      expect(statuses, <int>[200]);
      await body.close();
    });

    test('aborting a discovery request closes no other connection, such as an orbit request', () async {
      final List<_RecordingClient> clients = <_RecordingClient>[];
      final Completer<http.StreamedResponse> orbitAnswer = Completer<http.StreamedResponse>();
      final HttpOrbitProviderTransport sut = HttpOrbitProviderTransport(createClient: () {
        final _RecordingClient client = _RecordingClient(
            (http.BaseRequest request) => request.url.host == 'celestrak.org' && request.url.path.contains('NORAD')
                ? orbitAnswer.future
                : Completer<http.StreamedResponse>().future);
        clients.add(client);
        return client;
      });
      final Completer<void> abort = Completer<void>();

      final Future<OrbitHttpResponse> orbit = sut.get(
          Uri.https('celestrak.org', '/NORAD/elements/gp.php', <String, String>{'CATNR': '25544', 'FORMAT': 'CSV'}),
          userAgent: _agent,
          timeout: const Duration(seconds: 5),
          maxBytes: 64);
      final Future<OrbitHttpResponse> discovery = discover(sut, abort: abort.future);
      await Future<void>.delayed(Duration.zero);
      expect(clients, hasLength(2));

      abort.complete();
      await expectLater(discovery, throwsA(isA<DiscoveryCancelled>()));
      expect(clients[1].closed, isTrue);
      expect(clients[0].closed, isFalse, reason: 'the orbit request is unrelated');

      orbitAnswer.complete(chunks(200, <String>['ok']));
      expect(utf8.decode((await orbit).body!), 'ok');
    });

    test('the web and an unsupported platform refuse every discovery request', () async {
      const UnsupportedOrbitProviderTransport web = UnsupportedOrbitProviderTransport();

      expect(web.isSupported, isFalse);
      await expectLater(
          web.discover(target, userAgent: _agent, timeout: const Duration(seconds: 1), maxBytes: 1, abortTrigger: Completer<void>().future),
          fault(OrbitTransportFault.unsupported));
      expect(createDiscoveryProviderTransport(isWeb: true).isSupported, isFalse);
      expect(createDiscoveryProviderTransport(isWeb: false).isSupported, isTrue);
    });
  });

  group('NORAD catalogue number', () {
    test('is text of one to nine digits', () {
      for (final String number in <String>['5', '25544', '101691', '999999999']) {
        expect(NoradCatalogNumber.tryParse(number)?.value, number);
      }
      for (final String other in <String>['', '0', '025544', '1234567890', '25544 ', '25544&GROUP=active']) {
        expect(NoradCatalogNumber.tryParse(other), isNull, reason: other);
      }
    });
  });

  group('CelesTrak client', () {
    late _FakeTransport transport;
    late _Clock clock;
    late _MemoryStore store;
    late CelestrakOrbitClient sut;

    /// A client as after a restart: the same store, nothing in memory.
    CelestrakOrbitClient restarted() =>
        CelestrakOrbitClient(transport: transport, access: _cleared, store: store, now: clock.call);

    setUp(() {
      transport = _FakeTransport();
      clock = _Clock();
      store = _MemoryStore();
      sut = restarted();
    });

    test('active layer shares cadence, validates rows and respects the global stop', () async {
      String row(String id, [String type = '0']) =>
          _gp(<String, String>{'NORAD_CAT_ID': id, 'EPHEMERIS_TYPE': type}).values.join(',');
      transport.body(<String>[
        _gp().keys.join(','), row('25544'), row('999999001'), row('222'), row('222'),
        row('333', '4'), row('-1'), 'bad',
      ].join('\n'));
      final Uint8List body = (await sut.activeGroup()).body!;
      expect((await sut.activeGroup()).body, same(body));
      final CelestrakResponse missing = await restarted().activeGroup();
      expect(missing.failure!.failure, OrbitFetchFailure.cadenceWait);
      expect(missing.failure!.retryAt, _start.add(const Duration(hours: 2)));
      expect(transport.asked.single.toString(), 'https://celestrak.org/NORAD/elements/gp.php?GROUP=active&FORMAT=CSV');
      expect(transport.limits.single, 8 * 1024 * 1024);
      expect(CelestrakParser.active(body, fetchedAt: _start).map((CelestrakSolution o) => o.identity.providerId),
          <String>['25544', '999999001']);
      clock.advance(const Duration(hours: 2));
      transport.status(503);
      expect((await sut.activeGroup()).failure!.failure, OrbitFetchFailure.providerStopped);
      expect((await restarted().fetch(_satellite) as OrbitNotFetched).failure, OrbitFetchFailure.providerStopped);
      expect(transport.asked, hasLength(2));
    });

    test('the active group keeps the last good snapshot across a failed refresh and restart', () async {
      final Directory directory = Directory.systemTemp.createTempSync('astr_active_map');
      addTearDown(() async {
        await Hive.close();
        directory.deleteSync(recursive: true);
      });
      Hive.init(directory.path);
      Future<CelestrakOrbitClient> open() async => CelestrakOrbitClient(
          transport: transport,
          access: _cleared,
          store: HiveProviderPolicyStore(await Hive.openBox<String>('provider_policy')),
          groupCache: const HiveActiveGroupCache(),
          now: clock.call);

      transport.body(_csv(_gp()));
      final Uint8List first = (await (await open()).activeGroup()).body!;
      await Hive.close();
      clock.advance(const Duration(minutes: 119));
      expect((await (await open()).activeGroup()).body, orderedEquals(first));
      expect(transport.asked, hasLength(1));
      await Hive.close();

      // A timeout consumes a new slot. Never pair the previous response
      // with the new request timestamp.
      clock.advance(const Duration(minutes: 1));
      transport.answers.add(OrbitTransportFault.timeout);
      expect((await (await open()).activeGroup()).failure!.failure, OrbitFetchFailure.timeout);
      await Hive.close();
      final CelestrakOrbitClient afterFailure = await open();
      final CelestrakActiveCopy saved = (await afterFailure.latestActiveGroup())!;
      expect(saved.requestedAt, _start);
      expect(saved.body, orderedEquals(first));
      expect((await afterFailure.activeGroup()).failure!.failure, OrbitFetchFailure.cadenceWait);
      expect(await afterFailure.savedActiveGroup(), isNull);
      expect(transport.asked, hasLength(2));
      clock.advance(const Duration(hours: 2));
      transport.body('not an orbital catalogue');
      expect((await (await open()).activeGroup()).failure!.failure, OrbitFetchFailure.malformed);
      await Hive.close();
      expect((await (await open()).latestActiveGroup())!.body, orderedEquals(first));
      clock.advance(const Duration(hours: 2));
      final String replacement = _csv(_gp(<String, String>{'OBJECT_NAME': 'NEW'}));
      transport.body(replacement);
      expect((await (await open()).activeGroup()).body, orderedEquals(utf8.encode(replacement)));
      await Hive.close();
      expect((await (await open()).activeGroup()).body, orderedEquals(utf8.encode(replacement)));
      expect(transport.asked, hasLength(4));
    });

    test('asks for one object by number, in CSV', () async {
      transport.body(_csv(_gp()));

      await sut.fetch(_satellite);

      expect(transport.asked.single.toString(),
          'https://celestrak.org/NORAD/elements/gp.php?CATNR=999999001&FORMAT=CSV');
      expect(transport.agents.single, _agent);
      expect(transport.limits.single, CelestrakOrbitClient.maxBytes);
    });

    test('gives the identity and the element set of the object asked for', () async {
      final String body = _csv(_gp(<String, String>{'OBJECT_NAME': '"TESTSAT, ""ONE"""'}));
      transport.body(body);

      final CelestrakSolution solution = _elementSet(await sut.fetch(_satellite));

      expect(
          solution.identity,
          const ProviderIdentity(
            namespace: AliasNamespace.norad,
            providerId: '999999001',
            name: 'TESTSAT, "ONE"',
            family: ObjectFamily.artificialSatellite,
            designation: '2099-001A',
          ));
      expect(solution.solutionId, '999999001@2026-12-19T06:00:00.123456');
      expect(solution.fetchedAt, _start);
      expect(utf8.decode(solution.payload), body);
      final SatelliteOrbitInput input = solution.inputFor(_id);
      expect(input.objectId, _id);
      expect(input.source, SatelliteObserving.source);
      expect(input.schemaVersion, SatelliteObserving.schemaVersion);
      expect(input.epoch, DateTime.utc(2026, 12, 19, 6, 0, 0, 123, 456));
      expect(input.epochScale, OrbitTimeScale.utc);
      expect(
          input.elements,
          const SatelliteMeanElements(
            meanMotionRevolutionsPerDay: 14.2,
            eccentricity: 0.001,
            inclinationDegrees: 51.6,
            ascendingNodeDegrees: 100,
            argumentOfPericenterDegrees: 90,
            meanAnomalyDegrees: 270,
            bstar: 0.0001,
          ));
    });

    test('gives a set the model can propagate, which the product still refuses', () async {
      transport.body(_csv(_gp()));
      final SatelliteOrbitInput orbit = _elementSet(await sut.fetch(_satellite)).inputFor(_id);
      final CatalogueObservationRequest request = CatalogueObservationRequest(
        objectId: _id,
        site: const AstronomyObserverSite(
          latitudeDegrees: 51.5,
          longitudeDegrees: 0,
          timeZoneId: 'UTC',
          verifiedHeight: VerifiedEllipsoidalHeight(metres: 50, source: 'test'),
        ),
        instant: DateTime.utc(2026, 12, 19, 12),
        orbit: orbit,
      );
      const Provenance identity = Provenance(provider: 'celestrak-gp', schemaVersion: 1);
      final SatelliteObserving inside = SatelliteObserving.withElementAge(<SatelliteOrbitClass, Duration>{
        SatelliteOrbitClass.nearEarth: const Duration(days: 1),
      });

      expect(await inside.position(request, orbit, name: 'TESTSAT 1', identity: identity),
          isA<CatalogueObservationComputed<CelestialPosition>>());
      final CatalogueObservation<CelestialPosition> product =
          await SatelliteObserving().position(request, orbit, name: 'TESTSAT 1', identity: identity);
      expect((product as CatalogueObservationUnsupported<CelestialPosition>).cause,
          CatalogueUnsupportedCause.orbitAgeUnqualified);
    });

    test('asks for an object once in two hours', () async {
      transport.body(_csv(_gp()));
      final OrbitFetchResult first = await sut.fetch(_satellite);

      clock.advance(const Duration(hours: 1, minutes: 59, seconds: 59));
      expect(identical(await sut.fetch(_satellite), first), isTrue);
      final OrbitNotFetched after = await restarted().fetch(_satellite) as OrbitNotFetched;
      expect(after.failure, OrbitFetchFailure.cadenceWait);
      expect(after.retryAt, _start.add(const Duration(hours: 2)));
      expect(transport.asked, hasLength(1));

      clock.advance(const Duration(seconds: 1));
      transport.body(_csv(_gp()));
      expect(_elementSet(await sut.fetch(_satellite)).fetchedAt, clock.time);
      expect(transport.asked, hasLength(2));
    });

    test('drops a passed request time at the next write and stores no record', () async {
      transport.body(_csv(_gp()));
      await sut.fetch(_satellite);
      expect(store.value, contains('999999001'));

      clock.advance(const Duration(hours: 2));
      transport.body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));
      await sut.fetch(_second);

      expect(store.value, isNot(contains('999999001')));
      expect(store.value, isNot(contains('TESTSAT')));
    });

    test('shares one answer between equal requests and opens one request at a time', () async {
      transport
        ..gate = Completer<void>()
        ..body(_csv(_gp()))
        ..body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));

      final Future<OrbitFetchResult> first = sut.fetch(_satellite);
      final Future<OrbitFetchResult> same = sut.fetch(NoradCatalogNumber.tryParse('999999001')!);
      final Future<OrbitFetchResult> other = sut.fetch(_second);
      await pumpEventQueue();
      expect(transport.asked, hasLength(1));
      transport.gate!.complete();

      expect(identical(await first, await same), isTrue);
      _elementSet(await other);
      expect(transport.asked, hasLength(2));
      expect(transport.mostOpen, 1);
    });

    test('stops every request on any status but 200, also queued ones and after a restart', () async {
      for (final int status in <int>[204, 301, 302, 403, 404, 429, 500, 503]) {
        store = _MemoryStore();
        sut = restarted();
        transport
          ..asked.clear()
          ..gate = Completer<void>()
          ..status(status);

        final Future<OrbitFetchResult> first = sut.fetch(_satellite);
        final Future<OrbitFetchResult> queued = sut.fetch(_second);
        await pumpEventQueue();
        transport.gate!.complete();
        transport.gate = null;

        for (final OrbitFetchResult result in <OrbitFetchResult>[await first, await queued]) {
          expect(result, _not(OrbitFetchFailure.providerStopped), reason: '$status');
          expect((result as OrbitNotFetched).httpStatus, status);
          expect(result.retryAt, isNull, reason: 'nothing resumes by itself');
        }
        clock.advance(const Duration(days: 30));
        expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped), reason: '$status');
        expect(transport.asked, hasLength(1), reason: '$status');
        final CelestrakStop stop = (await restarted().currentStop())!;
        expect(stop.status, status);
        expect(stop.dataset, CelestrakDataset.gp);
      }
    });

    test('resumes only on a stated finding, never inside 15 minutes of a server error', () async {
      for (final int status in <int>[500, 503]) {
        store = _MemoryStore();
        sut = restarted();
        transport.status(status);
        await sut.fetch(_satellite);

        clock.advance(const Duration(minutes: 14, seconds: 59));
        expect(await sut.resumeAfterInvestigation('Server load'), isFalse, reason: '$status');
        expect(await restarted().resumeAfterInvestigation('Server load'), isFalse, reason: '$status');
        clock.advance(const Duration(seconds: 1));
        expect(await sut.resumeAfterInvestigation('   '), isFalse);
        expect(await sut.resumeAfterInvestigation('Server load has passed'), isTrue);
        expect(await sut.currentStop(), isNull);
        expect(store.value, contains('Server load has passed'));
      }
    });

    test('keeps the interval of the stopped object after a recovery', () async {
      transport.status(403);
      await sut.fetch(_satellite);
      expect(await sut.resumeAfterInvestigation('Block explained and lifted'), isTrue);

      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.cadenceWait));
      transport.body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));
      _elementSet(await sut.fetch(_second));
      expect(transport.asked, hasLength(2));
      expect(await sut.resumeAfterInvestigation('Nothing is stopped'), isFalse);
    });

    test('holds a stop it cannot write', () async {
      transport
        ..gate = Completer<void>()
        ..status(503);
      final Future<OrbitFetchResult> first = sut.fetch(_satellite);
      await pumpEventQueue();
      store.writeFails = true;
      transport.gate!.complete();

      expect(await first, _not(OrbitFetchFailure.providerStopped));
      expect(await sut.fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));

      // Written at the next call that can, so it also survives a restart.
      store.writeFails = false;
      expect(await sut.fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));
    });

    test('makes no request while its record cannot be written or read', () async {
      store.writeFails = true;
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable));
      store
        ..writeFails = false
        ..readFails = true;
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable));
      store
        ..readFails = false
        ..value = '{"v":2}';
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable));
      expect(transport.asked, isEmpty);

      // It may have held a server error, so recovery waits as long as one.
      expect(await sut.resumeAfterInvestigation('Record was damaged'), isFalse);
      expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
      clock.advance(const Duration(minutes: 15));
      expect(await restarted().resumeAfterInvestigation('Record was damaged'), isTrue);
      transport.body(_csv(_gp()));
      _elementSet(await restarted().fetch(_satellite));
    });

    test('does not count a request that never reached the server', () async {
      transport.answers.add(OrbitTransportFault.offline);
      final OrbitNotFetched offline = await sut.fetch(_satellite) as OrbitNotFetched;
      expect(offline.failure, OrbitFetchFailure.offline);
      expect(offline.retryAt, _start.add(const Duration(seconds: 5)));
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.backingOff));
      expect(transport.asked, hasLength(1));

      clock.advance(const Duration(seconds: 5));
      transport.body(_csv(_gp()));
      _elementSet(await sut.fetch(_satellite));
    });

    test('counts a request that may have reached the server', () async {
      for (final OrbitTransportFault fault in <OrbitTransportFault>[
        OrbitTransportFault.timeout,
        OrbitTransportFault.interrupted,
        OrbitTransportFault.tooLarge,
      ]) {
        store = _MemoryStore();
        sut = restarted();
        transport
          ..asked.clear()
          ..answers.add(fault);

        expect(await sut.fetch(_satellite), isA<OrbitNotFetched>());
        clock.advance(const Duration(hours: 1));
        expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.cadenceWait), reason: fault.name);
        expect(transport.asked, hasLength(1), reason: fault.name);
        expect(await sut.currentStop(), isNull, reason: 'no status was received');
      }
    });

    test('asks the catalogue only when there is no element set, and says why', () async {
      final Map<String, (String, OrbitFetchFailure)> cases = <String, (String, OrbitFetchFailure)>{
        'decayed': (_csv(_catalogueRow(decay: '2026-11-30')), OrbitFetchFailure.decayed),
        'no elements': (_csv(_catalogueRow()), OrbitFetchFailure.noCurrentElements),
        'no record': (CelestrakParser.noSatcatData, OrbitFetchFailure.noRecord),
        'header only': ('${_catalogueRow().keys.join(',')}\r\n', OrbitFetchFailure.noRecord),
        // An answer that cannot be read exactly leaves the first one standing.
        'other object': (_csv(_catalogueRow(number: '999999002')), OrbitFetchFailure.noCurrentElements),
        'several rows': (
          '${_csv(_catalogueRow())}${_catalogueRow().values.join(',')}\r\n',
          OrbitFetchFailure.noCurrentElements
        ),
        'error page': ('<html>Error</html>', OrbitFetchFailure.noCurrentElements),
      };
      for (final MapEntry<String, (String, OrbitFetchFailure)> entry in cases.entries) {
        store = _MemoryStore();
        sut = restarted();
        transport
          ..asked.clear()
          ..body(CelestrakParser.noGpData)
          ..body(entry.value.$1);

        final OrbitNotFetched result = await sut.fetch(_satellite) as OrbitNotFetched;

        expect(result.failure, entry.value.$2, reason: entry.key);
        expect(transport.asked.last.toString(),
            'https://celestrak.org/satcat/records.php?CATNR=999999001&FORMAT=CSV');
        expect(transport.asked, hasLength(2));
      }
    });

    test('keeps identity and decay date, and asks the catalogue once in twelve hours', () async {
      transport
        ..body(CelestrakParser.noGpData)
        ..body(_csv(_catalogueRow(decay: '2026-11-30')));
      final OrbitNotFetched decayed = await sut.fetch(_satellite) as OrbitNotFetched;
      expect(decayed.identity?.name, 'TESTSAT 1');
      expect(decayed.identity?.providerId, '999999001');
      expect(decayed.decayedOn, DateTime.utc(2026, 11, 30));

      clock.advance(const Duration(hours: 2));
      transport.body(CelestrakParser.noGpData);
      expect(identical(await sut.fetch(_satellite), decayed), isTrue);
      expect(transport.asked.map((Uri u) => u.path), <String>[
        '/NORAD/elements/gp.php',
        '/satcat/records.php',
        '/NORAD/elements/gp.php',
      ]);

      clock.advance(const Duration(hours: 10));
      transport
        ..body(CelestrakParser.noGpData)
        ..body(_csv(_catalogueRow(decay: '2026-11-30')));
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.decayed));
      expect(transport.asked, hasLength(5));
    });

    test('stops on a refused catalogue request', () async {
      transport
        ..body(CelestrakParser.noGpData)
        ..status(403);

      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.noCurrentElements));
      expect((await sut.currentStop())?.dataset, CelestrakDataset.satcat);
      expect(await sut.fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(2));
    });

    test('a failed catalogue request costs the decay detail, not the statement', () async {
      for (final OrbitTransportFault fault in <OrbitTransportFault>[
        OrbitTransportFault.offline,
        OrbitTransportFault.timeout,
        OrbitTransportFault.interrupted,
        OrbitTransportFault.tooLarge,
      ]) {
        store = _MemoryStore();
        sut = restarted();
        transport
          ..asked.clear()
          ..body(CelestrakParser.noGpData)
          ..answers.add(fault);

        expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.noCurrentElements), reason: fault.name);
        expect(transport.asked, hasLength(2), reason: fault.name);
      }
    });

    test('rejects what it cannot read exactly', () {
      final String header = _gp().keys.join(',');
      final Map<OrbitFetchFailure, List<String>> cases = <OrbitFetchFailure, List<String>>{
        OrbitFetchFailure.identityMismatch: <String>[_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'}))],
        OrbitFetchFailure.unsupportedSolution: <String>[
          _csv(_gp(<String, String>{'EPHEMERIS_TYPE': '4'})),
          _csv(_gp(<String, String>{'MEAN_ELEMENT_THEORY': 'SGP4-XP'})),
          _csv(_gp(<String, String>{'REF_FRAME': 'GCRF'})),
          _csv(_gp(<String, String>{'TIME_SYSTEM': 'TAI'})),
          _csv(_gp(<String, String>{'CENTER_NAME': 'MOON'})),
        ],
        OrbitFetchFailure.ambiguous: <String>['${_csv(_gp())}${_gp().values.join(',')}\r\n'],
        OrbitFetchFailure.noCurrentElements: <String>['$header\r\n', '${CelestrakParser.noGpData}\r\n'],
        OrbitFetchFailure.malformed: <String>[
          '',
          '<html><body>Error</body></html>',
          'No data',
          '$header,EPOCH\r\n',
          _csv(_gp()..remove('BSTAR')),
          '$header\r\n1,2\r\n',
          '$header\r\n"unterminated',
          // Neither may be read as the value it resembles.
          _csv(_gp(<String, String>{'NORAD_CAT_ID': '"99999900"1'})),
          _csv(_gp(<String, String>{'MEAN_MOTION': '1\r4.2'})),
          _csv(_gp(<String, String>{'EPOCH': '2026-12-19T06:00:60'})),
          _csv(_gp(<String, String>{'MEAN_MOTION': 'NaN'})),
          _csv(_gp(<String, String>{'MEAN_MOTION': '0'})),
          _csv(_gp(<String, String>{'MEAN_MOTION': '21'})),
          _csv(_gp(<String, String>{'ECCENTRICITY': '1'})),
          _csv(_gp(<String, String>{'ECCENTRICITY': '-0.1'})),
          _csv(_gp(<String, String>{'INCLINATION': '181'})),
          _csv(_gp(<String, String>{'BSTAR': ''})),
          _csv(_gp(<String, String>{'EPOCH': '2026-02-30T00:00:00.000000'})),
          _csv(_gp(<String, String>{'EPOCH': '2026-12-19T25:00:00.000000'})),
          _csv(_gp(<String, String>{'EPOCH': '2026-12-19T06:00:00Z'})),
          _csv(_gp(<String, String>{'OBJECT_NAME': 'x' * 201})),
        ],
      };
      for (final MapEntry<OrbitFetchFailure, List<String>> entry in cases.entries) {
        for (final String body in entry.value) {
          expect(CelestrakParser.gp(utf8.encode(body), _satellite, fetchedAt: _start), _not(entry.key),
              reason: body);
        }
      }
      // The documented defaults may also be written out.
      _elementSet(CelestrakParser.gp(
          utf8.encode(_csv(_gp(<String, String>{
            'CENTER_NAME': 'EARTH',
            'REF_FRAME': 'TEME',
            'TIME_SYSTEM': 'UTC',
            'MEAN_ELEMENT_THEORY': 'SGP4',
          }))),
          _satellite,
          fetchedAt: _start));
      final Uint8List unnamed = utf8.encode(_csv(_gp(<String, String>{'OBJECT_NAME': ''})));
      expect(_elementSet(CelestrakParser.gp(unnamed, _satellite, fetchedAt: _start)).identity.name,
          'NORAD 999999001');
    });

    test('makes no request and keeps no record from a browser or without clearance', () async {
      transport.supported = false;
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.unsupportedPlatform));
      transport.supported = true;
      final CelestrakOrbitClient uncleared = CelestrakOrbitClient(
          transport: transport, access: const OrbitProviderAccess.denied(), store: store, now: clock.call);
      expect(await uncleared.fetch(_satellite), _not(OrbitFetchFailure.notApproved));

      expect(transport.asked, isEmpty);
      expect(store.writes, 0);
    });

    test('keeps the stop in a box across a restart', () async {
      final Directory directory = Directory.systemTemp.createTempSync('astr_celestrak_policy');
      addTearDown(() async {
        await Hive.close();
        directory.deleteSync(recursive: true);
      });
      Hive.init(directory.path);
      Future<CelestrakOrbitClient> open() async => CelestrakOrbitClient(
          transport: transport,
          access: _cleared,
          store: HiveProviderPolicyStore(await Hive.openBox<String>('provider_policy')),
          now: clock.call);
      transport.status(503);
      await (await open()).fetch(_satellite);
      await Hive.close();

      expect(await (await open()).fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));
    });
  });

  // CelestrakRecoveryPolicy.automatic is chosen only here and in the
  // integration test; the app keeps its default.
  group('CelesTrak recovery (test policy)', () {
    late _FakeTransport transport;
    late _Clock clock;
    late _MemoryStore store;
    late CelestrakOrbitClient sut;

    CelestrakOrbitClient restarted() => CelestrakOrbitClient(
        transport: transport,
        access: _cleared,
        store: store,
        now: clock.call,
        recovery: CelestrakRecoveryPolicy.automatic);

    /// The same device after an update of the app.
    CelestrakOrbitClient updated([String version = '1.0.1']) => CelestrakOrbitClient(
        transport: transport,
        access: OrbitProviderAccess.from(sourceApproved: true, userAgent: OrbitProviderAccess.userAgentFor(version)),
        store: store,
        now: clock.call,
        recovery: CelestrakRecoveryPolicy.automatic);

    setUp(() {
      transport = _FakeTransport();
      clock = _Clock();
      store = _MemoryStore();
      sut = restarted();
    });

    /// A refusal of a request made now.
    Future<void> stopWith(int status) async {
      transport.status(status);
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
    }

    const Duration almost = Duration(hours: 23, minutes: 59, seconds: 59);
    const Duration second = Duration(seconds: 1);

    test('allows one attempt about 24 hours on, across restarts and concurrent calls', () async {
      for (final int status in <int>[500, 503]) {
        store = _MemoryStore();
        clock.time = _start;
        sut = restarted();
        transport.asked.clear();
        transport.status(status);
        final OrbitNotFetched first = await sut.fetch(_satellite) as OrbitNotFetched;
        expect(first.retryAt, _start.add(const Duration(hours: 24)));

        clock.advance(almost);
        for (final CelestrakOrbitClient client in <CelestrakOrbitClient>[sut, restarted()]) {
          expect(await client.fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
          expect(await client.fetch(_second), _not(OrbitFetchFailure.providerStopped));
        }
        expect(transport.asked, hasLength(1), reason: 'nothing before the wait has passed');
        CelestrakStop stop = (await sut.currentStop())!;
        expect((stop.status, stop.dataset, stop.at, stop.retryFrom), (status, CelestrakDataset.gp, _start, _start));

        clock.advance(second);
        transport
          ..gate = Completer<void>()
          ..status(503);
        final List<Future<OrbitFetchResult>> calls = <Future<OrbitFetchResult>>[
          sut.fetch(_satellite),
          sut.fetch(_satellite),
          sut.fetch(_second),
        ];
        await pumpEventQueue();
        transport.gate!.complete();
        transport.gate = null;
        for (final Future<OrbitFetchResult> call in calls) {
          expect(await call, _not(OrbitFetchFailure.providerStopped));
        }
        expect(transport.asked, hasLength(2), reason: 'one attempt, however many calls');

        // The new server error begins another wait.
        final DateTime again = clock.time;
        stop = (await restarted().currentStop())!;
        expect((stop.status, stop.at, stop.retryFrom), (503, again, again));
        clock.advance(almost);
        expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped));
        expect(transport.asked, hasLength(2));
      }
    });

    test('a 200 clears the stop, and the calls waiting behind it go on', () async {
      await stopWith(503);
      clock.advance(const Duration(hours: 24));
      transport
        ..gate = Completer<void>()
        ..body(_csv(_gp()))
        ..body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));
      final Future<OrbitFetchResult> attempt = sut.fetch(_satellite);
      final Future<OrbitFetchResult> behind = sut.fetch(_second);
      await pumpEventQueue();
      expect(transport.asked, hasLength(2), reason: 'only the attempt is open');
      transport.gate!.complete();

      _elementSet(await attempt);
      _elementSet(await behind);
      expect(transport.mostOpen, 1);
      expect(await restarted().currentStop(), isNull);
      transport.gate = null;
      expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.cadenceWait),
          reason: 'the update interval still holds');
      expect(transport.asked, hasLength(3));
    });

    test('an unreadable 200 stays typed and still clears the stop', () async {
      await stopWith(503);
      clock.advance(const Duration(hours: 24));
      transport.body('<html>Error</html>');

      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.malformed));
      expect(await restarted().currentStop(), isNull);
    });

    test('spends the attempt before it leaves', () async {
      await stopWith(503);
      clock.advance(const Duration(hours: 24));
      transport
        ..gate = Completer<void>()
        ..status(503);
      final Future<OrbitFetchResult> attempt = sut.fetch(_satellite);
      await pumpEventQueue();
      expect(transport.asked, hasLength(2));

      // As after the app died with the attempt open: no outcome was written.
      final String spent = store.value!;
      expect((await restarted().currentStop())!.retryFrom, isNull);
      transport.gate!.complete();
      await attempt;
      store.value = spent;
      clock.advance(const Duration(days: 30));
      final OrbitNotFetched later = await restarted().fetch(_second) as OrbitNotFetched;
      expect(later.failure, OrbitFetchFailure.providerStopped);
      expect(later.retryAt, isNull);
      expect(transport.asked, hasLength(2));
    });

    test('an attempt without a complete answer waits again', () async {
      for (final OrbitTransportFault fault in <OrbitTransportFault>[
        OrbitTransportFault.offline,
        OrbitTransportFault.timeout,
        OrbitTransportFault.interrupted,
        OrbitTransportFault.tooLarge,
      ]) {
        store = _MemoryStore();
        clock.time = _start;
        sut = restarted();
        transport.asked.clear();
        await stopWith(503);
        clock.advance(const Duration(hours: 24));
        transport.answers.add(fault);
        final OrbitFetchResult answer = await sut.fetch(_satellite);
        expect(answer, isA<OrbitNotFetched>(), reason: fault.name);
        expect((answer as OrbitNotFetched).failure, isNot(OrbitFetchFailure.providerStopped), reason: fault.name);
        final DateTime tried = clock.time;

        // Past the longest outage back-off, so only the stop holds it.
        clock.advance(const Duration(hours: 1));
        final CelestrakStop stop = (await restarted().currentStop())!;
        expect((stop.status, stop.at, stop.retryFrom), (503, _start, tried), reason: fault.name);
        expect(await sut.fetch(_second), _not(OrbitFetchFailure.providerStopped), reason: fault.name);
        expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped), reason: fault.name);
        expect(transport.asked, hasLength(2), reason: fault.name);

        clock.advance(const Duration(hours: 23));
        transport.body(_csv(_gp()));
        _elementSet(await restarted().fetch(_satellite));
      }
    });

    test('sends nothing when the attempt cannot be recorded', () async {
      await stopWith(503);
      clock.advance(const Duration(hours: 24));
      store.writeFails = true;
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable));
      expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable));
      expect(transport.asked, hasLength(1));

      store.writeFails = false;
      transport.body(_csv(_gp()));
      _elementSet(await sut.fetch(_satellite));
    });

    test('stays stopped after a restart when the outcome cannot be recorded', () async {
      for (final int status in <int>[200, 403, 503]) {
        store = _MemoryStore();
        clock.time = _start;
        sut = restarted();
        transport.asked.clear();
        await stopWith(503);
        clock.advance(const Duration(hours: 24));
        transport.gate = Completer<void>();
        status == 200 ? transport.body(_csv(_gp())) : transport.status(status);
        final Future<OrbitFetchResult> attempt = sut.fetch(_satellite);
        await pumpEventQueue();
        store.writeFails = true;
        transport.gate!.complete();
        transport.gate = null;
        await attempt;

        store.writeFails = false;
        clock.advance(const Duration(days: 30));
        expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped), reason: '$status');
        expect(transport.asked, hasLength(2), reason: '$status');
      }
    });

    test('holds any other status for the version that got it', () async {
      for (final int status in <int>[204, 301, 302, 400, 403, 404, 429, 502]) {
        store = _MemoryStore();
        clock.time = _start;
        sut = restarted();
        transport.asked.clear();
        await stopWith(status);

        clock.advance(const Duration(days: 30));
        for (final CelestrakOrbitClient client in <CelestrakOrbitClient>[sut, restarted()]) {
          final OrbitNotFetched held = await client.fetch(_second) as OrbitNotFetched;
          expect((held.failure, held.httpStatus, held.retryAt), (OrbitFetchFailure.providerStopped, status, null));
        }
        expect(transport.asked, hasLength(1), reason: '$status');

        // The update's first request leaves; refused again, it stops that version.
        transport.status(403);
        final CelestrakOrbitClient newer = updated();
        expect(await newer.fetch(_second), _not(OrbitFetchFailure.providerStopped));
        clock.advance(const Duration(days: 30));
        expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
        expect(transport.asked, hasLength(2), reason: '$status');

        transport.body(_csv(_gp()));
        _elementSet(await updated('1.1.0').fetch(_satellite));
        expect(await restarted().currentStop(), isNull);
      }
    });

    test('keeps the interval of the stopped object after an update', () async {
      await stopWith(403);
      clock.advance(const Duration(hours: 1));

      expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.cadenceWait));
      transport.body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));
      _elementSet(await updated().fetch(_second));
      expect(transport.asked, hasLength(2));
    });

    test('does not let an update shorten a server wait', () async {
      await stopWith(503);
      clock.advance(almost);
      expect(await updated().fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));

      clock.advance(second);
      transport.body(_csv(_gp()));
      _elementSet(await updated().fetch(_satellite));
    });

    test('holds a server error whose attempt left no outcome until an update', () async {
      await stopWith(503);
      clock.advance(const Duration(hours: 24));
      transport
        ..gate = Completer<void>()
        ..status(503);
      final CelestrakOrbitClient newer = updated();
      final Future<OrbitFetchResult> attempt = newer.fetch(_satellite);
      await pumpEventQueue();
      final String spent = store.value!;
      transport.gate!.complete();
      transport.gate = null;
      await attempt;
      store.value = spent;
      clock.advance(const Duration(days: 30));

      // Spent by 1.0.1, so that version stays stopped and the next one asks.
      expect(await updated().fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(2));
      transport.body(_csv(_gp(<String, String>{'NORAD_CAT_ID': '999999002'})));
      _elementSet(await updated('1.0.2').fetch(_second));
    });

    test('never lifts a stop recorded without a version', () async {
      for (final int status in <int>[0, 403, 503]) {
        store = _MemoryStore()
          ..value = '{"v":1,"stop":{"status":$status,"dataset":"gp","at":"2026-11-01T00:00:00.000Z"},'
              '"sent":{},"recovery":null}';
        expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.providerStopped), reason: '$status');
        expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.providerStopped), reason: '$status');
      }
      expect(transport.asked, isEmpty);
    });

    test('fails closed on a damaged or inconsistent stop', () async {
      String record(String more) =>
          '{"v":1,"stop":{"status":403,"dataset":"gp","at":"2026-11-01T00:00:00.000Z",$more},"sent":{}}';
      for (final String unreadable in <String>['"retryFrom":"soon"', '"retryFrom":5', '"app":5']) {
        store.value = record(unreadable);
        expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.policyStateUnavailable), reason: unreadable);
      }
      // A wait means nothing on any status but 500 and 503.
      store.value = record('"retryFrom":"2026-11-01T00:00:00.000Z","app":"$_agent"');
      expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
      // A stop stamped ahead of the clock has not waited.
      store = _MemoryStore();
      sut = restarted();
      await stopWith(503);
      clock.time = _start.subtract(const Duration(days: 30));
      expect(await restarted().fetch(_second), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));
    });

    test('treats a refused catalogue request the same way', () async {
      transport
        ..body(CelestrakParser.noGpData)
        ..status(503);
      expect(await sut.fetch(_satellite), _not(OrbitFetchFailure.noCurrentElements));
      expect((await sut.currentStop())!.dataset, CelestrakDataset.satcat);
      expect(await sut.fetch(_second), _not(OrbitFetchFailure.providerStopped));

      clock.advance(const Duration(hours: 24));
      transport
        ..body(CelestrakParser.noGpData)
        ..status(403);
      expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.noCurrentElements));
      final CelestrakStop stop = (await restarted().currentStop())!;
      expect((stop.status, stop.dataset, stop.retryFrom), (403, CelestrakDataset.satcat, null));
      expect(transport.asked, hasLength(4));
    });

    test('still lifts a stop on a written finding', () async {
      await stopWith(403);
      expect(await sut.resumeAfterInvestigation('Block explained and lifted'), isTrue);
      expect(await restarted().currentStop(), isNull);
    });

    test("the app's policy sends nothing, and a stop it made gets no attempt", () async {
      CelestrakOrbitClient app() =>
          CelestrakOrbitClient(transport: transport, access: _cleared, store: store, now: clock.call);
      transport.status(503);
      final OrbitNotFetched first = await app().fetch(_satellite) as OrbitNotFetched;
      expect(first.retryAt, isNull);
      final String written = store.value!;
      expect(written, isNot(contains('retryFrom')));
      expect(written, isNot(contains('"app"')));

      clock.advance(const Duration(days: 30));
      expect(await app().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
      // The record states no wait and no version, so neither is guessed.
      expect(await restarted().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
      expect(await updated().fetch(_satellite), _not(OrbitFetchFailure.providerStopped));
      expect(transport.asked, hasLength(1));
      expect(store.value, contains('"status":503'));
    });

    test("the app's policy ignores a wait another policy wrote", () async {
      await stopWith(503);
      clock.advance(const Duration(days: 30));

      final OrbitNotFetched answer = await CelestrakOrbitClient(
          transport: transport, access: _cleared, store: store, now: clock.call).fetch(_second) as OrbitNotFetched;

      expect(answer.failure, OrbitFetchFailure.providerStopped);
      expect(answer.retryAt, isNull);
      expect(transport.asked, hasLength(1));
    });
  });

  final Directory captures = Directory('data/reference-cache/celestrak-gp');
  group('cached element sets (local only)', () {
    test('every captured row reads exactly', () {
      final List<File> files = captures
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.csv'))
          .toList();
      expect(files, isNotEmpty);
      int rows = 0;
      for (final File file in files) {
        final List<String> lines = const LineSplitter().convert(file.readAsStringSync());
        final int column = lines.first.split(',').indexOf('NORAD_CAT_ID');
        for (final String line in lines.skip(1)) {
          final NoradCatalogNumber number = NoradCatalogNumber.tryParse(line.split(',')[column])!;
          final Uint8List body = utf8.encode('${lines.first}\r\n$line\r\n');
          final CelestrakSolution solution =
              _elementSet(CelestrakParser.gp(body, number, fetchedAt: _start));
          expect(solution.elements.meanMotionRevolutionsPerDay, greaterThan(0));
          rows++;
        }
      }
      expect(rows, greaterThan(30));
    });
  }, skip: captures.existsSync() ? false : 'the git-ignored element captures are absent');

  final Directory cached = Directory('data/reference-cache/small-bodies');
  group('cached SBDB captures (local only)', () {
    test('every captured response reads exactly', () {
      final List<File> files = cached
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('-sbdb.json'))
          .toList();
      expect(files, isNotEmpty);
      for (final File file in files) {
        final Uint8List body = file.readAsBytesSync();
        final Map<String, dynamic> object =
            (jsonDecode(utf8.decode(body)) as Map<String, dynamic>)['object'] as Map<String, dynamic>;
        final String des = object['des'] as String;
        final String full = object['kind'] == 'cu' ? '${object['prefix']}/$des' : des;

        for (final SbdbTarget target in <SbdbTarget>[
          SbdbTarget.designation(full)!,
          SbdbTarget.spkId(object['spkid'] as String)!,
        ]) {
          final SbdbSolution solution = _solution(SbdbOrbitParser.parse(body, target, fetchedAt: _start));
          expect(solution.identity.designation, full);
          expect(solution.photometry, isNotNull, reason: file.path);
        }
      }
    });
  }, skip: cached.existsSync() ? false : 'the git-ignored SBDB captures are absent');
}
