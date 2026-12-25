// What this tests: the shared query grammar, the scoped result contract and the
// cursor binding of free-text catalogue search (docs/catalogue-spec.md section 5).
// The grammar half runs the same vectors as scripts/astr_catalogue_paths.py, so
// the app and the Python reference fail together.
import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart' show kCatalogueNormaliserVersion, normaliseAliasKey;
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:flutter_test/flutter_test.dart';

const String _idA = '35K179RH9EJ13';
const String _idB = '1Z1Z4AEDC0BPT';

CatalogueSearchSourceResult _result(
  String id, {
  CatalogueSourceState state = CatalogueSourceState.noMatch,
  List<CatalogueSearchCandidate> candidates = const <CatalogueSearchCandidate>[],
  CatalogueSearchQuery? query,
  bool complete = true,
  bool truncated = false,
  String? release = 'rel-1',
  int bytes = 0,
  CatalogueSearchCursor? cursor,
}) =>
    CatalogueSearchSourceResult(
      sourceId: id,
      state: state,
      mode: QueryMode.exact,
      queryKey: query?.aliasKey ?? 'NGC224',
      namespace: query?.namespace ?? AliasNamespace.ngc,
      release: release,
      complete: complete,
      truncated: truncated,
      candidates: candidates,
      bytes: bytes,
      cursor: cursor,
    );

CatalogueSearchCandidate _cand(
  String key, {
  String name = 'Name',
  CatalogueMatchKind kind = CatalogueMatchKind.exact,
  String source = 'a',
  int? popularity,
  bool digit = false,
  ObjectFamily family = ObjectFamily.deepSky,
}) =>
    CatalogueSearchCandidate(
      identityKey: key,
      displayName: name,
      family: family,
      kind: kind,
      sourceId: source,
      popularity: popularity,
      digitChange: digit,
    );

