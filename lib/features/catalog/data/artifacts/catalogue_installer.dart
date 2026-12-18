import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'catalogue_manifest.dart';

/// Where release bytes come from. The installer never chooses a URL itself: the
/// caller names the source explicitly (docs/catalogue-pack-format.md).
abstract interface class CatalogueByteSource {
  /// Streams the bytes of [path], a release-bucket-relative path. Throws
  /// [CatalogueInstallException] with [CatalogueInstallReason.sourceFailed]
  /// when the file cannot be read.
  Stream<List<int>> open(String path);
}

/// A source backed by a local directory laid out like the fake bucket written
/// by `scripts/catalogue_release.py publish-local`.
final class DirectoryCatalogueSource implements CatalogueByteSource {
  const DirectoryCatalogueSource(this.root);

  final Directory root;

  @override
  Stream<List<int>> open(String path) {
    if (!isValidCataloguePath(path)) {
      throw const CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'path outside the bucket');
    }
    final File file = File('${root.path}/$path');
    if (!file.existsSync()) {
      throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'missing $path');
    }
    return file.openRead();
  }
}

enum CatalogueInstallReason {
  sourceFailed,
  pointerInvalid,
  manifestHashMismatch,
  manifestRejected,
  unknownPack,
  packDependencyMissing,
  lengthMismatch,
  hashMismatch,
  releaseConflict,
}

/// An install that stopped. Nothing was activated: the previous release, if
/// any, is still the active one.
final class CatalogueInstallException implements Exception {
  const CatalogueInstallException(this.reason, [this.message, this.manifestReason]);

  final CatalogueInstallReason reason;
  final String? message;

  /// Set when [reason] is [CatalogueInstallReason.manifestRejected].
  final CatalogueManifestReason? manifestReason;

  @override
  String toString() => 'CatalogueInstallException(${reason.name}${message == null ? '' : ': $message'})';
}

/// The small file that says which release is active.
final class CatalogueActivePointer {
  const CatalogueActivePointer(
      {required this.active,
      required this.previous,
      required this.manifestSha256,
      required this.installedAt,
      required this.packs});

  /// Decodes pointer text, or throws [FormatException].
  factory CatalogueActivePointer.decode(String text) {
    final Object? raw = jsonDecode(text);
    if (raw is! Map<String, Object?> || raw['format'] != 'astr-catalogue-active' || raw['schema_version'] != 1) {
      throw const FormatException('not an active pointer');
    }
    final Object? active = raw['active'];
    final Object? previous = raw['previous'];
    final Object? hash = raw['manifest_sha256'];
    final Object? at = raw['installed_at'];
    final Object? packs = raw['packs'];
    if (!isValidCatalogueReleaseId(active) || (previous != null && !isValidCatalogueReleaseId(previous))) {
      throw const FormatException('bad release id');
    }
    if (hash is! String || hash.length != 64 || at is! String || packs is! List<Object?>)
      throw const FormatException('bad pointer fields');
    return CatalogueActivePointer(
      active: active! as String,
      previous: previous as String?,
      manifestSha256: hash,
      installedAt: DateTime.parse(at).toUtc(),
      packs: <String>[for (final Object? p in packs) p! as String],
    );
  }

  final String active;
  final String? previous;
  final String manifestSha256;
  final DateTime installedAt;
  final List<String> packs;

  String encode() => jsonEncode(<String, Object?>{
        'format': 'astr-catalogue-active',
        'schema_version': 1,
        'active': active,
        'previous': previous,
        'manifest_sha256': manifestSha256,
        'installed_at': installedAt.toUtc().toIso8601String(),
        'packs': packs,
      });
}

/// What an install produced.
final class CatalogueInstallResult {
  const CatalogueInstallResult(
      {required this.releaseId, required this.manifest, required this.releaseDirectory, required this.packs});

  final String releaseId;
  final CatalogueManifest manifest;
  final Directory releaseDirectory;
  final List<String> packs;
}

/// Receives the one digest a chunked SHA-256 conversion emits.
final class _DigestSink implements Sink<Digest> {
  late Digest digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}

