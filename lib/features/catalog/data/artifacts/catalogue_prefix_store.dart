import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/object_id.dart';
import 'catalogue_disk_space.dart';
import 'catalogue_installer.dart' show CatalogueByteSource;
import 'catalogue_manifest.dart';

// Name portions and the exact identifier route (docs/catalogue-search-feasibility.md,
// docs/catalogue-spec.md section 10, plan 18-08, D-10 and D-11).
//
// A prefix release is built by scripts/catalogue_prefix_build.py from one verified core
// release. This file reads one on demand, a few small files at a time, and keeps what it
// fetched under a storage ceiling of its own:
//
// * Every file is checked before it is trusted: the pointer names the manifest by SHA-256,
//   the manifest names the directory and the identifier files by length and SHA-256, the
//   directory names every shard page the same way, and an identifier fence names every
//   block. A wrong release, schema, path, length, hash, page or row is a typed refusal,
//   never a miss.
// * One search spends at most [CataloguePrefixLimits.searchReads] reads and
//   [CataloguePrefixLimits.searchBytes] bytes, less what the rest of the search already
//   used. A page already on the device costs no read. Running out stops the search with a
//   truncated answer and a cursor, never with a complete one.
// * A new release is staged, verified and activated; the pointer moves last. Whatever goes
//   wrong before that leaves the old release serving and the installed pack, the saved
//   metadata and Recents untouched: this store owns only its own folder.
// * Pages are evicted least-recently-used under [CataloguePrefixLimits.storageCeilingBytes],
//   which counts staged work and the retained previous release as well.
//
// Every number is a provisional implementation limit, none measured on a phone. Nothing here
// opens a connection by itself: bytes come from the [CatalogueByteSource] the caller enrols,
// and with none enrolled the store reads only what is already on the device.

/// Provisional limits of the portion reader, all unmeasured (docs/catalogue-spec.md section 10).
abstract final class CataloguePrefixLimits {
  /// Most network reads one search may spend.
  static const int searchReads = 3;

  /// Most bytes one search may transfer in total, with everything else in the search.
  static const int searchBytes = 100 * 1024;

  /// Most pages, from disk or the network, one search may look at.
  static const int searchPages = 12;

  /// Most rows one portion answer returns.
  static const int maxRows = 50;

  /// Largest shard page.
  static const int pageMaxBytes = 24 * 1024;

  /// Largest identifier block.
  static const int identifierBlockMaxBytes = 8 * 1024;

  /// Largest identifier fence index.
  static const int identifierIndexMaxBytes = 256 * 1024;

  /// Largest directory file.
  static const int directoryMaxBytes = 1024 * 1024;

  /// Largest pointer file.
  static const int pointerMaxBytes = 4096;

  /// The separate storage ceiling: staged work, the active and the retained release, and every cached page.
  static const int storageCeilingBytes = 8 * 1024 * 1024;

  /// Free space that must remain on the volume after a write.
  static const int freeMarginBytes = 4 * 1024 * 1024;
}

/// Why a portion read or an update was refused.
enum CataloguePrefixReason {
  /// The origin could not deliver a file.
  sourceFailed,

  /// The pointer is unreadable, names another path or carries a bad hash.
  pointerInvalid,

  /// The manifest bytes do not match the hash the pointer names.
  manifestHashMismatch,

  /// The manifest was refused: shape, version, bound, path, coverage or sources.
  manifestRejected,

  /// The directory or a fence index was refused.
  directoryRejected,

  /// A file's bytes do not match the hash that names it.
  hashMismatch,

  /// A file has another length than the one that names it.
  lengthMismatch,

  /// A shard page or block names another release, prefix, page or row than the one asked for.
  pageRejected,

  /// A release id is already on the device with other content.
  releaseConflict,

  /// The volume has too little free space for the update.
  lowDisk,

  /// Free space could not be read.
  spaceUnknown,

  /// The store's own ceiling cannot hold the update.
  lowStorage,

  /// A storage call failed.
  storageFailed,

  /// A fixture release was offered to a store that does not accept one.
  fixtureRefused,

  /// A cursor was issued for another release, key or namespace, or points outside the release.
  cursorInvalid,
}

/// A portion read or update that stopped. Nothing was activated and the previous release still serves.
final class CataloguePrefixException implements Exception {
  const CataloguePrefixException(this.reason, [this.message]);

  final CataloguePrefixReason reason;
  final String? message;

  @override
  String toString() => 'CataloguePrefixException(${reason.name}${message == null ? '' : ': $message'})';
}

// ---------------------------------------------------------------------------
// Wire documents
// ---------------------------------------------------------------------------

const String _kPrefixFormat = 'astr-catalogue-prefix-release';
const String _kDirectoryFormat = 'astr-catalogue-prefix-directory';
const String _kShardFormat = 'astr-catalogue-prefix-shard';
const String _kFencesFormat = 'astr-catalogue-identifier-fences';
const String _kPointerFormat = 'astr-catalogue-prefix-pointer';
const String _kPointerFile = 'prefix/pointer.json';

/// The one folder of a bucket that holds prefix releases.
const String kCataloguePrefixBucketFolder = 'prefix';

/// Room kept beside what a write needs for the usage record and the pointer, which are written after it.
const int _kIndexHeadroom = 2048;

final RegExp _kSha = RegExp(r'^[0-9a-f]{64}$');
final RegExp _kCreatedAt = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$');

CataloguePrefixException _refuse(CataloguePrefixReason reason, [String? message]) => CataloguePrefixException(reason, message);

Map<String, Object?>? _map(Object? value) => value is Map<String, Object?> ? value : null;

int? _count(Object? value) => value is int && value >= 0 ? value : null;

String? _text(Object? value) => value is String && value.isNotEmpty ? value : null;

Object? _decodeJson(Uint8List bytes, CataloguePrefixReason reason) {
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw _refuse(reason, 'not JSON');
  }
}

/// The first [count] code points of [text], or all of it when shorter.
String cataloguePrefixOf(String text, int count) => String.fromCharCodes(text.runes.take(count));

int _runeCount(String text) => text.runes.length;

/// The key and every key with one code point removed: the one-edit deletion neighbourhood.
Set<String> cataloguePrefixDeletionKeys(String key) {
  final List<int> runes = key.runes.toList();
  final Set<String> found = <String>{key};
  for (int i = 0; i < runes.length; i++) {
    if (runes.length < 2) break;
    found.add(String.fromCharCodes(<int>[...runes.sublist(0, i), ...runes.sublist(i + 1)]));
  }
  return found;
}

/// True when [a] and [b] differ by one insertion, deletion, substitution or adjacent transposition.
bool cataloguePrefixWithinOneEdit(String a, String b) {
  if (a == b) return false;
  final List<int> x = a.runes.toList();
  final List<int> y = b.runes.toList();
  if ((x.length - y.length).abs() > 1) return false;
  if (x.length == y.length) {
    final List<int> diff = <int>[
      for (int i = 0; i < x.length; i++)
        if (x[i] != y[i]) i
    ];
    if (diff.length == 1) return true;
    return diff.length == 2 && diff[1] == diff[0] + 1 && x[diff[0]] == y[diff[1]] && x[diff[1]] == y[diff[0]];
  }
  final List<int> longer = x.length > y.length ? x : y;
  final List<int> shorter = x.length > y.length ? y : x;
  for (int i = 0; i < longer.length; i++) {
    final List<int> cut = <int>[...longer.sublist(0, i), ...longer.sublist(i + 1)];
    bool same = cut.length == shorter.length;
    for (int j = 0; same && j < cut.length; j++) {
      if (cut[j] != shorter[j]) same = false;
    }
    if (same) return true;
  }
  return false;
}

String _hex(String prefix) => <String>[for (final int b in utf8.encode(prefix)) b.toRadixString(16).padLeft(2, '0')].join();

/// The release-relative path of one shard page.
String cataloguePrefixShardPath(String kind, String prefix, int page) => '$kind/${_hex(prefix)}-$page.json';

/// One namespace the identifier route carries.
final class CataloguePrefixNamespace {
  const CataloguePrefixNamespace({
    required this.namespace,
    required this.covered,
    required this.upstream,
    required this.rows,
  });

  /// The wire name: `messier`, `ngc`, `ic` or `pgc`.
  final String namespace;

  /// True for `covered` (a miss is complete for [upstream]); false for `alias_only` (a hit is real, a miss proves nothing).
  final bool covered;