void main() {
  final Map<String, dynamic> vectors =
      jsonDecode(File('docs/data/catalogue-paths-vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final Set<String> slugs = <String>{for (final dynamic s in vectors['legacy_slugs'] as List<dynamic>) s as String};

  group('the shared vectors, run by the production grammar', () {
    test('normalise, route and full classification all match', () {
      int executed = 0;
      for (final dynamic c in vectors['normalise'] as List<dynamic>) {
        expect(catalogueNormalise(c['input'] as String), c['key'], reason: '${c['input']}');
        executed++;
      }
      for (final dynamic c in vectors['queries'] as List<dynamic>) {
        expect(CatalogueSearchQuery.parse(c['input'] as String, legacySlugs: slugs).route.wire, c['route'], reason: '${c['input']}');
        executed++;
      }
      for (final dynamic c in vectors['search'] as List<dynamic>) {
        final Map<String, dynamic> m = c as Map<String, dynamic>;
        final Map<String, Object?> want = <String, Object?>{
          for (final MapEntry<String, dynamic> e in m.entries)
            if (e.key != 'input') e.key: e.value,
        };
        expect(CatalogueSearchQuery.parse(m['input'] as String, legacySlugs: slugs).toVector(), want, reason: '${m['input']}');
        executed++;
      }
      expect(executed, greaterThan(100), reason: 'a runner that executed nothing must not pass');
    });

    test('every legacy slug in the vectors is a key the ledger binds', () {
      for (final String slug in slugs) {
        expect(LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, slug), isNotNull, reason: slug);
      }
    });

    test('a canonical Astr ID names its own route and a pure-digit run never does', () {
      expect(CatalogueSearchQuery.parse(_idA).route, CatalogueSearchRoute.canonicalId);
      expect(CatalogueSearchQuery.parse(_idA.toLowerCase()).route, CatalogueSearchRoute.nameCandidates);
      expect(CatalogueSearchQuery.parse('0123456789012').route, CatalogueSearchRoute.chooseNamespace);
      for (final CatalogueSearchRoute route in <CatalogueSearchRoute>[CatalogueSearchRoute.canonicalId, CatalogueSearchRoute.legacyRoute]) {
        expect(route.routesToProvider, isFalse, reason: 'a route entry is answered locally');
      }
    });
  });

  group('routing', () {
    test('3I/ATLAS and the interstellar forms are small bodies; fragments stay distinct', () {
      for (final String text in <String>['3I/ATLAS', '3i atlas', '03I / Atlas']) {
        final CatalogueSearchQuery q = CatalogueSearchQuery.parse(text);
        expect(q.route, CatalogueSearchRoute.smallBody, reason: text);
        expect(q.key, '3I/ATLAS');
        expect(q.designation, '3I/ATLAS');
      }
      final CatalogueSearchQuery a = CatalogueSearchQuery.parse('C/2025 R3-A');
      final CatalogueSearchQuery b = CatalogueSearchQuery.parse('c2025 r03-b');
      expect(a.key, 'C/2025R3-A');
      expect(b.key, 'C/2025R3-B');
      expect(a.key, isNot(b.key));
      expect(a.designation, 'C/2025 R3-A', reason: 'the provider form keeps the fragment');
      expect(CatalogueSearchQuery.parse('C/2025 R3').key, CatalogueSearchQuery.parse('c2025r3').key);
    });

    test('Gaia DR3 keeps every decimal digit as text', () {
      const String id = '9223372036854775807'; // beyond 2^53: a double would round it
      final CatalogueSearchQuery q = CatalogueSearchQuery.parse('Gaia DR3 $id');
      expect(q.route, CatalogueSearchRoute.gaiaDr3);
      expect(q.designation, id);
      expect(q.aliasKey, id);
      expect(CatalogueSearchQuery.parse('Gaia DR3 0$id').designation, id, reason: 'leading zeros fold, digits never change');
      expect(CatalogueSearchQuery.parse('Gaia DR3 9223372036854775808').designation, isNull, reason: 'past 63 bits');
      expect(CatalogueSearchQuery.parse('Gaia DR3 12345').allowsProviderRequest, isFalse);
    });

    test('NORAD and SATCAT carry the number the namespace stores', () {
      final CatalogueSearchQuery q = CatalogueSearchQuery.parse('norad 25544');
      expect((q.route, q.namespace, q.aliasKey, q.designation), (CatalogueSearchRoute.satcat, AliasNamespace.norad, '25544', '25544'));
      expect(CatalogueSearchQuery.parse('SATCAT 1000000000').designation, isNull, reason: 'more than nine digits');
    });

    test('a bare number never becomes a provider query, and impossible ranges are hidden', () {
      final CatalogueSearchQuery q = CatalogueSearchQuery.parse('25544');
      expect(q.route, CatalogueSearchRoute.chooseNamespace);
      expect(q.designation, isNull);
      expect(q.allowsProviderRequest, isFalse);
      expect(q.choices, <AliasNamespace>[AliasNamespace.pgc, AliasNamespace.hip, AliasNamespace.norad, AliasNamespace.satcat]);
      expect(CatalogueSearchQuery.parse('31').choices, contains(AliasNamespace.messier));
      expect(CatalogueSearchQuery.parse('120405').choices, isNot(contains(AliasNamespace.hip)));
      expect(CatalogueSearchQuery.parse('242301477657992064').choices, <AliasNamespace>[AliasNamespace.gaiaDr3]);
      expect(CatalogueSearchQuery.parse('0').choices, isEmpty);
      // Length never decides the namespace: a 19-digit number is still a choice, not Gaia.
      expect(CatalogueSearchQuery.parse('242301477657992064').allowsProviderRequest, isFalse);
    });

    test('choosing a namespace makes the explicit query and keeps the typed text', () {
      final CatalogueSearchQuery bare = CatalogueSearchQuery.parse('25544');
      final CatalogueSearchQuery chosen = bare.choose(AliasNamespace.norad)!;
      expect(chosen.input, '25544');
      expect(chosen.route, CatalogueSearchRoute.satcat);
      expect(chosen.designation, '25544');
      expect(chosen.allowsProviderRequest, isTrue);
      expect(bare.choose(AliasNamespace.ngc), isNull, reason: 'a namespace the number cannot belong to');
      expect(CatalogueSearchQuery.parse('M31').choose(AliasNamespace.ngc), isNull, reason: 'only a bare number is chosen for');
    });

    test('a name reaches a provider only after the person picks a family', () {
      final CatalogueSearchQuery name = CatalogueSearchQuery.parse('panstarrs');
      expect(name.route, CatalogueSearchRoute.nameCandidates);
      expect(name.allowsProviderRequest, isFalse);
      final CatalogueSearchQuery picked = name.withFamily(ObjectFamily.smallBody);
      expect(picked.allowsProviderRequest, isTrue);
      expect(picked.providerFamily, ObjectFamily.smallBody);
      expect(picked.input, 'panstarrs');
    });

    test('the alias key is the key the runtime alias index stores', () {
      for (final dynamic c in vectors['search'] as List<dynamic>) {
        final Map<String, dynamic> m = c as Map<String, dynamic>;
        final String? ns = m['namespace'] as String?;
        if (ns == null || ns == 'sbdb') continue;
        final CatalogueSearchQuery q = CatalogueSearchQuery.parse(m['input'] as String, legacySlugs: slugs);
        if (q.invalid != null) continue;
        final String stored = ns == 'name' ? normaliseAliasKey('name', q.input) : normaliseAliasKey(ns, q.designation!);
        // HIP and the satellite namespaces store the bare number; the others keep their letters.
        final String expected = <String>{'hip', 'norad', 'satcat', 'gaia_dr3'}.contains(ns)
            ? normaliseAliasKey(ns, q.designation!.replaceAll(RegExp('[^0-9]'), ''))
            : stored;
        expect(q.aliasKey, expected, reason: '${m['input']}');
      }
    });
  });

  group('digit variants and spelling distance', () {
    test('digit changes are bounded, keep the letters, never the key or a leading zero', () {
      final List<String> v = catalogueDigitVariants('NGC224');
      expect(v.length, lessThanOrEqualTo(CatalogueSearchLimits.digitVariantProbeCap));
      expect(v, isNot(contains('NGC224')));
      expect(v.every((String k) => k.startsWith('NGC') && !k.startsWith('NGC0')), isTrue);
      expect(v.first, 'NGC242', reason: 'an adjacent swap comes first');
      expect(v, contains('NGC225'));
      expect(v.toSet().length, v.length);
      expect(catalogueDigitVariants('ANDROMEDA'), isEmpty);
      expect(catalogueDigitVariants('25544', limit: 3).length, 3);
    });

    test('edit distance counts one swap as one change and stops at the bound', () {
      expect(catalogueEditDistance('andromda', 'andromeda'), 1);
      expect(catalogueEditDistance('andromdea', 'andromeda'), 1);
      expect(catalogueEditDistance('abc', 'xyz'), 3);
      expect(catalogueEditDistance('abcdefgh', 'abc'), 3, reason: 'past the bound it reports max + 1');
    });
  });

  group('scoped result contract', () {
    final CatalogueSearchQuery ngc = CatalogueSearchQuery.parse('NGC 224');

    test('rows merge only by stable identity, never by name or position', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: ngc,
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[
            _cand(_idA, name: 'Eagle Nebula'),
            _cand(_idB, name: 'Eagle Nebula', source: 'a'),
          ]),
          _result('b', state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[_cand(_idA, name: 'M16', source: 'b')]),
        ],
      );
      expect(s.rows.length, 2, reason: 'two objects with one name stay two rows');
      expect(s.rows.firstWhere((CatalogueSearchRow r) => r.identityKey == _idA).sourceIds, <String>['a', 'b']);
    });

    test('a redirect canonicalises two identities to one row', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: ngc,
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[_cand(_idA), _cand(_idB, source: 'a')]),
        ],
        canonicalise: (String key) => key == _idB ? _idA : key,
      );
      expect(s.rows.single.identityKey, _idA);
    });

    test('ranking is exact, prefix, then Popular, then a stable key', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: CatalogueSearchQuery.parse('and'),
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[
            _cand('Z', kind: CatalogueMatchKind.prefix),
            _cand('B', kind: CatalogueMatchKind.prefix, popularity: 3),
            _cand('A', kind: CatalogueMatchKind.prefix, popularity: 1),
            _cand('M', kind: CatalogueMatchKind.exact),
            _cand('C', kind: CatalogueMatchKind.prefix),
          ]),
        ],
      );
      expect(<String>[for (final CatalogueSearchRow r in s.rows) r.identityKey], <String>['M', 'A', 'B', 'C', 'Z']);
    });

    test('rows stop at 50 and the network transfer at 100 KB across sources', () {
      final CatalogueSearchSnapshot many = CatalogueSearchSnapshot.merge(
        query: CatalogueSearchQuery.parse('a'),
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[
            for (int i = 0; i < 80; i++) _cand('K${i.toString().padLeft(3, '0')}', kind: CatalogueMatchKind.prefix),
          ]),
        ],
      );
      expect(many.rows.length, 50);
      expect(many.truncated, isTrue);
      final CatalogueSearchSnapshot heavy = CatalogueSearchSnapshot.merge(
        query: CatalogueSearchQuery.parse('a'),
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, bytes: 60 * 1024, candidates: <CatalogueSearchCandidate>[_cand('A1')]),
          _result('b', state: CatalogueSourceState.match, bytes: 60 * 1024, candidates: <CatalogueSearchCandidate>[_cand('B1', source: 'b')]),
        ],
      );
      expect(heavy.transferredBytes, 60 * 1024);
      expect(heavy.droppedSourceIds, <String>['b']);
      expect(heavy.truncated, isTrue, reason: 'a dropped source is a truncated answer, never a miss');
      expect(heavy.rows.single.identityKey, 'A1');
    });

    test('a digit change shows only after every required source confirmed the exact miss', () {
      final CatalogueSearchCandidate near = _cand('NGC:NGC225', kind: CatalogueMatchKind.typo, digit: true);
      CatalogueSearchSnapshot snap(List<CatalogueSearchSourceResult> results) => CatalogueSearchSnapshot.merge(
            query: ngc,
            results: results,
            requiredSources: <String>{'exact', 'remote'},
            exactGroups: <Set<String>>[
              <String>{'exact'},
              <String>{'remote'},
            ],
          );
      final CatalogueSearchSourceResult exactMiss = _result('exact', query: ngc, candidates: <CatalogueSearchCandidate>[near]);
      final CatalogueSearchSourceResult remoteMiss = _result('remote', query: ngc);

      final CatalogueSearchSnapshot confirmed = snap(<CatalogueSearchSourceResult>[exactMiss, remoteMiss]);
      expect(confirmed.exactState, CatalogueExactState.confirmedMiss);
      expect(confirmed.suggestions.single.digitChange, isTrue);
      expect(confirmed.suggestions.single.opensAutomatically, isFalse);
      expect(confirmed.rows, isEmpty, reason: 'a suggestion is never a row');

      // Each way a required remote can fail to answer leaves exact unresolved, so no digit change.
      final Map<String, CatalogueSearchSourceResult> unresolved = <String, CatalogueSearchSourceResult>{
        'pending': _result('remote', query: ngc, state: CatalogueSourceState.pending, complete: false),
        'timeout': _result('remote', query: ngc, state: CatalogueSourceState.timeout, complete: false),
        'offline': _result('remote', query: ngc, state: CatalogueSourceState.unavailable, complete: false),
        'unsupported': _result('remote', query: ngc, state: CatalogueSourceState.unsupported, complete: false),
        'truncated': _result('remote', query: ngc, truncated: true),
        'no release': _result('remote', query: ngc, release: null),
        'other scope': CatalogueSearchSourceResult(
            sourceId: 'remote', state: CatalogueSourceState.noMatch, mode: QueryMode.exact, queryKey: 'NGC225', namespace: AliasNamespace.ngc, release: 'r', complete: true),
      };
      for (final MapEntry<String, CatalogueSearchSourceResult> e in unresolved.entries) {
        final CatalogueSearchSnapshot s = snap(<CatalogueSearchSourceResult>[exactMiss, e.value]);
        expect(s.exactState, CatalogueExactState.unresolved, reason: e.key);
        expect(s.suggestions, isEmpty, reason: e.key);
        expect(s.suppressedDigitChanges, 1, reason: e.key);
      }
      // A missing source is unresolved too, and a complete local scope cannot cover for it.
      expect(snap(<CatalogueSearchSourceResult>[exactMiss]).exactState, CatalogueExactState.unresolved);
    });

    test('a fallback in the same group can stand in for a failed primary', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: ngc,
        results: <CatalogueSearchSourceResult>[
          _result('vizier', query: ngc, state: CatalogueSourceState.timeout, complete: false),
          _result('esa', query: ngc),
        ],
        exactGroups: <Set<String>>[
          <String>{'vizier', 'esa'}
        ],
      );
      expect(s.exactState, CatalogueExactState.confirmedMiss);
    });

    test('any exact identity suppresses every suggestion, and a typo name never opens', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: ngc,
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, query: ngc, candidates: <CatalogueSearchCandidate>[
            _cand(_idA),
            _cand('NGC:NGC225', kind: CatalogueMatchKind.typo, digit: true),
            _cand('x', kind: CatalogueMatchKind.typo),
          ]),
        ],
        exactGroups: <Set<String>>[
          <String>{'a'}
        ],
      );
      expect(s.exactState, CatalogueExactState.resolved);
      expect(s.suggestions, isEmpty);
      expect(s.rows.single.identityKey, _idA);
    });

    test('a name typo is a labelled suggestion when no exact name is known', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: CatalogueSearchQuery.parse('andromda'),
        results: <CatalogueSearchSourceResult>[
          _result('a', state: CatalogueSourceState.match, query: CatalogueSearchQuery.parse('andromda'), candidates: <CatalogueSearchCandidate>[
            _cand(_idA, name: 'Andromeda Galaxy', kind: CatalogueMatchKind.typo),
          ]),
        ],
      );
      expect(s.rows, isEmpty);
      expect(s.suggestions.single.row.displayName, 'Andromeda Galaxy');
      expect(s.suggestions.single.digitChange, isFalse);
    });

    test('completeness follows the specified table', () {
      CatalogueCompleteness of(List<CatalogueSearchSourceResult> r, {Set<String> required = const <String>{'a'}}) =>
          CatalogueSearchSnapshot.merge(query: ngc, results: r, requiredSources: required).completeness;
      expect(of(<CatalogueSearchSourceResult>[_result('a', state: CatalogueSourceState.pending, complete: false)]), CatalogueCompleteness.pending);
      expect(of(<CatalogueSearchSourceResult>[]), CatalogueCompleteness.pending, reason: 'a required source that has not answered');
      expect(of(<CatalogueSearchSourceResult>[_result('a')]), CatalogueCompleteness.complete);
      expect(of(<CatalogueSearchSourceResult>[_result('a', truncated: true)]), CatalogueCompleteness.unavailable);
      expect(
        of(<CatalogueSearchSourceResult>[_result('a', truncated: true, state: CatalogueSourceState.match, candidates: <CatalogueSearchCandidate>[_cand(_idA)])]),
        CatalogueCompleteness.partial,
      );
      expect(of(<CatalogueSearchSourceResult>[_result('a', state: CatalogueSourceState.timeout, complete: false)]), CatalogueCompleteness.unavailable);
    });

    test('only a complete, named, untruncated scope can be a confirmed miss', () {
      CatalogueSearchSnapshot snap(CatalogueSearchSourceResult r) =>
          CatalogueSearchSnapshot.merge(query: ngc, results: <CatalogueSearchSourceResult>[r], requiredSources: <String>{'a'});
      expect(snap(_result('a')).isConfirmedMiss, isTrue);
      expect(CatalogNotFound(snap(_result('a')).coverageScope).isConfirmedMiss, isTrue);
      expect(snap(_result('a', release: null)).isConfirmedMiss, isFalse);
      expect(snap(_result('a', truncated: true)).isConfirmedMiss, isFalse);
      expect(snap(_result('a', complete: false)).isConfirmedMiss, isFalse);
      expect(snap(_result('a', state: CatalogueSourceState.timeout, complete: false)).isConfirmedMiss, isFalse);
    });

    test('a bare number is partial and asks for a namespace; connectivity is its own field', () {
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: CatalogueSearchQuery.parse('25544'),
        results: const <CatalogueSearchSourceResult>[],
        connectivity: CatalogueConnectivity.offline,
      );
      expect(s.completeness, CatalogueCompleteness.partial);
      expect(s.namespaceChoices, isNotEmpty);
      expect(s.connectivity, CatalogueConnectivity.offline);
      expect(s.rows, isEmpty);
    });

    test('the next cursor is the first truncated source cursor', () {
      const CatalogueSearchScopeKey scope =
          CatalogueSearchScopeKey(queryKey: 'ngc22', release: 'rel-1', mode: QueryMode.exact, namespace: 'ngc', normaliserVersion: 'alias-1');
      const CatalogueSearchCursor cursor = CatalogueSearchCursor(scope: scope, sourceId: 'installed', position: '3:4');
      final CatalogueSearchSnapshot s = CatalogueSearchSnapshot.merge(
        query: ngc,
        results: <CatalogueSearchSourceResult>[_result('a', truncated: true, cursor: cursor)],
      );
      expect(s.nextCursor, cursor);
      expect(s.truncated, isTrue);
    });

    test('source failures keep their reason and are never a miss', () {
      final CatalogueSearchSourceResult r = CatalogueSearchSourceResult(
          sourceId: 'x', state: CatalogueSourceState.rateLimited, mode: QueryMode.exact, queryKey: 'NGC224', reason: FailureReason.rateLimited);
      expect(r.isConfirmedMissFor(ngc), isFalse);
      expect(r.isUsable, isFalse);
    });
  });

  group('cursors', () {
    const CatalogueSearchScopeKey scope =
        CatalogueSearchScopeKey(queryKey: 'ngc22', release: 'rel-1', mode: QueryMode.prefix, namespace: 'ngc', normaliserVersion: kCatalogueNormaliserVersion);
    final String token = const CatalogueSearchCursor(scope: scope, sourceId: 'installed', position: '2:7').toToken();

    test('round-trips inside its own scope', () {
      final CatalogueSearchCursor back = CatalogueSearchCursor.decode(token, expected: scope);
      expect((back.sourceId, back.position, back.scope), ('installed', '2:7', scope));
    });

    test('is refused for another release, normaliser, mode, namespace or query, in that order', () {
      CatalogueSearchCursorReason reasonFor(CatalogueSearchScopeKey expected) {
        try {
          CatalogueSearchCursor.decode(token, expected: expected);
        } on CatalogueSearchCursorException catch (e) {
          return e.reason;
        }
        fail('the cursor was accepted in a scope it was not issued for');
      }

      CatalogueSearchScopeKey with_({String? q, String? release, QueryMode? mode, String? ns, String? normaliser}) => CatalogueSearchScopeKey(
          queryKey: q ?? scope.queryKey,
          release: release ?? scope.release,
          mode: mode ?? scope.mode,
          namespace: ns ?? scope.namespace,
          normaliserVersion: normaliser ?? scope.normaliserVersion);
      expect(reasonFor(with_(release: 'rel-2')), CatalogueSearchCursorReason.wrongRelease);
      expect(reasonFor(with_(normaliser: 'alias-2')), CatalogueSearchCursorReason.wrongNormaliser);
      expect(reasonFor(with_(mode: QueryMode.exact)), CatalogueSearchCursorReason.wrongMode);
      expect(reasonFor(with_(ns: 'ic')), CatalogueSearchCursorReason.wrongNamespace);
      expect(reasonFor(with_(q: 'ngc23')), CatalogueSearchCursorReason.wrongQuery);
      expect(reasonFor(with_(release: 'rel-2', q: 'zzz')), CatalogueSearchCursorReason.wrongRelease);
    });

    test('malformed text is refused, never read as a position', () {
      for (final String bad in <String>['', 'not a token', '${token}A', token.substring(1), 'e30', 'a' * 600]) {
        expect(() => CatalogueSearchCursor.decode(bad, expected: scope), throwsA(isA<CatalogueSearchCursorException>()), reason: bad);
      }
    });
  });

  test('the cancel token tells late listeners at once and cancels once', () {
    final CatalogueCancelToken token = CatalogueCancelToken();
    int calls = 0;
    token.onCancel(() => calls++);
    token.cancel();
    token.cancel();
    token.onCancel(() => calls++);
    expect(calls, 2);
    expect(token.isCancelled, isTrue);
  });

  test('an Astr ID in a candidate parses to the same ObjectId', () {
    expect(ObjectId.tryParse(_idA), isNotNull);
  });
}
