import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/namespaced_alias.dart' show AliasNamespace;
import 'catalogue_name_hold.dart';
import 'catalogue_search_provider_registry.dart';
import 'catalogue_search_repository.dart';
import 'sbdb_orbit_client.dart' show SbdbOrbitParser, SbdbTarget;

// Small-body discovery through the JPL SBDB lookup API (docs/catalogue-spec.md
// section 5, docs/orbit-provider-contracts.md, plan 18-06).
//
// It asks only through the provider gate in catalogue_search_provider_registry.dart,
// by two registered operations the owner clears one at a time: `jpl_sbdb_exact`
// for one recognised designation and `jpl_sbdb_name` for a name the person
// chose to search among Small bodies. Both belong to the `jpl_sbdb` service
// queue, which the orbit client (sbdb_orbit_client.dart) also uses when it is
// built with `sharedWith`: one JPL request is open at a time whoever asked, and
// a wait that either starts holds the other back.
//
// What the adapter claims, and no more:
//
// * A recognised designation (`C/2025 R3`, `73P-B`, `3I/ATLAS`, `2004 MN4`, an
//   asteroid number written `MPC433`) becomes one exact request in JPL's own
//   syntax. The one object that comes back is an exact row only if its own
//   primary designation is the one that was sent; any other object is a labelled
//   possible match, because a correction needs the person's selection.
// * A name is sent only after the person chose Small bodies. One object is JPL's
//   own resolution of the text. Several objects are a list of candidates: they
//   keep JPL's designation (`pdes`) and full name, stay separate (the parent and
//   each fragment of one comet are different rows), are never exact and never
//   collapsed to one guess.
// * JPL's list has no continuation, so nothing pages. A list past the row bound,
//   a row whose designation this app cannot send back, or an answer past the byte
//   bound is truncated or unsupported, never complete.
// * One tapped candidate is followed by [SbdbDiscovery.follow], which sends one
//   exact request for that designation and nothing else. A list never starts a
//   request per row.
// * The orbit's H and M1 are not read here: the request asks for no physical
//   parameters, and no row carries a magnitude. They are absolute magnitudes in
//   any case, never an apparent visual one.
// * An answer that names no object is `noMatch` without a release, so it can
//   never confirm that an object does not exist.
// * A name search is repeated from a short in-memory hold (catalogue_name_hold.dart:
//   5 minutes, 16 entries, both proposals) when the last answer to the same text
//   was a match or a clean no match. The repeat costs no request and reports zero
//   bytes. An outage, a rate limit, a timeout, no connection, an unsupported or
//   unreadable answer and a cancelled search are never held, and an exact
//   designation and a followed candidate never read or keep: they always ask.
//
// Nothing here logs, stores or returns a query or a payload beyond the one
// result handed back to the repository.

/// The source id of both JPL operations and of the orbit client's service queue.
const String kSbdbSourceId = 'jpl_sbdb';

/// The most rows a list is read for: the bound of one search, so a longer list is
/// shown cut and marked truncated.
const int kSbdbMaxListRows = CatalogueSearchLimits.maxResults;

/// The most list entries an answer may hold before it is refused as unreadable.
/// The byte bound already limits the body; this bounds the work.
const int kSbdbMaxListEntries = 1000;

/// The longest name text sent (a proposal; JPL states no limit).
const int kSbdbMaxNameChars = 64;

const int _kNameBytes = 200;

/// What a JPL answer came to once read.
enum SbdbEnvelopeKind {
  /// One object.
  object,

  /// More than one object: the list of what matched.
  list,

  /// JPL said that it found no object.
  notFound,

  /// HTTP 200 carrying a message that is not an answer.
  serviceError,

  /// Not the documented JSON, another API version, or past a bound.
  malformed,
}

/// The identity JPL states for one object: its SPK ID, its primary designation
/// (with the letter an unnumbered comet's `des` leaves off restored) and its
/// full name.
final class SbdbObjectIdentity {
  const SbdbObjectIdentity({required this.spkId, required this.designation, required this.fullName});

