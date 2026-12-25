import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/capability.dart';
import '../../domain/identity/catalog_lookup.dart';
import '../../domain/identity/catalog_object.dart';
import '../../domain/identity/catalogue_limits.dart';
import '../../domain/identity/namespaced_alias.dart';
import '../../domain/identity/object_id.dart';
import '../../domain/repositories/i_catalog_lookup.dart';
import '../../domain/repositories/i_catalog_repository.dart';
import '../legacy/legacy_route_id.dart';
import '../repositories/catalog_repository_impl.dart' show kIssObjectId;
import 'catalogue_disk_space.dart';
import 'catalogue_installer.dart';
import 'catalogue_manifest.dart';

/// An installed release that cannot be read as it declares itself. It is never
/// an answer about the catalogue: callers treat it as unavailable, not as absence.
final class CatalogueReadException implements Exception {
  const CatalogueReadException(this.message);

  final String message;

  @override
  String toString() => 'CatalogueReadException($message)';
}

/// Why a cursor was refused. The wire strings are shared with
/// `scripts/catalogue_release.py` through docs/data/catalogue-release-vectors.json.
enum CatalogueCursorReason {
  malformed('malformed'),
  wrongRelease('wrong_release'),
  wrongNormaliser('wrong_normaliser'),
  wrongScope('wrong_scope');

  const CatalogueCursorReason(this.wire);

  final String wire;
}

/// A lookup cursor that does not belong to the release, normaliser or query
/// scope it was used on, or that cannot be read.
final class CatalogueCursorException implements Exception {
  const CatalogueCursorException(this.reason, [this.message]);

  final CatalogueCursorReason reason;
  final String? message;

  @override
  String toString() => 'CatalogueCursorException(${reason.wire}${message == null ? '' : ': $message'})';
}

/// One alias an identity record lists.
final class CatalogueAliasRef {
  const CatalogueAliasRef({required this.namespace, required this.text, required this.key});

  final String namespace;
  final String text;
  final String key;
}

/// The identity facts the core stores for one object, with its detail when the
/// core holds it and the pack that holds it otherwise.
final class CatalogueIdentityRecord {
  const CatalogueIdentityRecord({
    required this.id,
    required this.family,
    required this.name,
    required this.recordVersion,
    required this.aliases,
    required this.pack,
    required this.detail,
  });

  final String id;
  final String family;
  final String name;
  final int recordVersion;
  final List<CatalogueAliasRef> aliases;

  /// The pack that carries this object's detail, or null when the core does.
  final String? pack;
  final Map<String, Object?>? detail;
}

/// One row of the alias index.
final class CatalogueAliasEntry {
  const CatalogueAliasEntry({required this.namespace, required this.key, required this.id, required this.text});

  final String namespace;
  final String key;
  final String id;
  final String text;
}

/// Where a bounded alias page stopped. It records the release, the normaliser
/// and the (namespace, key) scope it was issued for, and a reader refuses it
/// anywhere else.
final class CatalogueCursor {
  const CatalogueCursor({
    required this.releaseId,
    required this.normaliserVersion,
    required this.namespace,
    required this.key,
    required this.blockIndex,
    required this.rowIndex,
  });

  /// Reads [token] and checks it was issued for exactly this scope.
  ///
  /// Throws [CatalogueCursorException] with `malformed` for text that is not a
  /// canonical token, then `wrong_release`, `wrong_normaliser` or `wrong_scope`,
  /// checked in that order.
  factory CatalogueCursor.decode(
    String token, {
    required String releaseId,
    required String normaliserVersion,
    required String namespace,
    required String key,
  }) {
    CatalogueCursorException malformed(String why) => CatalogueCursorException(CatalogueCursorReason.malformed, why);
    if (!RegExp(r'^[A-Za-z0-9_-]{1,512}$').hasMatch(token)) throw malformed('cursor text');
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
    final Object? release = payload['release'];
    final Object? normaliser = payload['normaliser'];
    final Object? ns = payload['ns'];
    final Object? cursorKey = payload['key'];
    final Object? block = payload['block'];
    final Object? row = payload['row'];
    if (release is! String || normaliser is! String || ns is! String || cursorKey is! String)
      throw malformed('cursor fields');
    if (block is! int || row is! int || block < 0 || row < 0) throw malformed('cursor position');
    if (release != releaseId) throw const CatalogueCursorException(CatalogueCursorReason.wrongRelease);
    if (normaliser != normaliserVersion) throw const CatalogueCursorException(CatalogueCursorReason.wrongNormaliser);
    if (ns != namespace || cursorKey != key) throw const CatalogueCursorException(CatalogueCursorReason.wrongScope);
    return CatalogueCursor(
      releaseId: release,
      normaliserVersion: normaliser,
      namespace: ns,
      key: cursorKey,
      blockIndex: block,
      rowIndex: row,
    );
  }

  final String releaseId;
  final String normaliserVersion;
  final String namespace;
  final String key;
  final int blockIndex;
  final int rowIndex;

  /// The token text a caller can store and hand back to [CatalogueCursor.decode].
  String toToken() => base64Url
      .encode(canonicalJsonBytes(<String, Object?>{
        'v': 1,
        'release': releaseId,
        'normaliser': normaliserVersion,
        'ns': namespace,
        'key': key,
        'block': blockIndex,
        'row': rowIndex,
      }))
      .replaceAll('=', '');
}

/// A bounded page of alias matches.
final class CatalogueAliasPage {
  const CatalogueAliasPage({required this.entries, required this.nextCursor, required this.truncated, this.bytesRead = 0});

  final List<CatalogueAliasEntry> entries;

  /// Block bytes read from disk to build this page (never more than
  /// [CatalogueReleaseLimits.lookupResponseMaxBytes]).
  final int bytesRead;

  /// Set when more matches exist than this page returned.
  final CatalogueCursor? nextCursor;
  final bool truncated;
}

final class _FenceBlock {
  const _FenceBlock(
      {required this.first, required this.offset, required this.length, required this.rows, required this.sha256});

  final List<String> first;
  final int offset;
  final int length;
  final int rows;
  final String sha256;
}

final class _Fences {
  const _Fences(this.blocks);

  final List<_FenceBlock> blocks;
}

/// What search reads from one installed release: bounded alias reads and the
/// identity record of a hit. [CatalogueReleaseReader] is the real one; tests
/// supply fakes that count their reads.
abstract interface class CatalogueAliasIndex {
  /// The release this index belongs to.
  String get releaseId;

