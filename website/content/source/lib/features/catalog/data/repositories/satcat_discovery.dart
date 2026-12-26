import 'dart:typed_data';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/namespaced_alias.dart' show AliasNamespace;
import '../../domain/identity/object_id.dart';
import 'catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'catalogue_search_provider_registry.dart';
import 'catalogue_search_repository.dart';
import 'celestrak_orbit_client.dart' show CelestrakCatalogueRecord, CelestrakParser, NoradCatalogNumber;
import 'orbit_provider_transport.dart' show OrbitTransportFault;

// Satellite identity discovery through the CelesTrak SATCAT
// (docs/catalogue-spec.md section 5, docs/orbit-provider-contracts.md, plan 18-07).
//
// It asks only through the provider gate in catalogue_search_provider_registry.dart,
// by two registered operations the owner clears one at a time:
// `celestrak_satcat_exact` for one explicit `NORAD n` or `SATCAT n` and
// `celestrak_satcat_name` for a name the person chose to search among satellites.
// Both belong to the `celestrak_satcat` service, which the orbit client
// (celestrak_orbit_client.dart) joins when it is built with `sharedWith`, and the
// gate asks that client's own durable record before every request (see
// [ICatalogueServicePolicy]): the same queue, the same 12-hour catalogue interval
// per number and per name, and the same investigation-only stop for every CelesTrak
// request of the app, which survives a restart and applies to queued work. A name is
// counted in that record as a SHA-256 digest of its lowercased, whitespace-collapsed
// text, never as the text (WR-06): the same name is asked of CelesTrak once in 12
// hours across a restart and after this adapter's memory forgot it, and reads as a
// pause (no Retry) in between, exactly as the same number does.
//
// What the adapter claims, and no more:
//
// * A SATCAT record is an identity. It says the object is catalogued, its name and
//   international designator, and whether the catalogue states a decay date. It
//   says nothing about whether current elements exist, so a record is shown with
//   or without a GP set, and no GP request is made for any candidate, ever.
// * An explicit number is confirmed only when the one record that comes back states
//   the number that was sent. Another number, several rows, an unreadable answer
//   or another header is an invalid answer, never a candidate and never a miss.
// * The documented empty text is an empty answer with no release, so it can never
//   confirm that an object does not exist (and the text itself is unverified).
// * A name search is a substring search at CelesTrak. Its rows are candidates that
//   are never exact. The provider's `MAX` is a hint only: the list is cut here at
//   the search bound whatever the provider returned, and a list that reaches the
//   bound is marked truncated, because nothing proves there were no more.
// * Nothing pages: a SATCAT answer has no continuation.
// * Three things can end a request without an answer, and the record treats them
//   differently. A request cancelled after it was counted and before it left (a
//   quick supersession) is forgotten and starts no wait: it reached nothing. A
//   connection that was tried and failed (offline) is forgotten and waits 5
//   seconds doubling to 15 minutes. A timeout or a broken answer stays counted
//   and waits, because it may have reached the server.
//
// Nothing here logs, stores or returns a query or a payload beyond the one result
// handed back to the repository.

/// The source id of both SATCAT operations and of the CelesTrak service queue.
const String kSatcatSourceId = 'celestrak_satcat';

/// The most rows a name answer is read for: the bound of one search. It is also
/// sent as `MAX`, which CelesTrak may exceed (an earlier probe returned seven rows
/// when asked for six).
const int kSatcatMaxRows = CatalogueSearchLimits.maxResults;

/// The longest name text sent (a proposal; CelesTrak states no limit).
const int kSatcatMaxNameChars = 64;

/// How long an answer is repeated without asking again, in memory. The SATCAT
/// changes once or twice a day and the policy asks for one request per update, so
/// this is the interval the durable record also enforces, per number and per name.
/// The durable record is the authority; this memory only repeats an answer inside
/// that interval, and costs no request.
const Duration kSatcatAnswerHold = Duration(hours: 12);

const int _kMemoEntries = 32;

String _collapse(String text) => text.trim().split(RegExp(r'\s+')).join(' ');

/// The identity key a SATCAT record merges on: the station keeps its own Astr ID,
/// every other object is `norad:<number>` until one is bound.
String satcatIdentityKey(NoradCatalogNumber number) =>
    number.value == kIssNoradNumber ? kIssObjectId : '${AliasNamespace.norad.wire}:${number.value}';

/// What a request is for, decided before anything is sent.
final class _Request {
  const _Request.exact(NoradCatalogNumber this.number) : name = null;

  const _Request.name(String text)
      : number = null,
        name = text;

  final NoradCatalogNumber? number;
  final String? name;

  bool get isExact => number != null;

