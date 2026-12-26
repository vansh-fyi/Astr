// What this tests: the Objects search repository, over fake bounded readers and
// fake services (no network, no disk). It covers exact, prefix and typo ordering,
// merge by stable identity, cursor replay, release change, bounded work per edit,
// and the gate that lets a digit-changed suggestion appear only after every
// required source confirmed the exact miss (docs/catalogue-spec.md section 5).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart' show FailureReason, Provenance;
import 'package:astr/features/catalog/data/artifacts/catalogue_release_reader.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../domain/identity/identity_fixtures.dart';

const String _galaxy = '35K179RH9EJ13'; // andromeda-galaxy in the ledger
const String _constellation = '04QG3MSP2MG2J'; // andromeda in the ledger
const String _eagleOne = '1FXT0000EAG01';
const String _eagleTwo = '1FXT0000EAG02';
const String _nearStar = '1FXT0000STAR1';

const Provenance _provenance = Provenance(provider: 'fake', schemaVersion: 1, release: 'rel-1');

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

CatalogueAliasEntry _alias(String ns, String key, String id, [String? text]) =>
    CatalogueAliasEntry(namespace: ns, key: key, id: id, text: text ?? key);

/// A bounded alias index in memory. It counts every read, so a test can prove
/// that an edit did none.
final class _FakeIndex implements CatalogueAliasIndex {
  _FakeIndex({
    this.releaseId = 'rel-1',
    this.complete = true,
    List<CatalogueAliasEntry> aliases = const <CatalogueAliasEntry>[],
    Map<String, (String, String)> identities = const <String, (String, String)>{},
  })  : aliases = <CatalogueAliasEntry>[...aliases]..sort((CatalogueAliasEntry a, CatalogueAliasEntry b) {
          final int byNs = a.namespace.compareTo(b.namespace);
          if (byNs != 0) return byNs;
          final int byKey = a.key.compareTo(b.key);
          return byKey != 0 ? byKey : a.id.compareTo(b.id);
        }),
        _identities = identities;

  @override
  final String releaseId;
  @override
  final bool complete;
  final List<CatalogueAliasEntry> aliases;
  final Map<String, (String, String)> _identities;
  int reads = 0;
  int exactProbes = 0;
  Exception? failWith;

  @override
  String get normaliserVersion => 'alias-1';

  @override
  int get blockReads => reads;

  @override
  Future<CatalogueAliasPage> findAliases(String namespace, String key, {CatalogueCursor? cursor, int limit = 50}) async {
    reads++;
    exactProbes++;
    if (failWith != null) throw failWith!;
    final List<CatalogueAliasEntry> rows = <CatalogueAliasEntry>[
      for (final CatalogueAliasEntry a in aliases)
        if (a.namespace == namespace && a.key == key) a,
    ];
    return CatalogueAliasPage(
        entries: rows.take(limit).toList(), nextCursor: null, truncated: rows.length > limit, bytesRead: 100);
  }

  @override
  Future<CatalogueAliasPage> findAliasPrefix(String namespace, String keyPrefix, {CatalogueCursor? cursor, int limit = 50}) async {
    reads++;
    if (failWith != null) throw failWith!;
    final List<CatalogueAliasEntry> rows = <CatalogueAliasEntry>[
      for (final CatalogueAliasEntry a in aliases)
        if (a.namespace == namespace && a.key.startsWith(keyPrefix)) a,
    ]..sort((CatalogueAliasEntry a, CatalogueAliasEntry b) {
        final int byKey = a.key.compareTo(b.key);
        return byKey != 0 ? byKey : a.id.compareTo(b.id);
      });
    // Exact key first, as a sorted index returns it.
    final int start = cursor?.rowIndex ?? 0;
    final List<CatalogueAliasEntry> page = rows.skip(start).take(limit).toList();
    final bool more = start + page.length < rows.length;
    return CatalogueAliasPage(
      entries: page,
      nextCursor: more
          ? CatalogueCursor(
              releaseId: releaseId,
              normaliserVersion: normaliserVersion,
              namespace: namespace,
              key: keyPrefix,
              blockIndex: 0,
              rowIndex: start + page.length)
          : null,
      truncated: more,
      bytesRead: 100,
    );
  }

  @override
  Future<CatalogueIdentityRecord?> readIdentity(String id) async {
    reads++;
    final (String, String)? known = _identities[id];
    if (known == null) return null;
    return CatalogueIdentityRecord(
        id: id, family: known.$2, name: known.$1, recordVersion: 1, aliases: const <CatalogueAliasRef>[], pack: null, detail: null);
  }
}