  /// The normaliser version its keys were made with.
  String get normaliserVersion;

  /// Whether the release declares its scope complete. A fixture or partial
  /// release never is, so its silence is never absence.
  bool get complete;

  /// Block reads made so far, so a test can bound the work.
  int get blockReads;

  /// The rows whose key equals [key] inside [namespace].
  Future<CatalogueAliasPage> findAliases(String namespace, String key, {CatalogueCursor? cursor, int limit});

  /// The rows whose key starts with [keyPrefix] inside [namespace], exact key
  /// first, in key order. Bounded: at most [limit] rows and one response of block bytes.
  Future<CatalogueAliasPage> findAliasPrefix(String namespace, String keyPrefix, {CatalogueCursor? cursor, int limit});

  /// The identity record for [id], or null when the release does not list it.
  Future<CatalogueIdentityRecord?> readIdentity(String id);
}

/// Reads one installed release with bounded, hash-checked reads.
///
/// [open] checks the manifest against the pointer's hash, every file's length,
/// every fence file's hash, and performs one probe read of the first core
/// block. After that a lookup reads only the blocks it needs, and each block's
/// hash is checked before it is decoded. The whole catalogue is never decoded.
final class CatalogueReleaseReader implements CatalogueAliasIndex {
  CatalogueReleaseReader._(
      this.manifest, this._directory, this.installedAt, this._core, this._alias, this._packs, this.staleReason);

  /// Opens the release at [directory], which the active pointer names with
  /// [expectedManifestSha256]. Throws [CatalogueReadException] on any mismatch.
  ///
  /// [staleReason] marks a reader serving a prior release because a newer
  /// candidate could not open; its envelopes are then stale, with this
  /// release's own provenance.
  static Future<CatalogueReleaseReader> open(Directory directory,
      {required String expectedManifestSha256, required DateTime installedAt, String? staleReason}) async {
    final File manifestFile = File('${directory.path}/manifest.json');
    final Uint8List manifestBytes = _readCapped(manifestFile, CatalogueReleaseLimits.manifestMaxBytes);
    if (sha256Hex(manifestBytes) != expectedManifestSha256)
      throw const CatalogueReadException('manifest does not match the pointer');
    final CatalogueManifest manifest;
    try {
      manifest = CatalogueManifest.decode(manifestBytes);
    } on CatalogueManifestException catch (e) {
      throw CatalogueReadException('manifest refused: ${e.reason.wire}');
    }
    if (manifest.normaliserVersion != kCatalogueNormaliserVersion) {
      throw CatalogueReadException('normaliser ${manifest.normaliserVersion} is not supported');
    }
    _checkFiles(directory, manifest.coreFiles);
    final _Fences core =
        _loadFences(directory, manifest, CatalogueFileRole.coreDetailFences, null, CatalogueFileRole.coreDetailBlocks);
    final _Fences alias =
        _loadFences(directory, manifest, CatalogueFileRole.aliasFences, null, CatalogueFileRole.aliasBlocks);
    final Map<String, _Fences> packs = <String, _Fences>{};
    for (final CataloguePack pack in manifest.packs) {
      final List<CatalogueInventoryEntry> files = manifest.filesOfPack(pack.packId);
      final int present =
          files.where((CatalogueInventoryEntry e) => File('${directory.path}/${e.path}').existsSync()).length;
      if (present == 0) continue;
      if (present != files.length) throw CatalogueReadException('pack ${pack.packId} is incomplete');
      _checkFiles(directory, files);
      packs[pack.packId] = _loadFences(
          directory, manifest, CatalogueFileRole.packDetailFences, pack.packId, CatalogueFileRole.packDetailBlocks);
    }
    // Core, index and every installed pack must come from one coherent release:
    // a pack whose own dependency is absent is never offered.
    for (final CataloguePack pack in manifest.packs) {
      if (!packs.containsKey(pack.packId)) continue;
      for (final String need in pack.requires) {
        if (need != 'core' && !packs.containsKey(need)) {
          throw CatalogueReadException('pack ${pack.packId} needs $need, which is not installed');
        }
      }
    }
    final CatalogueReleaseReader reader =
        CatalogueReleaseReader._(manifest, directory, installedAt, core, alias, packs, staleReason);
    // The probe: the first core block must open, hash and decode before the release is offered.
    if (core.blocks.isNotEmpty) await reader._rows(CatalogueFileRole.coreDetailBlocks, null, core.blocks.first);
    return reader;
  }

  final CatalogueManifest manifest;
  final Directory _directory;

  /// When this release was installed, UTC. It is the envelope's fetch time.
  final DateTime installedAt;
  final _Fences _core;
  final _Fences _alias;
  final Map<String, _Fences> _packs;

  /// Why this reader serves a prior release, or null when it serves the newest.
  final String? staleReason;
  int _blockReads = 0;

  @override
  String get releaseId => manifest.releaseId;

  @override
  String get normaliserVersion => manifest.normaliserVersion;

  @override
  bool get complete => manifest.coverage.complete;

  /// How many blocks this reader has read and hashed since it opened. A lookup
  /// reads the blocks it needs and no others, so tests can bound it.
  @override
  int get blockReads => _blockReads;

  /// True when [packId]'s files are installed and verified.
  bool hasPack(String packId) => _packs.containsKey(packId);

  /// The ids of the packs this reader opened.
  Set<String> get installedPackIds => Set<String>.unmodifiable(_packs.keys);

  /// The provenance every envelope served from this release carries.
  Provenance get provenance => Provenance(
        provider: 'astr-catalogue-release',
        schemaVersion: manifest.schemaVersion,
        release: manifest.releaseId,
        fetchedAt: installedAt,
        hash: manifest.sha256,
      );

  /// A cursor that resumes the lookup of [key] in [namespace] at a block and row of this release.
  CatalogueCursor cursorAt(String namespace, String key, int blockIndex, int rowIndex) => CatalogueCursor(
      releaseId: manifest.releaseId,
      normaliserVersion: manifest.normaliserVersion,
      namespace: namespace,
      key: key,
      blockIndex: blockIndex,
      rowIndex: rowIndex);

