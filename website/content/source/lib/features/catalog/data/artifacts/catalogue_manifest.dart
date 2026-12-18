import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// The catalogue client format this app build reads. A release names the
/// inclusive range of client formats it supports (docs/catalogue-pack-format.md).
const int kCatalogueClientFormat = 1;

/// Version of the alias key normaliser this build implements.
const String kCatalogueNormaliserVersion = 'alias-1';

/// Bounds applied before any catalogue artifact byte is trusted.
///
/// These are proposals like the other catalogue budgets: unmeasured on named
/// devices, so they are guards against a hostile or broken file, not targets.
abstract final class CatalogueReleaseLimits {
  /// Largest manifest, in bytes, read from a source or from disk.
  static const int manifestMaxBytes = 1024 * 1024;

  /// Largest single inventory file, in bytes.
  static const int fileMaxBytes = 256 * 1024 * 1024;

  /// Most inventory entries one release may declare.
  static const int inventoryMaxFiles = 256;

  /// Longest release-relative path, in UTF-8 bytes.
  static const int pathMaxBytes = 160;

  /// Most segments in a release-relative path.
  static const int pathMaxSegments = 6;

  /// Largest single block read for a lookup, in bytes.
  static const int blockMaxBytes = 64 * 1024;

  /// Largest total of block bytes read to answer one alias lookup.
  static const int lookupResponseMaxBytes = 100 * 1024;

  /// Largest fence file, in bytes.
  static const int fencesMaxBytes = 1024 * 1024;
}

/// Why a manifest was refused. The wire strings are shared with
/// `scripts/catalogue_release.py` through docs/data/catalogue-release-vectors.json.
enum CatalogueManifestReason {
  malformed('malformed'),
  wrongFormat('wrong_format'),
  unsupportedSchema('unsupported_schema'),
  badReleaseId('bad_release_id'),
  unsupportedIdentityVersion('unsupported_identity_version'),
  unsupportedNormaliser('unsupported_normaliser'),
  badClientBounds('bad_client_bounds'),
  clientIncompatible('client_incompatible'),
  unsupportedEncoding('unsupported_encoding'),
  badPath('bad_path'),
  badHash('bad_hash'),
  badLength('bad_length'),
  unknownRole('unknown_role'),
  duplicatePath('duplicate_path'),
  duplicateRole('duplicate_role'),
  missingRole('missing_role'),
  unknownPack('unknown_pack'),
  packWithoutFiles('pack_without_files'),
  dependencyMissing('dependency_missing'),
  dependencyCycle('dependency_cycle'),
  sizeMismatch('size_mismatch'),
  badCoverage('bad_coverage'),
  badSource('bad_source'),
  unclearedPublishable('uncleared_publishable');

  const CatalogueManifestReason(this.wire);

  final String wire;
}

/// A manifest that must not be installed or read.
final class CatalogueManifestException implements Exception {
  const CatalogueManifestException(this.reason, [this.message]);

  final CatalogueManifestReason reason;
  final String? message;

  @override
  String toString() => 'CatalogueManifestException(${reason.wire}${message == null ? '' : ': $message'})';
}

final RegExp _kReleaseId = RegExp(r'^[a-z0-9][a-z0-9._-]{0,63}$');
final RegExp _kSegment = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$');
final RegExp _kSha256 = RegExp(r'^[0-9a-f]{64}$');
const String _kAsciiSpace = ' \t\n\r\f\v';

/// True when [path] is a relative path of plain ASCII segments: no empty, dot,
/// dotdot, backslash or absolute form, within the length and depth bounds.
bool isValidCataloguePath(Object? path) {
  if (path is! String || path.isEmpty) return false;
  if (utf8.encode(path).length > CatalogueReleaseLimits.pathMaxBytes) return false;
  final List<String> segments = path.split('/');
  if (segments.length > CatalogueReleaseLimits.pathMaxSegments) return false;
  return segments.every(_kSegment.hasMatch);
}

/// True for a valid release id.
bool isValidCatalogueReleaseId(Object? value) => value is String && _kReleaseId.hasMatch(value);

/// Hex SHA-256 of [bytes].
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

String _asciiLower(String text) => text.replaceAllMapped(RegExp('[A-Z]'), (Match m) => m[0]!.toLowerCase());

String _asciiUpper(String text) => text.replaceAllMapped(RegExp('[a-z]'), (Match m) => m[0]!.toUpperCase());

String _stripSpace(String text) =>
    String.fromCharCodes(text.runes.where((int r) => !_kAsciiSpace.contains(String.fromCharCode(r))));

