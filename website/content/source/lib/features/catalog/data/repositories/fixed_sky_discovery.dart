import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';
import '../../domain/identity/namespaced_alias.dart' show AliasNamespace;
import 'catalogue_search_provider_registry.dart';
import 'catalogue_search_repository.dart';

// Fixed-sky discovery: Sesame name and designation resolution (docs/catalogue-spec.md
// section 5, plan 18-05).
//
// The adapter asks only through the provider gate in
// catalogue_search_provider_registry.dart. They name a registered operation and
// pass parameters; they never build an address, and an operation the owner has
// not cleared opens no connection and reads as visibly unavailable, never a miss.
//
// What it claims, and no more: Sesame resolves one typed name or one explicit
// M, NGC, IC, PGC or HIP designation to the objects its resolvers (Simbad, NED,
// VizieR) name. It is a resolver, not a candidate search: a prefix, a wildcard,
// a typo guess and an exhaustive listing are unsupported, and a name answer is
// never a complete scope. An empty designation answer is a scoped miss only when
// a release with proof has been declared for the designation operation, and none
// is declared by the app.
//
// Nothing here logs, stores or returns a query or a payload beyond the one
// result handed back to the repository.

/// The source id of both Sesame operations.
const String kSesameSourceId = 'sesame';

/// The longest wait for one adapter: the gate's own 10 seconds for a request,
/// with a margin. A proposal; the repository's own backstop must not cut a
/// request short.
const Duration kFixedSkyRemoteTimeout = Duration(seconds: 12);

/// The most distinct objects one Sesame answer is allowed to name.
const int kSesameMaxRecords = 8;

const int _kSesameMaxLines = 2000;
const int _kSesameMaxLineChars = 512;
const int _kSesameMaxAliases = 200;

// ---------------------------------------------------------------------------
// Sesame response
// ---------------------------------------------------------------------------

/// One object that one or more Sesame resolvers named.
final class SesameRecord {
  const SesameRecord({
    required this.resolvers,
    required this.mainId,
    required this.aliases,
    required this.objectType,
    required this.raDegrees,
    required this.decDegrees,
  });

  /// The resolver letters that named it (`S` Simbad, `N` NED, `V` VizieR).
  final Set<String> resolvers;

  /// The identifier the resolver gave as the main one.
  final String mainId;

  /// Every identifier, the main one included.
  final Set<String> aliases;

  /// The resolver's object type code, or null.
  final String? objectType;
  final double raDegrees;
  final double decDegrees;
}

/// What a Sesame answer came to once read.
enum SesameEnvelopeKind {
  /// One or more objects.
  records,

  /// Every resolver said that it found nothing, and the answer was complete.
  notFound,

  /// HTTP 200 carrying a service error, or a resolver that failed without
  /// proving that nothing exists.
  serviceError,

  /// Not the documented text, truncated, or past a bound.
  malformed,
}

/// A read Sesame answer.
final class SesameEnvelope {
  const SesameEnvelope(this.kind, [this.records = const <SesameRecord>[]]);

  final SesameEnvelopeKind kind;

  /// Distinct objects, only for [SesameEnvelopeKind.records].
  final List<SesameRecord> records;
}

/// The resolver letters in plain words.
const Map<String, String> kSesameResolverNames = <String, String>{'S': 'Simbad', 'N': 'NED', 'V': 'VizieR'};

final RegExp _kResolverLine = RegExp('^#=([A-Za-z])=');
final RegExp _kErrorLine = RegExp(r'^#!([A-Za-z]*)!:\s*(.*)$');
final RegExp _kNothingFound = RegExp(r'^(nothing found|no known catalog could be found)\b', caseSensitive: false);

final class _Builder {
  String? main;
  String? type;
  double? ra;
  double? dec;
  bool coordinatesBad = false;
  final Set<String> aliases = <String>{};
  bool notFound = false;
  bool failed = false;

