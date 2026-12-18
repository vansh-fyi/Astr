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
  const CatalogueAliasPage({required this.entries, required this.nextCursor, required this.truncated});

  final List<CatalogueAliasEntry> entries;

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

/// Reads one installed release with bounded, hash-checked reads.
///
/// [open] checks the manifest against the pointer's hash, every file's length,
/// every fence file's hash, and performs one probe read of the first core
/// block. After that a lookup reads only the blocks it needs, and each block's
/// hash is checked before it is decoded. The whole catalogue is never decoded.
final class CatalogueReleaseReader {
  CatalogueReleaseReader._(this.manifest, this._directory, this.installedAt, this._core, this._alias, this._packs);

  /// Opens the release at [directory], which the active pointer names with
  /// [expectedManifestSha256]. Throws [CatalogueReadException] on any mismatch.
  static Future<CatalogueReleaseReader> open(Directory directory,
      {required String expectedManifestSha256, required DateTime installedAt}) async {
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
    final CatalogueReleaseReader reader =
        CatalogueReleaseReader._(manifest, directory, installedAt, core, alias, packs);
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

  /// True when [packId]'s files are installed and verified.
  bool hasPack(String packId) => _packs.containsKey(packId);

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
        entries: List<CatalogueAliasEntry>.unmodifiable(entries), nextCursor: next, truncated: next != null);
  }

  Future<List<Map<String, Object?>>> _rows(CatalogueFileRole role, String? pack, _FenceBlock block) async {
    if (block.length > CatalogueReleaseLimits.blockMaxBytes)
      throw const CatalogueReadException('block exceeds the size cap');
    final CatalogueInventoryEntry? entry = manifest.entryFor(role, pack: pack);
    if (entry == null) throw CatalogueReadException('no ${role.wire} entry');
    final RandomAccessFile handle = File('${_directory.path}/${entry.path}').openSync();
    final Uint8List body;
    try {
      handle.setPositionSync(block.offset);
      body = handle.readSync(block.length);
    } finally {
      handle.closeSync();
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
    if (!file.existsSync()) throw CatalogueReadException('missing ${file.path.split('/').last}');
    if (file.lengthSync() > cap) throw const CatalogueReadException('file exceeds the size cap');
    return file.readAsBytesSync();
  }

  static void _checkFiles(Directory directory, List<CatalogueInventoryEntry> files) {
    for (final CatalogueInventoryEntry entry in files) {
      final String path = '${directory.path}/${entry.path}';
      if (FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.file) {
        throw CatalogueReadException('missing or non-regular file ${entry.path}');
      }
      if (File(path).lengthSync() != entry.installedLength)
        throw CatalogueReadException('${entry.path} has the wrong length');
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

/// The app's view of installed catalogue releases: where they live, which one
/// is active, and how to install another. Resolution of the storage root is
/// injected so the production composition can use path_provider and a test a
/// temporary directory.
final class InstalledCatalogue {
  InstalledCatalogue({required Future<Directory> Function() rootResolver, DateTime Function()? clock})
      : _rootResolver = rootResolver,
        _clock = clock;

  final Future<Directory> Function() _rootResolver;
  final DateTime Function()? _clock;

  CatalogueInstaller? _installer;
  String? _cacheKey;
  Future<CatalogueReleaseReader?>? _cached;

  Future<CatalogueInstaller> installer() async =>
      _installer ??= CatalogueInstaller(root: await _rootResolver(), clock: _clock);

  /// Installs the release [source] points at, then drops any cached reader so the
  /// next read sees the new active release. Nothing downloads unless a caller asks.
  Future<CatalogueInstallResult> install(CatalogueByteSource source, {Set<String> packIds = const <String>{}}) async {
    final CatalogueInstaller installer = await this.installer();
    try {
      return await installer.install(source, packIds: packIds);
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
  /// catalogue", never "the object does not exist".
  Future<CatalogueReleaseReader?> activeReader() async {
    final CatalogueInstaller installer;
    final String text;
    try {
      installer = await this.installer();
      if (!installer.pointerFile.existsSync()) return null;
      text = installer.pointerFile.readAsStringSync();
    } on Object {
      return null;
    }
    if (text == _cacheKey && _cached != null) return _cached;
    _cacheKey = text;
    return _cached = _open(installer, text);
  }

  Future<CatalogueReleaseReader?> _open(CatalogueInstaller installer, String text) async {
    try {
      final CatalogueActivePointer pointer = CatalogueActivePointer.decode(text);
      return await CatalogueReleaseReader.open(
        installer.releaseDirectory(pointer.active),
        expectedManifestSha256: pointer.manifestSha256,
        installedAt: pointer.installedAt,
      );
    } on Object {
      return null;
    }
  }

  /// The detail of [id] from the active release as an envelope, or null when
  /// this release says nothing about it (no release, or an id outside its
  /// coverage). A null never means absence; the caller falls back to the bundled seed.
  Future<DataEnvelope<CelestialObject>?> objectData(ObjectId id) async {
    final CatalogueReleaseReader? reader = await activeReader();
    if (reader == null) return null;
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
          availability: Availability.available, payload: _celestial(identity, detail), provenance: provenance);
    } on CatalogueReadException catch (e) {
      return DataEnvelope<CelestialObject>(
        availability: Availability.corrupt,
        reason: FailureReason.malformedResponse,
        provenance: provenance,
        message: 'Installed catalogue data could not be read: ${e.message}',
      );
    }
  }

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
        CelestialType.galaxy => 'assets/icons/galaxy/andromeda.webp',
        CelestialType.nebula => 'assets/icons/nebula/orion_nebula.webp',
        CelestialType.cluster => 'assets/icons/cluster/pleidas.webp',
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
    // Unreadable or unlisted: a seed-backed id is still served from the bundled seed.
    final String seedKey = routeObjectKey(id);
    if (seedKey != id) return _fallback.getObjectData(seedKey);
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
    final CatalogueReleaseReader? reader = await _installed.activeReader();
    if (reader == null) return _fallback.resolveId(id);
    try {
      final CatalogueIdentityRecord? identity = await reader.readIdentity(id.value);
      if (identity == null) return _fallback.resolveId(id);
      return await _resolved(reader, identity);
    } on CatalogueReadException catch (e) {
      return _unreadable(id, e, fallback: () => _fallback.resolveId(id));
    }
  }

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    final CatalogueReleaseReader? reader = await _installed.activeReader();
    if (reader == null) return _fallback.resolveAlias(alias);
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
        if (identity == null || parsed == null)
          throw const CatalogueReadException('the alias index names an unlisted object');
        candidates.add(CatalogCandidate(
            id: parsed,
            displayName: identity.name,
            family: ObjectFamily.values.byName(identity.family),
            matchedAlias: alias));
      }
      return CatalogAmbiguous(candidates: candidates, reason: AmbiguityReason.aliasCollision);
    } on CatalogueReadException catch (e) {
      return _unreadable(null, e, fallback: () => _fallback.resolveAlias(alias));
    }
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