String _collapseSpace(String text) {
  final List<String> words = <String>[];
  final StringBuffer word = StringBuffer();
  for (final int rune in text.runes) {
    final String char = String.fromCharCode(rune);
    if (_kAsciiSpace.contains(char)) {
      if (word.isNotEmpty) {
        words.add(word.toString());
        word.clear();
      }
    } else {
      word.write(char);
    }
  }
  if (word.isNotEmpty) words.add(word.toString());
  return words.join(' ');
}

/// Normaliser `alias-1`: the key a lookup compares inside one namespace.
///
/// Names fold ASCII case and ASCII whitespace runs only; every other code point
/// is kept exactly, so no Unicode folding is claimed. Designations also drop
/// ASCII whitespace, upper-case ASCII, and strip leading zeros from a number
/// that follows a letter prefix. The `legacy_*` namespaces keep their text
/// exactly. Mirrors `normalise_alias_key` in
/// `scripts/catalogue_release.py`.
String normaliseAliasKey(String namespaceWire, String text) {
  if (namespaceWire.startsWith('legacy_')) return text;
  if (namespaceWire == 'name') return _asciiLower(_collapseSpace(text));
  final String key = _asciiUpper(_stripSpace(text));
  final Match? match = RegExp(r'^([A-Z]*)([0-9]+)([A-Z]*)$').firstMatch(key);
  if (match != null) {
    final String digits = match[2]!.replaceFirst(RegExp('^0+'), '');
    return '${match[1]}${digits.isEmpty ? '0' : digits}${match[3]}';
  }
  return key;
}

/// Compares two strings by their UTF-8 bytes, the order every catalogue file is
/// sorted in (Dart's own `compareTo` orders UTF-16 code units, which differs
/// for characters above U+FFFF).
int compareUtf8(String a, String b) {
  final List<int> left = utf8.encode(a);
  final List<int> right = utf8.encode(b);
  final int shared = left.length < right.length ? left.length : right.length;
  for (int i = 0; i < shared; i++) {
    if (left[i] != right[i]) return left[i] < right[i] ? -1 : 1;
  }
  return left.length.compareTo(right.length);
}

/// Compares two multi-part keys part by part in UTF-8 order.
int compareKeyParts(List<String> a, List<String> b) {
  final int shared = a.length < b.length ? a.length : b.length;
  for (int i = 0; i < shared; i++) {
    final int order = compareUtf8(a[i], b[i]);
    if (order != 0) return order;
  }
  return a.length.compareTo(b.length);
}

/// The role one inventory file plays in a release.
enum CatalogueFileRole {
  coreDetailBlocks('core_detail_blocks'),
  coreDetailFences('core_detail_fences'),
  aliasBlocks('alias_blocks'),
  aliasFences('alias_fences'),
  packDetailBlocks('pack_detail_blocks'),
  packDetailFences('pack_detail_fences');

  const CatalogueFileRole(this.wire);

  final String wire;

  /// True for the roles that belong to an optional pack.
  bool get isPackRole => this == packDetailBlocks || this == packDetailFences;

  /// The core roles every release must carry once.
  static const List<CatalogueFileRole> core = <CatalogueFileRole>[
    coreDetailBlocks,
    coreDetailFences,
    aliasBlocks,
    aliasFences
  ];

  static CatalogueFileRole? fromWire(Object? wire) {
    for (final CatalogueFileRole role in values) {
      if (role.wire == wire) return role;
    }
    return null;
  }
}

/// One file a release declares: where it is, how long and its SHA-256.
final class CatalogueInventoryEntry {
  const CatalogueInventoryEntry({
    required this.role,
    required this.path,
    required this.length,
    required this.installedLength,
    required this.sha256,
    this.pack,
  });

  final CatalogueFileRole role;
  final String path;

  /// Bytes in the bucket (the stored form).
  final int length;

  /// Bytes on disk after install. Equal to [length] while the encoding is `identity`.
  final int installedLength;
  final String sha256;

  /// The pack this file belongs to, or null for a core file.
  final String? pack;
}

/// One optional pack a release carries.
final class CataloguePack {
  const CataloguePack({
    required this.packId,
    required this.optional,
    required this.requires,
    required this.objects,
    required this.storedBytes,
    required this.installedBytes,
  });

  final String packId;
  final bool optional;
  final List<String> requires;
  final int objects;
  final int storedBytes;
  final int installedBytes;
}

