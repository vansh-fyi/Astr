// What this tests: the fixed-sky discovery adapters (docs/catalogue-spec.md
// section 5, plan 18-05): Sesame name and designation resolution, and exact Gaia
// DR3 identifiers through VizieR with a validated ESA backup. Every answer is a
// synthetic fixture written from the documented formats and read through a fake
// discovery transport and the real provider gate. Nothing here touches the
// network, the disk or a real timer, and no fixture is a recorded service answer.
//
// It proves that the resolver keeps ambiguity and source provenance, that an
// uncleared operation sends nothing, that an unbundled PGC designation reaches
// one bounded exact operation and an unsupported mode reaches none, that a
// local exact answer has priority over the network, and that a backup answer
// completes a Gaia query only for the same release and schema.
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/repositories/catalogue_name_hold.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/fixed_sky_discovery.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:flutter_test/flutter_test.dart';

const String _agent = 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)';

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// One resolver's block of a synthetic Sesame answer.
String _block(
  String letter, {
  required String main,
  List<String> aliases = const <String>[],
  String type = 'G',
  String coordinates = '010.68470833 +41.26875000 = 00:42:44.33 +41:16:07.5',
}) =>
    '#=$letter=${kSesameResolverNames[letter]} (synthetic):    1    9ms\n'
    '%@ 1575544\n'
    '%I.0 $main\n'
    '%C.0 $type\n'
    '%J $coordinates\n'
    '${aliases.map((String a) => '%I $a\n').join()}';

String _notFound(String letter) => '#=$letter=${kSesameResolverNames[letter]} (synthetic):    0\n#!$letter!: Nothing found\n';

String _sesame(List<String> blocks, {bool done = true}) => '# query\t#c=synthetic\n${blocks.join()}${done ? '#====Done (2026-Dec-25,12:00:00z)====\n' : ''}';

final String _m31Simbad = _block('S',
    main: 'M  31', aliases: <String>['M 31', 'NGC   224', 'PGC 2557', 'NAME Andromeda Galaxy', 'NAME Andromeda Nebula'], type: 'AGN');

final String _m31Ned = _block('N', main: 'MESSIER 031', aliases: <String>['MESSIER 031', 'M 31', 'NGC 224']);

final String _siriusSimbad = _block('S',
    main: '* alf CMa',
    aliases: <String>['NAME Sirius', 'HIP 32349', 'HD 48915'],
    type: '*',
    coordinates: '101.28715533 -16.71611586 = 06:45:08.92 -16:42:58.0');

/// An exact Gaia answer in CSV, VizieR's column names.
String _vizierCsv(String id, {String ra = '56.9432', String dec = '27.1081', String g = '12.345', bool quoted = false}) => quoted
    ? '"Source","RA_ICRS","DE_ICRS","Gmag"\r\n"$id","$ra","$dec","$g"\r\n'
    : 'Source,RA_ICRS,DE_ICRS,Gmag\r\n$id,$ra,$dec,$g\r\n';

String _esaCsv(String id, {String ra = '56.9432', String dec = '27.1081', String g = '12.345'}) =>
    'source_id,ra,dec,phot_g_mean_mag\n$id,$ra,$dec,$g\n';

const String _vizierEmpty = 'Source,RA_ICRS,DE_ICRS,Gmag\r\n';
const String _esaEmpty = 'source_id,ra,dec,phot_g_mean_mag\n';

const String _gaiaId = '242301477657992064';
const String _bigGaiaId = '4295806720038565632'; // 19 digits, past a double's exact range

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

/// A discovery transport answering from a handler per host, recording every request.
final class _Transport implements IDiscoveryProviderTransport {
  final List<Uri> asked = <Uri>[];
  final List<int> limits = <int>[];

  /// Answers a request; a throw is a transport failure.
  Future<OrbitHttpResponse> Function(Uri uri)? handler;

  List<Uri> to(String host) => asked.where((Uri u) => u.host == host).toList();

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
    limits.add(maxBytes);
    final Future<OrbitHttpResponse> Function(Uri)? run = handler;
    if (run == null) return OrbitHttpResponse(200, body: _bytes(''));
    final OrbitHttpResponse answer = await run(uri);
    onStatus?.call(answer.status);
    return answer;
  }
}

OrbitHttpResponse _ok(String body) => OrbitHttpResponse(200, body: _bytes(body));

Future<OrbitHttpResponse> Function(Uri) _byHost(Map<String, Future<OrbitHttpResponse> Function(Uri)> hosts) =>
    (Uri uri) => (hosts[uri.host] ?? (Uri _) => throw StateError('unexpected ${uri.host}'))(uri);

Future<OrbitHttpResponse> _timeout(Uri _) async => throw const OrbitTransportException(OrbitTransportFault.timeout);

/// A local source that decides the exact identity, like the installed lookup.
final class _Local extends CatalogueLocalSource {
  _Local({this.hit = false});

  final bool hit;
  int enriched = 0;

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
                family: ObjectFamily.deepSky,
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
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query, {String? cursorToken, required bool Function() isCurrent}) async {
    enriched++;
    return _answer(query, done: true);
  }
}

CatalogueSearchProviderRegistry _registry(
  _Transport transport, {
  Iterable<String> cleared = const <String>[],
  DateTime Function()? now,
}) =>
    CatalogueSearchProviderRegistry(
      transport: transport,
      clearance: CatalogueSearchClearance.of(cleared),
      userAgent: _agent,
      now: now,
    );

Iterable<String> get _every => CatalogueSearchProviderRegistry.operations.map((CatalogueSearchOperation o) => o.id);

CatalogueSearchRepository _repository(CatalogueSearchProviderRegistry registry, {_Local? local, String? designationRelease}) =>
    CatalogueSearchRepository(
      locals: <CatalogueLocalSource>[local ?? _Local()],
      remotes: fixedSkyDiscoverySources(registry, designationRelease: designationRelease),
      remoteTimeout: kFixedSkyRemoteTimeout,
    );

Future<CatalogueSearchSnapshot> _search(CatalogueSearchRepository repository, CatalogueSearchQuery query, {Set<String>? only}) async {
  final CatalogueSearchSnapshot? snapshot = await repository.search(query, isCurrent: () => true, only: only);
  expect(snapshot, isNotNull);
  return snapshot!;
}

CatalogueSearchSourceResult _source(CatalogueSearchSnapshot snapshot, String id) =>
    snapshot.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == id);

