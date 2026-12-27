import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart' show FailureReason;
import 'catalog_lookup.dart' show CoverageScope, QueryMode;
import 'catalog_object.dart' show ObjectFamily;
import 'catalogue_limits.dart';
import 'namespaced_alias.dart' show AliasNamespace;
import 'object_id.dart';

// Free-text catalogue search: the shared query grammar and the typed result
// contract that sits beside the exact lookup (docs/catalogue-spec.md section 5).
//
// Pure Dart on purpose. `scripts/astr_catalogue_paths.dart` imports this file
// and passes the shared vectors in `docs/data/catalogue-paths-vectors.json`
// with it; `scripts/astr_catalogue_paths.py` passes the same vectors with its
// own port, so the app and the Python reference cannot drift apart unnoticed.

/// The version of the query grammar below. It is part of every scope and cache
/// key, so a change of grammar can never be answered from an older key.
const String kCatalogueSearchGrammarVersion = 'search-1';

/// Bounds of one search, all provisional and unmeasured (docs/catalogue-spec.md
/// section 10): the owner locks them after the named-device runs of Phase 20.
abstract final class CatalogueSearchLimits {
  /// Most rows one search shows in total, across every source and group.
  static const int maxResults = CatalogueLimits.lookupCandidateCap;

  /// Most bytes the network sources of one search transfer in total.
  static const int maxTransferBytes = 100 * 1024;

  /// Most "Did you mean" rows shown.
  static const int suggestionCap = 8;

  /// Most digit-changed designations probed after a confirmed exact miss.
  static const int digitVariantProbeCap = 24;

  /// Longest cursor token, in characters.
  static const int cursorTokenMaxChars = 512;
}

// ---------------------------------------------------------------------------
// Grammar
// ---------------------------------------------------------------------------

const String _kSpace = ' \t\n\r\f\v';

String _asciiUpper(String text) => text.replaceAllMapped(RegExp('[a-z]'), (Match m) => m[0]!.toUpperCase());

String _asciiLower(String text) => text.replaceAllMapped(RegExp('[A-Z]'), (Match m) => m[0]!.toLowerCase());

String _stripSpace(String text) => String.fromCharCodes(text.runes.where((int r) => !_kSpace.contains(String.fromCharCode(r))));

String _trimSpace(String text) {
  int start = 0;
  int end = text.length;
  while (start < end && _kSpace.contains(text[start])) {
    start++;
  }
  while (end > start && _kSpace.contains(text[end - 1])) {
    end--;
  }
  return text.substring(start, end);
}

/// Digits without leading zeros, `0` for an all-zero run. Text, never an
/// integer: a Gaia source id does not survive a double on the web.
String _stripZeros(String digits) {
  final String stripped = digits.replaceFirst(RegExp('^0+'), '');
  return stripped.isEmpty ? '0' : stripped;
}

const String _kWs = r'[ \t\n\r\f\v]';
const String _kNameChars = r"A-Z0-9'\u02bb-";

final RegExp _kSpacedInterstellar =
    RegExp('^$_kWs*([0-9]+)$_kWs*[Ii](?:$_kWs*/$_kWs*|$_kWs+)([A-Za-z\\u02bb].*?)$_kWs*\$', dotAll: true);
final RegExp _kComet = RegExp(r'^([CPDXAI])/?([0-9]{4})([A-Z])([0-9]+)(-[A-Z0-9]+)?$');
final RegExp _kNumbered = RegExp(r'^(M|NGC|IC|PGC|HIP|GAIADR3|NORAD|SATCAT)0*([0-9]+)([A-Z]*)$');
final RegExp _kInterstellarKey = RegExp(r'^0*([0-9]+)I/(.+)$', dotAll: true);
final RegExp _kSmallBody = RegExp(
  '^(?:[CPDXAI]/[0-9]{4}[A-Z][0-9]+(?:-[A-Z0-9]+)?'
  '|[0-9]+[PD](?:-[A-Z0-9]+)?(?:/[$_kNameChars]+)?'
  '|[0-9]+I(?:/[A-Z\\u02bb][$_kNameChars]*)?'
  r'|[0-9]{4}[A-Z]{2}[0-9]*|(?:ASTEROID|MPC)[0-9]+|\([0-9]+\)(?:[A-Z][A-Z0-9-]*)?)$',
);
final RegExp _kCanonicalId = RegExp(r'^[0-7][0-9A-HJKMNP-TV-Z]{12}$');

/// The search key of [value]: designation grammar with ASCII case and spacing
/// folded and comet fragments kept distinct. Only ASCII letters and whitespace
/// fold, as in the `alias-1` normaliser, so no Unicode folding is claimed.
///
/// Mirrors `normalise` in `scripts/astr_catalogue_paths.py`.
String catalogueNormalise(String value) {
  final RegExpMatch? spaced = _kSpacedInterstellar.firstMatch(value);
  String text = value;
  if (spaced != null) text = '${_stripZeros(spaced[1]!)}I/${spaced[2]}'; // "3I ATLAS" is "3I/ATLAS"
  text = _asciiUpper(_stripSpace(text));
  final RegExpMatch? comet = _kComet.firstMatch(text);
  if (comet != null) {
    return '${comet[1]}/${comet[2]}${comet[3]}${_stripZeros(comet[4]!)}${comet[5] ?? ''}';
  }
  final RegExpMatch? numbered = _kNumbered.firstMatch(text);
  if (numbered != null) return '${numbered[1]}${_stripZeros(numbered[2]!)}${numbered[3]}';
  final RegExpMatch? interstellar = _kInterstellarKey.firstMatch(text);
  if (interstellar != null) return '${_stripZeros(interstellar[1]!)}I/${interstellar[2]}';
  return text;
}

/// Where a typed query goes. The wire strings are the `route` values of the
/// shared vectors.
enum CatalogueSearchRoute {
  /// Nothing typed: the screen shows Recents then Popular.
  empty('empty'),