_FakeIndex _index({String release = 'rel-1', bool complete = true, List<CatalogueAliasEntry> extra = const <CatalogueAliasEntry>[]}) =>
    _FakeIndex(
      releaseId: release,
      complete: complete,
      aliases: <CatalogueAliasEntry>[
        _alias('name', 'andromeda galaxy', _galaxy, 'Andromeda Galaxy'),
        _alias('name', 'andromeda', _constellation, 'Andromeda'),
        _alias('name', 'eagle nebula', _eagleOne, 'Eagle Nebula'),
        _alias('name', 'eagle nebula', _eagleTwo, 'Eagle Nebula'),
        _alias('name', 'eagle owl', '1FXT0000EAG03', 'Eagle Owl'),
        _alias('name', 'eagle ray', '1FXT0000EAG04', 'Eagle Ray'),
        _alias('name', 'eagle star', '1FXT0000EAG05', 'Eagle Star'),
        _alias('messier', 'M31', _galaxy, 'M31'),
        _alias('ngc', 'NGC224', _galaxy, 'NGC 224'),
        _alias('hip', '99998', _nearStar, 'HIP 99998'),
        ...extra,
      ],
      identities: <String, (String, String)>{
        _galaxy: ('Andromeda Galaxy', 'deepSky'),
        _constellation: ('Andromeda', 'constellation'),
        _eagleOne: ('Eagle Nebula', 'deepSky'),
        _eagleTwo: ('Eagle Nebula', 'deepSky'),
        '1FXT0000EAG03': ('Eagle Owl', 'star'),
        '1FXT0000EAG04': ('Eagle Ray', 'star'),
        '1FXT0000EAG05': ('Eagle Star', 'star'),
        _nearStar: ('Near Star', 'star'),
        for (final CatalogueAliasEntry e in extra) e.id: (e.text, 'star'),
      },
    );

/// An [ICatalogLookup] that answers as scripted and counts its calls.
final class _Lookup implements ICatalogLookup {
  _Lookup([CatalogLookup Function(NamespacedAlias alias)? onAlias]) : _onAlias = onAlias;

  final CatalogLookup Function(NamespacedAlias alias)? _onAlias;
  final List<NamespacedAlias> aliases = <NamespacedAlias>[];
  final List<ObjectId> ids = <ObjectId>[];

  static CatalogNotFound completeMiss([String release = 'rel-1']) =>
      CatalogNotFound(CoverageScope(sourceReleases: <String>{release}, mode: QueryMode.exact, complete: true));

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    ids.add(id);
    return completeMiss();
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    aliases.add(alias);
    return _onAlias?.call(alias) ?? completeMiss();
  }
}

CatalogResolved _resolved(String id, String name) =>
    CatalogResolved(object: tObject(id: id, displayName: name), provenance: _provenance);

/// A scripted remote source. Its answer is a [Completer], so a test decides when it arrives.
final class _Remote extends CatalogueRemoteSource {
  _Remote(this.id, {this.answer, this.bytes = 0, this.throws = false});

  @override
  final String id;
  final Completer<CatalogueSearchSourceResult>? answer;
  final int bytes;
  final bool throws;
  int calls = 0;

  /// The cancel token each call received, in order.
  final List<CatalogueCancelToken> tokens = <CatalogueCancelToken>[];

  @override
  bool handles(CatalogueSearchQuery query) => true;

  @override
  Future<CatalogueSearchSourceResult> search(CatalogueSearchQuery query, {required CatalogueCancelToken cancel, String? cursorToken}) {
    calls++;
    tokens.add(cancel);
    if (throws) return Future<CatalogueSearchSourceResult>.error(StateError('malformed'));
    return answer?.future ??
        Future<CatalogueSearchSourceResult>.value(CatalogueSearchSourceResult(
            sourceId: id, state: CatalogueSourceState.noMatch, mode: query.mode, queryKey: query.aliasKey, namespace: query.namespace, bytes: bytes));
  }
}

CatalogueSearchSourceResult _remoteMiss(CatalogueSearchQuery query, {String id = 'sesame', bool complete = true, bool truncated = false, String? release = 'sesame-1'}) =>
    CatalogueSearchSourceResult(
        sourceId: id,
        state: CatalogueSourceState.noMatch,
        mode: QueryMode.exact,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        release: release,
        complete: complete,
        truncated: truncated);

