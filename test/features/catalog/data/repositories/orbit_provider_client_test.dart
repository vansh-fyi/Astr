// The two live orbit providers (Phase 16, D-09), checked with fake transports
// and a fake clock; nothing here opens a connection. Every payload below is
// made up: provider payloads are live-only and are never committed. The last
// groups read real captures from the git-ignored cache and are skipped where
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
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/data/repositories/sbdb_orbit_client.dart';
import 'package:astr/features/catalog/data/services/small_body_observing.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