  /// A canonical Astr ID, as the detail route accepts it.
  canonicalId('canonical_id'),

  /// A legacy seed key such as `andromeda-galaxy`, still accepted by the detail route.
  legacyRoute('legacy_route'),

  /// `Gaia DR3 <id>`.
  gaiaDr3('gaia_dr3'),

  /// `NORAD <id>` or `SATCAT <id>`.
  satcat('satcat'),

  /// A comet, asteroid or interstellar designation.
  smallBody('small_body'),

  /// `M`, `NGC`, `IC`, `PGC` or `HIP` with a number.
  fixedCatalogue('fixed_catalogue'),

  /// A bare number: the person must pick a namespace first.
  chooseNamespace('choose_namespace'),

  /// A name or anything the grammar does not recognise.
  nameCandidates('name_candidates');

  const CatalogueSearchRoute(this.wire);

  final String wire;

  static CatalogueSearchRoute fromWire(String wire) =>
      values.firstWhere((CatalogueSearchRoute r) => r.wire == wire, orElse: () => throw ArgumentError.value(wire, 'wire'));

  /// A route a provider answers once the designation is valid: the grammar
  /// itself names the family, so no other choice is needed.
  bool get routesToProvider =>
      this == gaiaDr3 || this == satcat || this == smallBody || this == fixedCatalogue;
}

/// Proposed bounds, not measured: the published extents of each catalogue, used
/// only to hide a namespace a bare number cannot belong to. A bound never
/// decides that an object exists.
abstract final class CatalogueNumberBounds {
  static const Map<AliasNamespace, (int, int)> byNamespace = <AliasNamespace, (int, int)>{
    AliasNamespace.messier: (1, 110),
    AliasNamespace.ngc: (1, 7840),
    AliasNamespace.ic: (1, 5386),
    AliasNamespace.pgc: (1, 999999999),
    AliasNamespace.hip: (1, 120404),
    AliasNamespace.norad: (1, 999999999),
    AliasNamespace.satcat: (1, 999999999),
  };

  /// A Gaia DR3 source id is a 63-bit value of ten to nineteen digits (the
  /// smallest DR3 id has ten).
  static const (int, int) gaiaDr3Digits = (10, 19);

  /// The order namespace choices are offered in.
  static const List<AliasNamespace> choiceOrder = <AliasNamespace>[
    AliasNamespace.messier,
    AliasNamespace.ngc,
    AliasNamespace.ic,
    AliasNamespace.pgc,
    AliasNamespace.hip,
    AliasNamespace.gaiaDr3,
    AliasNamespace.norad,
    AliasNamespace.satcat,
  ];

  static final BigInt _gaiaMax = BigInt.parse('9223372036854775807');

  /// Whether [digits] (no leading zeros) can be an id in [namespace].
  static bool admits(AliasNamespace namespace, String digits) {
    if (namespace == AliasNamespace.gaiaDr3) {
      final BigInt? value = BigInt.tryParse(digits);
      return value != null && digits.length >= gaiaDr3Digits.$1 && digits.length <= gaiaDr3Digits.$2 && value <= _gaiaMax;
    }
    final (int, int)? bounds = byNamespace[namespace];
    if (bounds == null) return false;
    final BigInt? value = BigInt.tryParse(digits);
    return value != null && value >= BigInt.from(bounds.$1) && value <= BigInt.from(bounds.$2);
  }
}

/// Why an explicit designation cannot be sent anywhere.
enum CatalogueQueryInvalid {
  /// The number is outside the catalogue's published extent (a proposal).
  outOfRange('out_of_range');

  const CatalogueQueryInvalid(this.wire);

  final String wire;
}

const Map<String, AliasNamespace> _kPrefixNamespace = <String, AliasNamespace>{
  'M': AliasNamespace.messier,
  'NGC': AliasNamespace.ngc,
  'IC': AliasNamespace.ic,
  'PGC': AliasNamespace.pgc,
  'HIP': AliasNamespace.hip,
};

const Map<AliasNamespace, String> _kChoicePrefix = <AliasNamespace, String>{
  AliasNamespace.messier: 'M',
  AliasNamespace.ngc: 'NGC',
  AliasNamespace.ic: 'IC',
  AliasNamespace.pgc: 'PGC',
  AliasNamespace.hip: 'HIP',
  AliasNamespace.gaiaDr3: 'Gaia DR3',
  AliasNamespace.norad: 'NORAD',
  AliasNamespace.satcat: 'SATCAT',
};

String _smallBodyDesignation(String key) {
  final RegExpMatch? comet = RegExp(r'^([CPDXAI])/([0-9]{4})([A-Z])([0-9]+)(-[A-Z0-9]+)?$').firstMatch(key);
  if (comet != null) return '${comet[1]}/${comet[2]} ${comet[3]}${comet[4]}${comet[5] ?? ''}';
  final RegExpMatch? provisional = RegExp(r'^([0-9]{4})([A-Z]{2})([0-9]*)$').firstMatch(key);
  if (provisional != null) return '${provisional[1]} ${provisional[2]}${provisional[3]}';
  final RegExpMatch? numbered = RegExp(r'^(?:(?:ASTEROID|MPC)([0-9]+)|\(([0-9]+)\).*)$').firstMatch(key);
  if (numbered != null) return _stripZeros(numbered[1] ?? numbered[2]!);
  final RegExpMatch? periodic = RegExp(r'^([0-9]+[PD])(-[A-Z0-9]+)?(?:/.*)?$', dotAll: true).firstMatch(key);
  if (periodic != null) return '${periodic[1]}${periodic[2] ?? ''}';
  return key; // an interstellar designation such as 3I/ATLAS is already in provider form
}

/// One typed query, classified once.
///
/// Three things stay apart (docs/catalogue-spec.md section 5): the [input] the
/// person typed and sees, the [key] and [aliasKey] a lookup compares, and the
/// validated provider [designation]. Only a fully validated designation may be
/// sent to a provider, and a bare number or a name never carries one.
final class CatalogueSearchQuery extends Equatable {
  const CatalogueSearchQuery._({
    required this.input,
    required this.route,
    required this.key,
    required this.aliasKey,
    required this.namespace,
    required this.designation,
    required this.invalid,
    required this.choices,
    this.onlineFamily,
    this.askAllFamilies = false,
  });