  final String spkId;
  final String designation;
  final String fullName;
}

/// One entry of a list: the designation a follow-up sends, and the full name.
final class SbdbListEntry {
  const SbdbListEntry({required this.designation, required this.name});

  final String designation;
  final String name;
}

/// A read JPL answer.
final class SbdbEnvelope {
  const SbdbEnvelope(this.kind, {this.object, this.entries = const <SbdbListEntry>[]});

  final SbdbEnvelopeKind kind;

  /// Only for [SbdbEnvelopeKind.object].
  final SbdbObjectIdentity? object;

  /// Only for [SbdbEnvelopeKind.list], in JPL's order.
  final List<SbdbListEntry> entries;
}

final RegExp _kDigits = RegExp(r'^[0-9]{1,9}$');
final RegExp _kProvisional = RegExp(r'^[0-9]{4} [A-Z]{1,2}[0-9]{0,4}(-[A-Z]{1,2})?$');
const String _kNotFound = 'specified object was not found';

String? _text(Object? value) => value is String && value.isNotEmpty ? value : null;

bool _nameFits(String name) => name.isNotEmpty && utf8.encode(name).length <= _kNameBytes;

/// Reads a JPL SBDB lookup answer of API version 1.3 for [status] (200, or 300
/// for a list of several objects).
///
/// The reader is separate from the orbit reader on purpose: it keeps what the
/// orbit reader refuses (a list) and reads none of the orbit. A document is
/// trusted only if it states this API version and source, so a changed format
/// is unreadable and never an empty answer. An empty list, an object that
/// states no usable identity, two entries for one designation and a list past
/// [kSbdbMaxListEntries] are unreadable too.
SbdbEnvelope parseSbdbDiscovery(Uint8List body, {required int status}) {
  const SbdbEnvelope malformed = SbdbEnvelope(SbdbEnvelopeKind.malformed);
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(body));
  } on FormatException {
    return malformed;
  }
  if (decoded is! Map<String, Object?>) return malformed;
  // JPL's own "no such object" reply is a bare error document with no signature block, so it is read
  // first and only in that exact shape: the message, the code JPL puts in it, and nothing else.
  if (decoded['message'] == _kNotFound &&
      !decoded.containsKey('signature') &&
      !decoded.containsKey('list') &&
      !decoded.containsKey('object') &&
      !decoded.containsKey('orbit') &&
      decoded['code'] == '200') {
    return const SbdbEnvelope(SbdbEnvelopeKind.notFound);
  }
  final Object? signature = decoded['signature'];
  if (signature is! Map<String, Object?> ||
      signature['version'] != SbdbOrbitParser.apiVersion ||
      signature['source'] != SbdbOrbitParser.apiSource) {
    return malformed;
  }

  if (decoded.containsKey('list')) {
    if (decoded.containsKey('object')) return malformed;
    final Object? raw = decoded['list'];
    if (raw is! List<Object?> || raw.isEmpty || raw.length > kSbdbMaxListEntries) return malformed;
    final List<SbdbListEntry> entries = <SbdbListEntry>[];
    final Set<String> seen = <String>{};
    for (final Object? item in raw) {
      if (item is! Map<String, Object?>) return malformed;
      final String? designation = _text(item['pdes']);
      final String? name = _text(item['name'])?.trim();
      if (designation == null || name == null || !_nameFits(name) || !_nameFits(designation)) return malformed;
      if (!seen.add(catalogueNormalise(designation))) return malformed;
      entries.add(SbdbListEntry(designation: designation, name: name));
    }
    return SbdbEnvelope(SbdbEnvelopeKind.list, entries: List<SbdbListEntry>.unmodifiable(entries));
  }
  if (status == 300) return malformed; // a list was promised

  if (decoded.containsKey('object')) {
    final Object? raw = decoded['object'];
    if (raw is! Map<String, Object?>) return malformed;
    final String? spkId = _text(raw['spkid']);
    final String? primary = _text(raw['des']);
    final String? name = _text(raw['fullname'])?.trim();
    final String? kind = _text(raw['kind']);
    if (spkId == null || !_kDigits.hasMatch(spkId) || primary == null || name == null || !_nameFits(name)) return malformed;
    if (kind == null || !<String>{'an', 'au', 'cn', 'cu'}.contains(kind)) return malformed;
    // JPL leaves the letter off an unnumbered comet's designation.
    final Object? prefix = raw['prefix'];
    final String designation = kind == 'cu' && prefix is String && _kProvisional.hasMatch(primary) ? '$prefix/$primary' : primary;
    return SbdbEnvelope(
      SbdbEnvelopeKind.object,
      object: SbdbObjectIdentity(spkId: spkId, designation: designation, fullName: name),
    );
  }

  final Object? message = decoded['message'];
  if (message is String) {
    return message == _kNotFound && !decoded.containsKey('orbit')
        ? const SbdbEnvelope(SbdbEnvelopeKind.notFound)
        : const SbdbEnvelope(SbdbEnvelopeKind.serviceError);
  }
  return decoded.containsKey('error') || decoded.containsKey('code') ? const SbdbEnvelope(SbdbEnvelopeKind.serviceError) : malformed;
}