  CatalogueSearchOperation get gate =>
      isExact ? CatalogueSearchProviderRegistry.celestrakSatcatExact : CatalogueSearchProviderRegistry.celestrakSatcatName;

  Map<String, String> get parameters => isExact
      ? <String, String>{'CATNR': number!.value, 'FORMAT': 'CSV'}
      : <String, String>{'NAME': name!, 'FORMAT': 'CSV', 'MAX': '$kSatcatMaxRows'};

  /// What an answer is remembered under.
  String get memoKey => isExact ? 'exact:${number!.value}' : 'name:${name!.toLowerCase()}';
}

typedef _Memo = ({List<CelestrakCatalogueRecord> records, DateTime at});

/// Exact SATCAT numbers and explicit name search for satellites through CelesTrak.
final class SatcatDiscovery implements CatalogueRemoteSource, CatalogueRemoteSourcePolicy {
  SatcatDiscovery({required CatalogueSearchProviderRegistry registry, DateTime Function()? now})
      : _registry = registry,
        _now = now ?? DateTime.now;

  final CatalogueSearchProviderRegistry _registry;
  final DateTime Function() _now;
  final Map<String, _Memo> _memo = <String, _Memo>{};

  @override
  String get id => kSatcatSourceId;

  @override
  Set<String> get memberIds => <String>{kSatcatSourceId};

  /// A number the device already holds is not sent; a name the person chose to
  /// search online always is.
  @override
  bool yieldsToLocalExact(CatalogueSearchQuery query) => _isExact(query);