  /// The identity record for [id], or null when this release does not list it.
  @override
  Future<CatalogueIdentityRecord?> readIdentity(String id) async {
    final int index = _lastAtOrBefore(_core.blocks, <String>[id]);
    if (index < 0) return null;
    final List<Map<String, Object?>> rows = await _rows(CatalogueFileRole.coreDetailBlocks, null, _core.blocks[index]);
    for (final Map<String, Object?> row in rows) {
      if (row['id'] == id) return _identity(row);
    }
    return null;
  }

  /// The detail map a pack holds for [id], or null when the pack lacks it.
  /// Throws [CatalogueReadException] when [packId] is not installed.
  Future<Map<String, Object?>?> readPackDetail(String packId, String id) async {
    final _Fences? fences = _packs[packId];
    if (fences == null) throw CatalogueReadException('pack $packId is not installed');
    final int index = _lastAtOrBefore(fences.blocks, <String>[id]);
    if (index < 0) return null;
    final List<Map<String, Object?>> rows =
        await _rows(CatalogueFileRole.packDetailBlocks, packId, fences.blocks[index]);
    for (final Map<String, Object?> row in rows) {
      if (row['id'] == id) {
        final Object? detail = row['detail'];
        if (detail is! Map<String, Object?>) throw const CatalogueReadException('pack row has no detail');
        return detail;
      }
    }
    return null;
  }

  /// The alias rows whose key equals [key] inside [namespace], at most [limit]
  /// and at most [CatalogueReleaseLimits.lookupResponseMaxBytes] of block bytes.
  ///
  /// A [cursor] resumes a truncated page. It must have been issued by this
  /// release, normaliser and (namespace, key) scope, or a
  /// [CatalogueCursorException] is thrown.
  @override
  Future<CatalogueAliasPage> findAliases(
    String namespace,
    String key, {
    CatalogueCursor? cursor,
    int limit = CatalogueLimits.lookupCandidateCap,
  }) async {
    final List<String> target = <String>[namespace, key];
    int blockIndex;
    int rowIndex = 0;
    if (cursor == null) {
      final int before = _lastBefore(_alias.blocks, target);
      blockIndex = before < 0 ? 0 : before;
    } else {
      if (cursor.releaseId != manifest.releaseId)
        throw const CatalogueCursorException(CatalogueCursorReason.wrongRelease);
      if (cursor.normaliserVersion != manifest.normaliserVersion) {
        throw const CatalogueCursorException(CatalogueCursorReason.wrongNormaliser);
      }
      if (cursor.namespace != namespace || cursor.key != key) {
        throw const CatalogueCursorException(CatalogueCursorReason.wrongScope);
      }
      if (cursor.blockIndex < 0 || cursor.blockIndex >= _alias.blocks.length || cursor.rowIndex < 0) {
        throw const CatalogueCursorException(CatalogueCursorReason.malformed, 'cursor points outside this index');
      }
      blockIndex = cursor.blockIndex;
      rowIndex = cursor.rowIndex;
    }
    final int cap =
        limit < 1 ? 1 : (limit > CatalogueLimits.lookupCandidateCap ? CatalogueLimits.lookupCandidateCap : limit);
    final List<CatalogueAliasEntry> entries = <CatalogueAliasEntry>[];
    int bytesRead = 0;
    CatalogueCursor? next;
    scan:
    while (blockIndex < _alias.blocks.length) {
      final _FenceBlock block = _alias.blocks[blockIndex];
      if (compareKeyParts(block.first, target) > 0) break;
      if (bytesRead + block.length > CatalogueReleaseLimits.lookupResponseMaxBytes) {
        next = cursorAt(namespace, key, blockIndex, rowIndex);
        break;
      }
      final List<Map<String, Object?>> rows = await _rows(CatalogueFileRole.aliasBlocks, null, block);
      bytesRead += block.length;
      for (int r = rowIndex; r < rows.length; r++) {
        final CatalogueAliasEntry entry = _aliasEntry(rows[r]);
        final int order = compareKeyParts(<String>[entry.namespace, entry.key], target);
        if (order > 0) break scan;
        if (order < 0) continue;
        if (entries.length >= cap) {
          next = cursorAt(namespace, key, blockIndex, r);
          break scan;
        }
        entries.add(entry);
      }
      blockIndex++;
      rowIndex = 0;
    }
    return CatalogueAliasPage(
        entries: List<CatalogueAliasEntry>.unmodifiable(entries),
        nextCursor: next,
        truncated: next != null,
        bytesRead: bytesRead);
  }

  /// The alias rows whose key starts with [keyPrefix] inside [namespace], exact
  /// key first, at most [limit] and at most
  /// [CatalogueReleaseLimits.lookupResponseMaxBytes] of block bytes: a bounded
  /// range read of the sorted index, never a scan of it.
  ///
  /// A [cursor] resumes a truncated page. It must have been issued by this
  /// release, normaliser and (namespace, prefix) scope, or a
  /// [CatalogueCursorException] is thrown. An empty prefix is refused so a
  /// caller cannot walk a whole namespace.
  @override
  Future<CatalogueAliasPage> findAliasPrefix(
    String namespace,
    String keyPrefix, {
    CatalogueCursor? cursor,
    int limit = CatalogueLimits.lookupCandidateCap,
  }) async {
    if (keyPrefix.isEmpty) throw const CatalogueReadException('a prefix lookup needs at least one character');
    final List<String> target = <String>[namespace, keyPrefix];
    int blockIndex;
    int rowIndex = 0;
    if (cursor == null) {
      final int before = _lastBefore(_alias.blocks, target);
      blockIndex = before < 0 ? 0 : before;
    } else {
      if (cursor.releaseId != manifest.releaseId) {
        throw const CatalogueCursorException(CatalogueCursorReason.wrongRelease);
      }
      if (cursor.normaliserVersion != manifest.normaliserVersion) {
        throw const CatalogueCursorException(CatalogueCursorReason.wrongNormaliser);
      }
      if (cursor.namespace != namespace || cursor.key != keyPrefix) {
        throw const CatalogueCursorException(CatalogueCursorReason.wrongScope);
      }
      if (cursor.blockIndex < 0 || cursor.blockIndex >= _alias.blocks.length || cursor.rowIndex < 0) {
        throw const CatalogueCursorException(CatalogueCursorReason.malformed, 'cursor points outside this index');
      }
      blockIndex = cursor.blockIndex;
      rowIndex = cursor.rowIndex;
    }
    final int cap =
        limit < 1 ? 1 : (limit > CatalogueLimits.lookupCandidateCap ? CatalogueLimits.lookupCandidateCap : limit);
    final List<CatalogueAliasEntry> entries = <CatalogueAliasEntry>[];
    int bytesRead = 0;
    CatalogueCursor? next;
    scan:
    while (blockIndex < _alias.blocks.length) {
      final _FenceBlock block = _alias.blocks[blockIndex];
      // Keys that start with the prefix are contiguous from the prefix itself; a block that
      // opens past the last of them ends the range.
      if (compareKeyParts(block.first, target) > 0 && !_startsWith(block.first, namespace, keyPrefix)) break;
      if (bytesRead + block.length > CatalogueReleaseLimits.lookupResponseMaxBytes) {
        next = cursorAt(namespace, keyPrefix, blockIndex, rowIndex);
        break;
      }
      final List<Map<String, Object?>> rows = await _rows(CatalogueFileRole.aliasBlocks, null, block);
      bytesRead += block.length;
      for (int r = rowIndex; r < rows.length; r++) {
        final CatalogueAliasEntry entry = _aliasEntry(rows[r]);
        if (compareKeyParts(<String>[entry.namespace, entry.key], target) < 0) continue;
        if (entry.namespace != namespace || !entry.key.startsWith(keyPrefix)) break scan;
        if (entries.length >= cap) {
          next = cursorAt(namespace, keyPrefix, blockIndex, r);
          break scan;
        }
        entries.add(entry);
      }
      blockIndex++;
      rowIndex = 0;
    }
    return CatalogueAliasPage(
        entries: List<CatalogueAliasEntry>.unmodifiable(entries),
        nextCursor: next,
        truncated: next != null,
        bytesRead: bytesRead);
  }