  /// Classifies [input]. [legacySlugs] are the seed keys the detail route still
  /// accepts; an exact match of one is a [CatalogueSearchRoute.legacyRoute].
  factory CatalogueSearchQuery.parse(String input, {Set<String> legacySlugs = const <String>{}}) {
    final String text = _trimSpace(input);
    final String key = catalogueNormalise(input);
    CatalogueSearchQuery build(
      CatalogueSearchRoute route, {
      AliasNamespace? namespace,
      String? aliasKey,
      String? designation,
      CatalogueQueryInvalid? invalid,
      List<AliasNamespace> choices = const <AliasNamespace>[],
      String? keyOverride,
    }) =>
        CatalogueSearchQuery._(
          input: input,
          route: route,
          key: keyOverride ?? key,
          aliasKey: aliasKey ?? keyOverride ?? key,
          namespace: namespace,
          designation: designation,
          invalid: invalid,
          choices: List<AliasNamespace>.unmodifiable(choices),
        );
    if (key.isEmpty) return build(CatalogueSearchRoute.empty, aliasKey: '');
    if (_kCanonicalId.hasMatch(text) && RegExp('[A-Z]').hasMatch(text)) {
      return build(CatalogueSearchRoute.canonicalId, keyOverride: text, designation: text);
    }
    if (legacySlugs.contains(text)) {
      return build(CatalogueSearchRoute.legacyRoute, keyOverride: text, designation: text);
    }
    final RegExpMatch? explicit = RegExp(r'^(GAIADR3|NORAD|SATCAT)([0-9]+)$').firstMatch(key);
    if (explicit != null) {
      final String digits = _stripZeros(explicit[2]!);
      final AliasNamespace namespace = switch (explicit[1]!) {
        'GAIADR3' => AliasNamespace.gaiaDr3,
        'NORAD' => AliasNamespace.norad,
        _ => AliasNamespace.satcat,
      };
      final bool ok = CatalogueNumberBounds.admits(namespace, digits);
      return build(
        namespace == AliasNamespace.gaiaDr3 ? CatalogueSearchRoute.gaiaDr3 : CatalogueSearchRoute.satcat,
        namespace: namespace,
        aliasKey: digits,
        designation: ok ? digits : null,
        invalid: ok ? null : CatalogueQueryInvalid.outOfRange,
      );
    }
    if (_kSmallBody.hasMatch(key)) {
      return build(CatalogueSearchRoute.smallBody,
          namespace: AliasNamespace.sbdb, designation: _smallBodyDesignation(key));
    }
    final RegExpMatch? fixed = RegExp(r'^(M|NGC|IC|PGC|HIP)([0-9]+)([A-Z]*)$').firstMatch(key);
    if (fixed != null) {
      final AliasNamespace namespace = _kPrefixNamespace[fixed[1]!]!;
      final bool ok = CatalogueNumberBounds.admits(namespace, fixed[2]!);
      final String shown = fixed[1] == 'M' ? 'M${fixed[2]}${fixed[3]}' : '${fixed[1]} ${fixed[2]}${fixed[3]}';
      return build(
        CatalogueSearchRoute.fixedCatalogue,
        namespace: namespace,
        aliasKey: namespace == AliasNamespace.hip ? fixed[2]! : key,
        designation: ok ? shown : null,
        invalid: ok ? null : CatalogueQueryInvalid.outOfRange,
      );
    }
    if (RegExp(r'^[0-9]+$').hasMatch(key)) {
      final String digits = _stripZeros(key);
      final List<AliasNamespace> choices = <AliasNamespace>[
        for (final AliasNamespace ns in CatalogueNumberBounds.choiceOrder)
          if (CatalogueNumberBounds.admits(ns, digits)) ns,
      ];
      return build(
        CatalogueSearchRoute.chooseNamespace,
        aliasKey: digits,
        choices: choices,
        invalid: choices.isEmpty ? CatalogueQueryInvalid.outOfRange : null,
      );
    }
    return build(
      CatalogueSearchRoute.nameCandidates,
      namespace: AliasNamespace.name,
      aliasKey: _asciiLower(text.split(RegExp(r'[ \t\n\r\f\v]+')).join(' ')),
    );
  }

  /// What the person typed. It stays in the field and is never rewritten.
  final String input;

  final CatalogueSearchRoute route;

  /// The searchable form of [input] (`C/2025R3`, `NGC224`, `ANDROMEDAGALAXY`).
  final String key;

  /// The key the namespace's alias index stores (`32349` for HIP, `NGC224` for
  /// NGC, the lower-cased name for a name).
  final String aliasKey;

  /// The namespace the grammar recognised, or null for a bare number, an ID or nothing.
  final AliasNamespace? namespace;

  /// The validated provider designation, or null. Only a non-null value may be sent.
  final String? designation;

  /// Why an explicit designation or a bare number is unusable, when it is.
  final CatalogueQueryInvalid? invalid;

  /// For a bare number, the namespaces it can belong to (the impossible ones are hidden).
  final List<AliasNamespace> choices;

  /// The family the person chose for a name, which routes the name to that provider.
  final ObjectFamily? onlineFamily;

  /// A name asked of every family's service at once, in the background: the person is not made to choose a
  /// service, only receives what each one found. Only a name carries it.
  final bool askAllFamilies;

  /// Whether the name is being asked of [family]'s service: chosen by the person, or asked of every one.
  bool asksFamily(ObjectFamily family) =>
      route == CatalogueSearchRoute.nameCandidates && (onlineFamily == family || askAllFamilies);

  /// How the query is matched, which decides whether a miss can ever be final.
  QueryMode get mode => route == CatalogueSearchRoute.nameCandidates ? QueryMode.name : QueryMode.exact;