  /// The upstream source and release the rows come from, such as `openngc-v20260501`.
  final String upstream;
  final int rows;
}

/// One file the manifest declares.
final class CataloguePrefixFile {
  const CataloguePrefixFile({required this.role, required this.path, required this.length, required this.sha256, this.namespace});

  final String role;
  final String path;
  final int length;
  final String sha256;
  final String? namespace;
}

/// One source stamp.
final class CataloguePrefixSource {
  const CataloguePrefixSource({required this.id, required this.release, required this.cleared, required this.fixture});

  final String id;
  final String release;
  final bool cleared;
  final bool fixture;
}

/// The manifest of one prefix release, validated before any of its bytes is trusted.
final class CataloguePrefixManifest {
  const CataloguePrefixManifest._({
    required this.releaseId,
    required this.nameWidth,
    required this.typoWidth,
    required this.typoMinTerm,
    required this.typoMaxTerm,
    required this.namespaces,
    required this.files,
    required this.sources,
    required this.storedBytes,
  });

  /// Decodes and validates [bytes]. Throws [CataloguePrefixException] (`manifestRejected`) with the reason code
  /// scripts/catalogue_prefix_build.py uses.
  factory CataloguePrefixManifest.decode(Uint8List bytes) {
    CataloguePrefixException no(String why) => _refuse(CataloguePrefixReason.manifestRejected, why);
    if (bytes.length > CatalogueReleaseLimits.manifestMaxBytes) throw no('manifest_too_large');
    final Map<String, Object?>? doc = _map(_decodeJson(bytes, CataloguePrefixReason.manifestRejected));
    if (doc == null) throw no('malformed');
    if (doc['format'] != _kPrefixFormat) throw no('wrong_format');
    if (doc['schema_version'] != 1) throw no('unsupported_schema');
    final Object? release = doc['release_id'];
    if (release is! String || !isValidCatalogueReleaseId(release)) throw no('bad_release_id');
    if (doc['normaliser_version'] != kCatalogueNormaliserVersion) throw no('unsupported_normaliser');
    final Map<String, Object?>? client = _map(doc['supported_client']);
    final int? min = client == null ? null : _count(client['min']);
    final int? max = client == null ? null : _count(client['max']);
    if (min == null || max == null) throw no('malformed');
    if (min > max) throw no('bad_client_bounds');
    if (kCatalogueClientFormat < min || kCatalogueClientFormat > max) throw no('client_incompatible');
    if (doc['encoding'] != 'identity') throw no('unsupported_encoding');
    final Object? created = doc['created_at'];
    if (created is! String || !_kCreatedAt.hasMatch(created)) throw no('malformed');
    final Map<String, Object?>? source = _map(doc['source_release']);
    if (source == null || _text(source['release_id']) == null || !_kSha.hasMatch('${source['manifest_sha256']}')) throw no('malformed');
    final Map<String, Object?>? limits = _map(doc['limits']);
    if (limits == null) throw no('bad_limits');
    const Map<String, int> ceilings = <String, int>{
      'search_reads': 8,
      'search_bytes': 1024 * 1024,
      'max_rows': 200,
      'shard_max_bytes': 64 * 1024,
      'identifier_block_max_bytes': 64 * 1024,
    };
    for (final MapEntry<String, int> entry in ceilings.entries) {
      final int? value = _count(limits[entry.key]);
      if (value == null || value < 1 || value > entry.value) throw no('bad_limits');
    }
    final Map<String, Object?>? layout = _map(doc['layout']);
    final int? nameWidth = layout == null ? null : _count(layout['name_width']);
    final int? typoWidth = layout == null ? null : _count(layout['typo_width']);
    final int? typoMin = layout == null ? null : _count(layout['typo_min_term']);
    final int? typoMax = layout == null ? null : _count(layout['typo_max_term']);
    if (layout == null ||
        nameWidth == null ||
        typoWidth == null ||
        typoMin == null ||
        typoMax == null ||
        nameWidth < 2 ||
        nameWidth > 4 ||
        typoWidth < 1 ||
        typoWidth > _min(nameWidth, 2) ||
        layout['max_edit'] != 1 ||
        typoMin < 1 ||
        typoMax < typoMin ||
        typoMax > 128) {
      throw no('bad_layout');
    }
    final Object? inventoryRaw = doc['inventory'];
    if (inventoryRaw is! List<Object?> || inventoryRaw.isEmpty || inventoryRaw.length > 64) throw no('malformed');
    final List<CataloguePrefixFile> files = <CataloguePrefixFile>[];
    final Set<String> paths = <String>{};
    final Set<String> roles = <String>{};
    for (final Object? item in inventoryRaw) {
      final Map<String, Object?>? entry = _map(item);
      if (entry == null) throw no('malformed');
      final Object? path = entry['path'];
      if (!isValidCataloguePath(path) || path == 'manifest.json') throw no('bad_path');
      final Object? sha = entry['sha256'];
      if (sha is! String || !_kSha.hasMatch(sha)) throw no('bad_hash');
      final int? length = _count(entry['length']);
      final int? installed = _count(entry['installed_length']);
      if (length == null ||
          installed == null ||
          length > CatalogueReleaseLimits.fileMaxBytes ||
          installed > CatalogueReleaseLimits.fileMaxBytes) {
        throw no('bad_length');
      }
      final Object? role = entry['role'];
      if (role != 'directory' && role != 'identifier_index' && role != 'identifier_blocks') throw no('unknown_role');
      final Object? ns = entry['namespace'];
      if ((role == 'directory') != (path == 'directory.json')) throw no('malformed');
      if (role == 'directory' ? ns != null : ns is! String) throw no('malformed');
      if (!paths.add(path! as String)) throw no('duplicate_path');
      if (!roles.add('$role|$ns')) throw no('duplicate_role');
      files.add(CataloguePrefixFile(role: role! as String, path: path as String, length: length, sha256: sha, namespace: ns as String?));
    }
    if (!roles.contains('directory|null')) throw no('duplicate_role');
    final Map<String, Object?>? coverage = _map(doc['coverage']);
    if (coverage == null || coverage['complete'] != false || _text(coverage['scope']) == null) throw no('bad_coverage');
    final Object? namespacesRaw = coverage['namespaces'];
    if (namespacesRaw is! List<Object?>) throw no('bad_coverage');
    final List<CataloguePrefixNamespace> namespaces = <CataloguePrefixNamespace>[];
    for (final Object? item in namespacesRaw) {
      final Map<String, Object?>? ns = _map(item);
      final Object? wire = ns?['ns'];
      final Object? status = ns?['status'];
      final int? rows = ns == null ? null : _count(ns['rows']);
      if (ns == null ||
          wire is! String ||
          !const <String>{'messier', 'ngc', 'ic', 'pgc'}.contains(wire) ||
          namespaces.any((CataloguePrefixNamespace n) => n.namespace == wire) ||
          (status != 'covered' && status != 'alias_only') ||
          ns['complete'] != (status == 'covered') ||
          _text(ns['upstream']) == null ||
          rows == null) {
        throw no('bad_coverage');
      }
      namespaces
          .add(CataloguePrefixNamespace(namespace: wire, covered: status == 'covered', upstream: ns['upstream']! as String, rows: rows));
    }
    for (final CataloguePrefixNamespace item in namespaces) {
      if (!roles.contains('identifier_index|${item.namespace}') || !roles.contains('identifier_blocks|${item.namespace}')) {
        throw no('bad_coverage');
      }
    }
    if (files.where((CataloguePrefixFile f) => f.namespace != null).map((CataloguePrefixFile f) => f.namespace).toSet().length !=
        namespaces.length) {
      throw no('bad_coverage');
    }
    for (final String key in <String>['name_aliases', 'typo', 'modes']) {
      if (_map(coverage[key]) == null) throw no('bad_coverage');
    }
    final Map<String, Object?>? sizes = _map(doc['sizes']);
    final int? stored = sizes == null ? null : _count(sizes['stored_bytes']);
    final int? shardBytes = sizes == null ? null : _count(sizes['shard_bytes']);
    if (sizes == null ||
        stored == null ||
        shardBytes == null ||
        _count(sizes['installed_bytes']) == null ||
        _count(sizes['shard_pages']) == null) {
      throw no('malformed');
    }
    if (stored != files.fold<int>(0, (int a, CataloguePrefixFile f) => a + f.length) + shardBytes) throw no('size_mismatch');
    final Object? sourcesRaw = doc['sources'];
    if (sourcesRaw is! List<Object?> || sourcesRaw.isEmpty) throw no('bad_source');
    final List<CataloguePrefixSource> sources = <CataloguePrefixSource>[];
    for (final Object? item in sourcesRaw) {
      final Map<String, Object?>? s = _map(item);
      if (s == null ||
          _text(s['id']) == null ||
          _text(s['release']) == null ||
          _text(s['licence']) == null ||
          _text(s['attribution']) == null ||
          s['cleared'] is! bool ||
          s['fixture'] is! bool ||
          s['dry_run'] is! bool) {
        throw no('bad_source');
      }
      if (s['dry_run'] == true) throw no('bad_source');
      sources.add(CataloguePrefixSource(
        id: s['id']! as String,
        release: s['release']! as String,
        cleared: s['cleared']! as bool,
        fixture: s['fixture']! as bool,
      ));
    }
    if (doc['obligations'] is! List<Object?> || doc['source_reconciled'] is! bool) throw no('malformed');
    if (doc['publishable'] != false) throw no('malformed');
    // A real source must say it was cleared and reconciled; a fixture is a fixture and nothing else.
    final bool fixture = sources.every((CataloguePrefixSource s) => s.fixture);
    if (!fixture && (sources.any((CataloguePrefixSource s) => s.fixture || !s.cleared) || doc['source_reconciled'] != true)) {
      throw no('uncleared_source');
    }
    return CataloguePrefixManifest._(
      releaseId: release,
      nameWidth: nameWidth,
      typoWidth: typoWidth,
      typoMinTerm: typoMin,
      typoMaxTerm: typoMax,
      namespaces: List<CataloguePrefixNamespace>.unmodifiable(namespaces),
      files: List<CataloguePrefixFile>.unmodifiable(files),
      sources: List<CataloguePrefixSource>.unmodifiable(sources),
      storedBytes: stored,
    );
  }