  static bool _startsWith(List<String> first, String namespace, String prefix) =>
      first.length == 2 && first[0] == namespace && first[1].startsWith(prefix);

  Future<List<Map<String, Object?>>> _rows(CatalogueFileRole role, String? pack, _FenceBlock block) async {
    if (block.length > CatalogueReleaseLimits.blockMaxBytes)
      throw const CatalogueReadException('block exceeds the size cap');
    final CatalogueInventoryEntry? entry = manifest.entryFor(role, pack: pack);
    if (entry == null) throw CatalogueReadException('no ${role.wire} entry');
    _blockReads++;
    final Uint8List body;
    try {
      final RandomAccessFile handle = File('${_directory.path}/${entry.path}').openSync();
      try {
        handle.setPositionSync(block.offset);
        body = handle.readSync(block.length);
      } finally {
        handle.closeSync();
      }
    } on FileSystemException catch (e) {
      // A file removed or cut short after open is an unreadable release, never an answer.
      throw CatalogueReadException('could not read ${entry.path}: ${e.message}');
    }
    if (body.length != block.length || sha256Hex(body) != block.sha256) {
      throw CatalogueReadException('block at ${block.offset} of ${entry.path} failed its hash');
    }
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    try {
      for (final String line in const LineSplitter().convert(utf8.decode(body))) {
        if (line.isEmpty) continue;
        final Object? row = jsonDecode(line);
        if (row is! Map<String, Object?>) throw const FormatException('row is not an object');
        rows.add(row);
      }
    } on FormatException catch (e) {
      throw CatalogueReadException('block does not decode: ${e.message}');
    }
    if (rows.length != block.rows) throw const CatalogueReadException('block row count differs from its fence');
    return rows;
  }

  static Uint8List _readCapped(File file, int cap) {
    try {
      if (!file.existsSync()) throw CatalogueReadException('missing ${file.path.split('/').last}');
      if (file.lengthSync() > cap) throw const CatalogueReadException('file exceeds the size cap');
      return file.readAsBytesSync();
    } on FileSystemException catch (e) {
      throw CatalogueReadException('could not read ${file.path.split('/').last}: ${e.message}');
    }
  }

  static void _checkFiles(Directory directory, List<CatalogueInventoryEntry> files) {
    for (final CatalogueInventoryEntry entry in files) {
      final String path = '${directory.path}/${entry.path}';
      if (FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.file) {
        throw CatalogueReadException('missing or non-regular file ${entry.path}');
      }
      final int length;
      try {
        length = File(path).lengthSync();
      } on FileSystemException catch (e) {
        throw CatalogueReadException('could not read ${entry.path}: ${e.message}');
      }
      if (length != entry.installedLength) throw CatalogueReadException('${entry.path} has the wrong length');
    }
  }

  static _Fences _loadFences(Directory directory, CatalogueManifest manifest, CatalogueFileRole fenceRole, String? pack,
      CatalogueFileRole blocksRole) {
    final CatalogueInventoryEntry fenceEntry = manifest.entryFor(fenceRole, pack: pack)!;
    final CatalogueInventoryEntry blocksEntry = manifest.entryFor(blocksRole, pack: pack)!;
    final Uint8List bytes =
        _readCapped(File('${directory.path}/${fenceEntry.path}'), CatalogueReleaseLimits.fencesMaxBytes);
    if (sha256Hex(bytes) != fenceEntry.sha256) throw CatalogueReadException('${fenceEntry.path} failed its hash');
    final bool alias = fenceRole == CatalogueFileRole.aliasFences;
    final List<_FenceBlock> blocks = <_FenceBlock>[];
    try {
      final Object? raw = jsonDecode(utf8.decode(bytes));
      if (raw is! Map<String, Object?> || raw['format'] != 'astr-catalogue-fences' || raw['schema_version'] != 1) {
        throw const FormatException('not a fence file');
      }
      if (raw['kind'] != (alias ? 'alias' : 'detail')) throw const FormatException('wrong fence kind');
      final Object? list = raw['blocks'];
      if (list is! List<Object?>) throw const FormatException('blocks');
      int expectedOffset = 0;
      for (final Object? item in list) {
        if (item is! Map<String, Object?>) throw const FormatException('block');
        final Object? first = item['first'];
        final List<String> parts = alias
            ? <String>[for (final Object? p in first! as List<Object?>) p! as String]
            : <String>[first! as String];
        if (alias && parts.length != 2) throw const FormatException('alias fence key');
        final int offset = item['offset']! as int;
        final int length = item['length']! as int;
        final int rows = item['rows']! as int;
        final String hash = item['sha256']! as String;
        if (offset != expectedOffset ||
            length < 0 ||
            length > CatalogueReleaseLimits.blockMaxBytes ||
            rows < 1 ||
            hash.length != 64) {
          throw const FormatException('block range');
        }
        if (blocks.isNotEmpty && compareKeyParts(blocks.last.first, parts) > (alias ? 0 : -1))
          throw const FormatException('fences are not sorted');
        blocks.add(_FenceBlock(first: parts, offset: offset, length: length, rows: rows, sha256: hash));
        expectedOffset = offset + length;
      }
      if (expectedOffset != blocksEntry.installedLength) throw const FormatException('blocks do not cover the file');
    } on FormatException catch (e) {
      throw CatalogueReadException('${fenceEntry.path}: ${e.message}');
      // ignore: avoid_catching_errors
    } on TypeError {
      throw CatalogueReadException('${fenceEntry.path}: a field has the wrong type');
    }
    return _Fences(List<_FenceBlock>.unmodifiable(blocks));
  }