final class _Setup {
  _Setup({
    _FakeIndex? index,
    _Lookup? lookup,
    this.remotes = const <CatalogueRemoteSource>[],
    int rowCap = 50,
    Duration remoteTimeout = const Duration(seconds: 5),
    CatalogueIdentityCanonicaliser? canonicalise,
  })  : index = index ?? _index(),
        lookup = lookup ?? _Lookup() {
    current = this.index;
    installed = InstalledLocalSource(
      access: <T>(Future<T?> Function(CatalogueAliasIndex index) body) async => hasInstall ? body(current) : null,
      rowCap: rowCap,
    );
    final CatalogueSearch popular = CatalogueSearch.ready(popular: <CelestialObject>[
      const CelestialObject(id: 'andromeda-galaxy', name: 'Andromeda Galaxy', type: CelestialType.galaxy, iconPath: '', magnitude: 3.4),
      const CelestialObject(id: 'andromeda', name: 'Andromeda', type: CelestialType.constellation, iconPath: ''),
      const CelestialObject(id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46),
    ]);
    repository = CatalogueSearchRepository(
      locals: <CatalogueLocalSource>[PopularLocalSource(popular), ExactLookupSource(this.lookup), installed],
      remotes: remotes,
      legacySlugs: const <String>{'andromeda-galaxy'},
      canonicalise: canonicalise ?? catalogueCanonicaliser(),
      remoteTimeout: remoteTimeout,
    );
  }

  final _FakeIndex index;
  final _Lookup lookup;
  final List<CatalogueRemoteSource> remotes;
  late _FakeIndex current;
  bool hasInstall = true;
  late final InstalledLocalSource installed;
  late final CatalogueSearchRepository repository;

  Future<CatalogueSearchSnapshot> run(String text, {String? cursorToken, bool Function()? isCurrent}) async {
    final CatalogueSearchSnapshot? snapshot =
        await repository.search(repository.parse(text), cursorToken: cursorToken, isCurrent: isCurrent ?? () => true);
    return snapshot!;
  }

  List<String> names(CatalogueSearchSnapshot s) => <String>[for (final CatalogueSearchRow r in s.rows) r.displayName];
}