/// What a release declares it covers. A release is never presumed complete.
final class CatalogueCoverage {
  const CatalogueCoverage({
    required this.scope,
    required this.complete,
    required this.objects,
    required this.aliases,
    required this.withDetailInCore,
    required this.packObjects,
    required this.knownGaps,
  });

  final String scope;
  final bool complete;
  final int objects;
  final int aliases;
  final int withDetailInCore;

  /// Objects per pack id.
  final Map<String, int> packObjects;
  final List<String> knownGaps;
}

/// Where a release's content came from, with its terms.
final class CatalogueSourceInfo {
  const CatalogueSourceInfo({
    required this.id,
    required this.release,
    required this.cleared,
    required this.fixture,
    required this.dryRun,
    required this.licence,
    required this.attribution,
  });

  final String id;
  final String release;
  final bool cleared;
  final bool fixture;
  final bool dryRun;
  final String licence;
  final String attribution;
}

/// A decoded, validated release manifest (docs/catalogue-pack-format.md).
final class CatalogueManifest {
  const CatalogueManifest({
    required this.releaseId,
    required this.schemaVersion,
    required this.identityVersion,
    required this.normaliserVersion,
    required this.clientMin,
    required this.clientMax,
    required this.createdAt,
    required this.coverage,
    required this.storedBytes,
    required this.installedBytes,
    required this.inventory,
    required this.packs,
    required this.sources,
    required this.publishable,
    required this.sha256,
  });

