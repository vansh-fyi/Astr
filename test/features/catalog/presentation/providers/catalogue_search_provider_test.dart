// What this tests: the Objects search controller (docs/catalogue-spec.md
// section 5) over fake sources, a fake clock and a fake discovery transport.
// Nothing here touches the network, the disk or a real timer. It proves the
// debounce and the submit, one run when both arrive together, cancellation of
// a replaced, cleared or disposed search, rejection of late answers and late
// cache writes, the retry rules, the 50-row and 100 KB bounds across pages, the
// absence cache, and that a digit-changed suggestion appears only after a
// validated complete scoped exact miss.
import 'dart:async';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart' show FailureReason;
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart' show QueryMode;
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

/// A clock moved by hand. A timer runs when [advance] reaches it.
final class _Clock implements CatalogueSearchClock {
  DateTime time = DateTime.utc(2026, 12, 25, 12);
  final List<_Timer> timers = <_Timer>[];

  @override
  DateTime now() => time;

  @override
  CatalogueSearchTimer schedule(Duration after, void Function() run) {
    final _Timer timer = _Timer(time.add(after), run);
    timers.add(timer);
    return CatalogueSearchTimer(() => timer.cancelled = true);
  }

  int get waiting => timers.where((_Timer t) => !t.cancelled && !t.fired).length;

  void advance(Duration by) {
    time = time.add(by);
    final List<_Timer> due = timers.where((_Timer t) => !t.cancelled && !t.fired && !t.due.isAfter(time)).toList()
      ..sort((_Timer a, _Timer b) => a.due.compareTo(b.due));
    for (final _Timer timer in due) {
      timer.fired = true;
      timer.run();
    }
  }
}

final class _Timer {
  _Timer(this.due, this.run);

  final DateTime due;
  final void Function() run;
  bool cancelled = false;
  bool fired = false;
}

CatalogueSearchCandidate _candidate(String key, String name, {CatalogueMatchKind kind = CatalogueMatchKind.exact, bool digit = false}) =>
    CatalogueSearchCandidate(
      identityKey: key,
      displayName: name,
      family: ObjectFamily.artificialSatellite,
      kind: kind,
      sourceId: 'test',
      digitChange: digit,
    );

CatalogueSearchSourceResult _result(
  String id,
  CatalogueSearchQuery query,
  CatalogueSourceState state, {
  List<CatalogueSearchCandidate> rows = const <CatalogueSearchCandidate>[],
  bool complete = false,
  bool truncated = false,
  String? release,
  FailureReason? reason,
  CatalogueSearchCursor? cursor,
  int bytes = 0,
}) =>
    CatalogueSearchSourceResult(
      sourceId: id,
      state: state,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: release,
      complete: complete,
      truncated: truncated,
      reason: reason,
      cursor: cursor,
      candidates: rows,
      bytes: bytes,
    );

/// A local source that decides the exact identity (like the installed lookup).
final class _Local extends CatalogueLocalSource {
  _Local({this.answer, this.pages});

  static const String sourceId = 'exact_lookup';

  String release = 'rel-1';
  int enrichCalls = 0;
  int digitCalls = 0;
  List<CatalogueSearchCandidate> digitRows = const <CatalogueSearchCandidate>[];

  /// A scripted answer; the default is a complete miss in [release].
  CatalogueSearchSourceResult Function(CatalogueSearchQuery query)? answer;

  /// Pages by cursor position: `null` is the first page.
  Map<String?, CatalogueSearchSourceResult Function(CatalogueSearchQuery query)>? pages;

  /// When set, a continuation page waits for the test: each one adds a gate here.
  bool holdContinuations = false;
  final List<Completer<void>> gates = <Completer<void>>[];

  @override
  String get id => sourceId;

  @override
  String? get releaseKey => release;

  @override
  bool requiredFor(CatalogueSearchQuery query) => query.isExplicitDesignation || query.route == CatalogueSearchRoute.nameCandidates;

  @override
  bool decidesExact(CatalogueSearchQuery query) => query.isExplicitDesignation;

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) =>
      _result(id, query, CatalogueSourceState.pending);

  @override
  Future<CatalogueSearchSourceResult> enrich(
    CatalogueSearchQuery query, {
    String? cursorToken,
    required bool Function() isCurrent,
  }) async {
    enrichCalls++;
    final Map<String?, CatalogueSearchSourceResult Function(CatalogueSearchQuery)>? byPage = pages;
    if (byPage != null) {
      String? position;
      if (cursorToken != null) {
        position = CatalogueSearchCursor.decode(cursorToken, expected: scopeFor(query)).position;
      }
      if (position != null && holdContinuations) {
        final Completer<void> gate = Completer<void>();
        gates.add(gate);
        await gate.future;
      }
      return byPage[position]!(query);
    }
    return answer != null
        ? answer!(query)
        : _result(id, query, CatalogueSourceState.noMatch, complete: true, release: release);
  }

  CatalogueSearchScopeKey scopeFor(CatalogueSearchQuery query) => CatalogueSearchScopeKey(
      queryKey: query.aliasKey,
      release: release,
      mode: query.mode,
      namespace: query.namespace?.wire ?? '',
      normaliserVersion: 'alias-1');

  CatalogueSearchCursor cursor(CatalogueSearchQuery query, String position) =>
      CatalogueSearchCursor(scope: scopeFor(query), sourceId: id, position: position);

  @override
  Future<List<CatalogueSearchCandidate>> digitSuggestions(CatalogueSearchQuery query, {required bool Function() isCurrent}) async {
    digitCalls++;
    return digitRows;
  }
}

/// A local source the scope does not need, which has failed.
final class _Optional extends CatalogueLocalSource {
  @override
  String get id => 'optional';

  @override
  bool requiredFor(CatalogueSearchQuery query) => false;