void main() {
  group('the search answers each edit at once', () {
    test('a keystroke is synchronous, shows Popular rows and reads no disk while the rest is pending', () {
      final _Setup s = _Setup();
      final CatalogueSearchSnapshot snapshot = s.repository.project(s.repository.parse('andromeda'));
      // Local results never load: rows are there in the same frame, with no spinner state to wait on.
      expect(s.names(snapshot), <String>['Andromeda', 'Andromeda Galaxy']);
      expect(snapshot.completeness, CatalogueCompleteness.pending, reason: 'unopened index data is incomplete');
      expect(s.index.reads, 0);
      expect(s.installed.openRelease, isNull);
    });

    test('further edits read nothing: they filter a range already read for the same release', () async {
      final _Setup s = _Setup();
      await s.run('eag');
      final int reads = s.index.reads;
      expect(reads, greaterThan(0));
      for (final String typed in <String>['eagl', 'eagle', 'eagle ', 'eagle n', 'eagle nebula']) {
        final CatalogueSearchSnapshot snap = s.repository.project(s.repository.parse(typed));
        expect(s.index.reads, reads, reason: '"$typed" must not touch the index');
        expect(snap.rows.every((CatalogueSearchRow r) => r.displayName.toLowerCase().startsWith(typed.trim().isEmpty ? '' : typed.trim().split(' ').first)),
            isTrue);
      }
      expect(s.names(s.repository.project(s.repository.parse('eagle nebula'))), <String>['Eagle Nebula', 'Eagle Nebula']);
      expect(s.names(s.repository.project(s.repository.parse('eagle o'))), <String>['Eagle Owl']);
    });

    test('a release change drops every cached range and the old rows are never shown for the new release', () async {
      final _Setup s = _Setup();
      await s.run('eag');
      expect(s.installed.cachedRangeCount, greaterThan(0));
      s.current = _index(release: 'rel-2');
      await s.installed.warm();
      expect(s.installed.openRelease, 'rel-2');
      expect(s.installed.cachedRangeCount, 0);
      final CatalogueSearchSnapshot snap = s.repository.project(s.repository.parse('eagle'));
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'installed').state, CatalogueSourceState.pending);
    });
  });

  group('ranking, merging and ambiguity', () {
    test('exact comes before prefix, and a shared object is one row from every source that named it', () async {
      final _Setup s = _Setup();
      final CatalogueSearchSnapshot snap = await s.run('andromeda');
      expect(s.names(snap), <String>['Andromeda', 'Andromeda Galaxy']);
      expect(snap.rows.first.kind, CatalogueMatchKind.exact);
      expect(snap.rows.last.kind, CatalogueMatchKind.prefix);
      expect(snap.rows.first.sourceIds, <String>['installed', 'popular'], reason: 'one row, two sources');
    });

    test('an alias and a designation of one object are one row (M31 and NGC 224)', () async {
      final _Setup m31 = _Setup(lookup: _Lookup((_) => _resolved(_galaxy, 'Andromeda Galaxy')));
      for (final String text in <String>['m31', 'NGC 224']) {
        final CatalogueSearchSnapshot snap = await m31.run(text);
        expect(snap.rows.length, 1, reason: text);
        expect(snap.rows.single.identityKey, _galaxy, reason: text);
        expect(snap.exactState, CatalogueExactState.resolved, reason: text);
      }
      expect((await m31.run('m31')).rows.single.sourceIds, <String>['exact_lookup', 'installed', 'popular']);
    });

    test('two objects with one name stay two rows, never merged by name or position', () async {
      final _Setup s = _Setup();
      final CatalogueSearchSnapshot snap = await s.run('eagle nebula');
      expect(snap.rows.map((CatalogueSearchRow r) => r.identityKey).toSet(), <String>{_eagleOne, _eagleTwo});
      expect(s.names(snap), <String>['Eagle Nebula', 'Eagle Nebula']);
    });

    test('an ambiguous exact answer keeps every candidate and picks none', () async {
      final _Setup s = _Setup(lookup: _Lookup((NamespacedAlias alias) {
        return CatalogAmbiguous(
          reason: AmbiguityReason.aliasCollision,
          candidates: <CatalogCandidate>[
            CatalogCandidate(id: ObjectId.parse(_eagleOne), displayName: 'Eagle Nebula', family: ObjectFamily.deepSky),
            CatalogCandidate(id: ObjectId.parse(_eagleTwo), displayName: 'Eagle Nebula', family: ObjectFamily.deepSky),
          ],
        );
      }));
      final CatalogueSearchSnapshot snap = await s.run('NGC 6611');
      expect(snap.rows.map((CatalogueSearchRow r) => r.identityKey).toSet(), <String>{_eagleOne, _eagleTwo});
      expect(snap.exactState, CatalogueExactState.resolved);
    });

    test('a redirect and a legacy seed key reach one canonical row', () async {
      final CatalogueIdentityCanonicaliser canonical = catalogueCanonicaliser(
        redirects: IdentityRedirectResolver(_Merged(<ObjectId, ObjectId>{ObjectId.parse(_eagleTwo): ObjectId.parse(_eagleOne)})),
      );
      expect(canonical(_eagleTwo), _eagleOne);
      expect(canonical('andromeda-galaxy'), _galaxy, reason: 'a legacy seed key binds to its canonical id');
      expect(canonical('1FXT0000EAG09'), '1FXT0000EAG09');
      expect(canonical('not-bound'), 'not-bound');
    });

    test('a spelling candidate is a labelled suggestion, never a row, and only while no exact identity is known', () async {
      final _Setup s = _Setup();
      final CatalogueSearchSnapshot typo = await s.run('andromda');
      expect(typo.rows, isEmpty);
      expect(typo.suggestions.map((CatalogueSearchSuggestion x) => x.row.displayName).toSet(), <String>{'Andromeda', 'Andromeda Galaxy'});
      expect(typo.suggestions.every((CatalogueSearchSuggestion x) => !x.digitChange && !x.opensAutomatically), isTrue);
      expect(typo.query.input, 'andromda', reason: 'the typed text is never rewritten');

      final CatalogueSearchSnapshot exact = await s.run('andromeda');
      expect(exact.suggestions, isEmpty, reason: 'an exact identity suppresses every suggestion');
    });
  });

  group('cursors and the page ceiling', () {
    test('a page is truncated, resumes from its cursor, and the cursor is refused anywhere else', () async {
      final _Setup s = _Setup(rowCap: 2);
      final CatalogueSearchSnapshot first = await s.run('eagle');
      expect(first.rows.length, 2);
      expect(first.truncated, isTrue);
      expect(first.completeness, CatalogueCompleteness.partial);
      final CatalogueSearchCursor cursor = first.nextCursor!;
      expect(cursor.sourceId, 'installed');

      final CatalogueSearchSnapshot second = await s.run('eagle', cursorToken: cursor.toToken());
      expect(<String>{...first.rows.map((CatalogueSearchRow r) => r.identityKey)}.intersection(<String>{...second.rows.map((CatalogueSearchRow r) => r.identityKey)}), isEmpty);

      Future<CatalogueSearchCursorReason> refusedFor(Future<Object?> run) async {
        try {
          await run;
        } on CatalogueSearchCursorException catch (e) {
          return e.reason;
        }
        fail('a cursor was accepted for a scope it was not issued for');
      }

      // Another query, another mode, another release and another page size all refuse the token.
      expect(await refusedFor(s.run('eagl', cursorToken: cursor.toToken())), CatalogueSearchCursorReason.wrongQuery);
      expect(await refusedFor(s.run('NGC 224', cursorToken: cursor.toToken())), CatalogueSearchCursorReason.wrongMode);
      s.current = _index(release: 'rel-2');
      expect(await refusedFor(s.run('eagle', cursorToken: cursor.toToken())), CatalogueSearchCursorReason.wrongRelease);
      expect(await refusedFor(s.run('eagle', cursorToken: 'not-a-cursor')), CatalogueSearchCursorReason.malformed);
    });

    test('a search shows at most 50 rows in total', () async {
      final _Setup s = _Setup(
        index: _index(extra: <CatalogueAliasEntry>[
          for (int i = 0; i < 80; i++) _alias('name', 'zeta ${i.toString().padLeft(2, '0')}', '1FXT0000Z${i.toString().padLeft(4, '0')}', 'Zeta $i'),
        ]),
      );
      final CatalogueSearchSnapshot snap = await s.run('zeta');
      expect(snap.rows.length, lessThanOrEqualTo(50));
      expect(snap.truncated, isTrue);
      expect(snap.isConfirmedMiss, isFalse);
    });

    test('the network transfer stops at 100 KB across sources and says so', () async {
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[_Remote('sesame', bytes: 70 * 1024), _Remote('other', bytes: 70 * 1024)]);
      final CatalogueSearchSnapshot snap = await s.run('HIP 99999');
      expect(snap.transferredBytes, 70 * 1024);
      expect(snap.droppedSourceIds, <String>['other']);
      expect(snap.truncated, isTrue);
    });
  });

  group('providers are reached only by an explicit designation or a chosen family', () {
    test('a bare number and a name send nothing; a chosen family sends one request', () async {
      final _Remote remote = _Remote('jpl_sbdb');
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[remote]);
      await s.run('25544');
      await s.run('panstarrs');
      expect(remote.calls, 0);
      final CatalogueSearchQuery chosen = s.repository.parse('panstarrs').withFamily(ObjectFamily.smallBody);
      await s.repository.search(chosen, isCurrent: () => true);
      expect(remote.calls, 1);
      await s.repository.search(s.repository.parse('25544').choose(AliasNamespace.norad)!, isCurrent: () => true);
      expect(remote.calls, 2, reason: 'an explicit namespace choice routes the number');
    });

    test('a canonical ID and a legacy key are answered by the exact lookup alone', () async {
      final _Remote remote = _Remote('jpl_sbdb');
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[remote]);
      await s.run(_galaxy);
      await s.run('andromeda-galaxy');
      expect(remote.calls, 0);
      expect(s.lookup.ids.map((ObjectId id) => id.value), <String>[_galaxy, _galaxy], reason: 'the legacy key resolves through the ledger');
    });

    test('a superseded query is dropped, however late its answer arrives', () async {
      final Completer<CatalogueSearchSourceResult> gate = Completer<CatalogueSearchSourceResult>();
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[_Remote('sesame', answer: gate)]);
      bool current = true;
      final List<CatalogueSearchSnapshot> seen = <CatalogueSearchSnapshot>[];
      final Future<CatalogueSearchSnapshot?> run = s.repository.search(
        s.repository.parse('HIP 99999'),
        isCurrent: () => current,
        onUpdate: seen.add,
      );
      await Future<void>.delayed(Duration.zero);
      final int before = seen.length;
      current = false;
      gate.complete(_remoteMiss(s.repository.parse('HIP 99999')));
      expect(await run, isNull);
      expect(seen.length, before, reason: 'no update is published after the query was superseded');
    });
  });

  group('a digit-changed suggestion needs a confirmed scoped exact miss', () {
    const String text = 'HIP 99999';

    test('while no adapter can be asked, the exact identity stays unresolved and no digit variant is probed', () async {
      final _Setup s = _Setup();
      final CatalogueSearchSnapshot snap = await s.run(text);
      expect(snap.exactState, CatalogueExactState.unresolved);
      expect(snap.suggestions, isEmpty);
      expect(s.index.exactProbes, 0, reason: 'probing waits for the gate');
      final CatalogueSearchSourceResult sesame = snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'sesame');
      expect(sesame.state, CatalogueSourceState.unsupported);
      expect(sesame.reason, FailureReason.unsupportedRequest);
      expect(snap.isConfirmedMiss, isFalse);
    });

    test('pending, timeout, offline, truncated and unnamed answers all keep it unresolved', () async {
      final CatalogueSearchQuery query = CatalogueSearchQuery.parse(text);
      final Map<String, CatalogueSearchSourceResult> answers = <String, CatalogueSearchSourceResult>{
        'timeout': CatalogueSearchSourceResult(
            sourceId: 'sesame', state: CatalogueSourceState.timeout, mode: QueryMode.exact, queryKey: query.aliasKey, reason: FailureReason.timeout),
        'offline': CatalogueSearchSourceResult(
            sourceId: 'sesame', state: CatalogueSourceState.unavailable, mode: QueryMode.exact, queryKey: query.aliasKey, reason: FailureReason.offline),
        'truncated': _remoteMiss(query, truncated: true),
        'no release': _remoteMiss(query, release: null),
        'incomplete': _remoteMiss(query, complete: false),
      };
      for (final MapEntry<String, CatalogueSearchSourceResult> e in answers.entries) {
        final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[_Remote('sesame', answer: Completer<CatalogueSearchSourceResult>()..complete(e.value))]);
        final CatalogueSearchSnapshot snap = await s.run(text);
        expect(snap.exactState, CatalogueExactState.unresolved, reason: e.key);
        expect(snap.suggestions, isEmpty, reason: e.key);
        expect(s.index.exactProbes, 0, reason: e.key);
      }
      // A service that never answers times out; nothing is a miss.
      final _Setup hung = _Setup(
        remotes: <CatalogueRemoteSource>[_Remote('sesame', answer: Completer<CatalogueSearchSourceResult>())],
        remoteTimeout: const Duration(milliseconds: 20),
      );
      final CatalogueSearchSnapshot snap = await hung.run(text);
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'sesame').state, CatalogueSourceState.timeout);
      expect(snap.exactState, CatalogueExactState.unresolved);
      expect(snap.suggestions, isEmpty);
    });

    test('a complete local scope cannot override a remote source that has not answered', () async {
      final Completer<CatalogueSearchSourceResult> gate = Completer<CatalogueSearchSourceResult>();
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[_Remote('sesame', answer: gate)]);
      final List<CatalogueSearchSnapshot> seen = <CatalogueSearchSnapshot>[];
      final Future<CatalogueSearchSnapshot?> run =
          s.repository.search(s.repository.parse(text), isCurrent: () => true, onUpdate: seen.add);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final CatalogueSearchSnapshot waiting = seen.last;
      expect(waiting.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'exact_lookup').state, CatalogueSourceState.noMatch);
      expect(waiting.exactState, CatalogueExactState.unresolved);
      expect(waiting.completeness, CatalogueCompleteness.pending);
      expect(waiting.suggestions, isEmpty);
      gate.complete(_remoteMiss(s.repository.parse(text)));
      final CatalogueSearchSnapshot done = (await run)!;
      expect(done.exactState, CatalogueExactState.confirmedMiss);
    });

    test('only a validated complete scoped miss from every required source reveals a labelled tap-only suggestion', () async {
      final _Setup s = _Setup(
        remotes: <CatalogueRemoteSource>[
          _Remote('sesame', answer: Completer<CatalogueSearchSourceResult>()..complete(_remoteMiss(CatalogueSearchQuery.parse(text)))),
        ],
      );
      final CatalogueSearchSnapshot snap = await s.run(text);
      expect(snap.exactState, CatalogueExactState.confirmedMiss);
      expect(snap.rows, isEmpty);
      final CatalogueSearchSuggestion suggestion = snap.suggestions.single;
      expect(suggestion.digitChange, isTrue);
      expect(suggestion.row.displayName, 'Near Star');
      expect(suggestion.opensAutomatically, isFalse);
      expect(snap.query.input, text);
      expect(s.index.exactProbes, lessThanOrEqualTo(CatalogueSearchLimits.digitVariantProbeCap));
      expect(snap.isConfirmedMiss, isTrue, reason: 'the typed designation is confirmed absent; the suggestion is a separate labelled row');
    });

    test('a late remote hit makes the exact identity resolved and removes every suggestion', () async {
      final Completer<CatalogueSearchSourceResult> gate = Completer<CatalogueSearchSourceResult>();
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[_Remote('sesame', answer: gate)]);
      final CatalogueSearchQuery query = s.repository.parse(text);
      final Future<CatalogueSearchSnapshot?> run = s.repository.search(query, isCurrent: () => true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      gate.complete(CatalogueSearchSourceResult(
        sourceId: 'sesame',
        state: CatalogueSourceState.match,
        mode: QueryMode.exact,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        release: 'sesame-1',
        complete: true,
        candidates: const <CatalogueSearchCandidate>[
          CatalogueSearchCandidate(
              identityKey: 'hip:99999', displayName: 'HIP 99999', family: ObjectFamily.star, kind: CatalogueMatchKind.exact, sourceId: 'sesame'),
        ],
      ));
      final CatalogueSearchSnapshot done = (await run)!;
      expect(done.exactState, CatalogueExactState.resolved);
      expect(done.rows.single.displayName, 'HIP 99999');
      expect(done.suggestions, isEmpty);
    });

    test('a fallback in the same group stands in for a failed primary', () async {
      final CatalogueSearchQuery query = CatalogueSearchQuery.parse('Gaia DR3 4295806720');
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[
        _Remote('vizier_gaia_dr3',
            answer: Completer<CatalogueSearchSourceResult>()
              ..complete(CatalogueSearchSourceResult(
                  sourceId: 'vizier_gaia_dr3', state: CatalogueSourceState.timeout, mode: QueryMode.exact, queryKey: query.aliasKey, reason: FailureReason.timeout))),
        _Remote('esa_gaia_dr3',
            answer: Completer<CatalogueSearchSourceResult>()..complete(_remoteMiss(query, id: 'esa_gaia_dr3', release: 'gaia-dr3'))),
      ]);
      final CatalogueSearchSnapshot snap = await s.run('Gaia DR3 4295806720');
      expect(snap.exactState, CatalogueExactState.confirmedMiss);
    });
  });

  group('a source the repository gave up on is cancelled (WR-01)', () {
    const String text = 'HIP 99999';

    test('a timed-out source gets its token cancelled and its sibling keeps a live one', () async {
      final _Remote hung = _Remote('sesame', answer: Completer<CatalogueSearchSourceResult>());
      final _Remote quick = _Remote('other');
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[hung, quick], remoteTimeout: const Duration(milliseconds: 20));
      final CatalogueSearchSnapshot snap = await s.run(text);
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'sesame').state, CatalogueSourceState.timeout);
      expect(hung.tokens.single.isCancelled, isTrue);
      expect(quick.tokens.single.isCancelled, isFalse);
    });

    test('a source that answers in time is never cancelled', () async {
      final _Remote quick = _Remote('sesame');
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[quick], remoteTimeout: const Duration(milliseconds: 20));
      await s.run(text);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(quick.tokens.single.isCancelled, isFalse);
    });

    test("cancelling the search's own token cancels every call's token", () async {
      final _Remote a = _Remote('sesame', answer: Completer<CatalogueSearchSourceResult>());
      final _Remote b = _Remote('other', answer: Completer<CatalogueSearchSourceResult>());
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[a, b]);
      final CatalogueCancelToken search = CatalogueCancelToken();
      final Future<CatalogueSearchSnapshot?> run = s.repository.search(s.repository.parse(text), isCurrent: () => true, cancel: search);
      await pumpEventQueue();
      expect(a.tokens.single.isCancelled, isFalse);
      expect(b.tokens.single.isCancelled, isFalse);
      search.cancel();
      expect(a.tokens.single.isCancelled, isTrue);
      expect(b.tokens.single.isCancelled, isTrue);
      expect(await run, isNull);
    });

    test('a source that throws is read as an invalid response and its token is cancelled', () async {
      final _Remote broken = _Remote('sesame', throws: true);
      final _Setup s = _Setup(remotes: <CatalogueRemoteSource>[broken]);
      final CatalogueSearchSnapshot snap = await s.run(text);
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'sesame').state, CatalogueSourceState.invalidResponse);
      expect(broken.tokens.single.isCancelled, isTrue);
    });
  });

  group('exact identity is delegated to the installed-first lookup', () {
    test('its four answers become source states, and an outage is never a miss', () async {
      Future<CatalogueSearchSourceResult> via(CatalogLookup answer) async {
        final _Setup s = _Setup(lookup: _Lookup((_) => answer));
        final CatalogueSearchSnapshot snap = await s.run('NGC 224');
        return snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'exact_lookup');
      }

      expect((await via(_resolved(_galaxy, 'Andromeda Galaxy'))).state, CatalogueSourceState.match);
      final CatalogueSearchSourceResult miss = await via(_Lookup.completeMiss('rel-9'));
      expect((miss.state, miss.complete, miss.release), (CatalogueSourceState.noMatch, true, 'rel-9'));
      final CatalogueSearchSourceResult seedSilence = await via(CatalogNotFound(CoverageScope(sourceReleases: const <String>{'bundled-seed'}, mode: QueryMode.exact, complete: false)));
      expect(seedSilence.complete, isFalse, reason: 'the bundled seed is never proof of absence');
      expect((await via(const CatalogUnavailable(FailureReason.timeout))).state, CatalogueSourceState.timeout);
      expect((await via(const CatalogUnavailable(FailureReason.rateLimited))).state, CatalogueSourceState.rateLimited);
      expect((await via(const CatalogUnavailable(FailureReason.offline))).state, CatalogueSourceState.unavailable);
      expect((await via(const CatalogUnavailable(FailureReason.malformedResponse))).state, CatalogueSourceState.invalidResponse);
      expect((await via(const CatalogUnavailable(FailureReason.malformedResponse))).isConfirmedMissFor(CatalogueSearchQuery.parse('NGC 224')), isFalse);
    });

    test('a lookup that throws is a malformed answer, never a miss', () async {
      final _Setup s = _Setup(lookup: _Lookup((_) => throw StateError('boom')));
      final CatalogueSearchSnapshot snap = await s.run('NGC 7000');
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'exact_lookup').state, CatalogueSourceState.invalidResponse);
      expect(snap.exactState, CatalogueExactState.unresolved);
    });

    test('the alias is asked in its own namespace with the validated designation', () async {
      final _Setup s = _Setup();
      await s.run('ngc 0224');
      expect(s.lookup.aliases.single.namespace, AliasNamespace.ngc);
      expect(s.lookup.aliases.single.key, 'NGC224');
      expect(s.lookup.aliases.single.text, 'NGC 224');
    });
  });

  group('the installed index', () {
    test('no installed release is an unavailable source, not a miss', () async {
      final _Setup s = _Setup()..hasInstall = false;
      final CatalogueSearchSnapshot snap = await s.run('zzzz');
      final CatalogueSearchSourceResult installed = snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'installed');
      expect((installed.state, installed.reason), (CatalogueSourceState.unavailable, FailureReason.providerUnavailable));
      expect(snap.isConfirmedMiss, isFalse);
    });

    test('an unreadable release is an invalid answer, never a miss', () async {
      final _Setup s = _Setup();
      s.index.failWith = const CatalogueReadException('block failed its hash');
      final CatalogueSearchSnapshot snap = await s.run('eagle');
      expect(snap.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'installed').state, CatalogueSourceState.invalidResponse);
      expect(snap.isConfirmedMiss, isFalse);
    });

    test('a complete release makes an empty name search a confirmed miss in that release only', () async {
      final _Setup complete = _Setup();
      final CatalogueSearchSnapshot miss = await complete.run('zzzz');
      expect(miss.isConfirmedMiss, isTrue);
      expect(miss.releases, contains('rel-1'));
      expect(CatalogNotFound(miss.coverageScope).isConfirmedMiss, isTrue);
      final _Setup partial = _Setup(index: _index(complete: false));
      expect((await partial.run('zzzz')).isConfirmedMiss, isFalse, reason: 'a fixture or partial release proves nothing');
    });

    test('an exact key comes first in a prefix range, and each object appears once', () async {
      final _Setup s = _Setup(index: _index(extra: <CatalogueAliasEntry>[_alias('name', 'eagle', '1FXT0000EAG06', 'Eagle')]));
      final CatalogueSearchSnapshot snap = await s.run('eagle');
      expect(snap.rows.first.identityKey, '1FXT0000EAG06');
      expect(snap.rows.first.kind, CatalogueMatchKind.exact);
      expect(snap.rows.map((CatalogueSearchRow r) => r.identityKey).toSet().length, snap.rows.length);
    });
  });
}

/// A redirect table of merges.
final class _Merged implements IRedirectTable {
  _Merged(this._to);

  final Map<ObjectId, ObjectId> _to;

  @override
  IdentityRedirect? redirectFor(ObjectId id) => _to[id] == null ? null : MergedInto(_to[id]!);
}