String _collapse(String text) => text.trim().split(RegExp(r'\s+')).join(' ');

/// The designation in the form JPL's `des` takes, or null when the grammar's
/// designation is not one this app may send. An interstellar object is sent by
/// its number (`3I`), because the name after the slash is not part of JPL's
/// designation.
String? sbdbProviderDesignation(String designation) {
  final RegExpMatch? interstellar = RegExp(r'^([1-9][0-9]{0,3}I)/.+$', dotAll: true).firstMatch(designation);
  return SbdbTarget.designation(interstellar == null ? designation : interstellar[1]!)?.value;
}

/// The explicit small-body form of [designation] the shared grammar reads back:
/// a bare asteroid number is written `MPC<number>`, every other designation is
/// its own explicit form.
String _explicitForm(String designation) => RegExp(r'^[0-9]+$').hasMatch(designation) ? 'MPC$designation' : designation;

/// What a request is for, decided before anything is sent.
final class _Request {
  const _Request.exact(String value)
      : exactValue = value,
        name = null;

  const _Request.name(String text)
      : exactValue = null,
        name = text;

  /// The designation sent as `des`, for an exact request.
  final String? exactValue;

  /// The name sent as `sstr`, for a name request.
  final String? name;

  bool get isExact => exactValue != null;

  CatalogueSearchOperation get gate =>
      isExact ? CatalogueSearchProviderRegistry.jplSbdbExact : CatalogueSearchProviderRegistry.jplSbdbName;

  Map<String, String> get parameters => isExact ? <String, String>{'des': exactValue!} : <String, String>{'sstr': name!};
}

/// Exact designations and explicit name search for Small bodies through JPL SBDB.
final class SbdbDiscovery implements CatalogueRemoteSource, CatalogueRemoteSourcePolicy {
  SbdbDiscovery({required CatalogueSearchProviderRegistry registry, DateTime Function()? now})
      : _registry = registry,
        _hold = CatalogueNameHold(now: now);

  final CatalogueSearchProviderRegistry _registry;

  /// The short in-memory repeat of a name answer; never read or kept for an exact
  /// designation or a followed candidate.
  final CatalogueNameHold _hold;

  @override
  String get id => kSbdbSourceId;

  @override
  Set<String> get memberIds => <String>{kSbdbSourceId};

  /// A designation the installed release already holds is not sent; a name the
  /// person chose to search online always is.
  @override
  bool yieldsToLocalExact(CatalogueSearchQuery query) => _isExact(query);