  /// A canonical or legacy route entry: answered by the exact lookup alone.
  bool get isRouteEntry => route == CatalogueSearchRoute.canonicalId || route == CatalogueSearchRoute.legacyRoute;

  /// An explicit, valid designation in a namespace.
  bool get isExplicitDesignation => route.routesToProvider && invalid == null;

  /// Whether any provider may be asked. Only an explicit valid designation, or a
  /// name with a family the person chose, reaches one; a bare number never does.
  bool get allowsProviderRequest => switch (route) {
        CatalogueSearchRoute.gaiaDr3 ||
        CatalogueSearchRoute.satcat ||
        CatalogueSearchRoute.smallBody ||
        CatalogueSearchRoute.fixedCatalogue =>
          invalid == null && designation != null,
        CatalogueSearchRoute.nameCandidates => (onlineFamily != null || askAllFamilies) && aliasKey.isNotEmpty,
        _ => false,
      };

  /// The family a provider route belongs to.
  ObjectFamily? get providerFamily => switch (route) {
        CatalogueSearchRoute.gaiaDr3 => ObjectFamily.star,
        CatalogueSearchRoute.satcat => ObjectFamily.artificialSatellite,
        CatalogueSearchRoute.smallBody => ObjectFamily.smallBody,
        CatalogueSearchRoute.fixedCatalogue =>
          namespace == AliasNamespace.hip ? ObjectFamily.star : ObjectFamily.deepSky,
        CatalogueSearchRoute.nameCandidates => onlineFamily,
        _ => null,
      };

  /// The query the person gets by choosing [namespace] for a bare number, or
  /// null when [namespace] is not among [choices]. [input] stays as typed.
  CatalogueSearchQuery? choose(AliasNamespace namespace) {
    if (route != CatalogueSearchRoute.chooseNamespace || !choices.contains(namespace)) return null;
    final CatalogueSearchQuery explicit = CatalogueSearchQuery.parse('${_kChoicePrefix[namespace]} $aliasKey');
    return CatalogueSearchQuery._(
      input: input,
      route: explicit.route,
      key: explicit.key,
      aliasKey: explicit.aliasKey,
      namespace: explicit.namespace,
      designation: explicit.designation,
      invalid: explicit.invalid,
      choices: explicit.choices,
    );
  }

  /// The query for a name after the person picked [family] ("Search online").
  CatalogueSearchQuery withFamily(ObjectFamily family) => CatalogueSearchQuery._(
        input: input,
        route: route,
        key: key,
        aliasKey: aliasKey,
        namespace: namespace,
        designation: designation,
        invalid: invalid,
        choices: choices,
        onlineFamily: route == CatalogueSearchRoute.nameCandidates ? family : null,
      );

  /// The query for a name asked of every family's service in the background.
  CatalogueSearchQuery withAllFamilies() => CatalogueSearchQuery._(
        input: input,
        route: route,
        key: key,
        aliasKey: aliasKey,
        namespace: namespace,
        designation: designation,
        invalid: invalid,
        choices: choices,
        askAllFamilies: route == CatalogueSearchRoute.nameCandidates,
      );

  /// The text of the shared vectors for one query field, for tests and tooling.
  Map<String, Object?> toVector() => <String, Object?>{
        'route': route.wire,
        'namespace': namespace?.wire,
        'key': key,
        'alias_key': aliasKey,
        'designation': designation,
        'valid': invalid == null,
        'reason': invalid?.wire,
        'choices': <String>[for (final AliasNamespace ns in choices) ns.wire],
      };

  @override
  List<Object?> get props => <Object?>[input, route, key, aliasKey, namespace, designation, invalid, choices, onlineFamily, askAllFamilies];
}

/// Digit-changed forms of [aliasKey], nearest first, for a labelled "Did you
/// mean" after a confirmed scoped exact miss. Letter prefixes and suffixes stay
/// fixed. At most [limit] keys; never the key itself or one with a leading zero.
///
/// Order: adjacent swaps, last-digit substitutions, other substitutions,
/// deletions, appended digits.
List<String> catalogueDigitVariants(String aliasKey, {int limit = CatalogueSearchLimits.digitVariantProbeCap}) {
  final RegExpMatch? parts = RegExp(r'^([A-Z]*)([0-9]+)([A-Z]*)$').firstMatch(aliasKey);
  if (parts == null) return const <String>[];
  final String head = parts[1]!;
  final String digits = parts[2]!;
  final String tail = parts[3]!;
  final Set<String> seen = <String>{digits};
  final List<String> out = <String>[];
  void add(String candidate) {
    if (out.length >= limit || candidate.isEmpty || candidate.startsWith('0') || !seen.add(candidate)) return;
    out.add('$head$candidate$tail');
  }

  for (int i = digits.length - 2; i >= 0; i--) {
    final List<String> chars = digits.split('');
    final String swap = chars[i];
    chars[i] = chars[i + 1];
    chars[i + 1] = swap;
    add(chars.join());
  }
  for (int i = digits.length - 1; i >= 0; i--) {
    for (int d = 0; d <= 9; d++) {
      add('${digits.substring(0, i)}$d${digits.substring(i + 1)}');
    }
  }
  for (int i = digits.length - 1; i >= 0; i--) {
    add('${digits.substring(0, i)}${digits.substring(i + 1)}');
  }
  for (int d = 0; d <= 9; d++) {
    add('$digits$d');
  }
  return out;
}