  @override
  CatalogueSearchSourceResult project(CatalogueSearchQuery query) =>
      _result(id, query, CatalogueSourceState.unavailable, reason: FailureReason.persistenceFailure);

  @override
  Future<CatalogueSearchSourceResult> enrich(CatalogueSearchQuery query,
          {String? cursorToken, required bool Function() isCurrent}) async =>
      project(query);
}

/// A service whose answers the test releases one by one.
final class _Remote implements CatalogueRemoteSource {
  _Remote(this.id);

  @override
  final String id;

  final List<Completer<CatalogueSearchSourceResult>> pending = <Completer<CatalogueSearchSourceResult>>[];
  final List<CatalogueCancelToken> tokens = <CatalogueCancelToken>[];
  final List<String> asked = <String>[];
  CatalogueSearchSourceResult Function(CatalogueSearchQuery query)? immediate;

  int get calls => asked.length;

  @override
  bool handles(CatalogueSearchQuery query) => true;

  @override
  Future<CatalogueSearchSourceResult> search(
    CatalogueSearchQuery query, {
    required CatalogueCancelToken cancel,
    String? cursorToken,
  }) {
    asked.add(query.input);
    tokens.add(cancel);
    final CatalogueSearchSourceResult Function(CatalogueSearchQuery)? scripted = immediate;
    if (scripted != null) return Future<CatalogueSearchSourceResult>.value(scripted(query));
    final Completer<CatalogueSearchSourceResult> gate = Completer<CatalogueSearchSourceResult>();
    pending.add(gate);
    return gate.future;
  }

  void answer(CatalogueSearchQuery query, CatalogueSearchSourceResult result, {int index = 0}) => pending[index].complete(result);
}