  bool get hasNames => main != null || aliases.isNotEmpty;
}

String _collapse(String text) => text.trim().split(RegExp(r'\s+')).join(' ');

/// Reads a Sesame plain-text answer (`-oI`, resolvers S, N and V).
///
/// The text is trusted only when it ends with the `#====Done` line, so a cut
/// answer is malformed and never an empty one. A resolver that names an object
/// must give coordinates inside the sky. A resolver that says "Nothing found"
/// proves nothing for the resolvers that failed. Objects are merged only when
/// they share a normalised identifier and sit within 0.1 degrees; two resolvers
/// that name different objects leave two records, so the ambiguity survives.
SesameEnvelope parseSesameResponse(Uint8List body) {
  final String text;
  try {
    text = utf8.decode(body);
  } on FormatException {
    return const SesameEnvelope(SesameEnvelopeKind.malformed);
  }
  final List<String> lines = const LineSplitter().convert(text);
  if (lines.length > _kSesameMaxLines) return const SesameEnvelope(SesameEnvelopeKind.malformed);
  final Map<String, _Builder> resolvers = <String, _Builder>{};
  _Builder? current;
  bool done = false;
  bool generalNotFound = false;
  bool generalFailed = false;
  for (final String raw in lines) {
    if (raw.length > _kSesameMaxLineChars) return const SesameEnvelope(SesameEnvelopeKind.malformed);
    final String line = raw.trimRight();
    if (line.startsWith('#====Done')) {
      done = true;
      continue;
    }
    final RegExpMatch? resolver = _kResolverLine.firstMatch(line);
    if (resolver != null) {
      current = resolvers.putIfAbsent(resolver[1]!.toUpperCase(), _Builder.new);
      continue;
    }
    final RegExpMatch? error = _kErrorLine.firstMatch(line);
    if (error != null) {
      final bool nothing = _kNothingFound.hasMatch(error[2]!.trim());
      final String code = error[1]!.toUpperCase();
      if (code.isEmpty) {
        nothing ? generalNotFound = true : generalFailed = true;
      } else {
        final _Builder builder = resolvers.putIfAbsent(code, _Builder.new);
        nothing ? builder.notFound = true : builder.failed = true;
      }
      continue;
    }
    final _Builder? into = current;
    if (into == null) continue;
    if (line.startsWith('%J ')) {
      final List<String> parts = line.substring(3).trim().split(RegExp(r'\s+'));
      final double? ra = parts.isNotEmpty ? double.tryParse(parts[0]) : null;
      final double? dec = parts.length > 1 ? double.tryParse(parts[1]) : null;
      if (ra == null || dec == null || !ra.isFinite || !dec.isFinite || ra < 0 || ra >= 360 || dec < -90 || dec > 90) {
        into.coordinatesBad = true;
      } else if (into.ra == null) {
        into
          ..ra = ra
          ..dec = dec;
      }
    } else if (line.startsWith('%I.0 ')) {
      into.main ??= _collapse(line.substring(5));
    } else if (line.startsWith('%I ')) {
      final String alias = _collapse(line.substring(3));
      if (alias.isNotEmpty) into.aliases.add(alias);
      if (into.aliases.length > _kSesameMaxAliases) return const SesameEnvelope(SesameEnvelopeKind.malformed);
    } else if (line.startsWith('%C.0 ') || line.startsWith('%C ')) {
      final String type = _collapse(line.substring(line.startsWith('%C.0 ') ? 5 : 3));
      if (type.isNotEmpty) into.type ??= type.split(' ').first;
    }
  }
  if (!done) return const SesameEnvelope(SesameEnvelopeKind.malformed);

  final List<SesameRecord> found = <SesameRecord>[];
  bool anyFailed = generalFailed;
  bool everyNotFound = resolvers.isNotEmpty || generalNotFound;
  for (final MapEntry<String, _Builder> entry in resolvers.entries) {
    final _Builder b = entry.value;
    if (b.hasNames || b.ra != null) {
      // Names without a usable position, or a position without names, are not an object.
      if (b.coordinatesBad || b.ra == null || !b.hasNames) return const SesameEnvelope(SesameEnvelopeKind.malformed);
      final String main = b.main ?? b.aliases.first;
      found.add(SesameRecord(
        resolvers: <String>{entry.key},
        mainId: main,
        aliases: <String>{main, ...b.aliases},
        objectType: b.type,
        raDegrees: b.ra!,
        decDegrees: b.dec!,
      ));
      everyNotFound = false;
    } else if (b.failed) {
      anyFailed = true;
      everyNotFound = false;
    } else if (!b.notFound && !generalNotFound) {
      // A resolver that said nothing at all proved nothing.
      return const SesameEnvelope(SesameEnvelopeKind.malformed);
    }
  }
  if (found.isNotEmpty) {
    final List<SesameRecord> merged = _mergeRecords(found);
    if (merged.length > kSesameMaxRecords) return const SesameEnvelope(SesameEnvelopeKind.malformed);
    return SesameEnvelope(SesameEnvelopeKind.records, merged);
  }
  if (anyFailed) return const SesameEnvelope(SesameEnvelopeKind.serviceError);
  if (everyNotFound) return const SesameEnvelope(SesameEnvelopeKind.notFound);
  return const SesameEnvelope(SesameEnvelopeKind.malformed);
}