  /// Index of the last block whose first key is at or before [target], or -1.
  static int _lastAtOrBefore(List<_FenceBlock> blocks, List<String> target) {
    int low = 0;
    int high = blocks.length - 1;
    int found = -1;
    while (low <= high) {
      final int mid = (low + high) ~/ 2;
      if (compareKeyParts(blocks[mid].first, target) <= 0) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }

  /// Index of the last block whose first key is strictly before [target], or -1.
  static int _lastBefore(List<_FenceBlock> blocks, List<String> target) {
    int low = 0;
    int high = blocks.length - 1;
    int found = -1;
    while (low <= high) {
      final int mid = (low + high) ~/ 2;
      if (compareKeyParts(blocks[mid].first, target) < 0) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }

  static CatalogueIdentityRecord _identity(Map<String, Object?> row) {
    try {
      final Object? detail = row['detail'];
      return CatalogueIdentityRecord(
        id: row['id']! as String,
        family: row['family']! as String,
        name: row['name']! as String,
        recordVersion: row['record_version']! as int,
        aliases: <CatalogueAliasRef>[
          for (final Object? a in row['aliases']! as List<Object?>) _aliasRef(a! as Map<String, Object?>),
        ],
        pack: row['pack'] as String?,
        detail: detail == null ? null : detail as Map<String, Object?>,
      );
      // ignore: avoid_catching_errors
    } on TypeError {
      throw const CatalogueReadException('identity row has the wrong shape');
    }
  }

  static CatalogueAliasRef _aliasRef(Map<String, Object?> a) =>
      CatalogueAliasRef(namespace: a['ns']! as String, text: a['text']! as String, key: a['key']! as String);

  static CatalogueAliasEntry _aliasEntry(Map<String, Object?> row) {
    try {
      return CatalogueAliasEntry(
          namespace: row['ns']! as String,
          key: row['key']! as String,
          id: row['id']! as String,
          text: row['text']! as String);
      // ignore: avoid_catching_errors
    } on TypeError {
      throw const CatalogueReadException('alias row has the wrong shape');
    }
  }
}

/// A reader held open so pruning cannot delete the release under it. Close it
/// when the read is done; closing twice is harmless.
final class CatalogueReaderLease {
  CatalogueReaderLease._(this.reader, this._release);

  final CatalogueReleaseReader reader;
  final void Function() _release;
  bool _closed = false;

  void close() {
    if (_closed) return;
    _closed = true;
    _release();
  }
}

/// Which release a read is served from and why, for status and tests.
final class CatalogueStatus {
  const CatalogueStatus({
    required this.servedRelease,
    required this.activeRelease,
    required this.previousRelease,
    required this.candidateRelease,
    required this.staleReason,
    required this.packs,
    required this.recovery,
  });

  /// The release reads are answered from, or null when the bundled seed answers.
  final String? servedRelease;
  final String? activeRelease;
  final String? previousRelease;

  /// A staged release that has not opened yet (or could not).
  final String? candidateRelease;

  /// Set when [servedRelease] is a prior release kept because the candidate
  /// could not open. Provenance still names the prior release.
  final String? staleReason;
  final List<String> packs;

  /// What the last recovery pass in this process cleaned, if one ran.
  final CatalogueRecoveryReport? recovery;

  bool get isStale => staleReason != null;

  Map<String, Object?> toJson() => <String, Object?>{
        'served': servedRelease,
        'active': activeRelease,
        'previous': previousRelease,
        'candidate': candidateRelease,
        'stale': isStale,
        'stale_reason': staleReason,
        'packs': packs,
        'recovery': recovery?.toJson(),
      };
}

/// The app's view of installed catalogue releases: where they live, which one
/// is active, and how to install another. Resolution of the storage root is
/// injected so the production composition can use path_provider and a test a
/// temporary directory.
///
/// A fresh instance (a restart) runs one recovery pass before its first read, so
/// what a killed process left behind is finished or discarded without anyone
/// asking. A read that finds a staged candidate opens its core; only a core
/// that opens becomes the served release, and a candidate that cannot open
/// leaves the prior release serving, marked stale with its own provenance.
final class InstalledCatalogue {
  InstalledCatalogue({
    required Future<Directory> Function() rootResolver,
    DateTime Function()? clock,
    CatalogueDiskSpace? diskSpace,
    CatalogueInstallHooks hooks = const CatalogueInstallHooks(),
    bool retainPrevious = false,
  })  : _rootResolver = rootResolver,
        _clock = clock,
        _diskSpace = diskSpace,
        _hooks = hooks,
        _retainPrevious = retainPrevious;

  final Future<Directory> Function() _rootResolver;
  final DateTime Function()? _clock;
  final CatalogueDiskSpace? _diskSpace;
  final CatalogueInstallHooks _hooks;
  final bool _retainPrevious;

  Future<CatalogueInstaller>? _installer;
  String? _cacheKey;
  Future<CatalogueReleaseReader?>? _cached;
  bool _recovered = false;
  CatalogueRecoveryReport? _lastRecovery;
  final Map<String, int> _pins = <String, int>{};

  Future<CatalogueInstaller> installer() => _installer ??= _createInstaller();

  Future<CatalogueInstaller> _createInstaller() async => CatalogueInstaller(
        root: await _rootResolver(),
        clock: _clock,
        diskSpace: _diskSpace,
        hooks: _hooks,
        retainPrevious: _retainPrevious,
        isPinned: (String releaseId) => (_pins[releaseId] ?? 0) > 0,
        validator: (Directory directory, String manifestSha256, DateTime installedAt) async {
          await CatalogueReleaseReader.open(directory, expectedManifestSha256: manifestSha256, installedAt: installedAt);
        },
      );

  /// Runs a recovery pass now and remembers its report. Reads run it once on
  /// their own; calling it again is harmless.
  Future<CatalogueRecoveryReport> recover() async {
    final CatalogueInstaller installer = await this.installer();
    _recovered = true;
    final CatalogueRecoveryReport report = await installer.recover();
    _lastRecovery = report;
    invalidate();
    return report;
  }

  /// Installs the release [source] points at as a candidate and, with
  /// [confirmNow], opens its core and makes it active. Without [confirmNow] the
  /// release stays a candidate until the next read opens it. Nothing downloads
  /// unless a caller asks. When [packIds] is null the packs the active release
  /// holds are carried over.
  Future<CatalogueInstallResult> install(CatalogueByteSource source,
      {Set<String>? packIds, bool confirmNow = true}) async {
    final CatalogueInstaller installer = await this.installer();
    _recovered = true;
    try {
      final CatalogueInstallResult result = await installer.install(source, packIds: packIds);
      if (!confirmNow) return result;
      final CatalogueConfirmation confirmation = await installer.confirm();
      return CatalogueInstallResult(
        releaseId: result.releaseId,
        manifest: result.manifest,
        releaseDirectory: result.releaseDirectory,
        packs: result.packs,
        confirmed: confirmation.state == CatalogueConfirmState.confirmed,
      );
    } finally {
      invalidate();
    }
  }

  /// Rolls back to an older release; see [CatalogueInstaller.rollback].
  Future<CatalogueRollbackResult> rollback({CatalogueByteSource? source}) async {
    final CatalogueInstaller installer = await this.installer();
    _recovered = true;
    try {
      return await installer.rollback(source: source);
    } finally {
      invalidate();
    }
  }

  /// Installs one optional pack into the active release; see [CatalogueInstaller.installPack].
  Future<CatalogueInstallResult> installPack(CatalogueByteSource source, String packId) async {
    final CatalogueInstaller installer = await this.installer();
    _recovered = true;
    try {
      return await installer.installPack(source, packId);
    } finally {
      invalidate();
    }
  }

  /// Removes an installed pack's content; see [CatalogueInstaller.removePack].
  Future<void> removePack(String packId) async {
    final CatalogueInstaller installer = await this.installer();
    _recovered = true;
    try {
      await installer.removePack(packId);
    } finally {
      invalidate();
    }
  }

  /// Forgets the cached reader.
  void invalidate() {
    _cacheKey = null;
    _cached = null;
  }

  /// The reader for the active release, or null when none is installed or the
  /// installed files cannot be trusted. Null always means "use the bundled
  /// catalogue", never "the object does not exist". A reader obtained here is
  /// not pinned; use [lease] or [withReader] when a prune could race the read.
  Future<CatalogueReleaseReader?> activeReader() async {
    final CatalogueInstaller installer;
    final String text;
    try {
      installer = await this.installer();
      if (!_recovered) {
        _recovered = true;
        try {
          _lastRecovery = await installer.recover();
        } on Object {
          // A recovery that cannot finish never stops a read; the next start retries.
        }
      }
      if (!installer.pointerFile.existsSync()) return null;
      text = installer.pointerFile.readAsStringSync();
    } on Object {
      return null;
    }
    if (text == _cacheKey && _cached != null) return _cached;
    _cacheKey = text;
    return _cached = _resolve(installer, text);
  }

  Future<CatalogueReleaseReader?> _resolve(CatalogueInstaller installer, String text) async {
    try {
      CatalogueActivePointer pointer = CatalogueActivePointer.decode(text);
      String? staleReason;
      if (pointer.candidateRef != null) {
        final CatalogueConfirmation confirmation = await installer.confirm();
        switch (confirmation.state) {
          case CatalogueConfirmState.failed:
            staleReason = 'The newer catalogue release ${confirmation.releaseId} could not be opened, '
                'so the previous release stays in use.';
          case CatalogueConfirmState.confirmed:
            final String next = installer.pointerFile.readAsStringSync();
            pointer = CatalogueActivePointer.decode(next);
            _cacheKey = next;
          case CatalogueConfirmState.noCandidate:
            break;
        }
      }
      final CatalogueReleaseRef? active = pointer.activeRef;
      if (active == null) return null;
      return await CatalogueReleaseReader.open(
        installer.releaseDirectory(active.id),
        expectedManifestSha256: active.manifestSha256,
        installedAt: active.installedAt,
        staleReason: staleReason,
      );
    } on Object {
      return null;
    }
  }

  /// Where reads come from now, and what a restart or an upgrade left behind.
  Future<CatalogueStatus> status() async {
    final CatalogueReleaseReader? reader = await activeReader();
    CatalogueActivePointer? pointer;
    try {
      pointer = (await installer()).readPointer();
    } on Object {
      pointer = null;
    }
    return CatalogueStatus(
      servedRelease: reader?.manifest.releaseId,
      activeRelease: pointer?.active,
      previousRelease: pointer?.previous,
      candidateRelease: pointer?.candidate,
      staleReason: reader?.staleReason,
      packs: <String>[...?reader?.installedPackIds]..sort(),
      recovery: _lastRecovery,
    );
  }

  /// The active reader, pinned until the lease is closed so a prune never
  /// deletes the release a read is using. Null when no release is installed.
  Future<CatalogueReaderLease?> lease() async {
    final CatalogueReleaseReader? reader = await activeReader();
    if (reader == null) return null;
    final String id = reader.manifest.releaseId;
    _pins[id] = (_pins[id] ?? 0) + 1;
    return CatalogueReaderLease._(reader, () => _unpin(id));
  }

  /// Runs [body] with a pinned reader, or returns null when none is installed.
  Future<T?> withReader<T>(Future<T?> Function(CatalogueReleaseReader reader) body) async {
    final CatalogueReaderLease? held = await lease();
    if (held == null) return null;
    try {
      return await body(held.reader);
    } finally {
      held.close();
    }
  }

  /// True while any lease pins [releaseId].
  bool isPinned(String releaseId) => (_pins[releaseId] ?? 0) > 0;

  void _unpin(String id) {
    final int left = (_pins[id] ?? 1) - 1;
    if (left > 0) {
      _pins[id] = left;
      return;
    }
    _pins.remove(id);
    // A release that was only waiting for its last reader can go now.
    unawaited(() async {
      try {
        await (await installer()).prune();
      } on Object {
        // The next recovery pass sweeps it.
      }
    }());
  }

  /// The detail of [id] from the active release as an envelope, or null when
  /// this release says nothing about it (no release, or an id outside its
  /// coverage). A null never means absence; the caller falls back to the bundled seed.
  Future<DataEnvelope<CelestialObject>?> objectData(ObjectId id) =>
      withReader<DataEnvelope<CelestialObject>>((CatalogueReleaseReader reader) async {
        final Provenance provenance = reader.provenance;
        try {
          final CatalogueIdentityRecord? identity = await reader.readIdentity(id.value);
          if (identity == null) return null;
          Map<String, Object?>? detail = identity.detail;
          final String? pack = identity.pack;
          if (detail == null && pack != null) {
            if (!reader.hasPack(pack)) {
              return DataEnvelope<CelestialObject>(
                availability: Availability.missingCoverage,
                provenance: provenance,
                message: 'The optional pack $pack is not installed, so the details of ${id.value} are not available yet.',
              );
            }
            detail = await reader.readPackDetail(pack, id.value);
          }
          if (detail == null) throw const CatalogueReadException('the index lists an object whose detail is missing');
          return DataEnvelope<CelestialObject>(
            availability: reader.staleReason == null ? Availability.available : Availability.stale,
            payload: _celestial(identity, detail),
            provenance: provenance,
            message: reader.staleReason,
          );
        } on CatalogueReadException catch (e) {
          return DataEnvelope<CelestialObject>(
            availability: Availability.corrupt,
            reason: FailureReason.malformedResponse,
            provenance: provenance,
            message: 'Installed catalogue data could not be read: ${e.message}',
          );
        }
      });

  static CelestialObject _celestial(CatalogueIdentityRecord identity, Map<String, Object?> detail) {
    try {
      final CelestialType type = CelestialType.values.byName(detail['type']! as String);
      return CelestialObject(
        id: identity.id,
        name: identity.name,
        type: type,
        iconPath: _iconFor(type),
        magnitude: (detail['magnitude'] as num?)?.toDouble(),
        ra: (detail['ra'] as num?)?.toDouble(),
        dec: (detail['dec'] as num?)?.toDouble(),
      );
    } on Object {
      throw const CatalogueReadException('detail fields cannot be read');
    }
  }

  // A generic icon per type until the detail screen is rebuilt on the real design (Phase 18).
  static String _iconFor(CelestialType type) => switch (type) {
        CelestialType.star => 'assets/icons/stars/star.webp',
        CelestialType.galaxy => 'assets/icons/placeholders/galaxy.webp',
        CelestialType.nebula => 'assets/icons/placeholders/nebula.webp',
        CelestialType.cluster => 'assets/icons/placeholders/cluster.webp',
        CelestialType.planet => 'assets/icons/planets/mars.webp',
        CelestialType.constellation => 'assets/icons/constellations/orion.webp',
        CelestialType.satellite => 'assets/img/moon_full.webp',
      };
}

/// Serves installed releases ahead of the bundled seed, through the existing
/// [ICatalogRepository] contract.
///
/// An id the installed release lists is answered from it with the release as
/// provenance. An id it does not list, an absent release and an unreadable one
/// all fall back to the bundled seed, so first launch offline and a corrupt
/// install both keep the bundled detail. An installed answer is never a
/// confirmed absence.
final class InstalledCatalogueRepository implements ICatalogRepository {
  InstalledCatalogueRepository({required InstalledCatalogue installed, required ICatalogRepository fallback})
      : _installed = installed,
        _fallback = fallback;

  final InstalledCatalogue _installed;
  final ICatalogRepository _fallback;

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) =>
      _fallback.getObjectsByType(type);

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() => _fallback.getAllObjects();

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async {
    final ObjectId? canonical = ObjectId.tryParse(id);
    if (canonical == null) return _fallback.getObjectData(id);
    final DataEnvelope<CelestialObject>? installed = await _installed.objectData(canonical);
    if (installed != null &&
        installed.availability != Availability.corrupt &&
        installed.availability != Availability.unavailable) {
      return installed;
    }
    // Unreadable or unlisted: a bundled id (a seed-backed one, or the space station's) is still served from the bundle.
    final String seedKey = routeObjectKey(id);
    if (seedKey != id || id == kIssObjectId) return _fallback.getObjectData(seedKey);
    if (installed != null) return installed;
    return _fallback.getObjectData(id);
  }

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async {
    final DataEnvelope<CelestialObject> envelope = await getObjectData(id);
    final CelestialObject? object = envelope.payload;
    if (object != null) return right(object);
    return left(switch (envelope.availability) {
      Availability.missingCoverage || Availability.confirmedAbsence => CacheFailure('Object not found: $id'),
      Availability.corrupt => DatabaseFailure(envelope.message ?? 'Object data could not be read: $id'),
      _ => CacheFailure(envelope.message ?? 'Object unavailable: $id'),
    });
  }
}

/// Resolves exact canonical names and namespaced aliases from the installed
/// index ahead of the legacy seed adapter (Phase 15). Free-text and prefix
/// search stay with Phase 18.
///
/// A resolved object is read through [ICatalogRepository.getObjectData] with
/// its canonical id, so a pack-only object is served with no seed match. When
/// the index lists the object but its pack is absent, the verified identity is
/// kept and the lookup says the detail is partial; it is never reported as a
/// confirmed miss.
final class InstalledFirstCatalogLookup implements ICatalogLookup {
  InstalledFirstCatalogLookup(
      {required InstalledCatalogue installed, required ICatalogRepository repository, required ICatalogLookup fallback})
      : _installed = installed,
        _repository = repository,
        _fallback = fallback;

