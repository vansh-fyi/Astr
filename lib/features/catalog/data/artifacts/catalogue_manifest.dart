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
  clientIncompatible('client_incompatible'),
  badPath('bad_path'),
  badHash('bad_hash'),
  badLength('bad_length'),
  missingRole('missing_role');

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
/// that follows a letter prefix. Mirrors `normalise_alias_key` in
/// `scripts/catalogue_release.py`.
String normaliseAliasKey(String namespaceWire, String text) {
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
      throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'release_id');
    final Map<String, Object?> client = _object(json['supported_client']);
    final int clientMin = _int(client['min']);
    final int clientMax = _int(client['max']);
    if (clientMin > clientMax || clientFormat < clientMin || clientFormat > clientMax) {
      throw const CatalogueManifestException(CatalogueManifestReason.clientIncompatible);
    }
    final List<Object?> rawInventory = _list(json['inventory']);
    if (rawInventory.isEmpty || rawInventory.length > CatalogueReleaseLimits.inventoryMaxFiles) {
      throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'inventory size');
    }
    final List<CatalogueInventoryEntry> inventory = <CatalogueInventoryEntry>[];
    for (final Object? item in rawInventory) {
      final Map<String, Object?> entry = _object(item);
      final Object? path = entry['path'];
      if (!isValidCataloguePath(path)) throw const CatalogueManifestException(CatalogueManifestReason.badPath);
      final Object? hash = entry['sha256'];
      if (hash is! String || !_kSha256.hasMatch(hash))
        throw const CatalogueManifestException(CatalogueManifestReason.badHash);
      final int length = _length(entry['length']);
      final int installed = _length(entry['installed_length']);
      final CatalogueFileRole? role = CatalogueFileRole.fromWire(entry['role']);
      if (role == null) throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'role');
      final Object? pack = entry['pack'];
      if (pack != null && (pack is! String || !isValidCatalogueReleaseId(pack))) {
        throw const CatalogueManifestException(CatalogueManifestReason.malformed, 'pack');
      }
      inventory.add(CatalogueInventoryEntry(
        role: role,
        path: path! as String,
        length: length,
        installedLength: installed,
        sha256: hash,
        pack: pack as String?,
      ));
    }
    for (final CatalogueFileRole role in CatalogueFileRole.core) {
      if (!inventory.any((CatalogueInventoryEntry e) => e.role == role && e.pack == null)) {
        throw const CatalogueManifestException(CatalogueManifestReason.missingRole);
      }
    }
    return CatalogueManifest(
      releaseId: releaseId! as String,
      schemaVersion: schema,
      identityVersion: _int(json['identity_version']),
      normaliserVersion: _string(json['normaliser_version']),
      clientMin: clientMin,
      clientMax: clientMax,
      createdAt: _string(json['created_at']),
      coverage: _coverage(_object(json['coverage'])),
      storedBytes: _int(_object(json['sizes'])['stored_bytes']),
      installedBytes: _int(_object(json['sizes'])['installed_bytes']),
      inventory: List<CatalogueInventoryEntry>.unmodifiable(inventory),
      packs: List<CataloguePack>.unmodifiable(
          <CataloguePack>[for (final Object? p in _list(json['packs'])) _pack(_object(p))]),
      sources: List<CatalogueSourceInfo>.unmodifiable(
          <CatalogueSourceInfo>[for (final Object? s in _list(json['sources'])) _source(_object(s))]),
      publishable: _bool(json['publishable']),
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

int _length(Object? value) {
  if (value is! int || value < 0 || value > CatalogueReleaseLimits.fileMaxBytes) {
    throw const CatalogueManifestException(CatalogueManifestReason.badLength);
  }
  return value;
}

String _string(Object? value) {
  if (value is String && value.isNotEmpty) return value;
  throw _malformed('expected a string');
}

bool _bool(Object? value) {
  if (value is bool) return value;
  throw _malformed('expected a boolean');
}

CatalogueCoverage _coverage(Map<String, Object?> json) {
  return CatalogueCoverage(
    scope: _string(json['scope']),
    complete: _bool(json['complete']),
    objects: _int(json['objects']),
    aliases: _int(json['aliases']),
    withDetailInCore: _int(json['with_detail_in_core']),
    packObjects: <String, int>{
      for (final Object? p in _list(json['packs'])) _string(_object(p)['pack_id']): _int(_object(p)['objects']),
    },
    knownGaps: <String>[for (final Object? g in _list(json['known_gaps'])) _string(g)],
  );
}

CataloguePack _pack(Map<String, Object?> json) {
  return CataloguePack(
    packId: _string(json['pack_id']),
    optional: _bool(json['optional']),
    requires: <String>[for (final Object? r in _list(json['requires'])) _string(r)],
    objects: _int(json['objects']),
    storedBytes: _int(json['stored_bytes']),
    installedBytes: _int(json['installed_bytes']),
  );
}

CatalogueSourceInfo _source(Map<String, Object?> json) {
  return CatalogueSourceInfo(
    id: _string(json['id']),
    release: _string(json['release']),
    cleared: _bool(json['cleared']),
    fixture: _bool(json['fixture']),
    dryRun: _bool(json['dry_run']),
    licence: _string(json['licence']),
    attribution: _string(json['attribution']),
  );
}