  final String releaseId;
  final int nameWidth;
  final int typoWidth;
  final int typoMinTerm;
  final int typoMaxTerm;
  final List<CataloguePrefixNamespace> namespaces;
  final List<CataloguePrefixFile> files;
  final List<CataloguePrefixSource> sources;

  /// What the release says it stores in all, shards included.
  final int storedBytes;

  /// True when every source is the synthetic fixture registry: a release only a test or a fake bucket carries.
  bool get isFixture => sources.every((CataloguePrefixSource s) => s.fixture);

  /// The label of the first source, such as `openngc-v20260501`, for a name answer's release.
  String get sourceLabel => '${sources.first.id}-${sources.first.release}';

  CataloguePrefixNamespace? namespaceOf(String wire) {
    for (final CataloguePrefixNamespace item in namespaces) {
      if (item.namespace == wire) return item;
    }
    return null;
  }

  CataloguePrefixFile? file(String role, {String? namespace}) {
    for (final CataloguePrefixFile f in files) {
      if (f.role == role && f.namespace == namespace) return f;
    }
    return null;
  }
}

int _min(int a, int b) => a < b ? a : b;

/// One shard page the directory lists.
final class CataloguePrefixPageEntry {
  const CataloguePrefixPageEntry({
    required this.prefix,
    required this.page,
    required this.first,
    required this.rows,
    required this.length,
    required this.sha256,
  });

  final String prefix;
  final int page;
  final String first;
  final int rows;
  final int length;
  final String sha256;
}

/// The directory of one release: every shard page with its length and hash.
final class CataloguePrefixDirectory {
  const CataloguePrefixDirectory._(this.name, this.typo);

  factory CataloguePrefixDirectory.decode(Uint8List bytes, CataloguePrefixManifest manifest) {
    CataloguePrefixException no(String why) => _refuse(CataloguePrefixReason.directoryRejected, why);
    if (bytes.length > CataloguePrefixLimits.directoryMaxBytes) throw no('directory_too_large');
    final Map<String, Object?>? doc = _map(_decodeJson(bytes, CataloguePrefixReason.directoryRejected));
    if (doc == null || doc['format'] != _kDirectoryFormat || doc['schema_version'] != 1 || doc['release_id'] != manifest.releaseId) {
      throw no('format');
    }
    Map<String, List<CataloguePrefixPageEntry>> section(String kind, int width) {
      final Map<String, Object?>? part = _map(doc[kind]);
      final Object? pages = part?['pages'];
      if (part == null || part['width'] != width || pages is! List<Object?>) throw no(kind);
      final Map<String, List<CataloguePrefixPageEntry>> out = <String, List<CataloguePrefixPageEntry>>{};
      String? last;
      for (final Object? item in pages) {
        final Map<String, Object?>? e = _map(item);
        final Object? prefix = e?['prefix'];
        final int? page = e == null ? null : _count(e['page']);
        final Object? first = e?['first'];
        final int? rows = e == null ? null : _count(e['rows']);
        final int? length = e == null ? null : _count(e['length']);
        final Object? sha = e?['sha256'];
        if (e == null ||
            prefix is! String ||
            prefix.isEmpty ||
            _runeCount(prefix) > width ||
            page == null ||
            first is! String ||
            rows == null ||
            rows < 1 ||
            length == null ||
            length > CataloguePrefixLimits.pageMaxBytes ||
            sha is! String ||
            !_kSha.hasMatch(sha)) {
          throw no('$kind entry');
        }
        // Entries are sorted by prefix in UTF-8 order; the pages of one prefix follow each other from zero.
        if (last != null && last != prefix && compareUtf8(prefix, last) <= 0) throw no('$kind entries are not sorted');
        last = prefix;
        final List<CataloguePrefixPageEntry> list = out.putIfAbsent(prefix, () => <CataloguePrefixPageEntry>[]);
        if (page != list.length) throw no('$kind pages of a prefix are not contiguous');
        if (!isValidCataloguePath(cataloguePrefixShardPath(kind, prefix, page))) throw no('$kind path');
        list.add(CataloguePrefixPageEntry(prefix: prefix, page: page, first: first, rows: rows, length: length, sha256: sha));
      }
      return out;
    }

    return CataloguePrefixDirectory._(section('name', manifest.nameWidth), section('typo', manifest.typoWidth));
  }

  /// Name shard pages by prefix, in page order.
  final Map<String, List<CataloguePrefixPageEntry>> name;

  /// Typo shard pages by prefix, in page order.
  final Map<String, List<CataloguePrefixPageEntry>> typo;

  int get pageCount =>
      name.values.fold<int>(0, (int a, List<CataloguePrefixPageEntry> l) => a + l.length) +
      typo.values.fold<int>(0, (int a, List<CataloguePrefixPageEntry> l) => a + l.length);
}

/// One alias row of a shard page, with the identity it points at.
final class CataloguePrefixRow {
  const CataloguePrefixRow({required this.key, required this.id, required this.text, required this.name, required this.family});

  final String key;
  final ObjectId id;
  final String text;
  final String name;
  final ObjectFamily family;
}

final Map<String, ObjectFamily> _kFamilies = ObjectFamily.values.asNameMap();

CataloguePrefixRow _row(String key, String id, String text, String name, String family) {
  final ObjectId? parsed = ObjectId.tryParse(id);
  final ObjectFamily? known = _kFamilies[family];
  if (parsed == null || known == null || key.isEmpty) throw _refuse(CataloguePrefixReason.pageRejected, 'row identity');
  return CataloguePrefixRow(key: key, id: parsed, text: text, name: name, family: known);
}