  final InstalledCatalogue _installed;
  final ICatalogRepository _repository;
  final ICatalogLookup _fallback;

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    final CatalogLookup? answer = await _installed.withReader<CatalogLookup>((CatalogueReleaseReader reader) async {
      try {
        final CatalogueIdentityRecord? identity = await reader.readIdentity(id.value);
        if (identity == null) return _fallback.resolveId(id);
        return await _resolved(reader, identity);
      } on CatalogueReadException catch (e) {
        return _unreadable(id, e, fallback: () => _fallback.resolveId(id));
      }
    });
    return answer ?? await _fallback.resolveId(id);
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final CatalogLookup? answer = await _installed.withReader<CatalogLookup>((CatalogueReleaseReader reader) async {
      final String key = alias.normaliserVersion == reader.manifest.normaliserVersion
          ? alias.key
          : normaliseAliasKey(alias.namespaceWire, alias.text);
      try {
        final CatalogueAliasPage page = await reader.findAliases(alias.namespaceWire, key);
        final Set<String> ids = <String>{for (final CatalogueAliasEntry e in page.entries) e.id};
        if (ids.isEmpty) return _fallback.resolveAlias(alias);
        if (ids.length == 1) {
          final CatalogueIdentityRecord? identity = await reader.readIdentity(ids.single);
          if (identity == null) throw const CatalogueReadException('the alias index names an unlisted object');
          return await _resolved(reader, identity);
        }
        final List<CatalogCandidate> candidates = <CatalogCandidate>[];
        for (final String id in ids) {
          final CatalogueIdentityRecord? identity = await reader.readIdentity(id);
          final ObjectId? parsed = ObjectId.tryParse(id);
          final ObjectFamily? family = identity == null ? null : ObjectFamily.values.asNameMap()[identity.family];
          if (identity == null || parsed == null || family == null) {
            throw const CatalogueReadException('the alias index names an unlisted or unknown object');
          }
          candidates.add(CatalogCandidate(
              id: parsed,
              displayName: identity.name,
              family: family,
              matchedAlias: alias));
        }
        return CatalogAmbiguous(candidates: candidates, reason: AmbiguityReason.aliasCollision);
      } on CatalogueReadException catch (e) {
        return _unreadable(null, e, fallback: () => _fallback.resolveAlias(alias));
      }
    });
    return answer ?? await _fallback.resolveAlias(alias);
  }