/// The smallest number of single-character edits (insert, delete, replace, swap
/// of neighbours) turning [a] into [b], or [max] + 1 once it exceeds [max].
int catalogueEditDistance(String a, String b, {int max = 2}) {
  if ((a.length - b.length).abs() > max) return max + 1;
  final List<List<int>> d = <List<int>>[
    for (int i = 0; i <= a.length; i++) <int>[i, ...List<int>.filled(b.length, 0)],
  ];
  for (int j = 0; j <= b.length; j++) {
    d[0][j] = j;
  }
  for (int i = 1; i <= a.length; i++) {
    for (int j = 1; j <= b.length; j++) {
      final int cost = a[i - 1] == b[j - 1] ? 0 : 1;
      int best = <int>[d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost].reduce((int x, int y) => x < y ? x : y);
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        final int swap = d[i - 2][j - 2] + 1;
        if (swap < best) best = swap;
      }
      d[i][j] = best;
    }
  }
  return d[a.length][b.length] > max ? max + 1 : d[a.length][b.length];
}

// ---------------------------------------------------------------------------
// Results
// ---------------------------------------------------------------------------

/// Whether the device can reach the network, reported apart from every source's
/// answer: an offline phone and an upstream failure read differently.
enum CatalogueConnectivity { online, offline, unknown }

/// How complete a search is (docs/catalogue-spec.md section 5). HTTP success is
/// never a completeness flag.
enum CatalogueCompleteness { pending, complete, partial, unavailable }

/// What one source said. A [noMatch] proves absence only when the result also
/// states a complete, untruncated scope (see [CatalogueSearchSourceResult.isConfirmedMissFor]).
enum CatalogueSourceState { pending, match, noMatch, timeout, rateLimited, unavailable, invalidResponse, unsupported }

/// How well a candidate matched, the lower the better.
enum CatalogueMatchKind {
  /// The whole identity, alias or name.
  exact,

  /// The start of a key.
  prefix,

  /// A possible spelling or digit change. Never an identity.
  typo,
}

/// What the exact identity of the query resolved to.
enum CatalogueExactState {
  /// The query names no exact identity (a name, a bare number, nothing).
  notApplicable,

  /// Some source found the exact identity.
  resolved,

  /// A required source is pending, failed, unsupported, not cleared or truncated.
  unresolved,

  /// Every required source validated a complete, untruncated scoped miss.
  confirmedMiss,
}

/// One object a source offers, before sources are merged.
final class CatalogueSearchCandidate extends Equatable {
  const CatalogueSearchCandidate({
    required this.identityKey,
    required this.displayName,
    required this.family,
    required this.kind,
    required this.sourceId,
    this.id,
    this.matchedText,
    this.namespace,
    this.popularity,
    this.digitChange = false,
    this.provenance,
  });

  /// The stable identity rows merge on: a canonical Astr ID, or a
  /// `namespace:key` source identity until one is bound. Never the name.
  final String identityKey;

  final ObjectId? id;
  final String displayName;
  final ObjectFamily family;
  final CatalogueMatchKind kind;
  final String sourceId;

  /// The alias or name text that matched.
  final String? matchedText;
  final AliasNamespace? namespace;

  /// Position among Popular objects, lower first, or null when not Popular.
  final int? popularity;

  /// A digit-changed designation, which is shown only after a confirmed exact miss.
  final bool digitChange;

  /// Which service or resolver named this candidate, in plain words (for
  /// example `Sesame (Simbad)` or `VizieR I/355/gaiadr3`), so that two
  /// different answers for one query stay attributable. Null for local rows.
  final String? provenance;

  CatalogueSearchCandidate copyWith({String? identityKey, ObjectId? id}) => CatalogueSearchCandidate(
        identityKey: identityKey ?? this.identityKey,
        id: id ?? this.id,
        displayName: displayName,
        family: family,
        kind: kind,
        sourceId: sourceId,
        matchedText: matchedText,
        namespace: namespace,
        popularity: popularity,
        digitChange: digitChange,
        provenance: provenance,
      );

  @override
  List<Object?> get props =>
      <Object?>[identityKey, id, displayName, family, kind, sourceId, matchedText, namespace, popularity, digitChange, provenance];
}

/// One source's answer to one query, with the scope it covers.
final class CatalogueSearchSourceResult extends Equatable {
  const CatalogueSearchSourceResult({
    required this.sourceId,
    required this.state,
    required this.mode,
    required this.queryKey,
    this.namespace,
    this.release,
    this.complete = false,
    this.truncated = false,
    this.cursor,
    this.reason,
    this.candidates = const <CatalogueSearchCandidate>[],
    this.bytes = 0,
  });

  final String sourceId;
  final CatalogueSourceState state;
  final QueryMode mode;

  /// The normalised key this answer is for ([CatalogueSearchQuery.aliasKey]).
  final String queryKey;
  final AliasNamespace? namespace;

  /// The source release searched, such as `openngc-v20260501`. Empty or null
  /// means no release is named, which can never confirm a miss.
  final String? release;

  /// The source's scope covers everything this query could match.
  final bool complete;
  final bool truncated;
  final CatalogueSearchCursor? cursor;
  final FailureReason? reason;
  final List<CatalogueSearchCandidate> candidates;

  /// Bytes this source transferred over the network (local disk reads are 0).
  final int bytes;

  bool get isUsable => state == CatalogueSourceState.match || state == CatalogueSourceState.noMatch;

  /// A validated, complete, untruncated, non-typo answer with no exact or prefix
  /// match for exactly this scope: the only evidence that an exact identity does
  /// not exist. Possible-spelling candidates do not count as matches.
  bool isConfirmedMissFor(CatalogueSearchQuery query) =>
      state == CatalogueSourceState.noMatch &&
      !candidates.any((CatalogueSearchCandidate c) => c.kind != CatalogueMatchKind.typo) &&
      complete &&
      !truncated &&
      mode != QueryMode.typo &&
      (release ?? '').isNotEmpty &&
      namespace == query.namespace &&
      queryKey == query.aliasKey;

  @override
  List<Object?> get props =>
      <Object?>[sourceId, state, mode, queryKey, namespace, release, complete, truncated, cursor, reason, candidates, bytes];
}

/// One merged result row: one object, however many sources named it.
final class CatalogueSearchRow extends Equatable {
  const CatalogueSearchRow({
    required this.identityKey,
    required this.displayName,
    required this.family,
    required this.kind,
    required this.sourceIds,
    this.id,
    this.matchedText,
    this.popularity,
  });