/// Decodes one shard page and checks it names this release, prefix and page. [kind] is `name` or `typo`.
List<CataloguePrefixRow> _decodePage(String kind, CataloguePrefixPageEntry entry, Uint8List bytes, CataloguePrefixManifest manifest) {
  CataloguePrefixException no(String why) => _refuse(CataloguePrefixReason.pageRejected, why);
  final Map<String, Object?>? doc = _map(_decodeJson(bytes, CataloguePrefixReason.pageRejected));
  if (doc == null ||
      doc['format'] != _kShardFormat ||
      doc['schema_version'] != 1 ||
      doc['kind'] != kind ||
      doc['release_id'] != manifest.releaseId ||
      doc['prefix'] != entry.prefix ||
      doc['page'] != entry.page) {
    throw no('page header');
  }
  final Map<String, Object?>? objects = _map(doc['objects']);
  final Object? rows = doc['rows'];
  if (objects == null || rows is! List<Object?> || rows.length != entry.rows) throw no('page rows');
  final int width = kind == 'name' ? manifest.nameWidth : manifest.typoWidth;
  final List<CataloguePrefixRow> out = <CataloguePrefixRow>[];
  String? last;
  for (final Object? raw in rows) {
    if (raw is! List<Object?> || raw.length != 3 || raw.any((Object? v) => v is! String)) throw no('row shape');
    final String key = raw[0]! as String;
    final String id = raw[1]! as String;
    final String text = raw[2]! as String;
    final Object? identity = objects[id];
    if (identity is! List<Object?> || identity.length != 2 || identity[0] is! String || identity[1] is! String) throw no('row object');
    if (utf8.encode(key).length > 128 || utf8.encode(text).length > 128) throw no('row bound');
    if (kind == 'name'
        ? !key.startsWith(entry.prefix)
        : !cataloguePrefixDeletionKeys(key).any((String d) => cataloguePrefixOf(d, width) == entry.prefix)) {
      throw no('row outside its shard');
    }
    final String order = '$key\u0000$id\u0000$text';
    if (last != null && compareUtf8(order, last) < 0) throw no('rows are not sorted');
    last = order;
    out.add(_row(key, id, text, identity[0]! as String, identity[1]! as String));
  }
  if (out.isNotEmpty && out.first.key != entry.first) throw no('first key');
  return out;
}

/// One block the identifier fence names.
final class _Block {
  const _Block({required this.first, required this.offset, required this.length, required this.rows, required this.sha256});

  final String first;
  final int offset;
  final int length;
  final int rows;
  final String sha256;
}

List<_Block> _decodeFences(Uint8List bytes, String namespace, CataloguePrefixManifest manifest, int blocksLength) {
  CataloguePrefixException no(String why) => _refuse(CataloguePrefixReason.directoryRejected, '$namespace: $why');
  final Map<String, Object?>? doc = _map(_decodeJson(bytes, CataloguePrefixReason.directoryRejected));
  final Object? blocks = doc?['blocks'];
  if (doc == null ||
      doc['format'] != _kFencesFormat ||
      doc['schema_version'] != 1 ||
      doc['namespace'] != namespace ||
      doc['release_id'] != manifest.releaseId ||
      blocks is! List<Object?>) {
    throw no('fence header');
  }
  final List<_Block> out = <_Block>[];
  int expected = 0;
  String? last;
  for (final Object? item in blocks) {
    final Map<String, Object?>? b = _map(item);
    final Object? first = b?['first'];
    final int? offset = b == null ? null : _count(b['offset']);
    final int? length = b == null ? null : _count(b['length']);
    final int? rows = b == null ? null : _count(b['rows']);
    final Object? sha = b?['sha256'];
    if (b == null || first is! String || offset == null || length == null || rows == null || sha is! String || !_kSha.hasMatch(sha)) {
      throw no('block entry');
    }
    if (offset != expected || length < 1 || length > CataloguePrefixLimits.identifierBlockMaxBytes || rows < 1) throw no('block range');
    if (last != null && compareUtf8(first, last) <= 0) throw no('fences are not sorted');
    last = first;
    expected = offset + length;
    out.add(_Block(first: first, offset: offset, length: length, rows: rows, sha256: sha));
  }
  if (expected != blocksLength) throw no('blocks do not cover the file');
  return out;
}

// ---------------------------------------------------------------------------
// Reads
// ---------------------------------------------------------------------------

/// What one search may still spend on portions. A page already on the device costs a page and no read.
final class CataloguePrefixBudget {
  CataloguePrefixBudget({
    int reads = CataloguePrefixLimits.searchReads,
    int bytes = CataloguePrefixLimits.searchBytes,
    int usedBytes = 0,
    int pages = CataloguePrefixLimits.searchPages,
  })  : _readsLeft = reads,
        _bytesLeft = bytes - usedBytes,
        _pagesLeft = pages;

  int _readsLeft;
  int _bytesLeft;
  int _pagesLeft;

  /// Network reads made and bytes transferred by this search.
  int reads = 0;
  int bytes = 0;

  /// Whether another page may be looked at.
  bool takePage() {
    if (_pagesLeft < 1) return false;
    _pagesLeft--;
    return true;
  }

  /// Spends one read of [length] bytes, or refuses without spending when either limit would pass.
  bool takeRead(int length) {
    if (_readsLeft < 1 || length > _bytesLeft) return false;
    _readsLeft--;
    _bytesLeft -= length;
    reads++;
    bytes += length;
    return true;
  }
}

/// The answer of a name or typo read.
final class CataloguePrefixRead {
  const CataloguePrefixRead({
    required this.rows,
    required this.releaseId,
    required this.sourceLabel,
    required this.truncated,
    this.next,
    this.unsupported = false,
  });

  /// No release is active, or the key lies outside what the release serves.
  const CataloguePrefixRead.unsupported({String releaseId = '', String sourceLabel = ''})
      : this(rows: const <CataloguePrefixRow>[], releaseId: releaseId, sourceLabel: sourceLabel, truncated: false, unsupported: true);

  final List<CataloguePrefixRow> rows;
  final String releaseId;
  final String sourceLabel;

  /// A read, byte, page or row limit stopped the search before the end.
  final bool truncated;

  /// Where a continuation starts, when [truncated] came from a prefix page boundary or a row cut.
  final ({int page, int row})? next;
  final bool unsupported;
}

/// What an identifier read found.
enum CataloguePrefixIdentifierState { match, noMatch, unsupported, truncated }

/// The answer of an identifier read.
final class CataloguePrefixIdentifierRead {
  const CataloguePrefixIdentifierRead({
    required this.state,
    required this.rows,
    required this.complete,
    required this.upstream,
    required this.releaseId,
  });

  const CataloguePrefixIdentifierRead.unsupported({String releaseId = ''})
      : this(
            state: CataloguePrefixIdentifierState.unsupported,
            rows: const <CataloguePrefixRow>[],
            complete: false,
            upstream: '',
            releaseId: releaseId);

  final CataloguePrefixIdentifierState state;
  final List<CataloguePrefixRow> rows;

  /// True only for a namespace the manifest declares covered, answered in full.
  final bool complete;
  final String upstream;
  final String releaseId;
}

// ---------------------------------------------------------------------------
// The store
// ---------------------------------------------------------------------------

/// Where an update stopped, for tests that stand in for a killed process.
enum CataloguePrefixStage {
  pointerRead,
  manifestStaged,
  directoryStaged,
  releasePlaced,
  pointerTempWritten,
  pointerSwapped,
  pruned,
}

/// Test hooks. A throw inside [onStage] stands in for a process that died there.
final class CataloguePrefixHooks {
  const CataloguePrefixHooks({this.onStage});

  final Future<void> Function(CataloguePrefixStage stage)? onStage;
}

/// What [CataloguePrefixStore.refresh] did.
enum CataloguePrefixRefresh { unchanged, activated, notConfigured }

final class _Active {
  const _Active({required this.releaseId, required this.manifestSha, required this.manifest, required this.directory});

  final String releaseId;
  final String manifestSha;
  final CataloguePrefixManifest manifest;
  final CataloguePrefixDirectory directory;
}

final class _Entry {
  _Entry(this.release, this.pointerSha);

  final String release;
  final String pointerSha;
}

/// The device side of the name portions: a pointer, at most two releases, staged work and an LRU of fetched pages.
final class CataloguePrefixStore {
  CataloguePrefixStore({
    required Future<Directory> Function() rootResolver,
    this.origin,
    this.allowFixture = false,
    this.ceilingBytes = CataloguePrefixLimits.storageCeilingBytes,
    CatalogueDiskSpace? diskSpace,
    this.hooks = const CataloguePrefixHooks(),
  })  : _rootResolver = rootResolver,
        _diskSpace = diskSpace ?? const UnknownCatalogueDiskSpace();

  final Future<Directory> Function() _rootResolver;

  /// Where bytes come from, or null when no origin is enrolled: then the store serves only what is on the device and never reads.
  final CatalogueByteSource? origin;

  /// Whether a fixture release is accepted. Production never sets it.
  final bool allowFixture;
  final int ceilingBytes;
  final CataloguePrefixHooks hooks;
  final CatalogueDiskSpace _diskSpace;

  Directory? _base;
  _Active? _active;
  bool _loaded = false;
  Future<void> _tail = Future<void>.value();
  Future<CataloguePrefixRefresh>? _refreshing;
  final Map<String, int> _used = <String, int>{};
  int _seq = 0;
  bool _lruRead = false;