/// Installs a release into versioned app-support directories (D-06).
///
/// Layout under [root]: `catalogue/releases/<id>/` for installed releases,
/// `catalogue/staging/` for in-flight installs and `catalogue/active.json`
/// for the pointer. Every file is hashed while it streams into staging; the
/// staging directory is renamed into place and the pointer is replaced last,
/// all on the same volume, so a failure at any step leaves the previous
/// pointer untouched. It never downloads on its own.
final class CatalogueInstaller {
  CatalogueInstaller({required this.root, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Directory root;
  final DateTime Function() _clock;

  Directory get _base => Directory('${root.path}/catalogue');
  Directory get releasesDirectory => Directory('${_base.path}/releases');
  Directory get stagingDirectory => Directory('${_base.path}/staging');
  File get pointerFile => File('${_base.path}/active.json');

  /// The active pointer, or null when nothing is installed. Throws
  /// [FormatException] when the file exists but cannot be read.
  CatalogueActivePointer? readPointer() {
    if (!pointerFile.existsSync()) return null;
    return CatalogueActivePointer.decode(pointerFile.readAsStringSync());
  }

  Directory releaseDirectory(String releaseId) => Directory('${releasesDirectory.path}/$releaseId');

  /// Installs the release the source's `pointer.json` names, plus the optional
  /// packs in [packIds], then makes it active.
  Future<CatalogueInstallResult> install(CatalogueByteSource source, {Set<String> packIds = const <String>{}}) async {
    final Uint8List pointerBytes = await _readAll(source, 'pointer.json', CatalogueReleaseLimits.manifestMaxBytes);
    final String manifestPath;
    final String expectedHash;
    try {
      final Object? pointer = jsonDecode(utf8.decode(pointerBytes));
      if (pointer is! Map<String, Object?> || pointer['format'] != 'astr-catalogue-pointer')
        throw const FormatException('format');
      manifestPath = pointer['manifest_path']! as String;
      expectedHash = pointer['manifest_sha256']! as String;
      if (!isValidCataloguePath(manifestPath) || expectedHash.length != 64) throw const FormatException('fields');
    } on Object {
      throw const CatalogueInstallException(CatalogueInstallReason.pointerInvalid);
    }
    final Uint8List manifestBytes = await _readAll(source, manifestPath, CatalogueReleaseLimits.manifestMaxBytes);
    if (sha256Hex(manifestBytes) != expectedHash) {
      throw const CatalogueInstallException(CatalogueInstallReason.manifestHashMismatch);
    }
    final CatalogueManifest manifest;
    try {
      manifest = CatalogueManifest.decode(manifestBytes);
    } on CatalogueManifestException catch (e) {
      throw CatalogueInstallException(CatalogueInstallReason.manifestRejected, e.toString(), e.reason);
    }
    final List<CatalogueInventoryEntry> wanted = _filesFor(manifest, packIds);
    final String baseDir = manifestPath.substring(0, manifestPath.lastIndexOf('/'));

    stagingDirectory.createSync(recursive: true);
    releasesDirectory.createSync(recursive: true);
    final Directory staging = Directory('${stagingDirectory.path}/${manifest.releaseId}.${_nonce()}');
    staging.createSync();
    try {
      await File('${staging.path}/manifest.json').writeAsBytes(manifestBytes, flush: true);
      for (final CatalogueInventoryEntry entry in wanted) {
        await _fetch(source, '$baseDir/${entry.path}', entry, staging);
      }
      final Directory target = releaseDirectory(manifest.releaseId);
      if (target.existsSync()) {
        throw CatalogueInstallException(
            CatalogueInstallReason.releaseConflict, '${manifest.releaseId} is already installed');
      }
      staging.renameSync(target.path);
    } on Object {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
      rethrow;
    }

    CatalogueActivePointer? before;
    try {
      before = readPointer();
    } on FormatException {
      before = null;
    }
    final CatalogueActivePointer next = CatalogueActivePointer(
      active: manifest.releaseId,
      previous: before?.active,
      manifestSha256: manifest.sha256,
      installedAt: _clock().toUtc(),
      packs: List<String>.unmodifiable((packIds.toList()..sort())),
    );
    await _writePointer(next);
    return CatalogueInstallResult(
      releaseId: manifest.releaseId,
      manifest: manifest,
      releaseDirectory: releaseDirectory(manifest.releaseId),
      packs: next.packs,
    );
  }

  List<CatalogueInventoryEntry> _filesFor(CatalogueManifest manifest, Set<String> packIds) {
    final Set<String> chosen = <String>{};
    for (final String id in packIds) {
      final CataloguePack? pack = manifest.packById(id);
      if (pack == null) throw CatalogueInstallException(CatalogueInstallReason.unknownPack, id);
      chosen.add(id);
    }
    for (final String id in chosen) {
      for (final String need in manifest.packById(id)!.requires) {
        if (need != 'core' && !chosen.contains(need)) {
          throw CatalogueInstallException(CatalogueInstallReason.packDependencyMissing, '$id needs $need');
        }
      }
    }
    return <CatalogueInventoryEntry>[
      ...manifest.coreFiles,
      for (final String id in (chosen.toList()..sort())) ...manifest.filesOfPack(id),
    ];
  }

  Future<void> _fetch(
      CatalogueByteSource source, String sourcePath, CatalogueInventoryEntry entry, Directory staging) async {
    final File out = File('${staging.path}/${entry.path}');
    out.parent.createSync(recursive: true);
    final IOSink sink = out.openWrite();
    final _DigestSink digestOut = _DigestSink();
    final ByteConversionSink hasher = sha256.startChunkedConversion(digestOut);
    int count = 0;
    try {
      await for (final List<int> chunk in source.open(sourcePath)) {
        count += chunk.length;
        // Stop at the declared length: a longer stream is refused before it can fill the disk.
        if (count > entry.length) {
          throw CatalogueInstallException(CatalogueInstallReason.lengthMismatch, entry.path);
        }
        hasher.add(chunk);
        sink.add(chunk);
      }
      hasher.close();
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (count != entry.length) throw CatalogueInstallException(CatalogueInstallReason.lengthMismatch, entry.path);
    if (digestOut.digest.toString() != entry.sha256) {
      throw CatalogueInstallException(CatalogueInstallReason.hashMismatch, entry.path);
    }
  }

  Future<void> _writePointer(CatalogueActivePointer pointer) async {
    final File temp = File('${_base.path}/active.json.${_nonce()}.tmp');
    await temp.writeAsString(pointer.encode(), flush: true);
    temp.renameSync(pointerFile.path);
  }

  static final Random _random = Random.secure();

  static String _nonce() => _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');

  Future<Uint8List> _readAll(CatalogueByteSource source, String path, int cap) async {
    final BytesBuilder builder = BytesBuilder(copy: false);
    await for (final List<int> chunk in source.open(path)) {
      builder.add(chunk);
      if (builder.length > cap)
        throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, '$path is larger than $cap bytes');
    }
    return builder.takeBytes();
  }
}