  /// Decodes and validates the manifest bytes.
  ///
  /// Throws [CatalogueManifestException] for anything this build must not
  /// install: a wrong format or schema, an incompatible client range, a path
  /// outside the release, a bad hash or length, or a missing core role.
  factory CatalogueManifest.decode(Uint8List bytes, {int clientFormat = kCatalogueClientFormat}) {
    if (bytes.length > CatalogueReleaseLimits.manifestMaxBytes) {
      throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'manifest too large');
    }
    final Object? raw;
    try {
      raw = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'not JSON');
    }
    final Map<String, Object?> json = _object(raw);
    if (json['format'] != 'astr-catalogue-release') {
      throw const CatalogueManifestException(CatalogueManifestReason.wrongFormat);
    }
    final Object? schema = json['schema_version'];
    if (schema is! int || schema != 1)
      throw const CatalogueManifestException(CatalogueManifestReason.unsupportedSchema);
    final Object? releaseId = json['release_id'];
    if (!isValidCatalogueReleaseId(releaseId))
      throw const CatalogueManifestException(CatalogueManifestReason.badReleaseId);
    final int identityVersion = _int(json['identity_version']);
    if (identityVersion != 1)
      throw const CatalogueManifestException(CatalogueManifestReason.unsupportedIdentityVersion);
    final String normaliser = _string(json['normaliser_version'], allowEmpty: true);
    if (normaliser != kCatalogueNormaliserVersion) {
      throw const CatalogueManifestException(CatalogueManifestReason.unsupportedNormaliser);
    }
    final Map<String, Object?> client = _object(json['supported_client']);
    final int clientMin = _int(client['min']);
    final int clientMax = _int(client['max']);
    if (clientMin > clientMax) throw const CatalogueManifestException(CatalogueManifestReason.badClientBounds);
    if (clientFormat < clientMin || clientFormat > clientMax) {
      throw const CatalogueManifestException(CatalogueManifestReason.clientIncompatible);
    }
    if (_string(json['encoding'], allowEmpty: true) != 'identity') {
      throw const CatalogueManifestException(CatalogueManifestReason.unsupportedEncoding);
    }
    final String createdAt = _string(json['created_at']);
    if (!_kCreatedAt.hasMatch(createdAt)) throw _malformed('created_at');

    final List<Object?> rawInventory = _list(json['inventory']);
    if (rawInventory.isEmpty || rawInventory.length > CatalogueReleaseLimits.inventoryMaxFiles) {
      throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'inventory size');
    }
    final List<CatalogueInventoryEntry> inventory = <CatalogueInventoryEntry>[
      for (final Object? item in rawInventory) _entry(_object(item)),
    ];
    if (inventory.map((CatalogueInventoryEntry e) => e.path).toSet().length != inventory.length) {
      throw const CatalogueManifestException(CatalogueManifestReason.duplicatePath);
    }
    if (inventory.map((CatalogueInventoryEntry e) => '${e.role.wire}|${e.pack}').toSet().length != inventory.length) {
      throw const CatalogueManifestException(CatalogueManifestReason.duplicateRole);
    }
    for (final CatalogueFileRole role in CatalogueFileRole.core) {
      if (!inventory.any((CatalogueInventoryEntry e) => e.role == role && e.pack == null)) {
        throw const CatalogueManifestException(CatalogueManifestReason.missingRole);
      }
    }
    final List<CataloguePack> packs = <CataloguePack>[for (final Object? p in _list(json['packs'])) _pack(_object(p))];
    _checkPacks(packs, inventory);
    final Map<String, Object?> sizes = _object(json['sizes']);
    final int storedBytes = _count(sizes['stored_bytes']);
    final int installedBytes = _count(sizes['installed_bytes']);
    if (storedBytes != inventory.fold<int>(0, (int a, CatalogueInventoryEntry e) => a + e.length) ||
        installedBytes != inventory.fold<int>(0, (int a, CatalogueInventoryEntry e) => a + e.installedLength)) {
      throw const CatalogueManifestException(CatalogueManifestReason.sizeMismatch);
    }
    final CatalogueCoverage coverage = _coverage(json['coverage'], packs);
    final List<CatalogueSourceInfo> sources = _sources(json['sources']);
    final bool publishable = _bool(json['publishable']);
    if (publishable && sources.any((CatalogueSourceInfo s) => !s.cleared || s.fixture || s.dryRun)) {
      throw const CatalogueManifestException(CatalogueManifestReason.unclearedPublishable);
    }
    return CatalogueManifest(
      releaseId: releaseId! as String,
      schemaVersion: schema,
      identityVersion: identityVersion,
      normaliserVersion: normaliser,
      clientMin: clientMin,
      clientMax: clientMax,
      createdAt: createdAt,
      coverage: coverage,
      storedBytes: storedBytes,
      installedBytes: installedBytes,
      inventory: List<CatalogueInventoryEntry>.unmodifiable(inventory),
      packs: List<CataloguePack>.unmodifiable(packs),
      sources: List<CatalogueSourceInfo>.unmodifiable(sources),
      publishable: publishable,
      sha256: sha256Hex(bytes),
    );
  }

  final String releaseId;
  final int schemaVersion;
  final int identityVersion;
  final String normaliserVersion;
  final int clientMin;
  final int clientMax;
  final String createdAt;
  final CatalogueCoverage coverage;
  final int storedBytes;
  final int installedBytes;
  final List<CatalogueInventoryEntry> inventory;
  final List<CataloguePack> packs;
  final List<CatalogueSourceInfo> sources;
  final bool publishable;

  /// Hex SHA-256 of the exact manifest bytes this was decoded from.
  final String sha256;

  /// The inventory entries of one role, optionally inside one pack.
  CatalogueInventoryEntry? entryFor(CatalogueFileRole role, {String? pack}) {
    for (final CatalogueInventoryEntry entry in inventory) {
      if (entry.role == role && entry.pack == pack) return entry;
    }
    return null;
  }

  /// Every entry that belongs to [pack].
  List<CatalogueInventoryEntry> filesOfPack(String pack) => <CatalogueInventoryEntry>[
        for (final CatalogueInventoryEntry e in inventory)
          if (e.pack == pack) e
      ];

  /// The core entries, which every install fetches.
  List<CatalogueInventoryEntry> get coreFiles => <CatalogueInventoryEntry>[
        for (final CatalogueInventoryEntry e in inventory)
          if (e.pack == null) e
      ];

  CataloguePack? packById(String id) {
    for (final CataloguePack pack in packs) {
      if (pack.packId == id) return pack;
    }
    return null;
  }
}

CatalogueManifestException _malformed(String what) =>
    CatalogueManifestException(CatalogueManifestReason.malformed, what);

final RegExp _kCreatedAt = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$');

Map<String, Object?> _object(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map<dynamic, dynamic>) return value.cast<String, Object?>();
  throw _malformed('expected an object');
}

List<Object?> _list(Object? value) {
  if (value is List<Object?>) return value;
  throw _malformed('expected a list');
}

int _int(Object? value) {
  if (value is int) return value;
  throw _malformed('expected an integer');
}

int _count(Object? value) {
  if (value is int && value >= 0) return value;
  throw _malformed('expected a count');
}

int _length(Object? value) {
  if (value is! int || value < 0 || value > CatalogueReleaseLimits.fileMaxBytes) {
    throw const CatalogueManifestException(CatalogueManifestReason.badLength);
  }
  return value;
}

String _string(Object? value, {bool allowEmpty = false}) {
  if (value is String && (allowEmpty || value.isNotEmpty)) return value;
  throw _malformed('expected a string');
}