/// Lets every ready microtask and zero-delay future run.
Future<void> _pump() async {
  for (int i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

CatalogueSearchQuery _q(String text) => CatalogueSearchQuery.parse(text);

CatalogueSearchSourceResult _remoteMiss(String id, CatalogueSearchQuery query, {String release = 'satcat-1'}) =>
    _result(id, query, CatalogueSourceState.noMatch, complete: true, release: release);

typedef _T = ({CatalogueSearchController controller, _Clock clock, _Local local, _Remote remote, CatalogueAbsenceCache absence});

typedef _G = ({
  CatalogueSearchController controller,
  _Clock clock,
  _Local local,
  _Remote primary,
  _Remote backup,
  CatalogueAbsenceCache absence,
});

_T _build({
  String remoteId = 'celestrak_satcat',
  void Function(_Local local)? configure,
}) {
  final _Clock clock = _Clock();
  final _Local local = _Local();
  configure?.call(local);
  final _Remote remote = _Remote(remoteId);
  final CatalogueAbsenceCache absence = CatalogueAbsenceCache(now: clock.now);
  final CatalogueSearchController controller = CatalogueSearchController(
    repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[remote]),
    clock: clock,
    absence: absence,
  );
  addTearDown(() {
    if (controller.mounted) controller.dispose();
  });
  return (controller: controller, clock: clock, local: local, remote: remote, absence: absence);
}

void main() {
  group('debounce and submit', () {
    test('a keystroke shows a local answer at once and asks no service until the text rests', () async {
      final _T t = _build();

      t.controller.setText('NORAD 25544');
      expect(t.controller.state.snapshot, isNotNull, reason: 'a synchronous projection');
      expect(t.controller.state.phase, CatalogueSearchPhase.searching);
      await _pump();
      expect(t.controller.state.phase, CatalogueSearchPhase.waiting);
      expect(t.local.enrichCalls, 1);

      t.clock.advance(const Duration(milliseconds: 599));
      await _pump();
      expect(t.remote.calls, 0);
      t.clock.advance(const Duration(milliseconds: 1));
      await _pump();
      expect(t.remote.calls, 1);
      expect(t.controller.state.phase, CatalogueSearchPhase.searching);
    });

    test('every new keystroke restarts the pause and only the last text is asked', () async {
      final _T t = _build();

      for (final String text in <String>['NORAD 2', 'NORAD 25', 'NORAD 255', 'NORAD 25544']) {
        t.controller.setText(text);
        await _pump();
        t.clock.advance(const Duration(milliseconds: 400));
        await _pump();
      }
      expect(t.remote.calls, 0);
      expect(t.clock.waiting, 1);

      t.clock.advance(const Duration(milliseconds: 600));
      await _pump();
      expect(t.remote.asked, <String>['NORAD 25544']);
    });

    test('a submit asks at once, and a submit with the timer is one run', () async {
      final _T t = _build();

      t.controller.setText('NORAD 25544');
      await _pump();
      t.controller
        ..submit()
        ..submit();
      await _pump();
      t.clock.advance(const Duration(seconds: 5));
      await _pump();

      expect(t.remote.calls, 1);
      expect(t.clock.waiting, 0);
      // The pause had not run: the timer was cancelled, not merely late.
      expect(t.clock.timers.single.cancelled, isTrue);
    });

    test('a timer and a submit that arrive together start one run', () async {
      final _T t = _build();

      t.controller.setText('NORAD 25544');
      await _pump();
      t.clock.advance(const Duration(milliseconds: 600));
      t.controller.submit();
      await _pump();

      expect(t.remote.calls, 1);
    });

    test('a bare number asks no service until a namespace is chosen; a name is asked of every family once it rests', () async {
      final _T t = _build();

      t.controller.setText('25544');
      await _pump();
      t.clock.advance(const Duration(seconds: 30));
      await _pump();
      expect(t.remote.calls, 0);
      expect(t.controller.state.snapshot!.namespaceChoices, contains(AliasNamespace.norad));
      expect(t.clock.timers, isEmpty);

      t.controller.chooseNamespace(AliasNamespace.norad);
      await _pump();
      expect(t.remote.asked, <String>['25544'], reason: 'a choice is an explicit action: no pause');
      expect(t.controller.state.query!.designation, '25544');

      // A name is no longer put to the person as a choice of service (owner-directed, Phase 18 UAT): once the text
      // rests, every family's service is asked in the background.
      t.controller.setText('panstarrs');
      await _pump();
      expect(t.remote.calls, 1, reason: 'nothing is asked while the pause is running');
      expect(t.controller.state.query!.askAllFamilies, isTrue);
      t.clock.advance(const Duration(seconds: 30));
      await _pump();
      expect(t.remote.calls, 2, reason: 'the services are asked once the text has rested');
      expect(t.controller.state.text, 'panstarrs', reason: 'the typed text never changes');
    });

    test('a namespace the number cannot belong to changes nothing', () async {
      final _T t = _build();

      t.controller.setText('25544');
      await _pump();
      final CatalogueSearchState before = t.controller.state;
      t.controller.chooseNamespace(AliasNamespace.ngc);
      await _pump();

      expect(t.controller.state, before);
      expect(t.remote.calls, 0);
    });
  });

  group('supersession', () {
    test('a newer text cancels the active request and its late answer is never shown or remembered', () async {
      final _T t = _build();
      t.controller.setText('NORAD 25544');
      await _pump();
      t.controller.submit();
      await _pump();
      expect(t.remote.calls, 1);
      final CatalogueCancelToken first = t.remote.tokens.single;
      final CatalogueSearchQuery firstQuery = _q('NORAD 25544');

      t.controller.setText('NORAD 25545');
      await _pump();
      expect(first.isCancelled, isTrue);

      // The old request finishes late, with a complete miss that would be remembered if it counted.
      t.remote.answer(firstQuery, _remoteMiss('celestrak_satcat', firstQuery));
      await _pump();

      expect(t.controller.state.text, 'NORAD 25545');
      expect(t.controller.state.query!.aliasKey, '25545');
      expect(t.absence.length, 0);
    });

    test('answers that finish in the reverse order leave the newest text on screen', () async {
      final _T t = _build();
      final CatalogueSearchQuery a = _q('NORAD 25544');
      final CatalogueSearchQuery b = _q('NORAD 25545');
      t.controller.setText('NORAD 25544');
      await _pump();
      t.controller.submit();
      await _pump();
      t.controller.setText('NORAD 25545');
      await _pump();
      t.controller.submit();
      await _pump();
      expect(t.remote.calls, 2);

      t.remote.answer(b, _remoteMiss('celestrak_satcat', b), index: 1);
      await _pump();
      final CatalogueSearchState settled = t.controller.state;
      t.remote.answer(a, _remoteMiss('celestrak_satcat', a));
      await _pump();

      expect(t.controller.state, settled);
      expect(t.controller.state.query!.aliasKey, '25545');
      expect(t.controller.state.phase, CatalogueSearchPhase.settled);
      expect(t.absence.length, 1, reason: 'only the current text is remembered');
    });

    test('clearing cancels the pause, the active request and what it finishes later', () async {
      final _T t = _build();
      t.controller.setText('NORAD 25544');
      await _pump();
      t.controller.clear();
      t.clock.advance(const Duration(seconds: 5));
      await _pump();
      expect(t.remote.calls, 0);
      expect(t.clock.waiting, 0);
      expect(t.controller.state, const CatalogueSearchState());

      t.controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      expect(t.remote.calls, 1);
      t.controller.clear();
      expect(t.remote.tokens.single.isCancelled, isTrue);
      t.remote.answer(_q('NORAD 25544'), _remoteMiss('celestrak_satcat', _q('NORAD 25544')));
      await _pump();

      expect(t.controller.state, const CatalogueSearchState());
      expect(t.absence.length, 0);
    });

    test('an empty or blank text is cleared, not searched', () async {
      final _T t = _build();
      t.controller.setText('   ');
      await _pump();

      expect(t.controller.state.phase, CatalogueSearchPhase.idle);
      expect(t.controller.state.snapshot, isNull);
      expect(t.local.enrichCalls, 0);
    });

    test('disposal cancels everything and a late answer touches nothing', () async {
      final _T t = _build();
      t.controller.setText('NORAD 25544');
      await _pump();
      t.controller.submit();
      await _pump();
      final CatalogueCancelToken token = t.remote.tokens.single;

      t.controller.dispose();
      expect(token.isCancelled, isTrue);
      t.clock.advance(const Duration(seconds: 5));
      t.remote.answer(_q('NORAD 25544'), _remoteMiss('celestrak_satcat', _q('NORAD 25544')));
      await _pump();

      expect(t.controller.mounted, isFalse);
      expect(t.absence.length, 0);
    });
  });

  group('retry', () {
    _G gaia() {
      final _Clock clock = _Clock();
      final _Local local = _Local();
      final _Remote primary = _Remote('vizier_gaia_dr3');
      final _Remote backup = _Remote('esa_gaia_dr3');
      final CatalogueAbsenceCache absence = CatalogueAbsenceCache(now: clock.now);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(
            locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[primary, backup]),
        clock: clock,
        absence: absence,
      );
      addTearDown(() {
        if (controller.mounted) controller.dispose();
      });
      return (controller: controller, clock: clock, local: local, primary: primary, backup: backup, absence: absence);
    }

    const String text = 'Gaia DR3 4295806720';
    final CatalogueSearchQuery query = _q(text);

    test('retries one recoverable group once and asks no other source again', () async {
      final _G t = gaia();
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.primary.answer(query, _result('vizier_gaia_dr3', query, CatalogueSourceState.timeout, reason: FailureReason.timeout));
      t.backup.answer(query, _result('esa_gaia_dr3', query, CatalogueSourceState.unavailable, reason: FailureReason.offline));
      await _pump();
      expect(t.controller.state.retryable, <String>{'vizier_gaia_dr3', 'esa_gaia_dr3'});
      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.unresolved);

      // Two taps on the same group are one request.
      unawaited(t.controller.retry('vizier_gaia_dr3'));
      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 2);
      expect(t.backup.calls, 1, reason: 'a retry of one group asks no other');
      expect(t.local.enrichCalls, 1, reason: 'the local answer stands');
      t.primary.answer(query, _result('vizier_gaia_dr3', query, CatalogueSourceState.match, complete: true, release: 'gaia-dr3', rows: <CatalogueSearchCandidate>[_candidate('GAIA:4295806720', 'Gaia DR3 4295806720')]), index: 1);
      await _pump();

      expect(t.controller.state.snapshot!.rows.single.displayName, 'Gaia DR3 4295806720');
      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.resolved);
    });

    test('never retries a rate limit, a pause, an uncleared or an unsupported source, or a stranger', () async {
      final _G t = gaia();
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.primary.answer(query, _result('vizier_gaia_dr3', query, CatalogueSourceState.rateLimited, reason: FailureReason.rateLimited));
      t.backup.answer(query, _result('esa_gaia_dr3', query, CatalogueSourceState.unavailable, reason: FailureReason.denied));
      await _pump();

      expect(t.controller.state.retryable, isEmpty);
      for (final String id in <String>['vizier_gaia_dr3', 'esa_gaia_dr3', 'exact_lookup', 'nothing']) {
        await t.controller.retry(id);
      }
      await _pump();
      expect((t.primary.calls, t.backup.calls), (1, 1));

      for (final (CatalogueSourceState state, FailureReason reason) in <(CatalogueSourceState, FailureReason)>[
        (CatalogueSourceState.unsupported, FailureReason.unsupportedRequest),
        (CatalogueSourceState.invalidResponse, FailureReason.malformedResponse),
      ]) {
        expect(catalogueSourceRetryable(_result('x', query, state, reason: reason)), isFalse, reason: state.name);
      }
    });

    test('a retry for a replaced text is dropped', () async {
      final _G t = gaia();
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.primary.answer(query, _result('vizier_gaia_dr3', query, CatalogueSourceState.timeout, reason: FailureReason.timeout));
      t.backup.answer(query, _result('esa_gaia_dr3', query, CatalogueSourceState.timeout, reason: FailureReason.timeout));
      await _pump();

      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      t.controller.setText('Gaia DR3 4295806721');
      await _pump();
      t.primary.answer(query, _result('vizier_gaia_dr3', query, CatalogueSourceState.match, complete: true, release: 'gaia-dr3', rows: <CatalogueSearchCandidate>[_candidate('GAIA:old', 'Old')]), index: 1);
      await _pump();

      expect(t.controller.state.text, 'Gaia DR3 4295806721');
      expect(t.controller.state.snapshot!.rows, isEmpty);
    });
    test('an old search finishing late never frees the newer search Retry guard (WR-03)', () async {
      final _G t = gaia();
      final CatalogueSearchQuery next = _q('Gaia DR3 4295806721');
      CatalogueSearchSourceResult timeout(String id, CatalogueSearchQuery q) => _result(id, q, CatalogueSourceState.timeout, reason: FailureReason.timeout);
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.primary.answer(query, timeout('vizier_gaia_dr3', query));
      t.backup.answer(query, timeout('esa_gaia_dr3', query));
      await _pump();

      // Generation one's Retry is on the wire and held.
      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 2);

      // The text changes (generation two); both sources time out again; generation two's own Retry is held.
      t.controller
        ..setText('Gaia DR3 4295806721')
        ..submit();
      await _pump();
      expect(t.primary.calls, 3);
      t.primary.answer(next, timeout('vizier_gaia_dr3', next), index: 2);
      t.backup.answer(next, timeout('esa_gaia_dr3', next), index: 1);
      await _pump();
      expect(t.controller.state.retryable, contains('vizier_gaia_dr3'));
      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 4);

      // Generation one's held call now completes, late.
      t.primary.answer(query, timeout('vizier_gaia_dr3', query), index: 1);
      await _pump();

      // A further tap starts nothing: the guard still belongs to generation two.
      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 4, reason: 'a second request must not start in parallel against a rate-limited provider');
    });

    test('a Retry that finishes in its own generation still clears its guard, so a later Retry works', () async {
      final _G t = gaia();
      CatalogueSearchSourceResult timeout(String id) => _result(id, query, CatalogueSourceState.timeout, reason: FailureReason.timeout);
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.primary.answer(query, timeout('vizier_gaia_dr3'));
      t.backup.answer(query, timeout('esa_gaia_dr3'));
      await _pump();

      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 2);
      t.primary.answer(query, timeout('vizier_gaia_dr3'), index: 1);
      await _pump();

      unawaited(t.controller.retry('vizier_gaia_dr3'));
      await _pump();
      expect(t.primary.calls, 3);
    });
  });

  group('honest states', () {
    test('an outage is partial or unavailable, never a miss, and is not remembered', () async {
      final _T t = _build();
      t.controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      t.remote.answer(_q('NORAD 25544'),
          _result('celestrak_satcat', _q('NORAD 25544'), CatalogueSourceState.unavailable, reason: FailureReason.offline));
      await _pump();

      final CatalogueSearchSnapshot snapshot = t.controller.state.snapshot!;
      expect(snapshot.isConfirmedMiss, isFalse);
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.completeness, isNot(CatalogueCompleteness.complete));
      expect(snapshot.suggestions, isEmpty);
      expect(t.controller.state.phase, CatalogueSearchPhase.settled);
      expect(t.absence.length, 0);
    });

    test('a thrown error leaves the last answer standing and is no miss', () async {
      final _T t = _build(configure: (_Local local) => local.answer = (CatalogueSearchQuery q) => throw StateError('disk'));
      t.controller.setText('NORAD 25544');
      await _pump();

      expect(t.controller.state.snapshot, isNotNull);
      expect(t.controller.state.snapshot!.isConfirmedMiss, isFalse);
      expect(t.controller.state.phase, CatalogueSearchPhase.settled);
    });
  });

  group('the absence cache', () {
    Future<void> miss(_T t, String text) async {
      t.controller
        ..setText(text)
        ..submit();
      await _pump();
      t.remote.answer(_q(text), _remoteMiss('celestrak_satcat', _q(text)), index: t.remote.pending.length - 1);
      await _pump();
    }

    test('a validated complete miss is remembered for 15 minutes and answers without asking anyone', () async {
      final _T t = _build();
      await miss(t, 'NORAD 25544');
      expect(t.controller.state.snapshot!.isConfirmedMiss, isTrue);
      expect(t.absence.length, 1);

      t.controller.setText('NORAD 25544');
      await _pump();
      expect(t.controller.state.fromAbsenceCache, isTrue);
      expect(t.controller.state.phase, CatalogueSearchPhase.settled);
      expect((t.local.enrichCalls, t.remote.calls), (1, 1));
      expect(t.clock.waiting, 0);

      t.clock.advance(const Duration(minutes: 14, seconds: 59));
      t.controller.setText('NORAD 25544');
      await _pump();
      expect(t.controller.state.fromAbsenceCache, isTrue);

      t.clock.advance(const Duration(seconds: 1));
      t.controller.setText('NORAD 25544');
      await _pump();
      expect(t.controller.state.fromAbsenceCache, isFalse);
      expect(t.local.enrichCalls, 2, reason: 'asked again once the miss expired');
    });

    test('a release change invalidates it', () async {
      final _T t = _build();
      await miss(t, 'NORAD 25544');
      t.local.release = 'rel-2';

      t.controller.setText('NORAD 25544');
      await _pump();

      expect(t.controller.state.fromAbsenceCache, isFalse);
      expect(t.absence.length, 0, reason: 'the old entry is dropped, not kept');
    });

    test('the key separates the namespace and the family of the same text', () async {
      final _T t = _build();
      await miss(t, 'NORAD 25544');

      t.controller.setText('SATCAT 25544');
      await _pump();
      expect(t.controller.state.fromAbsenceCache, isFalse, reason: 'another namespace');
    });

    test('an outage, timeout, rate limit, unsupported source, malformed answer or truncated answer is never remembered', () async {
      final CatalogueSearchQuery query = _q('NORAD 25544');
      final Map<String, CatalogueSearchSourceResult> answers = <String, CatalogueSearchSourceResult>{
        'offline': _result('celestrak_satcat', query, CatalogueSourceState.unavailable, reason: FailureReason.offline),
        'timeout': _result('celestrak_satcat', query, CatalogueSourceState.timeout, reason: FailureReason.timeout),
        'rate limited': _result('celestrak_satcat', query, CatalogueSourceState.rateLimited, reason: FailureReason.rateLimited),
        'unsupported': _result('celestrak_satcat', query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest),
        'malformed': _result('celestrak_satcat', query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse),
        'truncated': _result('celestrak_satcat', query, CatalogueSourceState.noMatch, complete: true, truncated: true, release: 'satcat-1'),
        'no release': _result('celestrak_satcat', query, CatalogueSourceState.noMatch, complete: true),
        'incomplete scope': _result('celestrak_satcat', query, CatalogueSourceState.noMatch, release: 'satcat-1'),
      };
      for (final MapEntry<String, CatalogueSearchSourceResult> entry in answers.entries) {
        final _T t = _build();
        t.controller
          ..setText('NORAD 25544')
          ..submit();
        await _pump();
        t.remote.answer(query, entry.value);
        await _pump();

        expect(t.absence.length, 0, reason: entry.key);
        t.controller.setText('NORAD 25544');
        await _pump();
        expect(t.controller.state.fromAbsenceCache, isFalse, reason: entry.key);
      }
    });

    test('a miss is not remembered while any source of the search failed', () async {
      final _Clock clock = _Clock();
      final _Local local = _Local();
      final _Remote remote = _Remote('celestrak_satcat')..immediate = (CatalogueSearchQuery q) => _remoteMiss('celestrak_satcat', q);
      final CatalogueAbsenceCache absence = CatalogueAbsenceCache(now: clock.now);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(
            locals: <CatalogueLocalSource>[local, _Optional()], remotes: <CatalogueRemoteSource>[remote]),
        clock: clock,
        absence: absence,
      );
      addTearDown(controller.dispose);

      controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();

      expect(controller.state.snapshot!.isConfirmedMiss, isTrue, reason: 'the optional source is not needed for the scope');
      expect(absence.length, 0, reason: 'but a failed source means the search is not remembered as an absence');
    });

    test('a spelling guess and an unsettled search are not remembered', () {
      final CatalogueSearchQuery query = _q('NORAD 25544');
      final CatalogueAbsenceCache cache = CatalogueAbsenceCache();
      final CatalogueSearchSnapshot pending = CatalogueSearchSnapshot.merge(
        query: query,
        results: <CatalogueSearchSourceResult>[_result('exact_lookup', query, CatalogueSourceState.pending)],
        requiredSources: const <String>{'exact_lookup'},
        exactGroups: const <Set<String>>[
          <String>{'exact_lookup'}
        ],
      );

      expect(cache.remember(pending, localRelease: 'rel-1'), isFalse);
      expect(cache.length, 0);
    });
  });

  group('digit-changed suggestions', () {
    final CatalogueSearchQuery query = _q('NORAD 25544');
    final CatalogueSearchCandidate near = _candidate('SAT:25545', 'NORAD 25545', kind: CatalogueMatchKind.typo, digit: true);

    Future<_T> run(
      CatalogueSearchSourceResult Function(CatalogueSearchQuery) local,
      CatalogueSearchSourceResult? remote,
    ) async {
      final _T t = _build(configure: (_Local l) {
        l
          ..answer = local
          ..digitRows = <CatalogueSearchCandidate>[near];
      });
      t.controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      if (remote != null) {
        t.remote.answer(query, remote);
        await _pump();
      }
      return t;
    }

    CatalogueSearchSourceResult localMiss(CatalogueSearchQuery q) =>
        _result('exact_lookup', q, CatalogueSourceState.noMatch, complete: true, release: 'rel-1');

    test('a local hit shows no suggestion', () async {
      final _T t = await run(
          (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
              complete: true, release: 'rel-1', rows: <CatalogueSearchCandidate>[_candidate('SAT:25544', 'ISS (ZARYA)')]),
          _remoteMiss('celestrak_satcat', query));

      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.resolved);
      expect(t.controller.state.snapshot!.suggestions, isEmpty);
      expect(t.local.digitCalls, 0, reason: 'no probe at all');
    });

    test('a late remote hit, then no suggestion; while it is pending, none', () async {
      final _T t = await run(localMiss, null);
      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.unresolved, reason: 'pending');
      expect(t.controller.state.snapshot!.suggestions, isEmpty);
      expect(t.local.digitCalls, 0);

      t.remote.answer(
          query,
          _result('celestrak_satcat', query, CatalogueSourceState.match,
              complete: true, release: 'satcat-1', rows: <CatalogueSearchCandidate>[_candidate('SAT:25544', 'ISS (ZARYA)')]));
      await _pump();

      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.resolved);
      expect(t.controller.state.snapshot!.suggestions, isEmpty);
      expect(t.local.digitCalls, 0);
    });

    test('a timeout, an outage and a truncated answer show none, and the probe never runs', () async {
      for (final CatalogueSearchSourceResult remote in <CatalogueSearchSourceResult>[
        _result('celestrak_satcat', query, CatalogueSourceState.timeout, reason: FailureReason.timeout),
        _result('celestrak_satcat', query, CatalogueSourceState.unavailable, reason: FailureReason.offline),
        _result('celestrak_satcat', query, CatalogueSourceState.noMatch, complete: true, truncated: true, release: 'satcat-1'),
      ]) {
        final _T t = await run(localMiss, remote);

        expect(t.controller.state.snapshot!.exactState, CatalogueExactState.unresolved, reason: remote.state.name);
        expect(t.controller.state.snapshot!.suggestions, isEmpty);
        expect(t.local.digitCalls, 0);
      }
    });

    test('a complete local scope cannot override a remote source that is still required', () async {
      final _T t = await run(localMiss, _result('celestrak_satcat', query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest));

      expect(t.controller.state.snapshot!.exactState, CatalogueExactState.unresolved);
      expect(t.controller.state.snapshot!.suggestions, isEmpty);
    });

    test('only a validated complete scoped exact miss reveals a labelled, tap-only suggestion', () async {
      final _T t = await run(localMiss, _remoteMiss('celestrak_satcat', query));

      final CatalogueSearchSnapshot snapshot = t.controller.state.snapshot!;
      expect(snapshot.exactState, CatalogueExactState.confirmedMiss);
      expect(snapshot.suggestions, hasLength(1));
      expect(snapshot.suggestions.single.digitChange, isTrue);
      expect(snapshot.suggestions.single.opensAutomatically, isFalse);
      expect(snapshot.rows, isEmpty, reason: 'a suggestion is never a result row');
      expect(t.controller.state.text, 'NORAD 25544', reason: 'the typed text stays');
      expect(t.local.digitCalls, 1);
    });

    test('an exact answer from the cache shows its suggestion without probing again', () async {
      final _T t = await run(localMiss, _remoteMiss('celestrak_satcat', query));
      t.controller.setText('NORAD 25544');
      await _pump();

      expect(t.controller.state.fromAbsenceCache, isTrue);
      expect(t.controller.state.snapshot!.suggestions, hasLength(1));
      expect(t.local.digitCalls, 1);
    });
  });

  group('bounds across pages', () {
    final CatalogueSearchQuery query = _q('andromeda');

    List<CatalogueSearchCandidate> rows(String prefix, int count) => <CatalogueSearchCandidate>[
          for (int i = 0; i < count; i++)
            _candidate('NAME:$prefix$i', '$prefix $i', kind: CatalogueMatchKind.prefix),
        ];

    test('a continuation joins its source and stops at 50 rows with no further cursor', () async {
      final _Local local = _Local();
      final CatalogueSearchQuery sat = _q('NORAD 25544');
      local.pages = <String?, CatalogueSearchSourceResult Function(CatalogueSearchQuery)>{
        null: (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('a', 30), cursor: local.cursor(q, 'p2')),
        'p2': (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('b', 30), cursor: local.cursor(q, 'p3')),
      };
      final _Remote remote = _Remote('celestrak_satcat')..immediate = (CatalogueSearchQuery q) => _remoteMiss('celestrak_satcat', q);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[remote]),
        clock: _Clock(),
      );
      addTearDown(controller.dispose);

      controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      expect(controller.state.snapshot!.rows, hasLength(30));
      expect(controller.state.canLoadMore, isTrue);
      expect(remote.calls, 1);

      await controller.loadMore();

      final CatalogueSearchSnapshot snapshot = controller.state.snapshot!;
      expect(snapshot.rows, hasLength(CatalogueSearchLimits.maxResults));
      expect(snapshot.truncated, isTrue);
      expect(snapshot.nextCursor, isNull, reason: 'the 50-row ceiling ends the paging');
      expect(controller.state.canLoadMore, isFalse);
      expect(local.enrichCalls, 2);
      expect(remote.calls, 1, reason: 'a cursor resumes only the source that issued it');
      expect(sat.mode, QueryMode.exact);
    });

    test('an old search finishing late never frees the newer search Load more guard (WR-03)', () async {
      final _Local local = _Local()..holdContinuations = true;
      local.pages = <String?, CatalogueSearchSourceResult Function(CatalogueSearchQuery)>{
        null: (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('a', 10), cursor: local.cursor(q, 'p2')),
        'p2': (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('b', 10), cursor: local.cursor(q, 'p3')),
      };
      final _Remote remote = _Remote('celestrak_satcat')..immediate = (CatalogueSearchQuery q) => _remoteMiss('celestrak_satcat', q);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[remote]),
        clock: _Clock(),
      );
      addTearDown(controller.dispose);

      controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      expect(controller.state.canLoadMore, isTrue);

      // Generation one's Load more is held.
      unawaited(controller.loadMore());
      await _pump();
      expect(local.gates, hasLength(1));

      // The text changes; generation two produces its own cursor and its own Load more is held.
      controller
        ..setText('NORAD 25545')
        ..submit();
      await _pump();
      expect(controller.state.canLoadMore, isTrue);
      unawaited(controller.loadMore());
      await _pump();
      expect(local.gates, hasLength(2));

      // The old page finishes late.
      local.gates.first.complete();
      await _pump();

      // A further Load more starts no third search.
      unawaited(controller.loadMore());
      await _pump();
      expect(local.gates, hasLength(2), reason: 'the guard still belongs to generation two');
    });

    test('a Load more that finishes in its own generation still clears its guard, so the next page can be asked', () async {
      final _Local local = _Local()..holdContinuations = true;
      local.pages = <String?, CatalogueSearchSourceResult Function(CatalogueSearchQuery)>{
        null: (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('a', 10), cursor: local.cursor(q, 'p2')),
        'p2': (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('b', 10), cursor: local.cursor(q, 'p3')),
        'p3': (CatalogueSearchQuery q) => _result('exact_lookup', q, CatalogueSourceState.match,
            complete: true, truncated: true, release: 'rel-1', rows: rows('c', 10), cursor: local.cursor(q, 'p4')),
      };
      final _Remote remote = _Remote('celestrak_satcat')..immediate = (CatalogueSearchQuery q) => _remoteMiss('celestrak_satcat', q);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[remote]),
        clock: _Clock(),
      );
      addTearDown(controller.dispose);

      controller
        ..setText('NORAD 25544')
        ..submit();
      await _pump();

      // Two quick taps are one request.
      unawaited(controller.loadMore());
      unawaited(controller.loadMore());
      await _pump();
      expect(local.gates, hasLength(1));
      local.gates.single.complete();
      await _pump();
      expect(controller.state.snapshot!.rows, hasLength(20));

      unawaited(controller.loadMore());
      await _pump();
      expect(local.gates, hasLength(2));
    });

    test('a page that would pass 100 KB is not added and the answer reads as truncated', () async {
      final _Local local = _Local();
      final _Remote remote = _Remote('jpl_sbdb');
      final CatalogueSearchQuery sbdb = _q('C/2025 R3');
      CatalogueSearchCursor? next;
      remote.immediate = (CatalogueSearchQuery q) => _result('jpl_sbdb', q, CatalogueSourceState.match,
          complete: true, truncated: true, release: 'sbdb-1', rows: rows('s', 3), bytes: 60 * 1024, cursor: next);
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[remote]),
        clock: _Clock(),
      );
      addTearDown(controller.dispose);
      next = CatalogueSearchCursor(
          scope: CatalogueSearchScopeKey(
              queryKey: sbdb.aliasKey, release: 'sbdb-1', mode: sbdb.mode, namespace: 'sbdb', normaliserVersion: 'alias-1'),
          sourceId: 'jpl_sbdb',
          position: 'p2');

      controller
        ..setText('C/2025 R3')
        ..submit();
      await _pump();
      expect(controller.state.snapshot!.transferredBytes, 60 * 1024);
      expect(controller.state.canLoadMore, isTrue);

      await controller.loadMore();

      final CatalogueSearchSnapshot snapshot = controller.state.snapshot!;
      expect(snapshot.transferredBytes, 60 * 1024, reason: 'the second 60 KB page is not added');
      expect(snapshot.transferredBytes, lessThanOrEqualTo(CatalogueSearchLimits.maxTransferBytes));
      expect(snapshot.truncated, isTrue);
      expect(snapshot.nextCursor, isNull);
      expect(snapshot.rows, hasLength(3));
    });

    test('joining pages keeps one row per identity and never exceeds the bounds', () {
      final CatalogueSearchSourceResult first = _result('s', query, CatalogueSourceState.match,
          rows: rows('a', 40), truncated: true, bytes: 10, release: 'r');
      final CatalogueSearchSourceResult second = _result('s', query, CatalogueSourceState.match,
          rows: <CatalogueSearchCandidate>[...rows('a', 5), ...rows('b', 30)], truncated: true, bytes: 10, release: 'r');

      final CatalogueSearchSourceResult joined = catalogueAccumulateSourcePage(first, second, byteBudget: 1000);

      expect(joined.candidates, hasLength(CatalogueSearchLimits.maxResults));
      expect(joined.candidates.map((CatalogueSearchCandidate c) => c.identityKey).toSet(), hasLength(50));
      expect(joined.truncated, isTrue);
      expect(joined.cursor, isNull);
      expect(joined.bytes, 20);
    });

    test('a failed page leaves the earlier rows and their cursor so it can be asked again', () {
      final CatalogueSearchSourceResult first = _result('s', query, CatalogueSourceState.match, rows: rows('a', 5), truncated: true);
      final CatalogueSearchSourceResult failed = _result('s', query, CatalogueSourceState.timeout, reason: FailureReason.timeout);

      expect(catalogueAccumulateSourcePage(first, failed, byteBudget: 1000), same(first));
    });
  });

  group('registry-backed adapters', () {
    final CatalogueSearchQuery sat = _q('NORAD 25544');

    /// What an adapter plan does: take its status from the registry, never from an address.
    CatalogueRemoteSource adapter(CatalogueSearchProviderRegistry registry, {int? bytes}) =>
        _RegistryRemote(registry, bytes: bytes);

    CatalogueSearchController controllerFor(CatalogueSearchProviderRegistry registry, _Clock clock, _Local local) {
      final CatalogueSearchController controller = CatalogueSearchController(
        repository: CatalogueSearchRepository(locals: <CatalogueLocalSource>[local], remotes: <CatalogueRemoteSource>[adapter(registry)]),
        clock: clock,
      );
      addTearDown(() {
        if (controller.mounted) controller.dispose();
      });
      return controller;
    }

    test('an uncleared operation is visibly unavailable, opens no connection and is no miss', () async {
      final _DiscoveryTransport transport = _DiscoveryTransport();
      final CatalogueSearchProviderRegistry registry =
          CatalogueSearchProviderRegistry(transport: transport, userAgent: 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)');
      final CatalogueSearchController controller = controllerFor(registry, _Clock(), _Local())
        ..setText('NORAD 25544')
        ..submit();
      await _pump();

      final CatalogueSearchSnapshot snapshot = controller.state.snapshot!;
      final CatalogueSearchSourceResult shown = snapshot.sources.firstWhere((CatalogueSearchSourceResult r) => r.sourceId == 'celestrak_satcat');
      expect((shown.state, shown.reason), (CatalogueSourceState.unavailable, FailureReason.denied));
      expect(snapshot.exactState, CatalogueExactState.unresolved);
      expect(snapshot.isConfirmedMiss, isFalse);
      expect(controller.state.retryable, isEmpty);
      expect(transport.asked, isEmpty);
    });

    test('a cleared operation answers through the registry and a validated miss is confirmed', () async {
      final _DiscoveryTransport transport = _DiscoveryTransport()..body = 'NO RECORDS';
      final CatalogueSearchProviderRegistry registry = CatalogueSearchProviderRegistry(
          transport: transport,
          clearance: CatalogueSearchClearance.of(<String>['celestrak_satcat_exact']),
          userAgent: 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)');
      final CatalogueSearchController controller = controllerFor(registry, _Clock(), _Local())
        ..setText('NORAD 25544')
        ..submit();
      await _pump();

      expect(transport.asked, hasLength(1));
      expect(controller.state.snapshot!.exactState, CatalogueExactState.confirmedMiss);
    });

    test('a superseded search cancels its queued exchange and aborts its active one', () async {
      final _DiscoveryTransport transport = _DiscoveryTransport()..hold = true;
      final CatalogueSearchProviderRegistry registry = CatalogueSearchProviderRegistry(
          transport: transport,
          clearance: CatalogueSearchClearance.of(<String>['celestrak_satcat_exact']),
          userAgent: 'Astr/1.0.0 (https://github.com/vansh-fyi/Astr)');
      final CatalogueSearchController controller = controllerFor(registry, _Clock(), _Local())
        ..setText('NORAD 25544')
        ..submit();
      await _pump();
      expect(transport.asked, hasLength(1));
      controller
        ..setText('NORAD 25545')
        ..submit();
      await _pump();
      // The first request was aborted, so the second one's turn came and it was sent.
      expect(transport.aborted, 1);
      expect(transport.asked, hasLength(2));

      controller.setText('NORAD 25546');
      await _pump();
      expect(transport.aborted, 2);
      // The third text was never submitted: nothing was queued or sent for it.
      expect(transport.asked, hasLength(2));

      controller.clear();
      await _pump();
      expect(controller.state, const CatalogueSearchState());
      expect(sat.aliasKey, '25544');
    });

    test('the app composition clears nothing', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final CatalogueSearchProviderRegistry registry = container.read(catalogueSearchProviderRegistryProvider);

      for (final CatalogueSearchOperation operation in CatalogueSearchProviderRegistry.operations) {
        expect(registry.availabilityOf(operation), CatalogueSearchAvailability.notCleared, reason: operation.id);
      }
    });
  });
}