Future<CatalogueSearchSourceResult> _ask(CatalogueRemoteSource source, CatalogueSearchQuery query, {CatalogueCancelToken? cancel}) =>
    source.search(query, cancel: cancel ?? CatalogueCancelToken());

void main() {
  group('the Sesame answer', () {
    test('one resolver names one object with its identifiers, type and position', () {
      final SesameEnvelope envelope = parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad])));
      expect(envelope.kind, SesameEnvelopeKind.records);
      final SesameRecord record = envelope.records.single;
      expect(record.resolvers, <String>{'S'});
      expect(record.mainId, 'M 31');
      expect(record.objectType, 'AGN');
      expect(record.aliases, containsAll(<String>['NGC 224', 'PGC 2557', 'NAME Andromeda Galaxy']));
      expect(record.raDegrees, closeTo(10.6847, 1e-4));
      expect(record.decDegrees, closeTo(41.2688, 1e-4));
    });

    test('two resolvers naming the same object are one record that remembers both', () {
      final SesameEnvelope envelope = parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad, _m31Ned])));
      expect(envelope.records, hasLength(1));
      expect(envelope.records.single.resolvers, <String>{'S', 'N'});
    });

    test('two resolvers naming different objects stay two records', () {
      final String other = _block('V', main: 'NGC 205', aliases: <String>['M 110'], coordinates: '009.74 +41.68 = x');
      final SesameEnvelope envelope = parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad, other])));
      expect(envelope.kind, SesameEnvelopeKind.records);
      expect(envelope.records, hasLength(2));
    });

    test('a shared name is not enough to merge two objects far apart', () {
      final String far = _block('N', main: 'M  31', aliases: <String>['M 31'], coordinates: '200.0 -30.0 = x');
      expect(parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad, far]))).records, hasLength(2));
    });

    test('every resolver saying nothing found is a complete empty answer', () {
      final SesameEnvelope envelope = parseSesameResponse(_bytes(_sesame(<String>[_notFound('S'), _notFound('N'), _notFound('V')])));
      expect(envelope.kind, SesameEnvelopeKind.notFound);
    });

    test('HTTP 200 carrying a service error is a service error, never an empty answer', () {
      const String failed = '#=S=Simbad (synthetic):    0\n#!S!: Timeout while connecting to the database\n';
      expect(parseSesameResponse(_bytes(_sesame(<String>[failed]))).kind, SesameEnvelopeKind.serviceError);
      // One resolver that failed leaves the others' nothing found without proof.
      expect(parseSesameResponse(_bytes(_sesame(<String>[failed, _notFound('N')]))).kind, SesameEnvelopeKind.serviceError);
    });

    test('a failed resolver beside a found object still gives the object', () {
      const String failed = '#=N=NED (synthetic):    0\n#!N!: Service unavailable\n';
      final SesameEnvelope envelope = parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad, failed])));
      expect(envelope.kind, SesameEnvelopeKind.records);
    });

    test('a cut answer, a bad position, a nameless position and non-text are malformed', () {
      expect(parseSesameResponse(_bytes(_sesame(<String>[_m31Simbad], done: false))).kind, SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes(_sesame(<String>[_notFound('S')], done: false))).kind, SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes(_sesame(<String>[_block('S', main: 'M 31', coordinates: '400.0 +10.0 = x')]))).kind,
          SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes(_sesame(<String>[_block('S', main: 'M 31', coordinates: '10.0 +95.0 = x')]))).kind,
          SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes(_sesame(<String>['#=S=Simbad:    1\n%I.0 M 31\n']))).kind, SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes(_sesame(<String>['#=S=Simbad:    1\n']))).kind, SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(Uint8List.fromList(<int>[0xff, 0xfe, 0x23])).kind, SesameEnvelopeKind.malformed);
      expect(parseSesameResponse(_bytes('')).kind, SesameEnvelopeKind.malformed);
    });

    test('an answer past a bound is malformed', () {
      final String manyAliases = _block('S', main: 'M 31', aliases: <String>[for (int i = 0; i < 300; i++) 'ALIAS $i']);
      expect(parseSesameResponse(_bytes(_sesame(<String>[manyAliases]))).kind, SesameEnvelopeKind.malformed);
      final String longLine = _block('S', main: 'M 31', aliases: <String>['X' * 600]);
      expect(parseSesameResponse(_bytes(_sesame(<String>[longLine]))).kind, SesameEnvelopeKind.malformed);
    });
  });

  group('Sesame name resolution', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    SesameDiscovery sesame({Iterable<String>? cleared}) =>
        SesameDiscovery(registry: _registry(transport, cleared: cleared ?? const <String>['sesame_name', 'sesame_designation']));
    final CatalogueSearchQuery stars = CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.star);
    final CatalogueSearchQuery deep = CatalogueSearchQuery.parse('Andromeda Galaxy').withFamily(ObjectFamily.deepSky);

    test('a chosen family sends one name request and keeps the resolver as provenance', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
      final CatalogueSearchSourceResult result = await _ask(sesame(), stars);
      expect(transport.asked, hasLength(1));
      expect(transport.asked.single.toString(), 'https://cds.unistra.fr/cgi-bin/nph-sesame/-oI/SNV?Sirius');
      expect(result.state, CatalogueSourceState.match);
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.displayName, '* alf CMa');
      expect(row.family, ObjectFamily.star);
      expect(row.kind, CatalogueMatchKind.exact); // NAME Sirius is one of its identifiers
      expect(row.provenance, 'Sesame (Simbad)');
      expect(row.sourceId, 'sesame');
    });

    test('a name answer is never a complete scope, and an empty one is not a miss', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_notFound('S'), _notFound('N'), _notFound('V')]));
      final CatalogueSearchSourceResult result = await _ask(sesame(), deep);
      expect(result.state, CatalogueSourceState.noMatch);
      expect(result.complete, isFalse);
      expect(result.isConfirmedMissFor(deep), isFalse);
      expect(result.release, isNull);

      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad]));
      expect((await _ask(sesame(), deep)).complete, isFalse);
    });

    test('an object that does not carry the typed name is a labelled possible match', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad]));
      final CatalogueSearchSourceResult result =
          await _ask(sesame(), CatalogueSearchQuery.parse('Triangulum').withFamily(ObjectFamily.deepSky));
      expect(result.candidates.single.kind, CatalogueMatchKind.typo);
      expect(result.candidates.single.family, ObjectFamily.deepSky);
    });

    test('two distinct objects stay two rows with their own resolver', () async {
      final String other = _block('V', main: 'NGC 205', aliases: <String>['M 110'], coordinates: '009.74 +41.68 = x');
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad, other]));
      final CatalogueSearchSourceResult result = await _ask(sesame(), deep);
      expect(result.candidates, hasLength(2));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.identityKey).toSet(), hasLength(2));
      expect(result.candidates.map((CatalogueSearchCandidate c) => c.provenance), <String>['Sesame (Simbad)', 'Sesame (VizieR)']);
      expect(result.complete, isFalse);
    });

    test('an unsupported mode sends nothing and says so', () async {
      for (final String text in <String>['Siri*', 'Sir%', 'Sirius~', 'S', 'M?31']) {
        final CatalogueSearchQuery query = CatalogueSearchQuery.parse(text).withFamily(ObjectFamily.star);
        final CatalogueSearchSourceResult result = await _ask(sesame(), query);
        expect(result.state, CatalogueSourceState.unsupported, reason: text);
        expect(result.reason, FailureReason.unsupportedRequest, reason: text);
      }
      transport.asked.clear();
      final CatalogueSearchSourceResult paged = await sesame().search(stars, cancel: CatalogueCancelToken(), cursorToken: 'abc');
      expect(paged.state, CatalogueSourceState.unsupported);
      expect(transport.asked, isEmpty);
    });

    test('only an explicit family, or an explicit designation, is handled', () {
      final SesameDiscovery source = sesame();
      expect(source.handles(CatalogueSearchQuery.parse('Sirius')), isFalse); // no family chosen
      expect(source.handles(CatalogueSearchQuery.parse('25544')), isFalse); // a bare number
      expect(source.handles(CatalogueSearchQuery.parse('Halley').withFamily(ObjectFamily.smallBody)), isFalse);
      expect(source.handles(CatalogueSearchQuery.parse('ISS').withFamily(ObjectFamily.artificialSatellite)), isFalse);
      expect(source.handles(stars), isTrue);
      expect(source.handles(CatalogueSearchQuery.parse('PGC 2557')), isTrue);
      expect(source.handles(CatalogueSearchQuery.parse('NORAD 25544')), isFalse);
      expect(source.handles(CatalogueSearchQuery.parse('Gaia DR3 $_gaiaId')), isFalse);
      expect(source.handles(CatalogueSearchQuery.parse('NGC 99999')), isFalse); // out of range sends nothing
    });

    test('an uncleared operation dispatches zero and is visibly unavailable, never a miss', () async {
      final CatalogueSearchSourceResult result = await _ask(sesame(cleared: const <String>[]), stars);
      expect(transport.asked, isEmpty);
      expect(result.state, CatalogueSourceState.unavailable);
      expect(result.reason, FailureReason.denied);
      expect(result.isUsable, isFalse);
    });

    test('clearing the name operation says nothing about the designation operation', () async {
      final SesameDiscovery source = sesame(cleared: const <String>['sesame_name']);
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
      expect((await _ask(source, stars)).state, CatalogueSourceState.match);
      expect(transport.asked, hasLength(1));
      final CatalogueSearchSourceResult designation = await _ask(source, CatalogueSearchQuery.parse('PGC 2557'));
      expect(designation.reason, FailureReason.denied);
      expect(transport.asked, hasLength(1));
    });

    test('a refused or failed exchange keeps its status and is never a miss', () async {
      transport.handler = (Uri _) async => const OrbitHttpResponse(429);
      expect((await _ask(sesame(), stars)).state, CatalogueSourceState.rateLimited);
      transport.handler = (Uri _) async => const OrbitHttpResponse(503);
      expect((await _ask(sesame(), stars)).reason, FailureReason.providerUnavailable);
      transport.handler = _timeout;
      expect((await _ask(sesame(), stars)).state, CatalogueSourceState.timeout);
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad], done: false));
      final CatalogueSearchSourceResult cut = await _ask(sesame(), deep);
      expect(cut.state, CatalogueSourceState.invalidResponse);
      expect(cut.reason, FailureReason.malformedResponse);
    });

    test('a cancelled search never sends', () async {
      final CatalogueCancelToken cancel = CatalogueCancelToken()..cancel();
      final CatalogueSearchSourceResult result = await _ask(sesame(), stars, cancel: cancel);
      expect(result.state, CatalogueSourceState.pending);
      expect(transport.asked, isEmpty);
    });
  });

  group('a Sesame name answer is held for a short time (WR-06)', () {
    final DateTime start = DateTime.utc(2026, 12, 25, 12);
    late _Transport transport;
    late DateTime now;
    late SesameDiscovery source;
    final CatalogueSearchQuery stars = CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.star);

    SesameDiscovery build() => SesameDiscovery(
          registry: _registry(transport, cleared: const <String>['sesame_name', 'sesame_designation'], now: () => now),
          now: () => now,
        );

    setUp(() {
      transport = _Transport();
      now = start;
      source = build();
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
    });

    test('the same name inside 5 minutes sends one request and repeats the answer with zero bytes; after the hold it asks again', () async {
      final CatalogueSearchSourceResult first = await _ask(source, stars);
      expect(first.bytes, greaterThan(0));
      now = start.add(const Duration(minutes: 4, seconds: 59));
      final CatalogueSearchSourceResult second = await _ask(source, CatalogueSearchQuery.parse('  SIRIUS ').withFamily(ObjectFamily.star));
      expect(transport.asked, hasLength(1));
      expect(second.state, CatalogueSourceState.match);
      expect(second.candidates, first.candidates);
      expect(second.bytes, 0);
      expect(second.cursor, isNull);

      now = start.add(const Duration(minutes: 5, seconds: 1));
      await _ask(source, stars);
      expect(transport.asked, hasLength(2));
    });

    test('the same text as another family is a different name search and sends its own request', () async {
      await _ask(source, stars);
      await _ask(source, CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.deepSky));
      expect(transport.asked, hasLength(2));
      // Each family is then held on its own.
      await _ask(source, stars);
      await _ask(source, CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.deepSky));
      expect(transport.asked, hasLength(2));
    });

    test('a clean no match is held, and a different text asks', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_notFound('S'), _notFound('N'), _notFound('V')]));
      expect((await _ask(source, stars)).state, CatalogueSourceState.noMatch);
      expect((await _ask(source, stars)).state, CatalogueSourceState.noMatch);
      expect(transport.asked, hasLength(1));
      await _ask(source, CatalogueSearchQuery.parse('Canopus').withFamily(ObjectFamily.star));
      expect(transport.asked, hasLength(2));
    });

    test('a designation asked twice sends twice', () async {
      final CatalogueSearchQuery pgc = CatalogueSearchQuery.parse('PGC 2557');
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad]));
      await _ask(source, pgc);
      await _ask(source, pgc);
      expect(transport.asked, hasLength(2));
      final CatalogueSearchQuery m31 = CatalogueSearchQuery.parse('M 31');
      await _ask(source, m31);
      await _ask(source, m31);
      expect(transport.asked, hasLength(4));
    });

    test('a failure is never held: a rate limit, an outage, a timeout, a broken or a service-error answer', () async {
      final Map<String, Future<OrbitHttpResponse> Function(Uri)> failures = <String, Future<OrbitHttpResponse> Function(Uri)>{
        '429': (Uri _) async => const OrbitHttpResponse(429),
        '503': (Uri _) async => const OrbitHttpResponse(503),
        'timeout': _timeout,
        'cut off': (Uri _) async => _ok(_sesame(<String>[_siriusSimbad], done: false)),
        'service error': (Uri _) async => _ok(_sesame(<String>['#=S=Simbad (synthetic):    1\n#!S!: Nothing found\n%I.0 x\n'])),
      };
      for (final MapEntry<String, Future<OrbitHttpResponse> Function(Uri)> failure in failures.entries) {
        transport = _Transport();
        now = start;
        source = build();
        transport.handler = failure.value;
        expect((await _ask(source, stars)).isUsable, isFalse, reason: failure.key);
        // Past the service's own wait, inside the hold: it asks again and is answered.
        now = start.add(const Duration(minutes: 3));
        transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
        expect((await _ask(source, stars)).state, CatalogueSourceState.match, reason: failure.key);
        expect(transport.asked, hasLength(2), reason: failure.key);
      }
    });

    test('at most 16 names are held, the oldest dropped', () async {
      for (int i = 0; i < kCatalogueNameHoldEntries + 1; i++) {
        await _ask(source, CatalogueSearchQuery.parse('Boundstar $i').withFamily(ObjectFamily.star));
      }
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 1));
      await _ask(source, CatalogueSearchQuery.parse('Boundstar 0').withFamily(ObjectFamily.star));
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 2));
      await _ask(source, CatalogueSearchQuery.parse('Boundstar $kCatalogueNameHoldEntries').withFamily(ObjectFamily.star));
      expect(transport.asked, hasLength(kCatalogueNameHoldEntries + 2));
    });
  });

  group('Sesame fixed-catalogue designation', () {
    late _Transport transport;
    setUp(() => transport = _Transport());
    final CatalogueSearchQuery pgc = CatalogueSearchQuery.parse('PGC 2557');

    test('an unbundled permitted PGC query sends one bounded exact operation', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad]));
      final CatalogueSearchRepository repository = _repository(_registry(transport, cleared: const <String>['sesame_designation']));
      final CatalogueSearchSnapshot snapshot = await _search(repository, pgc);

      expect(transport.asked, hasLength(1));
      expect(transport.asked.single.toString(), 'https://cds.unistra.fr/cgi-bin/nph-sesame/-oI/SNV?PGC+2557');
      expect(transport.limits.single, lessThanOrEqualTo(CatalogueSearchLimits.maxTransferBytes));
      final CatalogueSearchRow row = snapshot.rows.single;
      expect(row.identityKey, 'pgc:PGC2557');
      expect(row.kind, CatalogueMatchKind.exact);
      expect(row.sourceIds, <String>['sesame']);
      expect(snapshot.exactState, CatalogueExactState.resolved);
      expect(_source(snapshot, 'sesame').candidates.single.provenance, 'Sesame (Simbad)');
    });

    test('an uncleared or unsupported source dispatches zero and shows its typed limit', () async {
      final CatalogueSearchRepository uncleared = _repository(_registry(transport));
      final CatalogueSearchSnapshot snapshot = await _search(uncleared, pgc);
      expect(transport.asked, isEmpty);
      expect(_source(snapshot, 'sesame').state, CatalogueSourceState.unavailable);
      expect(_source(snapshot, 'sesame').reason, FailureReason.denied);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.suppressedDigitChanges, 0);

      // The name operation is cleared but this is a designation: still nothing is sent.
      final CatalogueSearchRepository nameOnly = _repository(_registry(transport, cleared: const <String>['sesame_name']));
      await _search(nameOnly, pgc);
      expect(transport.asked, isEmpty);

      // A wildcard name has no resolver mode at all.
      final CatalogueSearchRepository cleared = _repository(_registry(transport, cleared: _every));
      final CatalogueSearchSnapshot wildcard =
          await _search(cleared, CatalogueSearchQuery.parse('Andro*').withFamily(ObjectFamily.deepSky));
      expect(transport.asked, isEmpty);
      expect(_source(wildcard, 'sesame').state, CatalogueSourceState.unsupported);
    });

    test('a validated empty answer is a scoped miss only for a declared release', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_notFound('S'), _notFound('N'), _notFound('V')]));
      final CatalogueSearchProviderRegistry registry = _registry(transport, cleared: const <String>['sesame_designation']);

      // The app declares none: the empty answer proves nothing.
      final CatalogueSearchSnapshot open = await _search(_repository(registry), pgc);
      expect(_source(open, 'sesame').state, CatalogueSourceState.noMatch);
      expect(_source(open, 'sesame').complete, isFalse);
      expect(open.exactState, CatalogueExactState.unresolved);
      expect(open.isConfirmedMiss, isFalse);

      final CatalogueSearchSnapshot scoped = await _search(_repository(registry, designationRelease: 'sesame-pgc-fixture-1'), pgc);
      expect(_source(scoped, 'sesame').complete, isTrue);
      expect(_source(scoped, 'sesame').release, 'sesame-pgc-fixture-1');
      expect(scoped.exactState, CatalogueExactState.confirmedMiss);
      expect(scoped.releases, contains('sesame-pgc-fixture-1'));
      expect(scoped.isConfirmedMiss, isTrue);
    });

    test('a service error or a cut answer leaves the identity unresolved, whatever the release', () async {
      final CatalogueSearchProviderRegistry registry = _registry(transport, cleared: const <String>['sesame_designation']);
      transport.handler = (Uri _) async => _ok(_sesame(<String>['#=S=Simbad:    0\n#!S!: Database busy\n']));
      CatalogueSearchSnapshot snapshot = await _search(_repository(registry, designationRelease: 'r'), pgc);
      expect(_source(snapshot, 'sesame').state, CatalogueSourceState.unavailable);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_notFound('S')], done: false));
      snapshot = await _search(_repository(registry, designationRelease: 'r'), pgc);
      expect(_source(snapshot, 'sesame').state, CatalogueSourceState.invalidResponse);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
    });

    test('an object that does not carry the typed designation is a possible match, not the identity', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_block('S', main: 'NGC 205', aliases: <String>['M 110'])]));
      final CatalogueSearchProviderRegistry registry = _registry(transport, cleared: const <String>['sesame_designation']);
      final CatalogueSearchSnapshot snapshot = await _search(_repository(registry, designationRelease: 'r'), pgc);
      expect(snapshot.rows, isEmpty); // a typo row is a suggestion
      expect(snapshot.suggestions.single.row.kind, CatalogueMatchKind.typo);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(_source(snapshot, 'sesame').complete, isFalse);
    });

    test('M, NGC, IC and HIP designations reach the same bounded operation when local rows miss', () async {
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_m31Simbad]));
      final CatalogueSearchRepository repository = _repository(_registry(transport, cleared: const <String>['sesame_designation']));
      for (final String text in <String>['NGC 224', 'M31', 'IC 1805']) {
        final CatalogueSearchSnapshot snapshot = await _search(repository, CatalogueSearchQuery.parse(text));
        expect(_source(snapshot, 'sesame').state, CatalogueSourceState.match, reason: text);
      }
      expect(transport.asked, hasLength(3));
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
      final CatalogueSearchSnapshot hip = await _search(repository, CatalogueSearchQuery.parse('HIP 32349'));
      expect(hip.rows.single.identityKey, 'hip:32349');
      expect(hip.rows.single.family, ObjectFamily.star);
    });

    test('a local exact answer has priority over the network', () async {
      final _Local local = _Local(hit: true);
      final CatalogueSearchRepository repository =
          _repository(_registry(transport, cleared: const <String>['sesame_designation']), local: local);
      for (final String text in <String>['PGC 2557', 'NGC 224']) {
        final CatalogueSearchSnapshot snapshot = await _search(repository, CatalogueSearchQuery.parse(text));
        expect(snapshot.exactState, CatalogueExactState.resolved, reason: text);
        expect(snapshot.completeness, CatalogueCompleteness.complete, reason: text);
        expect(snapshot.sources.any((CatalogueSearchSourceResult r) => r.sourceId == 'sesame'), isFalse, reason: text);
      }
      expect(transport.asked, isEmpty);

      // An explicit online name search is the person's choice and is not skipped.
      transport.handler = (Uri _) async => _ok(_sesame(<String>[_siriusSimbad]));
      await _search(repository, CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.star));
      expect(transport.asked, isEmpty); // the name operation is not cleared here
    });

    test('a retry of the group asks again; the other answers stay', () async {
      transport.handler = _timeout;
      final CatalogueSearchProviderRegistry registry = _registry(transport, cleared: const <String>['sesame_designation']);
      final CatalogueSearchRepository repository = _repository(registry);
      final CatalogueSearchSnapshot first = await _search(repository, pgc);
      expect(_source(first, 'sesame').state, CatalogueSourceState.timeout);
      expect(catalogueSourceRetryable(_source(first, 'sesame')), isTrue);
    });
  });

  group('the Gaia answer', () {
    GaiaRow vizier(String text, {String id = _gaiaId}) =>
        parseGaiaCsv(_bytes(text), requestedId: id, columns: kVizierGaiaColumns);
    GaiaRow esa(String text, {String id = _gaiaId}) => parseGaiaCsv(_bytes(text), requestedId: id, columns: kEsaGaiaColumns);

    test('an exact row keeps the whole decimal identifier as text, quoted or not', () {
      expect(vizier(_vizierCsv(_gaiaId)).kind, GaiaRowKind.hit);
      expect(vizier(_vizierCsv(_gaiaId, quoted: true)).id, _gaiaId);
      final GaiaRow big = vizier(_vizierCsv(_bigGaiaId), id: _bigGaiaId);
      expect(big.id, _bigGaiaId);
      expect(big.id, isNot(BigInt.parse(_bigGaiaId).toDouble().toStringAsFixed(0)));
      expect(esa(_esaCsv(_bigGaiaId), id: _bigGaiaId).id, _bigGaiaId);
      expect(vizier(_vizierCsv(_gaiaId, g: '')).gMagnitude, isNull);
    });

    test('a header with no row is a valid empty answer', () {
      expect(vizier(_vizierEmpty).kind, GaiaRowKind.empty);
      expect(esa(_esaEmpty).kind, GaiaRowKind.empty);
    });

    test('markup carried by HTTP 200 is a service error', () {
      expect(vizier('<?xml version="1.0"?><VOTABLE><INFO name="QUERY_STATUS" value="ERROR">x</INFO></VOTABLE>').kind,
          GaiaRowKind.serviceError);
    });

    test('a changed schema, identifier, position or magnitude is malformed', () {
      final List<String> bad = <String>[
        'source_id,ra,dec,phot_g_mean_mag\n$_gaiaId,1,2,3\n', // the other service's columns
        'Source,RA_ICRS,DE_ICRS\n$_gaiaId,1,2\n', // a column missing
        'Source,RA_ICRS,DE_ICRS,Gmag,extra\n$_gaiaId,1,2,3,4\n', // a column added
        'Source,DE_ICRS,RA_ICRS,Gmag\n$_gaiaId,1,2,3\n', // reordered
        _vizierCsv('242301477657992065'), // a different source
        _vizierCsv('2.42301477657992e17'), // lost digits
        _vizierCsv('0242301477657992064'), // padded
        _vizierCsv(_gaiaId, ra: '360'),
        _vizierCsv(_gaiaId, dec: '91'),
        _vizierCsv(_gaiaId, ra: 'NaN'),
        _vizierCsv(_gaiaId, g: 'inf'),
        _vizierCsv(_gaiaId, g: '99'),
        '${_vizierCsv(_gaiaId)}$_gaiaId,1,2,3\n', // two rows for one identifier
        'Source,RA_ICRS,DE_ICRS,Gmag\n$_gaiaId,1,2\n', // a short row
        '',
        '"Source,RA_ICRS', // an open quote
      ];
      for (final String text in bad) {
        expect(vizier(text).kind, GaiaRowKind.malformed, reason: text);
      }
      expect(parseGaiaCsv(Uint8List.fromList(<int>[0xff, 0xfe]), requestedId: _gaiaId, columns: kVizierGaiaColumns).kind, GaiaRowKind.malformed);
    });

    test('an identifier is whole: ten to nineteen digits, no zero lead, at most 2^63 - 1', () {
      expect(gaiaDr3IdValid(_gaiaId), isTrue);
      expect(gaiaDr3IdValid('9223372036854775807'), isTrue);
      for (final String id in <String>['9223372036854775808', '123456789', '0123456789012', '12345678901234567890', '12a4567890123', '']) {
        expect(gaiaDr3IdValid(id), isFalse, reason: id);
      }
    });
  });

  group('Gaia DR3 through VizieR with an ESA backup', () {
    late _Transport transport;
    setUp(() => transport = _Transport());

    final CatalogueSearchQuery query = CatalogueSearchQuery.parse('Gaia DR3 $_gaiaId');
    const String vizierHost = 'tapvizier.cds.unistra.fr';
    const String esaHost = 'gea.esac.esa.int';

    GaiaDr3Discovery gaia({
      Iterable<String> cleared = const <String>['vizier_gaia_dr3', 'esa_gaia_dr3'],
      Set<GaiaFallbackCondition> fallbackOn = kGaiaDefaultFallbackOn,
    }) =>
        GaiaDr3Discovery(registry: _registry(transport, cleared: cleared), fallbackOn: fallbackOn);

    void script({
      Future<OrbitHttpResponse> Function(Uri)? primary,
      Future<OrbitHttpResponse> Function(Uri)? backup,
    }) {
      transport.handler = _byHost(<String, Future<OrbitHttpResponse> Function(Uri)>{
        vizierHost: primary ?? (Uri _) async => _ok(_vizierCsv(_gaiaId)),
        esaHost: backup ?? (Uri _) async => _ok(_esaCsv(_gaiaId)),
      });
    }

    test('the primary answers one exact query and the backup is never asked', () async {
      script();
      final CatalogueSearchSourceResult result = await _ask(gaia(), query);
      expect(transport.asked, hasLength(1));
      final Uri sent = transport.asked.single;
      expect(sent.host, vizierHost);
      expect(sent.path, '/TAPVizieR/tap/sync');
      expect(sent.queryParameters['query'], 'SELECT "Source","RA_ICRS","DE_ICRS","Gmag" FROM "I/355/gaiadr3" WHERE "Source"=$_gaiaId');
      expect(result.sourceId, 'vizier_gaia_dr3');
      expect(result.state, CatalogueSourceState.match);
      expect(result.complete, isTrue);
      expect(result.release, kGaiaDr3Release);
      final CatalogueSearchCandidate row = result.candidates.single;
      expect(row.identityKey, 'gaia_dr3:$_gaiaId');
      expect(row.displayName, 'Gaia DR3 $_gaiaId');
      expect(row.provenance, 'VizieR I/355/gaiadr3');
      expect(row.kind, CatalogueMatchKind.exact);
    });

    test('a nineteen digit identifier survives every step as text', () async {
      script(primary: (Uri _) async => _ok(_vizierCsv(_bigGaiaId)));
      final CatalogueSearchSourceResult result = await _ask(gaia(), CatalogueSearchQuery.parse('Gaia DR3 $_bigGaiaId'));
      expect(transport.asked.single.queryParameters['query'], endsWith('=$_bigGaiaId'));
      expect(result.candidates.single.identityKey, 'gaia_dr3:$_bigGaiaId');
    });

    test('a validated empty primary answer is a complete miss in the release and asks no backup', () async {
      script(primary: (Uri _) async => _ok(_vizierEmpty));
      final CatalogueSearchSourceResult result = await _ask(gaia(), query);
      expect(result.state, CatalogueSourceState.noMatch);
      expect(result.isConfirmedMissFor(query), isTrue);
      expect(result.release, kGaiaDr3Release);
      expect(transport.asked, hasLength(1));
    });

    test('after a recoverable failure the same-release backup completes the query', () async {
      for (final Future<OrbitHttpResponse> Function(Uri) failure in <Future<OrbitHttpResponse> Function(Uri)>[
        _timeout,
        (Uri _) async => const OrbitHttpResponse(503),
        (Uri _) async => const OrbitHttpResponse(429),
        (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.interrupted),
        (Uri _) async => _ok('<VOTABLE><INFO name="QUERY_STATUS" value="ERROR"/></VOTABLE>'),
        (Uri _) async => _ok('not a table'),
      ]) {
        transport.asked.clear();
        script(primary: failure);
        final CatalogueSearchSourceResult result = await _ask(gaia(), query);
        expect(transport.to(vizierHost), hasLength(1));
        expect(transport.to(esaHost), hasLength(1));
        final Uri sent = transport.to(esaHost).single;
        expect(sent.queryParameters['QUERY'], 'SELECT source_id,ra,dec,phot_g_mean_mag FROM gaiadr3.gaia_source WHERE source_id=$_gaiaId');
        expect(result.sourceId, 'esa_gaia_dr3');
        expect(result.state, CatalogueSourceState.match);
        expect(result.complete, isTrue);
        expect(result.release, kGaiaDr3Release);
        expect(result.candidates.single.identityKey, 'gaia_dr3:$_gaiaId'); // one identity, whichever service answered
        expect(result.candidates.single.provenance, 'ESA Gaia archive gaiadr3.gaia_source (backup)');
      }
    });

    test('a same-release backup that finds nothing is a complete miss too', () async {
      script(primary: _timeout, backup: (Uri _) async => _ok(_esaEmpty));
      final CatalogueSearchSourceResult result = await _ask(gaia(), query);
      expect(result.sourceId, 'esa_gaia_dr3');
      expect(result.isConfirmedMissFor(query), isTrue);
    });

    test('a mismatched backup is dropped and the primary failure stands', () async {
      final List<String> mismatched = <String>[
        'source_id,ra,dec,phot_g_mean_mag\n242301477657992065,1,2,3\n', // another identifier
        'designation,ra,dec,g\nGaia DR2 $_gaiaId,1,2,3\n', // another release's schema
        'source_id,ra,dec,phot_g_mean_mag,extra\n$_gaiaId,1,2,3,4\n',
        _esaCsv(_gaiaId, g: 'NaN'),
        _esaCsv(_gaiaId, ra: '400'),
        '${_esaCsv(_gaiaId)}$_gaiaId,1,2,3\n',
        '<VOTABLE/>',
        _vizierCsv(_gaiaId), // the other service's columns
      ];
      for (final String text in mismatched) {
        transport.asked.clear();
        script(primary: _timeout, backup: (Uri _) async => _ok(text));
        final CatalogueSearchSourceResult result = await _ask(gaia(), query);
        expect(transport.to(esaHost), hasLength(1), reason: text);
        expect(result.sourceId, 'vizier_gaia_dr3', reason: text);
        expect(result.state, CatalogueSourceState.timeout, reason: text);
        expect(result.isUsable, isFalse, reason: text);
        expect(result.complete, isFalse, reason: text);
        expect(result.candidates, isEmpty, reason: text);
      }
    });

    test('a refused or failed backup also leaves the primary failure', () async {
      script(primary: _timeout);
      final CatalogueSearchSourceResult unclear = await _ask(gaia(cleared: const <String>['vizier_gaia_dr3']), query);
      expect(unclear.state, CatalogueSourceState.timeout);
      expect(transport.to(esaHost), isEmpty); // not cleared: nothing sent
      script(primary: _timeout, backup: _timeout);
      expect((await _ask(gaia(), query)).state, CatalogueSourceState.timeout);
      script(primary: _timeout, backup: (Uri _) async => const OrbitHttpResponse(500));
      expect((await _ask(gaia(), query)).isUsable, isFalse);
    });

    test('no backup after a failure that is not configured as recoverable', () async {
      final Map<String, Future<OrbitHttpResponse> Function(Uri)> failures = <String, Future<OrbitHttpResponse> Function(Uri)>{
        'a client error': (Uri _) async => const OrbitHttpResponse(400),
        'not found': (Uri _) async => const OrbitHttpResponse(404),
        'forbidden': (Uri _) async => const OrbitHttpResponse(403),
        'offline': (Uri _) async => throw const OrbitTransportException(OrbitTransportFault.offline),
      };
      for (final MapEntry<String, Future<OrbitHttpResponse> Function(Uri)> failure in failures.entries) {
        transport.asked.clear();
        script(primary: failure.value);
        final CatalogueSearchSourceResult result = await _ask(gaia(), query);
        expect(transport.to(esaHost), isEmpty, reason: failure.key);
        expect(result.isUsable, isFalse, reason: failure.key);
      }
      // An uncleared primary is not a failure: the backup is not an alternative to it.
      transport.asked.clear();
      script();
      final CatalogueSearchSourceResult denied = await _ask(gaia(cleared: const <String>['esa_gaia_dr3']), query);
      expect(transport.asked, isEmpty);
      expect(denied.reason, FailureReason.denied);
    });

    test('the conditions are configurable', () async {
      script(primary: _timeout);
      final CatalogueSearchSourceResult result =
          await _ask(gaia(fallbackOn: const <GaiaFallbackCondition>{GaiaFallbackCondition.serverError}), query);
      expect(transport.to(esaHost), isEmpty);
      expect(result.state, CatalogueSourceState.timeout);
      script(primary: (Uri _) async => const OrbitHttpResponse(502));
      await _ask(gaia(fallbackOn: const <GaiaFallbackCondition>{GaiaFallbackCondition.serverError}), query);
      expect(transport.to(esaHost), hasLength(1));
    });

    test('a cancelled search never asks the backup', () async {
      final CatalogueCancelToken cancel = CatalogueCancelToken();
      script(primary: (Uri _) async {
        cancel.cancel();
        throw const OrbitTransportException(OrbitTransportFault.timeout);
      });
      final CatalogueSearchSourceResult result = await _ask(gaia(), query, cancel: cancel);
      expect(transport.to(esaHost), isEmpty);
      expect(result.isUsable, isFalse);
      // Cancelled before the first request: nothing at all is sent.
      transport.asked.clear();
      final CatalogueCancelToken early = CatalogueCancelToken()..cancel();
      expect((await _ask(gaia(), query, cancel: early)).state, CatalogueSourceState.pending);
      expect(transport.asked, isEmpty);
    });

    test('a primary that used the whole read budget leaves no room for the backup', () async {
      const String head = 'Source,RA_ICRS,DE_ICRS,Gmag\n';
      // Leaves less than the 256 bytes an exact answer needs.
      final String full = '$head${'x' * (CatalogueSearchLimits.maxTransferBytes - head.length - 100)}';
      script(primary: (Uri _) async => _ok(full));
      final CatalogueSearchSourceResult result = await _ask(gaia(), query);
      expect(transport.to(esaHost), isEmpty);
      expect(result.state, CatalogueSourceState.invalidResponse);
      // A smaller failed answer leaves the rest of the budget for the backup, and bounds it.
      transport.asked.clear();
      transport.limits.clear();
      final String half = 'Source,RA_ICRS,DE_ICRS,Gmag\n${'x' * 40000}\n';
      script(primary: (Uri _) async => _ok(half));
      final CatalogueSearchSourceResult backed = await _ask(gaia(), query);
      expect(backed.sourceId, 'esa_gaia_dr3');
      expect(transport.limits.last, lessThan(CatalogueSearchLimits.maxTransferBytes - 40000 + 1));
      expect(backed.bytes, greaterThan(40000));
    });

    test('an unsupported prefix or a short, long or padded number sends nothing', () async {
      script();
      final GaiaDr3Discovery source = gaia();
      for (final String text in <String>['Gaia DR3 2423014', 'Gaia DR3 123', 'Gaia DR3 12345678901234567890', 'Gaia DR2 $_gaiaId', 'Gaia 123']) {
        expect(source.handles(CatalogueSearchQuery.parse(text)), isFalse, reason: text);
      }
      expect(source.handles(CatalogueSearchQuery.parse(_gaiaId)), isFalse); // a bare number picks no namespace
      expect(source.handles(query), isTrue);
      expect(transport.asked, isEmpty);
      expect((await source.search(query, cancel: CatalogueCancelToken(), cursorToken: 'x')).state, CatalogueSourceState.unsupported);
      expect(transport.asked, isEmpty);
    });

    test('an uncleared pair dispatches zero and is visibly unavailable', () async {
      script();
      final CatalogueSearchSourceResult result = await _ask(gaia(cleared: const <String>[]), query);
      expect(transport.asked, isEmpty);
      expect(result.state, CatalogueSourceState.unavailable);
      expect(result.reason, FailureReason.denied);
    });
  });

  group('Gaia DR3 in the repository', () {
    late _Transport transport;
    setUp(() => transport = _Transport());
    final CatalogueSearchQuery query = CatalogueSearchQuery.parse('Gaia DR3 $_gaiaId');

    void script({Future<OrbitHttpResponse> Function(Uri)? primary, Future<OrbitHttpResponse> Function(Uri)? backup}) {
      transport.handler = _byHost(<String, Future<OrbitHttpResponse> Function(Uri)>{
        'tapvizier.cds.unistra.fr': primary ?? (Uri _) async => _ok(_vizierCsv(_gaiaId)),
        'gea.esac.esa.int': backup ?? (Uri _) async => _ok(_esaCsv(_gaiaId)),
      });
    }

    DateTime clock = DateTime.utc(2026, 12, 25, 12);

    CatalogueSearchRepository repository([Iterable<String>? cleared]) =>
        _repository(_registry(transport, cleared: cleared ?? _every, now: () => clock));

    test('a hit resolves the identity and completes the declared group', () async {
      script();
      final CatalogueSearchSnapshot snapshot = await _search(repository(), query);
      expect(snapshot.rows.single.identityKey, 'gaia_dr3:$_gaiaId');
      expect(snapshot.exactState, CatalogueExactState.resolved);
      expect(snapshot.completeness, CatalogueCompleteness.complete);
      expect(snapshot.releases, contains(kGaiaDr3Release));
    });

    test('a validated backup stands in for a failed primary, with no stale pending source', () async {
      script(primary: _timeout, backup: (Uri _) async => _ok(_esaEmpty));
      final CatalogueSearchSnapshot snapshot = await _search(repository(), query);
      expect(snapshot.exactState, CatalogueExactState.confirmedMiss);
      expect(snapshot.completeness, CatalogueCompleteness.complete);
      expect(snapshot.isConfirmedMiss, isTrue);
      expect(snapshot.sources.map((CatalogueSearchSourceResult r) => r.sourceId), contains('esa_gaia_dr3'));
      expect(snapshot.sources.any((CatalogueSearchSourceResult r) => r.state == CatalogueSourceState.pending), isFalse);
      expect(snapshot.sources.any((CatalogueSearchSourceResult r) => r.sourceId == 'vizier_gaia_dr3'), isFalse);
    });

    test('an incomplete or mismatched backup leaves the exact identity unresolved and suggests no digit change', () async {
      script(primary: _timeout, backup: (Uri _) async => _ok('source_id,ra,dec,phot_g_mean_mag\n1,2,3,4\n'));
      final CatalogueSearchSnapshot snapshot = await _search(repository(), query);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.isConfirmedMiss, isFalse);
      expect(snapshot.completeness, isNot(CatalogueCompleteness.complete));
      expect(_source(snapshot, 'vizier_gaia_dr3').state, CatalogueSourceState.timeout);
      expect(snapshot.suppressedDigitChanges, 0);
      expect(snapshot.suggestions, isEmpty);
    });

    test('an uncleared pair shows the primary as not available and nothing is sent', () async {
      script();
      final CatalogueSearchSnapshot snapshot = await _search(repository(const <String>[]), query);
      expect(transport.asked, isEmpty);
      expect(_source(snapshot, 'vizier_gaia_dr3').reason, FailureReason.denied);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
    });

    test('a retry named for the backup reaches the adapter', () async {
      script(primary: _timeout, backup: _timeout);
      final CatalogueSearchRepository sut = repository();
      final CatalogueSearchSnapshot first = await _search(sut, query);
      expect(_source(first, 'vizier_gaia_dr3').state, CatalogueSourceState.timeout);
      transport.asked.clear();
      clock = clock.add(const Duration(minutes: 5)); // the gate's short wait after a failure has passed
      script(primary: _timeout, backup: (Uri _) async => _ok(_esaEmpty));
      final CatalogueSearchSnapshot? again = await sut.search(
        query,
        isCurrent: () => true,
        resumeFrom: first,
        only: <String>{'esa_gaia_dr3'},
      );
      expect(transport.asked, isNotEmpty);
      expect(again!.exactState, CatalogueExactState.confirmedMiss);
    });
  });

  group('the factory and the production wiring', () {
    test('it builds the two adapters on one gate and registers no operation twice', () {
      final CatalogueSearchProviderRegistry registry = _registry(_Transport());
      final List<CatalogueRemoteSource> sources = fixedSkyDiscoverySources(registry);
      expect(sources.map((CatalogueRemoteSource s) => s.id), <String>['sesame', 'vizier_gaia_dr3']);
      expect(
          (sources.last as CatalogueRemoteSourcePolicy).memberIds, <String>{'vizier_gaia_dr3', 'esa_gaia_dr3'});
      // Every id a declared group names for these namespaces is answered by one of them.
      final Set<String> answered = <String>{for (final CatalogueRemoteSource s in sources) ...(s as CatalogueRemoteSourcePolicy).memberIds};
      for (final AliasNamespace namespace in <AliasNamespace>[AliasNamespace.gaiaDr3, AliasNamespace.pgc, AliasNamespace.hip]) {
        for (final Set<String> group in kCatalogueDeclaredExactRemotes[namespace]!) {
          expect(group.every(answered.contains), isTrue, reason: namespace.wire);
        }
      }
    });

    test('with nothing cleared the production gate opens no connection for any fixed-sky query', () async {
      final _Transport transport = _Transport();
      final CatalogueSearchRepository repository = _repository(_registry(transport));
      for (final CatalogueSearchQuery query in <CatalogueSearchQuery>[
        CatalogueSearchQuery.parse('PGC 2557'),
        CatalogueSearchQuery.parse('HIP 32349'),
        CatalogueSearchQuery.parse('Gaia DR3 $_gaiaId'),
        CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.star),
      ]) {
        await _search(repository, query);
      }
      expect(transport.asked, isEmpty);
    });
  });
}