bool _bool(Object? value) {
  if (value is bool) return value;
  throw _malformed('expected a boolean');
}

CatalogueInventoryEntry _entry(Map<String, Object?> entry) {
  final Object? path = entry['path'];
  if (!isValidCataloguePath(path)) throw const CatalogueManifestException(CatalogueManifestReason.badPath);
  final Object? hash = entry['sha256'];
  if (hash is! String || !_kSha256.hasMatch(hash))
    throw const CatalogueManifestException(CatalogueManifestReason.badHash);
  final int length = _length(entry['length']);
  final int installed = _length(entry['installed_length']);
  final CatalogueFileRole? role = CatalogueFileRole.fromWire(entry['role']);
  if (role == null) throw const CatalogueManifestException(CatalogueManifestReason.unknownRole);
  final Object? pack = entry['pack'];
  if (pack != null && !isValidCatalogueReleaseId(pack)) throw _malformed('pack');
  if (role.isPackRole != (pack != null)) throw _malformed('role and pack disagree');
  return CatalogueInventoryEntry(
    role: role,
    path: path! as String,
    length: length,
    installedLength: installed,
    sha256: hash,
    pack: pack as String?,
  );
}

CataloguePack _pack(Map<String, Object?> json) {
  final Object? id = json['pack_id'];
  if (!isValidCatalogueReleaseId(id)) throw _malformed('pack_id');
  return CataloguePack(
    packId: id! as String,
    optional: _bool(json['optional']),
    requires: <String>[for (final Object? r in _list(json['requires'])) _string(r)],
    objects: _count(json['objects']),
    storedBytes: _count(json['stored_bytes']),
    installedBytes: _count(json['installed_bytes']),
  );
}

/// The pack rules: unique ids, every inventory pack declared, both pack files
/// present, dependencies known and acyclic, and per-pack sizes that add up.
void _checkPacks(List<CataloguePack> packs, List<CatalogueInventoryEntry> inventory) {
  final Set<String> declared = <String>{};
  for (final CataloguePack pack in packs) {
    if (!declared.add(pack.packId)) throw _malformed('pack declared twice');
  }
  if (inventory.any((CatalogueInventoryEntry e) => e.pack != null && !declared.contains(e.pack))) {
    throw const CatalogueManifestException(CatalogueManifestReason.unknownPack);
  }
  for (final CataloguePack pack in packs) {
    final List<String> roles = <String>[
      for (final CatalogueInventoryEntry e in inventory)
        if (e.pack == pack.packId) e.role.wire,
    ]..sort();
    if (roles.join(',') != 'pack_detail_blocks,pack_detail_fences') {
      throw const CatalogueManifestException(CatalogueManifestReason.packWithoutFiles);
    }
  }
  for (final CataloguePack pack in packs) {
    if (pack.requires.any((String need) => need != 'core' && !declared.contains(need))) {
      throw const CatalogueManifestException(CatalogueManifestReason.dependencyMissing);
    }
  }
  final Map<String, List<String>> graph = <String, List<String>>{
    for (final CataloguePack p in packs)
      p.packId: <String>[
        for (final String n in p.requires)
          if (n != 'core') n
      ],
  };
  final Map<String, int> state = <String, int>{};
  bool cyclic(String node) {
    if (state[node] == 2) return false;
    if (state[node] == 1) return true;
    state[node] = 1;
    if (graph[node]!.any(cyclic)) return true;
    state[node] = 2;
    return false;
  }

  if (graph.keys.any(cyclic)) throw const CatalogueManifestException(CatalogueManifestReason.dependencyCycle);
  for (final CataloguePack pack in packs) {
    final Iterable<CatalogueInventoryEntry> files =
        inventory.where((CatalogueInventoryEntry e) => e.pack == pack.packId);
    if (pack.storedBytes != files.fold<int>(0, (int a, CatalogueInventoryEntry e) => a + e.length) ||
        pack.installedBytes != files.fold<int>(0, (int a, CatalogueInventoryEntry e) => a + e.installedLength)) {
      throw const CatalogueManifestException(CatalogueManifestReason.sizeMismatch);
    }
  }
}