  /// An unreadable installed release never becomes a miss. The bundled path
  /// answers if it can; otherwise the outage is reported as malformed data.
  Future<CatalogLookup> _unreadable(ObjectId? id, CatalogueReadException error,
      {required Future<CatalogLookup> Function() fallback}) async {
    final CatalogLookup bundled = await fallback();
    if (bundled is CatalogResolved || bundled is CatalogAmbiguous) return bundled;
    return CatalogUnavailable(FailureReason.malformedResponse, message: error.message);
  }

  Future<CatalogLookup> _resolved(CatalogueReleaseReader reader, CatalogueIdentityRecord identity) async {
    final ObjectId? id = ObjectId.tryParse(identity.id);
    if (id == null) throw const CatalogueReadException('the release lists a malformed object id');
    final ObjectFamily family =
        ObjectFamily.values.asNameMap()[identity.family] ?? (throw const CatalogueReadException('unknown family'));
    final DataEnvelope<CelestialObject> envelope = await _repository.getObjectData(id.value);
    final Provenance provenance = envelope.provenance ?? reader.provenance;
    final List<NamespacedAlias> aliases = <NamespacedAlias>[
      for (final CatalogueAliasRef a in identity.aliases)
        if (NamespacedAlias.tryCreate(
          namespaceWire: a.namespace,
          text: a.text,
          key: a.key,
          normaliserVersion: reader.manifest.normaliserVersion,
        )
            case final NamespacedAlias alias)
          alias,
    ];
    CatalogObject object(ObjectCapabilities capabilities, String? subtype) => CatalogObject(
          id: id,
          family: family,
          subtype: subtype,
          displayName: identity.name,
          aliases: aliases,
          recordVersion: identity.recordVersion,
          capabilities: capabilities,
        );
    final CelestialObject? payload = envelope.payload;
    // No default arm: a new Availability value must fail compilation here.
    return switch (envelope.availability) {
      Availability.available || Availability.partial || Availability.stale when payload != null => CatalogResolved(
          object: object(_capabilitiesFor(payload), payload.type.name),
          provenance: provenance,
          freshness: switch (envelope.availability) {
            Availability.stale => ResolutionFreshness.stale,
            Availability.partial => ResolutionFreshness.partial,
            _ => ResolutionFreshness.current,
          },
        ),
      Availability.available || Availability.partial || Availability.stale => CatalogUnavailable(
          envelope.reason ?? FailureReason.malformedResponse,
          message: envelope.message,
        ),
      Availability.missingCoverage => CatalogResolved(
          object: object(_identityOnly(envelope.message), null),
          provenance: provenance,
          freshness: ResolutionFreshness.partial,
        ),
      Availability.confirmedAbsence => CatalogNotFound(
          CoverageScope(sourceReleases: <String>{reader.manifest.releaseId}, mode: QueryMode.exact, complete: true),
        ),
      Availability.unavailable =>
        CatalogUnavailable(envelope.reason ?? FailureReason.providerUnavailable, message: envelope.message),
      Availability.corrupt => CatalogUnavailable(FailureReason.malformedResponse, message: envelope.message),
    };
  }