  bool _isExact(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.satcat && query.isExplicitDesignation && query.designation != null;

  bool _isNameSearch(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.nameCandidates && query.onlineFamily == ObjectFamily.artificialSatellite;

  @override
  bool handles(CatalogueSearchQuery query) => _isExact(query) || _isNameSearch(query);

  /// A name CelesTrak can search once: two or more characters and at most
  /// [kSatcatMaxNameChars]. A shorter text would match thousands of objects.
  static bool searchableName(String text) => text.length >= 2 && text.length <= kSatcatMaxNameChars;

  _Request? _requestFor(CatalogueSearchQuery query) {
    if (_isExact(query)) {
      final NoradCatalogNumber? number = NoradCatalogNumber.tryParse(query.designation!);
      return number == null ? null : _Request.exact(number);
    }
    if (_isNameSearch(query)) {
      final String text = _collapse(query.input);
      return searchableName(text) ? _Request.name(text) : null;
    }
    return null;
  }

  @override
  Future<CatalogueSearchSourceResult> search(
    CatalogueSearchQuery query, {
    required CatalogueCancelToken cancel,
    String? cursorToken,
  }) async {
    // A SATCAT answer has no continuation, so no cursor was ever issued by this source.
    final _Request? request = cursorToken != null ? null : _requestFor(query);
    if (request == null) return _status(query, CatalogueSourceState.unsupported, FailureReason.unsupportedRequest);
    final _Memo? held = _memo[request.memoKey];
    if (held != null && _now().difference(held.at).abs() < kSatcatAnswerHold) {
      // Repeated without a request: nothing was transferred.
      return _answer(query, request, held.records, 0);
    }
    _memo.remove(request.memoKey);
    return _ask(query, request, cancel);
  }

  CatalogueSearchSourceResult _status(
    CatalogueSearchQuery query,
    CatalogueSourceState state,
    FailureReason? reason, {
    int bytes = 0,
    bool truncated = false,
  }) =>
      CatalogueSearchSourceResult(
        sourceId: id,
        state: state,
        mode: query.mode,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        reason: reason,
        truncated: truncated,
        bytes: bytes,
      );

  Future<CatalogueSearchSourceResult> _ask(CatalogueSearchQuery query, _Request request, CatalogueCancelToken cancel) async {
    final CatalogueSearchExchange exchange = await _registry.exchange(
      request.gate,
      request.parameters,
      cancellation: CatalogueSearchCancellation.of(cancel),
    );
    if (exchange.outcome == CatalogueSearchExchangeOutcome.answered && exchange.status != 200) {
      // Any status but 200 stops CelesTrak for everyone: shown as a pause, never as a failure to retry.
      return _status(query, CatalogueSourceState.rateLimited, FailureReason.rateLimited);
    }
    if (exchange.outcome == CatalogueSearchExchangeOutcome.tooLarge && !request.isExact) {
      // More matches than the answer may hold: a refinement is needed, and nothing partial is read.
      return _status(query, CatalogueSourceState.unsupported, FailureReason.unsupportedRequest,
          bytes: kCatalogueDiscoveryResponseMaxBytes, truncated: true);
    }
    final CatalogueSearchSourceResult? failure = exchange.statusResult(id, query);
    if (failure != null) return failure;
    final Uint8List? body = exchange.body;
    if (body == null) return _status(query, CatalogueSourceState.invalidResponse, FailureReason.malformedResponse);
    final List<CelestrakCatalogueRecord> records;
    try {
      records = CelestrakParser.satcatRecords(body);
    } on FormatException {
      return _status(query, CatalogueSourceState.invalidResponse, FailureReason.malformedResponse, bytes: body.length);
    }
    // An exact answer is one record for the number sent; another number or several rows is no identity.
    if (request.isExact && (records.length > 1 || (records.length == 1 && records.single.number != request.number))) {
      return _status(query, CatalogueSourceState.invalidResponse, FailureReason.malformedResponse, bytes: body.length);
    }
    if (_memo.length >= _kMemoEntries) _memo.remove(_memo.keys.first);
    _memo[request.memoKey] = (records: records, at: _now());
    return _answer(query, request, records, body.length);
  }

  CatalogueSearchSourceResult _answer(
    CatalogueSearchQuery query,
    _Request request,
    List<CelestrakCatalogueRecord> records,
    int bytes,
  ) {
    if (records.isEmpty) {
      // CelesTrak holds nothing under this text; that is no release and no proof that nothing exists.
      return CatalogueSearchSourceResult(
        sourceId: id,
        state: CatalogueSourceState.noMatch,
        mode: query.mode,
        queryKey: query.aliasKey,
        namespace: query.namespace,
        bytes: bytes,
      );
    }
    final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[
      for (final CelestrakCatalogueRecord record in records.take(kSatcatMaxRows)) _candidate(record, request),
    ];
    // MAX is only a hint: more than the bound is cut, and a list that fills it may have had more.
    final bool truncated = !request.isExact && records.length >= kSatcatMaxRows;
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      truncated: truncated,
      bytes: bytes,
      candidates: rows,
    );
  }

  CatalogueSearchCandidate _candidate(CelestrakCatalogueRecord record, _Request request) {
    final bool station = record.number.value == kIssNoradNumber;
    final String? decayed = record.decayedOn == null ? null : _date(record.decayedOn!);
    return CatalogueSearchCandidate(
      identityKey: satcatIdentityKey(record.number),
      id: station ? ObjectId.parse(kIssObjectId) : null,
      displayName: record.name,
      family: ObjectFamily.artificialSatellite,
      // A name is a substring search, never an identity; a number is the identity asked for.
      kind: request.isExact ? CatalogueMatchKind.exact : CatalogueMatchKind.prefix,
      sourceId: id,
      matchedText: 'NORAD ${record.number.value}',
      namespace: AliasNamespace.norad,
      provenance: decayed == null ? 'CelesTrak SATCAT' : 'CelesTrak SATCAT, decayed $decayed',
    );
  }

  static String _date(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

/// A service policy whose owner is built later: the app's CelesTrak client needs
/// the transport and an asynchronous version lookup, but the gate that asks it
/// is built first. A load that fails or throws leaves the service without a
/// readable record, so no request leaves.
final class DeferredCatalogueServicePolicy implements ICatalogueServicePolicy {
  const DeferredCatalogueServicePolicy(this._load);

  final Future<ICatalogueServicePolicy> Function() _load;

  @override
  Future<CatalogueServiceAdmission> admit(CatalogueSearchOperation operation, Map<String, String> parameters) async {
    try {
      return await (await _load()).admit(operation, parameters);
    } on Object {
      return CatalogueServiceAdmission.policyUnavailable;
    }
  }

  @override
  Future<void> reportStatus(CatalogueSearchOperation operation, Map<String, String> parameters, int status) async =>
      (await _load()).reportStatus(operation, parameters, status);

  @override
  Future<void> reportNoAnswer(
          CatalogueSearchOperation operation, Map<String, String> parameters, OrbitTransportFault fault) async =>
      (await _load()).reportNoAnswer(operation, parameters, fault);

  @override
  Future<void> reportNotSent(CatalogueSearchOperation operation, Map<String, String> parameters) async =>
      (await _load()).reportNotSent(operation, parameters);
}

/// The SATCAT adapter for the production search dispatcher. It shares [registry],
/// so each exchange is gated, queued with the orbit client's, counted in the
/// durable CelesTrak record and cancelled by it. With a registry that clears
/// nothing, Satellites read as unavailable and no connection is opened.
List<CatalogueRemoteSource> satelliteDiscoverySources(CatalogueSearchProviderRegistry registry) =>
    <CatalogueRemoteSource>[SatcatDiscovery(registry: registry)];