CatalogueCoverage _coverage(Object? raw, List<CataloguePack> packs) {
  const CatalogueManifestException bad = CatalogueManifestException(CatalogueManifestReason.badCoverage);
  if (raw is! Map<String, Object?>) throw bad;
  final Object? scope = raw['scope'];
  final Object? complete = raw['complete'];
  final Object? gaps = raw['known_gaps'];
  final Object? listed = raw['packs'];
  if (scope is! String || scope.isEmpty || complete is! bool || gaps is! List<Object?> || listed is! List<Object?>)
    throw bad;
  final List<int> counts = <int>[
    for (final String key in <String>['objects', 'aliases', 'with_detail_in_core'])
      if (raw[key] case final int n when n >= 0) n else throw bad,
  ];
  if (gaps.any((Object? g) => g is! String || g.isEmpty)) throw bad;
  final Map<String, int> packObjects = <String, int>{};
  for (final Object? item in listed) {
    if (item is! Map<String, Object?>) throw bad;
    final Object? id = item['pack_id'];
    final Object? objects = item['objects'];
    if (id is! String || objects is! int || packObjects.containsKey(id)) throw bad;
    packObjects[id] = objects;
  }
  if (packObjects.length != packs.length || packs.any((CataloguePack p) => packObjects[p.packId] != p.objects))
    throw bad;
  return CatalogueCoverage(
    scope: scope,
    complete: complete,
    objects: counts[0],
    aliases: counts[1],
    withDetailInCore: counts[2],
    packObjects: packObjects,
    knownGaps: <String>[for (final Object? g in gaps) g! as String],
  );
}

List<CatalogueSourceInfo> _sources(Object? raw) {
  const CatalogueManifestException bad = CatalogueManifestException(CatalogueManifestReason.badSource);
  if (raw is! List<Object?> || raw.isEmpty) throw bad;
  final List<CatalogueSourceInfo> sources = <CatalogueSourceInfo>[];
  for (final Object? item in raw) {
    if (item is! Map<String, Object?>) throw bad;
    final List<Object?> texts = <Object?>[item['id'], item['release'], item['licence'], item['attribution']];
    final List<Object?> flags = <Object?>[item['cleared'], item['fixture'], item['dry_run']];
    if (texts.any((Object? t) => t is! String || t.isEmpty) || flags.any((Object? f) => f is! bool)) throw bad;
    sources.add(CatalogueSourceInfo(
      id: texts[0]! as String,
      release: texts[1]! as String,
      cleared: flags[0]! as bool,
      fixture: flags[1]! as bool,
      dryRun: flags[2]! as bool,
      licence: texts[2]! as String,
      attribution: texts[3]! as String,
    ));
  }
  return sources;
}

/// Canonical UTF-8 JSON, byte for byte what `canonical_bytes` writes in
/// `scripts/catalogue_release.py`: object keys sorted by UTF-8 bytes, no
/// whitespace, strings escaped only where JSON requires it. Only null, bool,
/// integers, strings, lists and maps are allowed; a number with a fraction is
/// refused because its text differs between languages, and the manifest and
/// index never carry one.
Uint8List canonicalJsonBytes(Object? value) {
  final StringBuffer out = StringBuffer();
  void write(Object? v) {
    switch (v) {
      case null:
        out.write('null');
      case final bool b:
        out.write(b ? 'true' : 'false');
      case final int n:
        out.write(n);
      case final String text:
        _writeJsonString(out, text);
      case final List<Object?> list:
        out.write('[');
        for (int i = 0; i < list.length; i++) {
          if (i > 0) out.write(',');
          write(list[i]);
        }
        out.write(']');
      case final Map<Object?, Object?> map:
        final List<String> keys = <String>[for (final Object? k in map.keys) k! as String]..sort(compareUtf8);
        out.write('{');
        for (int i = 0; i < keys.length; i++) {
          if (i > 0) out.write(',');
          _writeJsonString(out, keys[i]);
          out.write(':');
          write(map[keys[i]]);
        }
        out.write('}');
      default:
        throw ArgumentError.value(v, 'value', 'not canonical JSON');
    }
  }

  write(value);
  return Uint8List.fromList(utf8.encode(out.toString()));
}

void _writeJsonString(StringBuffer out, String text) {
  out.write('"');
  for (final int unit in text.runes) {
    switch (unit) {
      case 0x22:
        out.write(r'\"');
      case 0x5c:
        out.write(r'\\');
      case 0x0a:
        out.write(r'\n');
      case 0x0d:
        out.write(r'\r');
      case 0x09:
        out.write(r'\t');
      case 0x08:
        out.write(r'\b');
      case 0x0c:
        out.write(r'\f');
      default:
        if (unit < 0x20) {
          out.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
        } else {
          out.writeCharCode(unit);
        }
    }
  }
  out.write('"');
}