  /// Whether an origin is enrolled.
  bool get isEnrolled => origin != null;

  Future<T> _serial<T>(Future<T> Function() action) {
    final Completer<T> done = Completer<T>();
    final Future<void> previous = _tail;
    _tail = done.future.then<void>((_) {}, onError: (Object _) {});
    previous.then<void>((_) async {
      try {
        done.complete(await action());
      } on Object catch (error, stack) {
        done.completeError(error, stack);
      }
    });
    return done.future;
  }

  Future<Directory> _baseDir() async {
    final Directory? held = _base;
    if (held != null) return held;
    final Directory root = await _rootResolver();
    return _base = Directory('${root.path}/catalogue_portions');
  }

  Future<void> _stage(CataloguePrefixStage stage) async => hooks.onStage?.call(stage);

  File _pointerFile(Directory base) => File('${base.path}/pointer.json');
  Directory _releaseDir(Directory base, String id) => Directory('${base.path}/releases/$id');
  Directory _stagingDir(Directory base, String id) => Directory('${base.path}/staging/$id');
  File _lruFile(Directory base) => File('${base.path}/lru.json');

  // ----- pointer ---------------------------------------------------------------------------

  static Map<String, Object?> _entryJson(_Entry e) => <String, Object?>{'release_id': e.release, 'manifest_sha256': e.pointerSha};

  _Entry? _entryOf(Object? raw) {
    final Map<String, Object?>? m = _map(raw);
    final Object? id = m?['release_id'];
    final Object? sha = m?['manifest_sha256'];
    if (id is! String || !isValidCatalogueReleaseId(id) || sha is! String || !_kSha.hasMatch(sha)) return null;
    return _Entry(id, sha);
  }

  /// (active, previous) from the pointer file, or null when absent. Throws `pointerInvalid` when unreadable.
  ({_Entry active, _Entry? previous})? _readPointer(Directory base) {
    final File file = _pointerFile(base);
    if (!file.existsSync()) return null;
    try {
      final Uint8List bytes = file.readAsBytesSync();
      if (bytes.length > CataloguePrefixLimits.pointerMaxBytes) throw _refuse(CataloguePrefixReason.pointerInvalid, 'too large');
      final Map<String, Object?>? doc = _map(jsonDecode(utf8.decode(bytes)));
      final _Entry? active = _entryOf(doc?['active']);
      if (doc == null || doc['format'] != 'astr-catalogue-prefix-local-pointer' || doc['schema_version'] != 1 || active == null) {
        throw _refuse(CataloguePrefixReason.pointerInvalid, 'shape');
      }
      final Object? previousRaw = doc['previous'];
      final _Entry? previous = previousRaw == null ? null : _entryOf(previousRaw);
      if (previousRaw != null && previous == null) throw _refuse(CataloguePrefixReason.pointerInvalid, 'previous');
      return (active: active, previous: previous);
    } on CataloguePrefixException {
      rethrow;
    } on Object {
      throw _refuse(CataloguePrefixReason.pointerInvalid, 'unreadable');
    }
  }

  Future<void> _writePointer(Directory base, _Entry active, _Entry? previous) async {
    base.createSync(recursive: true);
    final File temp = File('${base.path}/pointer.json.${_nonce()}.tmp');
    try {
      final RandomAccessFile out = await temp.open(mode: FileMode.write);
      try {
        await out.writeString(jsonEncode(<String, Object?>{
          'format': 'astr-catalogue-prefix-local-pointer',
          'schema_version': 1,
          'active': _entryJson(active),
          'previous': previous == null ? null : _entryJson(previous),
        }));
        await out.flush();
      } finally {
        await out.close();
      }
      await _stage(CataloguePrefixStage.pointerTempWritten);
      temp.renameSync(_pointerFile(base).path);
    } on FileSystemException catch (e) {
      if (temp.existsSync()) temp.deleteSync();
      throw _refuse(CataloguePrefixReason.storageFailed, 'could not write the pointer: ${e.message}');
    }
    await _stage(CataloguePrefixStage.pointerSwapped);
  }

  static final Random _random = Random.secure();
  static String _nonce() => _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');

  // ----- loading a release from disk ---------------------------------------------------------

  /// Reads and verifies one release directory against the hash the pointer names. Null when it cannot be trusted.
  _Active? _verifyRelease(Directory base, _Entry entry) {
    try {
      final Directory dir = _releaseDir(base, entry.release);
      final File manifestFile = File('${dir.path}/manifest.json');
      final Uint8List manifestBytes = manifestFile.readAsBytesSync();
      if (sha256Hex(manifestBytes) != entry.pointerSha) return null;
      final CataloguePrefixManifest manifest = CataloguePrefixManifest.decode(manifestBytes);
      if (manifest.releaseId != entry.release) return null;
      if (manifest.isFixture && !allowFixture) return null;
      final CataloguePrefixFile? listed = manifest.file('directory');
      final Uint8List directoryBytes = File('${dir.path}/directory.json').readAsBytesSync();
      if (listed == null || directoryBytes.length != listed.length || sha256Hex(directoryBytes) != listed.sha256) return null;
      return _Active(
        releaseId: entry.release,
        manifestSha: entry.pointerSha,
        manifest: manifest,
        directory: CataloguePrefixDirectory.decode(directoryBytes, manifest),
      );
    } on Object {
      return null;
    }
  }

  /// The active release, verified. A release that no longer verifies is replaced by the retained previous one,
  /// and the pointer is rewritten so the next start agrees.
  Future<_Active?> _activeRelease() async {
    if (_loaded) return _active;
    return _serial<_Active?>(() async {
      if (_loaded) return _active;
      final Directory base = await _baseDir();
      ({_Entry active, _Entry? previous})? pointer;
      try {
        pointer = _readPointer(base);
      } on CataloguePrefixException {
        pointer = null;
      }
      _Active? active;
      if (pointer != null) {
        active = _verifyRelease(base, pointer.active);
        if (active == null && pointer.previous != null) {
          final _Active? fallback = _verifyRelease(base, pointer.previous!);
          if (fallback != null) {
            active = fallback;
            try {
              await _writePointer(base, pointer.previous!, null);
            } on Object {
              // the retained release still serves; the pointer is repaired by the next recover
            }
          }
        }
      }
      _active = active;
      _loaded = true;
      return active;
    });
  }

  /// The release id now served, or null when none is active.
  Future<String?> activeReleaseId() async => (await _activeRelease())?.releaseId;

  /// The manifest now served, or null when none is active.
  Future<CataloguePrefixManifest?> activeManifest() async => (await _activeRelease())?.manifest;

  // ----- recovery -----------------------------------------------------------------------------

  /// Cleans what a killed or failed update left: temporary pointer files, abandoned staging, and release folders
  /// the pointer does not name. It never touches the active release and never deletes anything while the pointer is
  /// unreadable. An active release that no longer verifies hands over to the retained previous one.
  Future<void> recover() => _serial<void>(() async {
        final Directory base = await _baseDir();
        if (!base.existsSync()) {
          _loaded = true;
          _active = null;
          return;
        }
        for (final FileSystemEntity entity in base.listSync()) {
          if (entity is File && entity.path.endsWith('.tmp')) entity.deleteSync();
        }
        final Directory staging = Directory('${base.path}/staging');
        if (staging.existsSync()) staging.deleteSync(recursive: true);
        ({_Entry active, _Entry? previous})? pointer;
        try {
          pointer = _readPointer(base);
        } on CataloguePrefixException {
          pointer = null;
          _loaded = true;
          _active = null;
          return;
        }
        if (pointer == null) {
          _loaded = true;
          _active = null;
          return;
        }
        _Active? active = _verifyRelease(base, pointer.active);
        _Entry keepActive = pointer.active;
        _Entry? keepPrevious = pointer.previous;
        if (active == null && pointer.previous != null) {
          final _Active? fallback = _verifyRelease(base, pointer.previous!);
          if (fallback != null) {
            active = fallback;
            keepActive = pointer.previous!;
            keepPrevious = null;
            await _writePointer(base, keepActive, null);
          }
        }
        final Directory releases = Directory('${base.path}/releases');
        if (releases.existsSync() && active != null) {
          final Set<String> keep = <String>{keepActive.release, if (keepPrevious != null) keepPrevious.release};
          for (final FileSystemEntity entity in releases.listSync()) {
            if (entity is Directory && !keep.contains(entity.uri.pathSegments.where((String s) => s.isNotEmpty).last)) {
              entity.deleteSync(recursive: true);
            }
          }
        }
        _active = active;
        _loaded = true;
      });