/// An adapter in the way a later plan writes one: the registry is its only way out.
final class _RegistryRemote implements CatalogueRemoteSource {
  _RegistryRemote(this.registry, {this.bytes});

  final CatalogueSearchProviderRegistry registry;
  final int? bytes;

  @override
  String get id => 'celestrak_satcat';

  @override
  bool handles(CatalogueSearchQuery query) => query.namespace == AliasNamespace.norad;

  @override
  Future<CatalogueSearchSourceResult> search(CatalogueSearchQuery query, {required CatalogueCancelToken cancel, String? cursorToken}) async {
    final CatalogueSearchExchange exchange = await registry.exchange(
      CatalogueSearchProviderRegistry.celestrakSatcatExact,
      <String, String>{'CATNR': query.designation!, 'FORMAT': 'CSV'},
      cancellation: CatalogueSearchCancellation.of(cancel),
    );
    final CatalogueSearchSourceResult? status = exchange.statusResult(id, query);
    if (status != null) return status;
    // A validated empty answer for this exact query and release.
    return _result(id, query, CatalogueSourceState.noMatch, complete: true, release: 'satcat-fixture', bytes: exchange.bytes);
  }
}

/// A discovery transport that records the requests and can hold them until aborted.
final class _DiscoveryTransport implements IDiscoveryProviderTransport {
  final List<Uri> asked = <Uri>[];
  int aborted = 0;
  bool hold = false;
  String body = '';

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
    if (!hold) {
      onStatus?.call(200);
      return OrbitHttpResponse(200, body: Uint8List.fromList(body.codeUnits));
    }
    await abortTrigger;
    aborted++;
    throw const DiscoveryCancelled();
  }
}