  final String identityKey;
  final ObjectId? id;
  final String displayName;
  final ObjectFamily family;
  final CatalogueMatchKind kind;
  final List<String> sourceIds;
  final String? matchedText;
  final int? popularity;

  @override
  List<Object?> get props => <Object?>[identityKey, id, displayName, family, kind, sourceIds, matchedText, popularity];
}

/// A labelled "Did you mean" row. Never an identity and never opened by itself.
final class CatalogueSearchSuggestion extends Equatable {
  const CatalogueSearchSuggestion({required this.row, required this.digitChange});

  final CatalogueSearchRow row;

  /// A digit-changed designation, shown only after a confirmed exact miss.
  final bool digitChange;

  /// A suggestion is picked by the person; there is no automatic open.
  bool get opensAutomatically => false;

  @override
  List<Object?> get props => <Object?>[row, digitChange];
}

/// Maps an identity key to its canonical key (permanent redirects, source bindings).
typedef CatalogueIdentityCanonicaliser = String Function(String identityKey);

String _sameIdentity(String key) => key;

/// Everything one search knows after merging its sources.
///
/// The fields are independent, as the spec requires: connectivity, completeness,
/// source and release coverage, truncation with the next cursor, and the status
/// of every source. Rows merge only by stable identity, never by name or position.
final class CatalogueSearchSnapshot extends Equatable {
  const CatalogueSearchSnapshot._({
    required this.query,
    required this.rows,
    required this.suggestions,
    required this.sources,
    required this.connectivity,
    required this.completeness,
    required this.truncated,
    required this.nextCursor,
    required this.exactState,
    required this.releases,
    required this.transferredBytes,
    required this.suppressedDigitChanges,
    required this.droppedSourceIds,
  });

  /// Merges [results] for [query].
  ///
  /// [requiredSources] are the sources the declared scope needs for completeness;
  /// [exactGroups] are the sources that decide the exact identity (a group is
  /// satisfied by any one member, so a valid fallback can stand in for a failed
  /// primary). Rows are capped at [CatalogueSearchLimits.maxResults] and the
  /// network transfer at [CatalogueSearchLimits.maxTransferBytes] in total.
  factory CatalogueSearchSnapshot.merge({
    required CatalogueSearchQuery query,
    required List<CatalogueSearchSourceResult> results,
    Set<String> requiredSources = const <String>{},
    List<Set<String>> exactGroups = const <Set<String>>[],
    CatalogueConnectivity connectivity = CatalogueConnectivity.unknown,
    CatalogueIdentityCanonicaliser canonicalise = _sameIdentity,
  }) {
    // The transfer ceiling spans every source: a source that would pass it is dropped whole.
    int used = 0;
    bool overBudget = false;
    final List<CatalogueSearchSourceResult> kept = <CatalogueSearchSourceResult>[];
    final List<String> dropped = <String>[];
    for (final CatalogueSearchSourceResult result in results) {
      if (used + result.bytes > CatalogueSearchLimits.maxTransferBytes) {
        dropped.add(result.sourceId);
        overBudget = true;
        continue;
      }
      used += result.bytes;
      kept.add(result);
    }

    final Map<String, _Merged> merged = <String, _Merged>{};
    for (final CatalogueSearchSourceResult result in kept) {
      for (final CatalogueSearchCandidate candidate in result.candidates) {
        final String key = canonicalise(candidate.identityKey);
        final ObjectId? id = ObjectId.tryParse(key) ?? candidate.id;
        (merged[key] ??= _Merged(key)).add(candidate.copyWith(identityKey: key, id: id));
      }
    }
    final List<_Merged> ordered = merged.values.toList()..sort(_Merged.compare);
    final List<CatalogueSearchRow> everyRow = <CatalogueSearchRow>[for (final _Merged m in ordered) m.toRow()];

    final bool hasExact = everyRow.any((CatalogueSearchRow r) => r.kind == CatalogueMatchKind.exact);
    bool rowIsTypo(CatalogueSearchRow r) => r.kind == CatalogueMatchKind.typo;
    final List<CatalogueSearchRow> real = <CatalogueSearchRow>[for (final CatalogueSearchRow r in everyRow) if (!rowIsTypo(r)) r];
    final bool rowsCut = real.length > CatalogueSearchLimits.maxResults;
    final List<CatalogueSearchRow> rows = rowsCut ? real.sublist(0, CatalogueSearchLimits.maxResults) : real;

    // Exact identity: found, confirmed absent, or still unresolved.
    final CatalogueExactState exact;
    if (!query.isExplicitDesignation && !query.isRouteEntry) {
      exact = hasExact ? CatalogueExactState.resolved : CatalogueExactState.notApplicable;
    } else if (hasExact) {
      exact = CatalogueExactState.resolved;
    } else {
      final Map<String, CatalogueSearchSourceResult> byId = <String, CatalogueSearchSourceResult>{
        for (final CatalogueSearchSourceResult r in kept) r.sourceId: r,
      };
      final bool allMissing = exactGroups.isNotEmpty &&
          exactGroups.every((Set<String> group) => group.any((String id) => byId[id]?.isConfirmedMissFor(query) ?? false));
      exact = allMissing ? CatalogueExactState.confirmedMiss : CatalogueExactState.unresolved;
    }

    // "Did you mean": none at all when an exact identity is known; a digit change
    // only after a confirmed scoped exact miss. Never merged into the rows.
    int suppressed = 0;
    final List<CatalogueSearchSuggestion> suggestions = <CatalogueSearchSuggestion>[];
    if (!hasExact) {
      for (final _Merged m in ordered) {
        final CatalogueSearchRow row = m.toRow();
        if (!rowIsTypo(row)) continue;
        final bool digit = m.candidates.any((CatalogueSearchCandidate c) => c.digitChange);
        if (digit && exact != CatalogueExactState.confirmedMiss) {
          suppressed++;
          continue;
        }
        if (suggestions.length < CatalogueSearchLimits.suggestionCap) {
          suggestions.add(CatalogueSearchSuggestion(row: row, digitChange: digit));
        }
      }
    }

    final bool anyTruncated = kept.any((CatalogueSearchSourceResult r) => r.truncated) || rowsCut || overBudget;
    final Set<String> requiredIds = <String>{...requiredSources};
    final Map<String, CatalogueSearchSourceResult> answered = <String, CatalogueSearchSourceResult>{
      for (final CatalogueSearchSourceResult r in kept) r.sourceId: r,
    };
    final CatalogueCompleteness completeness;
    if (query.route == CatalogueSearchRoute.chooseNamespace) {
      completeness = CatalogueCompleteness.partial;
    } else if (requiredIds.any((String id) {
      final CatalogueSearchSourceResult? r = answered[id];
      return r == null || r.state == CatalogueSourceState.pending;
    })) {
      completeness = CatalogueCompleteness.pending;
    } else if (!anyTruncated &&
        requiredIds.every((String id) => answered[id]!.isUsable && answered[id]!.complete && !answered[id]!.truncated)) {
      completeness = CatalogueCompleteness.complete;
    } else if (rows.isNotEmpty || suggestions.isNotEmpty) {
      completeness = CatalogueCompleteness.partial;
    } else {
      completeness = CatalogueCompleteness.unavailable;
    }

    CatalogueSearchCursor? next;
    for (final CatalogueSearchSourceResult r in kept) {
      if (r.truncated && r.cursor != null) {
        next = r.cursor;
        break;
      }
    }
    return CatalogueSearchSnapshot._(
      query: query,
      rows: List<CatalogueSearchRow>.unmodifiable(rows),
      suggestions: List<CatalogueSearchSuggestion>.unmodifiable(suggestions),
      sources: List<CatalogueSearchSourceResult>.unmodifiable(kept),
      connectivity: connectivity,
      completeness: completeness,
      truncated: anyTruncated,
      nextCursor: next,
      exactState: exact,
      releases: Set<String>.unmodifiable(<String>{
        for (final CatalogueSearchSourceResult r in kept)
          if (r.isUsable && (r.release ?? '').isNotEmpty) r.release!,
      }),
      transferredBytes: used,
      suppressedDigitChanges: suppressed,
      droppedSourceIds: List<String>.unmodifiable(dropped),
    );
  }