/// The normalised identifiers of [record]; a name is also kept without Sesame's `NAME ` marker.
Set<String> _normalisedAliases(SesameRecord record) => <String>{
      for (final String alias in record.aliases) ...<String>[
        catalogueNormalise(alias),
        catalogueNormalise(alias.replaceFirst(RegExp(r'^NAME\s+'), '')),
      ],
    };

bool _near(SesameRecord a, SesameRecord b) {
  final double dRa = (a.raDegrees - b.raDegrees).abs();
  final double wrapped = dRa > 180 ? 360 - dRa : dRa;
  final double dx = wrapped * math.cos(a.decDegrees * math.pi / 180);
  final double dy = a.decDegrees - b.decDegrees;
  return math.sqrt(dx * dx + dy * dy) <= 0.1;
}

List<SesameRecord> _mergeRecords(List<SesameRecord> records) {
  final List<SesameRecord> out = <SesameRecord>[];
  for (final SesameRecord next in records) {
    final Set<String> keys = _normalisedAliases(next);
    final int at = out.indexWhere((SesameRecord have) => _near(have, next) && _normalisedAliases(have).intersection(keys).isNotEmpty);
    if (at < 0) {
      out.add(next);
    } else {
      final SesameRecord have = out[at];
      out[at] = SesameRecord(
        resolvers: <String>{...have.resolvers, ...next.resolvers},
        mainId: have.mainId,
        aliases: <String>{...have.aliases, ...next.aliases},
        objectType: have.objectType ?? next.objectType,
        raDegrees: have.raDegrees,
        decDegrees: have.decDegrees,
      );
    }
  }
  return out;
}

// SIMBAD object type codes that name a deep-sky object rather than a star. A
// proposal; an unknown code falls back to the family the person chose.
const Set<String> _kDeepSkyTypes = <String>{
  'G', 'GIG', 'GIC', 'GIP', 'GRG', 'CGG', 'PAG', 'IG', 'SYG', 'SY1', 'SY2', 'SY*', 'AGN', 'LIN', 'QSO', 'BLA', 'BLL', 'EMG',
  'SBG', 'BCG', 'H2G', 'LSB', 'BIC', 'NEB', 'HII', 'PN', 'SNR', 'RNE', 'ISM', 'CLD', 'DNE', 'MOC', 'GLC', 'OPC', 'CL*', 'AS*',
};