  // ----- update -------------------------------------------------------------------------------

  Future<Uint8List> _readAll(String path, int expectedLength, int cap) async {
    final CatalogueByteSource? source = origin;
    if (source == null) throw _refuse(CataloguePrefixReason.sourceFailed, 'no origin is enrolled');
    final BytesBuilder builder = BytesBuilder(copy: false);
    try {
      await for (final List<int> chunk in source.open(path)) {
        builder.add(chunk);
        if (builder.length > cap) throw _refuse(CataloguePrefixReason.lengthMismatch, '$path is larger than $cap bytes');
      }
    } on CataloguePrefixException {
      rethrow;
    } on Object {
      throw _refuse(CataloguePrefixReason.sourceFailed, 'could not read $path');
    }
    final Uint8List bytes = builder.takeBytes();
    if (expectedLength >= 0 && bytes.length != expectedLength) throw _refuse(CataloguePrefixReason.lengthMismatch, path);
    return bytes;
  }

  Future<Uint8List> _readRange(String path, int offset, int length) async {
    final CatalogueByteSource? source = origin;
    if (source == null) throw _refuse(CataloguePrefixReason.sourceFailed, 'no origin is enrolled');
    final BytesBuilder builder = BytesBuilder(copy: false);
    try {
      await for (final List<int> chunk in source.open(path, offset: offset)) {
        builder.add(chunk);
        if (builder.length >= length) break;
      }
    } on Object {
      throw _refuse(CataloguePrefixReason.sourceFailed, 'could not read $path');
    }
    final Uint8List all = builder.takeBytes();
    if (all.length < length) throw _refuse(CataloguePrefixReason.lengthMismatch, path);
    return Uint8List.sublistView(all, 0, length);
  }

  Future<void> _checkFree(Directory base, int needed) async {
    base.createSync(recursive: true);
    final CatalogueFreeSpace space = await _diskSpace.freeBytes(base);
    switch (space) {
      case CatalogueFreeSpaceUnknown(:final String reason):
        throw _refuse(CataloguePrefixReason.spaceUnknown, reason);
      case CatalogueFreeSpaceKnown(:final int bytes):
        if (bytes < needed + CataloguePrefixLimits.freeMarginBytes) {
          throw _refuse(CataloguePrefixReason.lowDisk, 'needs ${needed + CataloguePrefixLimits.freeMarginBytes} bytes free, found $bytes');
        }
    }
  }

  /// Checks the bucket's prefix pointer and, when it names a release other than the active one, stages it, verifies it
  /// and activates it. The pointer moves last, so a failure at any step leaves the old release serving. With no
  /// origin enrolled nothing is read and the answer is [CataloguePrefixRefresh.notConfigured].
  Future<CataloguePrefixRefresh> refresh({bool Function()? isCurrent}) {
    if (origin == null) return Future<CataloguePrefixRefresh>.value(CataloguePrefixRefresh.notConfigured);
    return _refreshing ??= _refresh(isCurrent ?? () => true).whenComplete(() => _refreshing = null);
  }

  Future<CataloguePrefixRefresh> _refresh(bool Function() isCurrent) async {
    final Directory base = await _baseDir();
    final Uint8List pointerBytes = await _readAll(_kPointerFile, -1, CataloguePrefixLimits.pointerMaxBytes);
    final Map<String, Object?>? doc = _map(_decodeJson(pointerBytes, CataloguePrefixReason.pointerInvalid));
    final _Entry? target = _entryOf(doc);
    if (doc == null ||
        doc['format'] != _kPointerFormat ||
        doc['schema_version'] != 1 ||
        target == null ||
        doc['manifest_path'] != '$kCataloguePrefixBucketFolder/releases/${target.release}/manifest.json') {
      throw _refuse(CataloguePrefixReason.pointerInvalid, 'the bucket pointer');
    }
    await _stage(CataloguePrefixStage.pointerRead);
    final _Active? current = await _activeRelease();
    if (current != null && current.releaseId == target.release && current.manifestSha == target.pointerSha) {
      return CataloguePrefixRefresh.unchanged;
    }
    if (!isCurrent()) return CataloguePrefixRefresh.unchanged;
    final String bucketRelease = '$kCataloguePrefixBucketFolder/releases/${target.release}';
    final Uint8List manifestBytes = await _readAll('$bucketRelease/manifest.json', -1, CatalogueReleaseLimits.manifestMaxBytes);
    if (sha256Hex(manifestBytes) != target.pointerSha) throw _refuse(CataloguePrefixReason.manifestHashMismatch, target.release);
    final CataloguePrefixManifest manifest = CataloguePrefixManifest.decode(manifestBytes);
    if (manifest.releaseId != target.release) throw _refuse(CataloguePrefixReason.manifestRejected, 'release id');
    if (manifest.isFixture && !allowFixture) throw _refuse(CataloguePrefixReason.fixtureRefused, target.release);
    final CataloguePrefixFile listed =
        manifest.file('directory') ?? (throw _refuse(CataloguePrefixReason.manifestRejected, 'no directory'));
    final Uint8List directoryBytes =
        await _readAll('$bucketRelease/${listed.path}', listed.length, CataloguePrefixLimits.directoryMaxBytes);
    if (sha256Hex(directoryBytes) != listed.sha256) throw _refuse(CataloguePrefixReason.hashMismatch, listed.path);
    CataloguePrefixDirectory.decode(directoryBytes, manifest);
    final int staged = manifestBytes.length + directoryBytes.length;
    return _serial<CataloguePrefixRefresh>(() async {
      if (!isCurrent()) return CataloguePrefixRefresh.unchanged;
      await _checkFree(base, staged);
      final Directory release = _releaseDir(base, target.release);
      final Directory staging = _stagingDir(base, target.release);
      bool placed = false;
      try {
        if (!await _makeRoom(base, staged, keepReleases: <String>{target.release})) {
          throw _refuse(CataloguePrefixReason.lowStorage, 'the ceiling of $ceilingBytes bytes cannot hold the update');
        }
        if (staging.existsSync()) staging.deleteSync(recursive: true);
        staging.createSync(recursive: true);
        File('${staging.path}/manifest.json').writeAsBytesSync(manifestBytes, flush: true);
        await _stage(CataloguePrefixStage.manifestStaged);
        File('${staging.path}/directory.json').writeAsBytesSync(directoryBytes, flush: true);
        await _stage(CataloguePrefixStage.directoryStaged);
        if (release.existsSync()) {
          final File held = File('${release.path}/manifest.json');
          if (!held.existsSync() || sha256Hex(held.readAsBytesSync()) != target.pointerSha) {
            throw _refuse(CataloguePrefixReason.releaseConflict, target.release);
          }
          staging.deleteSync(recursive: true);
        } else {
          release.parent.createSync(recursive: true);
          staging.renameSync(release.path);
          placed = true;
        }
        await _stage(CataloguePrefixStage.releasePlaced);
        final ({_Entry active, _Entry? previous})? pointer = _tryPointer(base);
        final _Entry? previous = pointer == null || pointer.active.release == target.release ? pointer?.previous : pointer.active;
        await _writePointer(base, target, previous);
        _active = null;
        _loaded = false;
        await _prune(base, <String>{target.release, if (previous != null) previous.release});
        await _stage(CataloguePrefixStage.pruned);
        return CataloguePrefixRefresh.activated;
      } on Object {
        if (staging.existsSync()) staging.deleteSync(recursive: true);
        final ({_Entry active, _Entry? previous})? pointer = _tryPointer(base);
        if (placed && (pointer == null || pointer.active.release != target.release) && release.existsSync()) {
          release.deleteSync(recursive: true);
        }
        rethrow;
      }
    });
  }

  ({_Entry active, _Entry? previous})? _tryPointer(Directory base) {
    try {
      return _readPointer(base);
    } on CataloguePrefixException {
      return null;
    }
  }

  Future<void> _prune(Directory base, Set<String> keep) async {
    final Directory releases = Directory('${base.path}/releases');
    if (!releases.existsSync()) return;
    for (final FileSystemEntity entity in releases.listSync()) {
      if (entity is! Directory) continue;
      final String name = entity.uri.pathSegments.where((String s) => s.isNotEmpty).last;
      if (!keep.contains(name)) entity.deleteSync(recursive: true);
    }
    _used.removeWhere((String key, int _) => !keep.contains(key.split('/').first));
  }