  final CatalogueSearchQuery query;

  /// Merged rows, best first, at most [CatalogueSearchLimits.maxResults].
  final List<CatalogueSearchRow> rows;

  /// Labelled possible matches, shown below [rows].
  final List<CatalogueSearchSuggestion> suggestions;

  /// Every source's own status and reason.
  final List<CatalogueSearchSourceResult> sources;

  final CatalogueConnectivity connectivity;
  final CatalogueCompleteness completeness;
  final bool truncated;

  /// The cursor for the next page of the first truncated source, if any.
  final CatalogueSearchCursor? nextCursor;
  final CatalogueExactState exactState;

  /// The source releases that gave a usable answer.
  final Set<String> releases;
  final int transferredBytes;

  /// Digit-changed suggestions held back because the exact identity was not a confirmed miss.
  final int suppressedDigitChanges;
  final List<String> droppedSourceIds;

  /// For a bare number, the namespaces the person must choose between.
  List<AliasNamespace> get namespaceChoices => query.choices;

  /// An empty, complete, untruncated search for a validated scope: a confirmed
  /// miss inside that scope, and never outside it. A typo suggestion cannot make
  /// one.
  bool get isConfirmedMiss =>
      completeness == CatalogueCompleteness.complete &&
      rows.isEmpty &&
      !truncated &&
      releases.isNotEmpty &&
      query.mode != QueryMode.typo;

  /// The scope this search answered, in the form the exact lookup contract uses.
  CoverageScope get coverageScope => CoverageScope(
        sourceReleases: releases,
        mode: query.mode,
        complete: completeness == CatalogueCompleteness.complete && releases.isNotEmpty,
        truncated: truncated,
      );

  @override
  List<Object?> get props => <Object?>[
        query,
        rows,
        suggestions,
        sources,
        connectivity,
        completeness,
        truncated,
        nextCursor,
        exactState,
        releases.toList()..sort(),
        transferredBytes,
        suppressedDigitChanges,
        droppedSourceIds,
      ];
}

final class _Merged {
  _Merged(this.key);

  final String key;
  final List<CatalogueSearchCandidate> candidates = <CatalogueSearchCandidate>[];

  void add(CatalogueSearchCandidate candidate) => candidates.add(candidate);

  CatalogueSearchCandidate get best {
    CatalogueSearchCandidate pick = candidates.first;
    for (final CatalogueSearchCandidate c in candidates.skip(1)) {
      if (_rank(c, pick) < 0) pick = c;
    }
    return pick;
  }

  static int _rank(CatalogueSearchCandidate a, CatalogueSearchCandidate b) {
    final int byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    final int byPopular = (a.popularity ?? 1 << 30).compareTo(b.popularity ?? 1 << 30);
    if (byPopular != 0) return byPopular;
    return a.identityKey.compareTo(b.identityKey);
  }

  /// Exact identity or alias, then prefix, then fuzzy; ties by Popular, then a
  /// deterministic stable key.
  static int compare(_Merged a, _Merged b) => _rank(a.best, b.best);

  CatalogueSearchRow toRow() {
    final CatalogueSearchCandidate pick = best;
    final List<String> sources = <String>{for (final CatalogueSearchCandidate c in candidates) c.sourceId}.toList()..sort();
    final int? popularity = candidates.map((CatalogueSearchCandidate c) => c.popularity).whereType<int>().fold<int?>(
        null, (int? m, int v) => m == null || v < m ? v : m);
    return CatalogueSearchRow(
      identityKey: key,
      id: pick.id,
      displayName: pick.displayName,
      family: pick.family,
      kind: pick.kind,
      sourceIds: sources,
      matchedText: pick.matchedText,
      popularity: popularity,
    );
  }
}