ObjectFamily _familyFor(String? type, ObjectFamily fallback) {
  if (type == null) return fallback;
  final String code = type.toUpperCase();
  if (_kDeepSkyTypes.contains(code)) return ObjectFamily.deepSky;
  if (code.startsWith('*') || code.endsWith('*')) return ObjectFamily.star;
  return fallback;
}

String _displayName(String mainId) => mainId.replaceFirst(RegExp(r'^NAME\s+'), '');

// ---------------------------------------------------------------------------
// Sesame adapter
// ---------------------------------------------------------------------------

/// Sesame resolution of one name for the explicitly chosen Stars or deep-sky
/// family, and of one explicit M, NGC, IC, PGC or HIP designation.
///
/// The two are separate registered operations, each cleared by the owner on its
/// own. The designation operation is a bounded exact resolver: it is not name
/// matching and not full-catalogue coverage, and a local exact answer has
/// priority over it, so a designation the installed release holds is never sent.
final class SesameDiscovery implements CatalogueRemoteSource, CatalogueRemoteSourcePolicy {
  SesameDiscovery({required CatalogueSearchProviderRegistry registry, this.designationRelease}) : _registry = registry;

  final CatalogueSearchProviderRegistry _registry;

  /// The release for which an empty designation answer has proof, or null. With
  /// none, an empty answer is never a complete scope, so it can never confirm a miss.
  final String? designationRelease;

  static const Set<AliasNamespace> _fixedNamespaces = <AliasNamespace>{
    AliasNamespace.messier,
    AliasNamespace.ngc,
    AliasNamespace.ic,
    AliasNamespace.pgc,
    AliasNamespace.hip,
  };

  @override
  String get id => kSesameSourceId;

  @override
  Set<String> get memberIds => <String>{kSesameSourceId};

  @override
  bool yieldsToLocalExact(CatalogueSearchQuery query) => query.isExplicitDesignation;