  /// The capabilities of an object whose detail the release lists but this
  /// device has not installed: every one is stated, with its reason.
  ObjectCapabilities _identityOnly(String? why) {
    final CapabilityUnsupported missing =
        CapabilityUnsupported(reason: CapabilityAbsenceReason.sourceLacksField, detail: why);
    return ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
      ObjectCapability.position: missing,
      ObjectCapability.riseSet: missing,
      ObjectCapability.orbit: missing,
      ObjectCapability.photometry: missing,
      ObjectCapability.observingWindow: missing,
    });
  }

  ObjectCapabilities _capabilitiesFor(CelestialObject payload) {
    final bool fixedDirection = payload.ra != null && payload.dec != null;
    final CapabilityStatus position = fixedDirection
        ? const CapabilitySupported(ValidityLimit(note: 'direction as stated by the installed release'))
        : const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition);
    final CapabilityStatus photometry = payload.magnitude == null
        ? const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry)
        : const CapabilitySupported(ValidityLimit(note: 'magnitude as stated by the installed release'));
    final CapabilityStatus window = position is! CapabilitySupported
        ? const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPosition)
        : photometry is! CapabilitySupported
            ? const CapabilityUnsupported(reason: CapabilityAbsenceReason.noPhotometry)
            : const CapabilitySupported(ValidityLimit(note: 'derived from position and photometry'));
    return ObjectCapabilities(<ObjectCapability, CapabilityStatus>{
      ObjectCapability.position: position,
      ObjectCapability.riseSet: position,
      ObjectCapability.orbit: const CapabilityUnsupported(reason: CapabilityAbsenceReason.noOrbitSolution),
      ObjectCapability.photometry: photometry,
      ObjectCapability.observingWindow: window,
    });
  }
}