  bool _isExact(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.smallBody && query.isExplicitDesignation && query.designation != null;

  bool _isNameSearch(CatalogueSearchQuery query) =>
      query.asksFamily(ObjectFamily.smallBody);

  @override
  bool handles(CatalogueSearchQuery query) => _isExact(query) || _isNameSearch(query);

  /// A name JPL can search once: two or more characters, at most
  /// [kSbdbMaxNameChars], and no wildcard. The documentation allows `*` and asks
  /// for the Query API instead, whose paging and filtering of a name are not
  /// established, so a wildcard is not sent.
  static bool searchableName(String text) =>
      text.length >= 2 && text.length <= kSbdbMaxNameChars && !RegExp(r'[*?%~\\]').hasMatch(text);

  _Request? _requestFor(CatalogueSearchQuery query) {
    if (_isExact(query)) {
      final String? value = sbdbProviderDesignation(query.designation!);
      return value == null ? null : _Request.exact(value);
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
    // JPL's list has no continuation, so no cursor was ever issued by this source.
    final _Request? request = cursorToken != null ? null : _requestFor(query);
    if (request == null) return _status(query, CatalogueSourceState.unsupported, FailureReason.unsupportedRequest);
    // Only a name search is repeated from the hold: an exact designation is an
    // explicit lookup and always asks (and so does [follow]).
    if (request.isExact) return _ask(query, request, cancel);
    final String key = CatalogueNameHold.keyFor(request.gate.id, query.onlineFamily, request.name!);
    final CatalogueSearchSourceResult? held = _hold.read(key, query);
    if (held != null) return held;
    final CatalogueSearchSourceResult result = await _ask(query, request, cancel);
    _hold.keep(key, result);
    return result;
  }

  /// Follows one candidate the person selected: one exact request for its own
  /// designation, never a request per row. A candidate this source did not give,
  /// or whose designation cannot be sent, sends nothing and reads `unsupported`.
  ///
  /// The answer is an exact row for the designation JPL states, which is the
  /// validated identity the candidate stood for.
  Future<CatalogueSearchSourceResult> follow(
    CatalogueSearchCandidate selected, {
    required CatalogueCancelToken cancel,
  }) async {
    final String? designation = selected.matchedText;
    final String? value = designation == null ? null : sbdbProviderDesignation(designation);
    final CatalogueSearchQuery? query =
        value == null || selected.sourceId != id || selected.namespace != AliasNamespace.sbdb
            ? null
            : CatalogueSearchQuery.parse(_explicitForm(value));
    if (query == null || !_isExact(query) || query.designation != value) {
      return catalogueSourceStatus(
        id,
        CatalogueSearchQuery.parse(selected.matchedText ?? selected.displayName),
        CatalogueSourceState.unsupported,
        reason: FailureReason.unsupportedRequest,
      );
    }
    return _ask(query, _Request.exact(value!), cancel);
  }

  CatalogueSearchSourceResult _status(CatalogueSearchQuery query, CatalogueSourceState state, FailureReason? reason, {int bytes = 0, bool truncated = false}) =>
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
    final bool answered = exchange.outcome == CatalogueSearchExchangeOutcome.answered;
    final int status = exchange.status ?? 0;
    // JPL answers a request it cannot read with 400 or 405: it will not answer this form of request.
    if (answered && (status == 400 || status == 405)) {
      return _status(query, CatalogueSourceState.unsupported, FailureReason.unsupportedRequest);
    }
    // HTTP 300 is the ordinary answer to a search that matched several objects.
    final bool listed = answered && request.gate.answerStatuses.contains(status);
    if (!listed) {
      if (exchange.outcome == CatalogueSearchExchangeOutcome.tooLarge && !request.isExact) {
        // More matches than the answer may hold: a refinement is needed, and nothing partial is read.
        return _status(query, CatalogueSourceState.unsupported, FailureReason.unsupportedRequest,
            bytes: kCatalogueDiscoveryResponseMaxBytes, truncated: true);
      }
      final CatalogueSearchSourceResult? failure = exchange.statusResult(id, query);
      if (failure != null) return failure;
    }
    final Uint8List? body = exchange.body;
    if (body == null) return _status(query, CatalogueSourceState.invalidResponse, FailureReason.malformedResponse);
    return _read(query, request, body, status);
  }

  CatalogueSearchSourceResult _read(CatalogueSearchQuery query, _Request request, Uint8List body, int status) {
    final SbdbEnvelope envelope = parseSbdbDiscovery(body, status: status);
    switch (envelope.kind) {
      case SbdbEnvelopeKind.malformed:
        return _status(query, CatalogueSourceState.invalidResponse, FailureReason.malformedResponse, bytes: body.length);
      case SbdbEnvelopeKind.serviceError:
        return _status(query, CatalogueSourceState.unavailable, FailureReason.providerUnavailable, bytes: body.length);
      case SbdbEnvelopeKind.notFound:
        // JPL holds nothing under this text; that is no release and no proof that nothing exists.
        return CatalogueSearchSourceResult(
          sourceId: id,
          state: CatalogueSourceState.noMatch,
          mode: query.mode,
          queryKey: query.aliasKey,
          namespace: query.namespace,
          bytes: body.length,
        );
      case SbdbEnvelopeKind.object:
        return _object(query, request, envelope.object!, body.length);
      case SbdbEnvelopeKind.list:
        return _list(query, envelope.entries, body.length);
    }
  }

  static String _identityKey(String designation) => '${AliasNamespace.sbdb.wire}:${catalogueNormalise(designation)}';

  CatalogueSearchSourceResult _object(CatalogueSearchQuery query, _Request request, SbdbObjectIdentity object, int bytes) {
    // A name search is JPL's own resolution of the text. An exact request is
    // confirmed only when the object states the designation that was sent;
    // another object is a possible match that the person must select.
    final bool confirmed = !request.isExact || catalogueNormalise(object.designation) == catalogueNormalise(request.exactValue!);
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      bytes: bytes,
      candidates: <CatalogueSearchCandidate>[
        CatalogueSearchCandidate(
          identityKey: _identityKey(object.designation),
          displayName: object.fullName,
          family: ObjectFamily.smallBody,
          kind: confirmed ? CatalogueMatchKind.exact : CatalogueMatchKind.typo,
          sourceId: id,
          matchedText: object.designation,
          namespace: AliasNamespace.sbdb,
          provenance: 'JPL Small-Body Database',
        ),
      ],
    );
  }