  // ----- storage and the page LRU -------------------------------------------------------------

  int _usage(Directory base) {
    if (!base.existsSync()) return 0;
    int total = 0;
    for (final FileSystemEntity entity in base.listSync(recursive: true)) {
      if (entity is File) total += entity.lengthSync();
    }
    return total;
  }

  /// Total bytes the store holds on disk, staged work and retained releases included.
  Future<int> usageBytes() async => _usage(await _baseDir());

  Directory _portions(Directory base, String release) => Directory('${base.path}/releases/$release/portions');

  void _readLru(Directory base) {
    if (_lruRead) return;
    _lruRead = true;
    try {
      final File file = _lruFile(base);
      if (!file.existsSync()) return;
      final Map<String, Object?>? doc = _map(jsonDecode(file.readAsStringSync()));
      final Map<String, Object?>? entries = _map(doc?['used']);
      if (entries == null) return;
      for (final MapEntry<String, Object?> e in entries.entries) {
        final int? n = _count(e.value);
        if (n != null) _used[e.key] = n;
        if (n != null && n > _seq) _seq = n;
      }
    } on Object {
      // an unreadable usage record only forgets the order: every page is still verified on read
    }
  }

  void _writeLru(Directory base) {
    try {
      base.createSync(recursive: true);
      File('${base.path}/lru.json.${_nonce()}.tmp')
        ..writeAsStringSync(jsonEncode(<String, Object?>{'used': _used}), flush: true)
        ..renameSync(_lruFile(base).path);
    } on Object {
      // best effort: eviction order is advice, never a correctness input
    }
  }

  /// Evicts least-recently-used pages until [needed] more bytes fit under the ceiling. Pages of releases other than
  /// the active one go first. Returns false when nothing more can be evicted and it still does not fit.
  Future<bool> _makeRoom(Directory base, int needed, {Set<String> keepReleases = const <String>{}}) async {
    _readLru(base);
    int usage = _usage(base);
    if (usage + needed + _kIndexHeadroom <= ceilingBytes) return true;
    final String? active = _active?.releaseId;
    final List<({File file, String key, int used, bool other})> candidates = <({File file, String key, int used, bool other})>[];
    final Directory releases = Directory('${base.path}/releases');
    if (releases.existsSync()) {
      for (final FileSystemEntity r in releases.listSync()) {
        if (r is! Directory) continue;
        final String id = r.uri.pathSegments.where((String s) => s.isNotEmpty).last;
        final Directory portions = _portions(base, id);
        if (!portions.existsSync()) continue;
        for (final FileSystemEntity f in portions.listSync()) {
          if (f is! File) continue;
          final String key = '$id/${f.uri.pathSegments.last}';
          candidates.add((file: f, key: key, used: _used[key] ?? 0, other: id != active));
        }
      }
    }
    candidates.sort((({File file, String key, int used, bool other}) a, ({File file, String key, int used, bool other}) b) {
      if (a.other != b.other) return a.other ? -1 : 1;
      return a.used.compareTo(b.used);
    });
    for (final ({File file, String key, int used, bool other}) c in candidates) {
      if (usage + needed + _kIndexHeadroom <= ceilingBytes) break;
      final int size = c.file.lengthSync();
      c.file.deleteSync();
      _used.remove(c.key);
      usage -= size;
    }
    _writeLru(base);
    return usage + needed + _kIndexHeadroom <= ceilingBytes;
  }

  Uint8List? _cacheGet(Directory base, String release, String fileName, int length, String sha) {
    final File file = File('${_portions(base, release).path}/$fileName');
    try {
      if (!file.existsSync()) return null;
      final Uint8List bytes = file.readAsBytesSync();
      if (bytes.length != length || sha256Hex(bytes) != sha) {
        file.deleteSync(); // a cached portion that no longer matches its hash is dropped, never served
        _used.remove('$release/$fileName');
        return null;
      }
      _used['$release/$fileName'] = ++_seq;
      return bytes;
    } on Object {
      return null;
    }
  }

  /// Caches a verified portion unless the search was superseded, the release is no longer held or there is no room.
  Future<void> _cachePut(String release, String fileName, Uint8List bytes, bool Function() isCurrent) {
    if (!isCurrent()) return Future<void>.value(); // superseded work writes nothing
    return _serial<void>(() async {
      if (!isCurrent()) return;
      final Directory base = await _baseDir();
      if (!_releaseDir(base, release).existsSync()) return;
      try {
        final CatalogueFreeSpace space = await _diskSpace.freeBytes(base);
        if (space is! CatalogueFreeSpaceKnown || space.bytes < bytes.length + CataloguePrefixLimits.freeMarginBytes) return;
        if (!await _makeRoom(base, bytes.length)) return;
        final Directory portions = _portions(base, release)..createSync(recursive: true);
        File('${portions.path}/$fileName.${_nonce()}.tmp')
          ..writeAsBytesSync(bytes, flush: true)
          ..renameSync('${portions.path}/$fileName');
        _used['$release/$fileName'] = ++_seq;
        _writeLru(base);
      } on Object {
        // a cache that cannot be written is only a cache that is cold
      }
    });
  }

  // ----- reading pages -------------------------------------------------------------------------

  /// One verified shard page: from disk when cached, else one counted read. Null when the budget cannot pay for it.
  Future<List<CataloguePrefixRow>?> _page(
    String kind,
    CataloguePrefixPageEntry entry,
    _Active active,
    CataloguePrefixBudget budget,
    bool Function() isCurrent,
  ) async {
    if (!budget.takePage()) return null;
    final Directory base = await _baseDir();
    final String fileName = '$kind-${_hex(entry.prefix)}-${entry.page}.json';
    Uint8List? bytes = _cacheGet(base, active.releaseId, fileName, entry.length, entry.sha256);
    if (bytes == null) {
      if (origin == null) throw _refuse(CataloguePrefixReason.sourceFailed, 'no origin is enrolled');
      if (!budget.takeRead(entry.length)) return null;
      bytes = await _readAll(
          '$kCataloguePrefixBucketFolder/releases/${active.releaseId}/${cataloguePrefixShardPath(kind, entry.prefix, entry.page)}',
          entry.length,
          CataloguePrefixLimits.pageMaxBytes);
      if (sha256Hex(bytes) != entry.sha256) throw _refuse(CataloguePrefixReason.hashMismatch, fileName);
      final List<CataloguePrefixRow> rows = _decodePage(kind, entry, bytes, active.manifest);
      await _cachePut(active.releaseId, fileName, bytes, isCurrent);
      return rows;
    }
    return _decodePage(kind, entry, bytes, active.manifest);
  }

  /// Names whose key starts with [key]. [resume] continues a cut answer. With no active release, or a key shorter than
  /// the release's shard width, the answer is unsupported and nothing is read.
  Future<CataloguePrefixRead> readPrefix(
    String key, {
    required CataloguePrefixBudget budget,
    ({int page, int row})? resume,
    int limit = CataloguePrefixLimits.maxRows,
    bool Function()? isCurrent,
  }) async {
    final bool Function() live = isCurrent ?? () => true;
    final _Active? active = await _activeRelease();
    if (active == null) return const CataloguePrefixRead.unsupported();
    final CataloguePrefixManifest manifest = active.manifest;
    final String label = manifest.sourceLabel;
    if (_runeCount(key) < manifest.nameWidth) {
      return CataloguePrefixRead.unsupported(releaseId: active.releaseId, sourceLabel: label);
    }
    final List<CataloguePrefixPageEntry>? pages = active.directory.name[cataloguePrefixOf(key, manifest.nameWidth)];
    if (pages == null) {
      return CataloguePrefixRead(rows: const <CataloguePrefixRow>[], releaseId: active.releaseId, sourceLabel: label, truncated: false);
    }
    int pageNumber = 0;
    int rowSkip = 0;
    if (resume != null) {
      if (resume.page < 0 || resume.page >= pages.length || resume.row < 0 || resume.row > pages[resume.page].rows) {
        throw _refuse(CataloguePrefixReason.cursorInvalid, 'position');
      }
      pageNumber = resume.page;
      rowSkip = resume.row;
    } else {
      for (int i = 0; i < pages.length; i++) {
        if (compareUtf8(pages[i].first, key) <= 0) pageNumber = i;
      }
    }
    final List<CataloguePrefixRow> out = <CataloguePrefixRow>[];
    bool truncated = false;
    ({int page, int row})? next;
    while (pageNumber < pages.length) {
      if (!live()) break;
      final List<CataloguePrefixRow>? rows = await _page('name', pages[pageNumber], active, budget, live);
      if (rows == null) {
        truncated = true;
        next = (page: pageNumber, row: rowSkip);
        break;
      }
      for (int i = rowSkip; i < rows.length; i++) {
        if (!rows[i].key.startsWith(key)) continue;
        if (out.length >= limit) {
          truncated = true;
          next = (page: pageNumber, row: i);
          break;
        }
        out.add(rows[i]);
      }
      if (truncated) break;
      rowSkip = 0;
      pageNumber++;
      if (pageNumber < pages.length && !pages[pageNumber].first.startsWith(key)) break;
    }
    return CataloguePrefixRead(rows: out, releaseId: active.releaseId, sourceLabel: label, truncated: truncated, next: next);
  }