// ---------------------------------------------------------------------------
// Cursors
// ---------------------------------------------------------------------------

/// The scope a cursor is issued for. A cursor is accepted only where every
/// field is equal, so a page of one query, release, mode or namespace can never
/// be replayed into another.
final class CatalogueSearchScopeKey extends Equatable {
  const CatalogueSearchScopeKey({
    required this.queryKey,
    required this.release,
    required this.mode,
    required this.namespace,
    required this.normaliserVersion,
  });

  /// The normalised alias key of the query.
  final String queryKey;
  final String release;
  final QueryMode mode;

  /// The namespace wire text; empty when the query has none.
  final String namespace;
  final String normaliserVersion;

  @override
  List<Object?> get props => <Object?>[queryKey, release, mode, namespace, normaliserVersion];
}

/// Why a cursor was refused.
enum CatalogueSearchCursorReason {
  malformed('malformed'),
  wrongRelease('wrong_release'),
  wrongNormaliser('wrong_normaliser'),
  wrongMode('wrong_mode'),
  wrongNamespace('wrong_namespace'),
  wrongQuery('wrong_query');

  const CatalogueSearchCursorReason(this.wire);

  final String wire;
}

final class CatalogueSearchCursorException implements Exception {
  const CatalogueSearchCursorException(this.reason, [this.message]);

  final CatalogueSearchCursorReason reason;
  final String? message;

  @override
  String toString() => 'CatalogueSearchCursorException(${reason.wire}${message == null ? '' : ': $message'})';
}

/// Where a bounded page stopped, bound to the scope it was issued for.
final class CatalogueSearchCursor extends Equatable {
  const CatalogueSearchCursor({required this.scope, required this.sourceId, required this.position});

  /// Reads [token] and checks it was issued for exactly [expected].
  ///
  /// Throws [CatalogueSearchCursorException]: `malformed` for text that is not a
  /// canonical token, then `wrong_release`, `wrong_normaliser`, `wrong_mode`,
  /// `wrong_namespace` and `wrong_query`, checked in that order.
  factory CatalogueSearchCursor.decode(String token, {required CatalogueSearchScopeKey expected}) {
    CatalogueSearchCursorException malformed(String why) =>
        CatalogueSearchCursorException(CatalogueSearchCursorReason.malformed, why);
    if (!RegExp('^[A-Za-z0-9_-]{1,${CatalogueSearchLimits.cursorTokenMaxChars}}\$').hasMatch(token)) {
      throw malformed('cursor text');
    }
    final List<int> raw;
    final Object? payload;
    try {
      raw = base64Url.decode(base64Url.normalize(token));
      payload = jsonDecode(utf8.decode(raw));
    } on FormatException {
      throw malformed('cursor body');
    }
    if (base64Url.encode(raw).replaceAll('=', '') != token) throw malformed('cursor is not canonical');
    if (payload is! Map<String, Object?> || payload['v'] != 1) throw malformed('cursor version');
    final Object? query = payload['query'];
    final Object? release = payload['release'];
    final Object? mode = payload['mode'];
    final Object? namespace = payload['ns'];
    final Object? normaliser = payload['normaliser'];
    final Object? source = payload['source'];
    final Object? position = payload['pos'];
    if (query is! String ||
        release is! String ||
        mode is! String ||
        namespace is! String ||
        normaliser is! String ||
        source is! String ||
        position is! String) {
      throw malformed('cursor fields');
    }
    final QueryMode? parsedMode = QueryMode.values.asNameMap()[mode];
    if (parsedMode == null) throw malformed('cursor mode');
    if (release != expected.release) throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.wrongRelease);
    if (normaliser != expected.normaliserVersion) {
      throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.wrongNormaliser);
    }
    if (parsedMode != expected.mode) throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.wrongMode);
    if (namespace != expected.namespace) {
      throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.wrongNamespace);
    }
    if (query != expected.queryKey) throw const CatalogueSearchCursorException(CatalogueSearchCursorReason.wrongQuery);
    return CatalogueSearchCursor(scope: expected, sourceId: source, position: position);
  }

  /// The source that issued [token], read without checking its scope, or null
  /// when [token] is not a canonical cursor. Used only to route the token to its
  /// source, which then checks the whole scope.
  static String? peekSourceId(String token) {
    if (!RegExp('^[A-Za-z0-9_-]{1,${CatalogueSearchLimits.cursorTokenMaxChars}}\$').hasMatch(token)) return null;
    try {
      final List<int> raw = base64Url.decode(base64Url.normalize(token));
      final Object? payload = jsonDecode(utf8.decode(raw));
      if (payload is! Map<String, Object?> || payload['v'] != 1) return null;
      if (base64Url.encode(raw).replaceAll('=', '') != token) return null;
      final Object? source = payload['source'];
      return source is String ? source : null;
    } on FormatException {
      return null;
    }
  }

  final CatalogueSearchScopeKey scope;

  /// The source that issued the cursor.
  final String sourceId;

  /// The source's own opaque position (an index block and row, or a provider's next page).
  final String position;

  /// The token text a caller stores and hands back to [CatalogueSearchCursor.decode].
  String toToken() => base64Url
      .encode(utf8.encode(jsonEncode(<String, Object?>{
        'mode': scope.mode.name,
        'normaliser': scope.normaliserVersion,
        'ns': scope.namespace,
        'pos': position,
        'query': scope.queryKey,
        'release': scope.release,
        'source': sourceId,
        'v': 1,
      })))
      .replaceAll('=', '');

  @override
  List<Object?> get props => <Object?>[scope, sourceId, position];
}

/// A request's cancellation. A superseded query cancels it; a source must stop
/// work and its late answer is ignored either way.
final class CatalogueCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  /// Runs [listener] when the token is cancelled (at once if it already was).
  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final void Function() listener in _listeners) {
      listener();
    }
    _listeners.clear();
  }
}