  CatalogueSearchSourceResult _list(CatalogueSearchQuery query, List<SbdbListEntry> entries, int bytes) {
    // Every row stays a candidate: never exact, and each keeps JPL's own designation
    // (a comet's fragments are rows of their own) and full name. A row whose designation
    // this app cannot send back could not be followed, so it is withheld and the answer
    // is marked truncated rather than shown as a row that cannot be opened.
    final List<CatalogueSearchCandidate> rows = <CatalogueSearchCandidate>[];
    bool truncated = false;
    for (final SbdbListEntry entry in entries) {
      if (sbdbProviderDesignation(entry.designation) == null) {
        truncated = true;
        continue;
      }
      if (rows.length >= kSbdbMaxListRows) {
        truncated = true;
        break;
      }
      rows.add(CatalogueSearchCandidate(
        identityKey: _identityKey(entry.designation),
        displayName: entry.name,
        family: ObjectFamily.smallBody,
        kind: CatalogueMatchKind.prefix,
        sourceId: id,
        matchedText: entry.designation,
        namespace: AliasNamespace.sbdb,
        provenance: 'JPL Small-Body Database (matches of the text)',
      ));
    }
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: rows.isEmpty ? CatalogueSourceState.unsupported : CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      reason: rows.isEmpty ? FailureReason.unsupportedRequest : null,
      truncated: truncated,
      bytes: bytes,
      candidates: rows,
    );
  }
}

/// The small-body adapter for the production search dispatcher. It shares
/// [registry], so each exchange is gated, queued with the orbit client's and
/// cancelled by it. With a registry that clears nothing, Small bodies read as
/// unavailable and no connection is opened.
List<CatalogueRemoteSource> smallBodyDiscoverySources(CatalogueSearchProviderRegistry registry) =>
    <CatalogueRemoteSource>[SbdbDiscovery(registry: registry)];