  /// Names within one edit of [key], never [key] itself. A key outside the release's length bounds is unsupported.
  Future<CataloguePrefixRead> readTypo(
    String key, {
    required CataloguePrefixBudget budget,
    bool Function()? isCurrent,
  }) async {
    final bool Function() live = isCurrent ?? () => true;
    final _Active? active = await _activeRelease();
    if (active == null) return const CataloguePrefixRead.unsupported();
    final CataloguePrefixManifest manifest = active.manifest;
    final int length = _runeCount(key);
    if (length < manifest.typoMinTerm || length > manifest.typoMaxTerm) {
      return CataloguePrefixRead.unsupported(releaseId: active.releaseId, sourceLabel: manifest.sourceLabel);
    }
    final List<String> order = <String>[];
    final List<String> neighbours = (cataloguePrefixDeletionKeys(key)..remove(key)).toList()..sort(compareUtf8);
    for (final String dk in <String>[key, ...neighbours]) {
      final String prefix = cataloguePrefixOf(dk, manifest.typoWidth);
      if (!order.contains(prefix)) order.add(prefix);
    }
    final Map<String, CataloguePrefixRow> found = <String, CataloguePrefixRow>{};
    bool truncated = false;
    for (final String prefix in order) {
      for (final CataloguePrefixPageEntry entry in active.directory.typo[prefix] ?? const <CataloguePrefixPageEntry>[]) {
        if (!live()) break;
        final List<CataloguePrefixRow>? rows = await _page('typo', entry, active, budget, live);
        if (rows == null) {
          truncated = true;
          break;
        }
        for (final CataloguePrefixRow row in rows) {
          if (row.key != key && cataloguePrefixWithinOneEdit(key, row.key)) found['${row.key}\u0000${row.id.value}'] = row;
        }
      }
      if (truncated) break;
    }
    final List<String> keys = found.keys.toList()..sort(compareUtf8);
    final bool cut = keys.length > CataloguePrefixLimits.maxRows;
    return CataloguePrefixRead(
      rows: <CataloguePrefixRow>[for (final String k in keys.take(CataloguePrefixLimits.maxRows)) found[k]!],
      releaseId: active.releaseId,
      sourceLabel: manifest.sourceLabel,
      truncated: truncated || cut,
    );
  }

  /// One designation of [namespace]: the fence index (cached once read), then at most one block. A namespace the
  /// manifest does not list is unsupported and reads nothing; an alias-only namespace never answers a complete miss.
  Future<CataloguePrefixIdentifierRead> readIdentifier(
    String namespace,
    String key, {
    required CataloguePrefixBudget budget,
    bool Function()? isCurrent,
  }) async {
    final bool Function() live = isCurrent ?? () => true;
    final _Active? active = await _activeRelease();
    if (active == null) return const CataloguePrefixIdentifierRead.unsupported();
    final CataloguePrefixManifest manifest = active.manifest;
    final CataloguePrefixNamespace? item = manifest.namespaceOf(namespace);
    final CataloguePrefixFile? indexFile = manifest.file('identifier_index', namespace: namespace);
    final CataloguePrefixFile? blocksFile = manifest.file('identifier_blocks', namespace: namespace);
    if (item == null || indexFile == null || blocksFile == null) {
      return CataloguePrefixIdentifierRead.unsupported(releaseId: active.releaseId);
    }
    CataloguePrefixIdentifierRead stopped() => CataloguePrefixIdentifierRead(
        state: CataloguePrefixIdentifierState.truncated,
        rows: const <CataloguePrefixRow>[],
        complete: false,
        upstream: item.upstream,
        releaseId: active.releaseId);
    final Directory base = await _baseDir();
    if (!budget.takePage()) return stopped();
    final String indexName = 'id-$namespace.index.json';
    Uint8List? indexBytes = _cacheGet(base, active.releaseId, indexName, indexFile.length, indexFile.sha256);
    if (indexBytes == null) {
      if (origin == null) throw _refuse(CataloguePrefixReason.sourceFailed, 'no origin is enrolled');
      if (indexFile.length > CataloguePrefixLimits.identifierIndexMaxBytes) {
        throw _refuse(CataloguePrefixReason.lengthMismatch, indexFile.path);
      }
      if (!budget.takeRead(indexFile.length)) return stopped();
      indexBytes = await _readAll('$kCataloguePrefixBucketFolder/releases/${active.releaseId}/${indexFile.path}', indexFile.length,
          CataloguePrefixLimits.identifierIndexMaxBytes);
      if (sha256Hex(indexBytes) != indexFile.sha256) throw _refuse(CataloguePrefixReason.hashMismatch, indexFile.path);
      final List<_Block> checked = _decodeFences(indexBytes, namespace, manifest, blocksFile.length);
      if (checked.isEmpty && item.rows > 0) throw _refuse(CataloguePrefixReason.directoryRejected, '$namespace has no blocks');
      await _cachePut(active.releaseId, indexName, indexBytes, live);
    }
    final List<_Block> blocks = _decodeFences(indexBytes, namespace, manifest, blocksFile.length);
    _Block? target;
    for (final _Block block in blocks) {
      if (compareUtf8(block.first, key) <= 0) target = block;
    }
    CataloguePrefixIdentifierRead answer(CataloguePrefixIdentifierState state, List<CataloguePrefixRow> rows) =>
        CataloguePrefixIdentifierRead(
            state: state, rows: rows, complete: item.covered, upstream: item.upstream, releaseId: active.releaseId);
    if (target == null) return answer(CataloguePrefixIdentifierState.noMatch, const <CataloguePrefixRow>[]);
    if (!budget.takePage()) return stopped();
    final String blockName = 'id-$namespace-${target.offset}.blk';
    Uint8List? body = _cacheGet(base, active.releaseId, blockName, target.length, target.sha256);
    if (body == null) {
      if (origin == null) throw _refuse(CataloguePrefixReason.sourceFailed, 'no origin is enrolled');
      if (!budget.takeRead(target.length)) return stopped();
      body =
          await _readRange('$kCataloguePrefixBucketFolder/releases/${active.releaseId}/${blocksFile.path}', target.offset, target.length);
      if (sha256Hex(body) != target.sha256) throw _refuse(CataloguePrefixReason.hashMismatch, blocksFile.path);
      await _cachePut(active.releaseId, blockName, body, live);
    }
    final List<CataloguePrefixRow> hits = <CataloguePrefixRow>[];
    int count = 0;
    for (final String line in const LineSplitter().convert(utf8.decode(body))) {
      if (line.isEmpty) continue;
      final Map<String, Object?>? row = _map(jsonDecode(line));
      final Object? rowKey = row?['key'];
      final Object? id = row?['id'];
      final Object? text = row?['text'];
      final Object? name = row?['name'];
      final Object? family = row?['family'];
      if (row == null || rowKey is! String || id is! String || text is! String || name is! String || family is! String) {
        throw _refuse(CataloguePrefixReason.pageRejected, 'identifier row');
      }
      if (normaliseAliasKey(namespace, text) != rowKey) throw _refuse(CataloguePrefixReason.pageRejected, 'identifier key');
      count++;
      if (rowKey == key) hits.add(_row(rowKey, id, text, name, family));
    }
    if (count != target.rows) throw _refuse(CataloguePrefixReason.pageRejected, 'block rows');
    return answer(hits.isEmpty ? CataloguePrefixIdentifierState.noMatch : CataloguePrefixIdentifierState.match, hits);
  }
}