  bool _isDesignation(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.fixedCatalogue &&
      query.isExplicitDesignation &&
      _fixedNamespaces.contains(query.namespace);

  bool _isNameSearch(CatalogueSearchQuery query) =>
      query.route == CatalogueSearchRoute.nameCandidates &&
      (query.onlineFamily == ObjectFamily.star || query.onlineFamily == ObjectFamily.deepSky);

  @override
  bool handles(CatalogueSearchQuery query) => _isDesignation(query) || _isNameSearch(query);

  /// A name Sesame can resolve: two or more characters and no wildcard or fuzzy
  /// marker, because a resolver does not search by prefix or by spelling.
  static bool resolvableName(String text) => text.length >= 2 && !RegExp(r'[*%?~_\\]').hasMatch(text);

  @override
  Future<CatalogueSearchSourceResult> search(
    CatalogueSearchQuery query, {
    required CatalogueCancelToken cancel,
    String? cursorToken,
  }) async {
    CatalogueSearchSourceResult unsupported() =>
        catalogueSourceStatus(id, query, CatalogueSourceState.unsupported, reason: FailureReason.unsupportedRequest);
    // Sesame has no pages: a cursor was never issued by this source.
    if (cursorToken != null) return unsupported();
    final bool designation = _isDesignation(query);
    final CatalogueSearchOperation operation =
        designation ? CatalogueSearchProviderRegistry.sesameDesignation : CatalogueSearchProviderRegistry.sesameName;
    final String text = designation ? query.designation! : _collapse(query.input);
    if (!designation && !(_isNameSearch(query) && resolvableName(text))) return unsupported();

    final CatalogueSearchExchange exchange = await _registry.exchange(
      operation,
      <String, String>{'text': text},
      cancellation: CatalogueSearchCancellation.of(cancel),
    );
    final CatalogueSearchSourceResult? status = exchange.statusResult(id, query);
    if (status != null) return status;
    final Uint8List? body = exchange.body;
    if (body == null) {
      return catalogueSourceStatus(id, query, CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
    }
    return _read(query, designation, body);
  }

  CatalogueSearchSourceResult _read(CatalogueSearchQuery query, bool designation, Uint8List body) {
    CatalogueSearchSourceResult withBody(CatalogueSourceState state, {FailureReason? reason}) => CatalogueSearchSourceResult(
          sourceId: id,
          state: state,
          mode: query.mode,
          queryKey: query.aliasKey,
          namespace: query.namespace,
          reason: reason,
          bytes: body.length,
        );
    final SesameEnvelope envelope = parseSesameResponse(body);
    switch (envelope.kind) {
      case SesameEnvelopeKind.malformed:
        return withBody(CatalogueSourceState.invalidResponse, reason: FailureReason.malformedResponse);
      case SesameEnvelopeKind.serviceError:
        return withBody(CatalogueSourceState.unavailable, reason: FailureReason.providerUnavailable);
      case SesameEnvelopeKind.notFound:
        final String? release = designation ? designationRelease : null;
        final bool scoped = release != null && release.isNotEmpty;
        return CatalogueSearchSourceResult(
          sourceId: id,
          state: CatalogueSourceState.noMatch,
          mode: query.mode,
          queryKey: query.aliasKey,
          namespace: query.namespace,
          release: scoped ? release : null,
          complete: scoped,
          bytes: body.length,
        );
      case SesameEnvelopeKind.records:
        return _records(query, designation, envelope.records, body.length);
    }
  }

  CatalogueSearchSourceResult _records(CatalogueSearchQuery query, bool designation, List<SesameRecord> records, int bytes) {
    final ObjectFamily fallback = designation ? query.providerFamily ?? ObjectFamily.deepSky : query.onlineFamily!;
    final String typed = catalogueNormalise(query.input);
    final List<CatalogueSearchCandidate> candidates = <CatalogueSearchCandidate>[];
    for (final SesameRecord record in records) {
      final Set<String> names = _normalisedAliases(record);
      // A record confirms the typed text only when one of its identifiers is that text.
      final bool confirmed = designation
          ? names.contains(query.key)
          : names.contains(typed) || names.contains(catalogueNormalise('NAME ${query.input}'));
      final String resolvers = <String>[
        for (final String r in record.resolvers) kSesameResolverNames[r] ?? r,
      ].join(', ');
      candidates.add(CatalogueSearchCandidate(
        identityKey: designation && confirmed
            ? '${query.namespace!.wire}:${query.aliasKey}'
            : 'sesame:${catalogueNormalise(_displayName(record.mainId))}',
        displayName: _displayName(record.mainId),
        family: _familyFor(record.objectType, fallback),
        kind: confirmed ? CatalogueMatchKind.exact : CatalogueMatchKind.typo,
        sourceId: id,
        matchedText: designation ? query.designation : query.input,
        namespace: query.namespace,
        provenance: 'Sesame ($resolvers)',
      ));
    }
    // Two objects, or a record that does not carry the typed identifier, are kept
    // as they came: separate rows, the unconfirmed ones as labelled possible
    // matches, and never a complete scope.
    return CatalogueSearchSourceResult(
      sourceId: id,
      state: CatalogueSourceState.match,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      release: designation ? designationRelease : null,
      candidates: candidates,
      bytes: bytes,
    );
  }
}

// ---------------------------------------------------------------------------
// The factory
// ---------------------------------------------------------------------------

/// The fixed-sky adapters for the production search dispatcher. They share
/// [registry], so each exchange is gated, queued and cancelled by it. With a
/// registry that clears nothing, every group reads as unavailable and no
/// connection is opened.
List<CatalogueRemoteSource> fixedSkyDiscoverySources(
  CatalogueSearchProviderRegistry registry, {
  String? designationRelease,
}) =>
    <CatalogueRemoteSource>[
      SesameDiscovery(registry: registry, designationRelease: designationRelease),
    ];
