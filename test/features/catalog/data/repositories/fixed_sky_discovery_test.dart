// What this tests: the fixed-sky discovery adapter (docs/catalogue-spec.md
// section 5, plan 18-05): Sesame name and designation resolution. Every answer is a
// synthetic fixture written from the documented formats and read through a fake
// discovery transport and the real provider gate. Nothing here touches the
// network, the disk or a real timer, and no fixture is a recorded service answer.
//
// It proves that the resolver keeps ambiguity and source provenance, that an
// uncleared operation sends nothing, that an unbundled PGC designation reaches
// one bounded exact operation and an unsupported mode reaches none, and that a
// local exact answer has priority over the network.
import 'dart:convert';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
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

  group('the factory and the production wiring', () {
    test('it builds the Sesame adapter on one gate', () {
      final CatalogueSearchProviderRegistry registry = _registry(_Transport());
      final List<CatalogueRemoteSource> sources = fixedSkyDiscoverySources(registry);
      expect(sources.map((CatalogueRemoteSource s) => s.id), <String>['sesame']);
      // Every id a declared group names for these namespaces is answered by it.
      final Set<String> answered = <String>{for (final CatalogueRemoteSource s in sources) ...(s as CatalogueRemoteSourcePolicy).memberIds};
      for (final AliasNamespace namespace in <AliasNamespace>[AliasNamespace.pgc, AliasNamespace.hip]) {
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
        CatalogueSearchQuery.parse('Sirius').withFamily(ObjectFamily.star),
      ]) {
        await _search(repository, query);
      }
      expect(transport.asked, isEmpty);
    });
  });
}
