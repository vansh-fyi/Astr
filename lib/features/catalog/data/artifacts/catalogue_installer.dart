import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'catalogue_disk_space.dart';
import 'catalogue_manifest.dart';

/// Where release bytes come from. The installer never chooses a URL itself: the
/// caller names the source explicitly (docs/catalogue-pack-format.md).
abstract interface class CatalogueByteSource {
  /// Streams the bytes of [path], a release-bucket-relative path, starting at
  /// byte [offset]. A resumed download asks for the bytes after the verified
  /// prefix it already holds. Throws [CatalogueInstallException] with
  /// [CatalogueInstallReason.sourceFailed] when the file cannot be read.
  Stream<List<int>> open(String path, {int offset = 0});
}

/// A source backed by a local directory laid out like the fake bucket written
/// by `scripts/catalogue_release.py publish-local`.
final class DirectoryCatalogueSource implements CatalogueByteSource {
  const DirectoryCatalogueSource(this.root);

  final Directory root;

  @override
  Stream<List<int>> open(String path, {int offset = 0}) {
    if (!isValidCataloguePath(path)) {
      throw const CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'path outside the bucket');
    }
    final File file = File('${root.path}/$path');
    if (!file.existsSync()) {
      throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'missing $path');
    }
    if (offset < 0 || offset > file.lengthSync()) {
      throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, 'offset outside $path');
    }
    return file.openRead(offset);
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

  /// The volume has less free space than the install needs (D-08).
  lowDisk,

  /// Free space could not be read, so the install is refused rather than guessed.
  spaceUnknown,

  /// A storage call failed for a reason other than space.
  storageFailed,

  /// The staged files did not open as a release; nothing was activated.
  stagingInvalid,

  /// There is no installed release for the operation to act on.
  noActiveRelease,

  /// The source names a different release than the installed one a pack belongs to.
  releaseMismatch,

  /// Another installed pack depends on the pack being removed.
  packRequired,

  /// A reader pins the release, so its files cannot change under it.
  readersActive,

  /// Neither a previous release nor a source to stage an older one from exists.
  noRollbackTarget,

  /// The source names a release created after the installed one, so it is not a
  /// rollback (D-02). Nothing was changed.
  rollbackNotOlder,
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

/// One release the pointer names: which files, which manifest and which packs.
final class CatalogueReleaseRef {
  const CatalogueReleaseRef({
    required this.id,
    required this.manifestSha256,
    required this.installedAt,
    required this.packs,
    this.confirmedAt,
  });

  /// Decodes one pointer entry, or throws [FormatException].
  factory CatalogueReleaseRef.fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) throw const FormatException('release entry');
    final Object? id = raw['release'];
    final Object? hash = raw['manifest_sha256'];
    final Object? at = raw['installed_at'];
    final Object? confirmed = raw['confirmed_at'];
    final Object? packs = raw['packs'];
    if (!isValidCatalogueReleaseId(id)) throw const FormatException('bad release id');
    if (hash is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) || at is! String || packs is! List<Object?>) {
      throw const FormatException('bad release fields');
    }
    if (confirmed != null && confirmed is! String) throw const FormatException('bad confirmation time');
    return CatalogueReleaseRef(
      id: id! as String,
      manifestSha256: hash,
      installedAt: DateTime.parse(at).toUtc(),
      confirmedAt: confirmed == null ? null : DateTime.parse(confirmed as String).toUtc(),
      packs: List<String>.unmodifiable(<String>[for (final Object? p in packs) p! as String]),
    );
  }

  final String id;
  final String manifestSha256;
  final DateTime installedAt;
  final List<String> packs;

  /// When the first successful bounded open of this release's core was recorded.
  /// Null for a candidate, which no read ever serves.
  final DateTime? confirmedAt;

  CatalogueReleaseRef copyWith({List<String>? packs, DateTime? confirmedAt}) => CatalogueReleaseRef(
        id: id,
        manifestSha256: manifestSha256,
        installedAt: installedAt,
        packs: packs ?? this.packs,
        confirmedAt: confirmedAt ?? this.confirmedAt,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'release': id,
        'manifest_sha256': manifestSha256,
        'installed_at': installedAt.toUtc().toIso8601String(),
        'confirmed_at': confirmedAt?.toUtc().toIso8601String(),
        'packs': packs,
      };
}

/// The small file that says which release is active (D-06, D-08).
///
/// Three slots: the [activeRef] every read serves (always a release whose core
/// opened once), the [previousRef] kept until pruning, and the [candidateRef]
/// an install has staged but no read serves until its core opens. The file is
/// replaced whole by a same-directory rename, so a restart sees the pointer
/// before a change or after it, never half of one.
final class CatalogueActivePointer {
  const CatalogueActivePointer({this.activeRef, this.previousRef, this.candidateRef});

  /// Decodes pointer text, or throws [FormatException]. Schema 1 (plan 15-01,
  /// a single confirmed release) is read as an active release with no previous
  /// and no candidate.
  factory CatalogueActivePointer.decode(String text) {
    final Object? raw = jsonDecode(text);
    if (raw is! Map<String, Object?> || raw['format'] != 'astr-catalogue-active') {
      throw const FormatException('not an active pointer');
    }
    final Object? version = raw['schema_version'];
    if (version == 1) {
      final Object? active = raw['active'];
      final Object? hash = raw['manifest_sha256'];
      final Object? at = raw['installed_at'];
      final Object? packs = raw['packs'];
      if (!isValidCatalogueReleaseId(active) || hash is! String || at is! String || packs is! List<Object?>) {
        throw const FormatException('bad pointer fields');
      }
      final CatalogueReleaseRef ref = CatalogueReleaseRef.fromJson(<String, Object?>{
        'release': active,
        'manifest_sha256': hash,
        'installed_at': at,
        'confirmed_at': at,
        'packs': packs,
      });
      return CatalogueActivePointer(activeRef: ref);
    }
    if (version != 2) throw const FormatException('unsupported pointer version');
    CatalogueReleaseRef? slot(String key) => raw[key] == null ? null : CatalogueReleaseRef.fromJson(raw[key]);
    final CatalogueReleaseRef? active = slot('active');
    final CatalogueReleaseRef? previous = slot('previous');
    final CatalogueReleaseRef? candidate = slot('candidate');
    final List<String> ids = <String>[
      if (active != null) active.id,
      if (previous != null) previous.id,
      if (candidate != null) candidate.id,
    ];
    if (ids.toSet().length != ids.length) throw const FormatException('a release holds two slots');
    if (active != null && active.confirmedAt == null) throw const FormatException('active release is unconfirmed');
    if (candidate != null && candidate.confirmedAt != null) throw const FormatException('candidate is confirmed');
    if (active == null && previous != null) throw const FormatException('previous without active');
    return CatalogueActivePointer(activeRef: active, previousRef: previous, candidateRef: candidate);
  }

  final CatalogueReleaseRef? activeRef;
  final CatalogueReleaseRef? previousRef;
  final CatalogueReleaseRef? candidateRef;

  String? get active => activeRef?.id;
  String? get previous => previousRef?.id;
  String? get candidate => candidateRef?.id;

  /// The active release's manifest hash, or null when nothing is active.
  String? get manifestSha256 => activeRef?.manifestSha256;
  DateTime? get installedAt => activeRef?.installedAt;
  List<String> get packs => activeRef?.packs ?? const <String>[];

  /// Every release id this pointer refers to.
  Set<String> get referencedIds => <String>{
        if (activeRef != null) activeRef!.id,
        if (previousRef != null) previousRef!.id,
        if (candidateRef != null) candidateRef!.id,
      };

  CatalogueActivePointer copyWith({
    CatalogueReleaseRef? activeRef,
    bool clearPrevious = false,
    CatalogueReleaseRef? previousRef,
    bool clearCandidate = false,
    CatalogueReleaseRef? candidateRef,
  }) =>
      CatalogueActivePointer(
        activeRef: activeRef ?? this.activeRef,
        previousRef: clearPrevious ? null : (previousRef ?? this.previousRef),
        candidateRef: clearCandidate ? null : (candidateRef ?? this.candidateRef),
      );

  String encode() => jsonEncode(<String, Object?>{
        'format': 'astr-catalogue-active',
        'schema_version': 2,
        'active': activeRef?.toJson(),
        'previous': previousRef?.toJson(),
        'candidate': candidateRef?.toJson(),
      });
}

/// What an install produced. The release is a candidate: the active release
/// keeps serving until the candidate's core opens (D-08).
final class CatalogueInstallResult {
  const CatalogueInstallResult(
      {required this.releaseId,
      required this.manifest,
      required this.releaseDirectory,
      required this.packs,
      this.confirmed = false});

  final String releaseId;
  final CatalogueManifest manifest;
  final Directory releaseDirectory;
  final List<String> packs;

  /// True when the candidate's core opened and it became the active release.
  final bool confirmed;
}

/// The persisted seams of an install and of the confirmation that follows it.
/// A hook sees each one after the work it names is on disk, so a process killed
/// inside the hook leaves exactly that state behind.
enum CatalogueInstallStage {
  /// A file's first bytes are flushed to its partial file; the file is unfinished.
  partialDownload,

  /// Every wanted file is fetched, length-checked and hash-checked in staging.
  stagingComplete,

  /// The staged tree opened as a release (schema, client, dependencies, hashes).
  stagingValidated,

  /// Staging was renamed to its immutable release directory; no pointer names it.
  releaseRenamed,

  /// The candidate pointer is written and flushed to a temporary file.
  pointerTempWritten,

  /// The pointer file was replaced: the release is now the candidate.
  pointerSwapped,

  /// The candidate's core opened and hashed; nothing is recorded yet.
  coreOpened,

  /// The confirming pointer is written to a temporary file.
  confirmTempWritten,

  /// The pointer file was replaced: the candidate is the active release and the
  /// former active release is the previous one. Nothing is deleted yet.
  confirmed,

  /// The previous release no longer appears in the pointer; its bytes remain.
  prunePointerCleared,

  /// Unreferenced release directories were deleted.
  pruned,

  /// A pack directory was renamed into the active release; the pointer's pack
  /// list does not name it yet.
  packPlaced,

  /// A pack directory was moved aside; the pointer still lists it and its bytes
  /// are not yet deleted.
  packTrashed,
}

/// How a rollback took effect.
enum CatalogueRollbackMode {
  /// The previous release still existed and the pointer switched back to it.
  switched,

  /// The previous release was gone; an older verified release was staged from
  /// the source and became active only after its core opened.
  staged,
}

final class CatalogueRollbackResult {
  const CatalogueRollbackResult(
      {required this.mode, required this.releaseId, required this.activated, this.droppedCandidateId});

  final CatalogueRollbackMode mode;

  /// The release the rollback targeted.
  final String releaseId;

  /// True when that release is now the active one.
  final bool activated;

  /// The staged but unconfirmed candidate this rollback un-recorded, if any, so a
  /// caller can tell the person that update was set aside (D-01).
  final String? droppedCandidateId;
}

/// Observation and fault seams for tests and the crash worker. Production
/// passes none.
final class CatalogueInstallHooks {
  const CatalogueInstallHooks({this.onStage, this.beforeWrite});

  /// Awaited at each [CatalogueInstallStage].
  final Future<void> Function(CatalogueInstallStage stage)? onStage;

  /// Awaited before each chunk is written to staging, with the bytes the file
  /// will hold after the write. A throw here stands in for a failing write.
  final Future<void> Function(String path, int bytesAfterWrite)? beforeWrite;
}

/// Opens a release directory the way a reader would and throws when it cannot
/// be trusted. The installer calls it on the staged tree and on a candidate.
typedef CatalogueReleaseValidator = Future<void> Function(
    Directory directory, String manifestSha256, DateTime installedAt);

/// What a confirmation attempt found.
enum CatalogueConfirmState { noCandidate, confirmed, failed }

final class CatalogueConfirmation {
  const CatalogueConfirmation(this.state, {this.releaseId, this.reason});

  final CatalogueConfirmState state;
  final String? releaseId;

  /// Why a candidate could not open, when [state] is [CatalogueConfirmState.failed].
  final String? reason;
}

/// What a recovery pass cleaned up. Nothing in it touches an active release.
final class CatalogueRecoveryReport {
  const CatalogueRecoveryReport({
    this.removedTemps = const <String>[],
    this.removedOrphans = const <String>[],
    this.removedStaging = const <String>[],
    this.clearedCandidate,
    this.repairedPacks = false,
    this.repairedPointer = false,
  });

  /// Leftover `active.json.*.tmp` files.
  final List<String> removedTemps;

  /// Release directories no pointer slot named and no reader pinned.
  final List<String> removedOrphans;

  /// Staging and trash directories deleted (too old, or moved-aside packs).
  final List<String> removedStaging;

  /// A candidate whose directory was missing and so was dropped from the pointer.
  final String? clearedCandidate;

  /// The pointer's pack list was rewritten to match the files on disk.
  final bool repairedPacks;

  /// An unreadable pointer was rebuilt from release directories that verified.
  /// Nothing is pruned in the same pass.
  final bool repairedPointer;

  bool get isEmpty =>
      removedTemps.isEmpty &&
      removedOrphans.isEmpty &&
      removedStaging.isEmpty &&
      clearedCandidate == null &&
      !repairedPacks &&
      !repairedPointer;

  Map<String, Object?> toJson() => <String, Object?>{
        'removed_temps': removedTemps,
        'removed_orphans': removedOrphans,
        'removed_staging': removedStaging,
        'cleared_candidate': clearedCandidate,
        'repaired_packs': repairedPacks,
        'repaired_pointer': repairedPointer,
      };
}

/// Receives the one digest a chunked SHA-256 conversion emits.
final class _DigestSink implements Sink<Digest> {
  late Digest digest;

  @override
  void add(Digest data) => digest = data;

  @override
  void close() {}
}

/// Installs a release into versioned app-support directories (D-06, D-08).
///
/// Layout under [root]: `catalogue/releases/<id>/` for installed releases,
/// `catalogue/staging/` for in-flight installs and `catalogue/active.json`
/// for the pointer. An install checks free space first, streams every file
/// through SHA-256 into a staging directory named for the exact manifest (so a
/// later attempt resumes only that candidate and reconciles each partial file
/// against its verified prefix), opens the staged tree as a release, renames it
/// into place and records it as the pointer's *candidate*. The active release
/// is never touched. [confirm] opens the candidate's core; only then does it
/// become active, the former active release becomes the previous one, and
/// pruning may delete the previous bytes. Every step is on one volume, so a
/// process killed at any seam leaves either the old pointer or the new one,
/// and [recover] finishes or discards what the kill left. It never downloads on
/// its own, never deletes a release it cannot prove unreferenced, and never
/// deletes a release a reader still pins.
///
/// One installer serialises its own operations. Two processes sharing a root
/// are not supported.
final class CatalogueInstaller {
  CatalogueInstaller({
    required this.root,
    DateTime Function()? clock,
    CatalogueDiskSpace? diskSpace,
    this.hooks = const CatalogueInstallHooks(),
    bool Function(String releaseId)? isPinned,
    this.validator,
    this.retainPrevious = false,
  })  : _clock = clock ?? DateTime.now,
        _diskSpace = diskSpace ?? const UnknownCatalogueDiskSpace(),
        _isPinned = isPinned ?? ((String _) => false);

  final Directory root;
  final CatalogueInstallHooks hooks;
  final CatalogueReleaseValidator? validator;

  /// Keep the previous release after confirmation (spec section 7). The default
  /// is D-08: delete it once the new core has opened.
  final bool retainPrevious;
  final DateTime Function() _clock;
  final CatalogueDiskSpace _diskSpace;
  final bool Function(String releaseId) _isPinned;

  /// Staging older than this is abandoned and deleted by [recover].
  static const Duration stagingMaxAge = Duration(days: 14);

  /// Bytes written between flushes of a partial file.
  static const int flushEveryBytes = 256 * 1024;

  Directory get _base => Directory('${root.path}/catalogue');
  Directory get releasesDirectory => Directory('${_base.path}/releases');
  Directory get stagingDirectory => Directory('${_base.path}/staging');
  File get pointerFile => File('${_base.path}/active.json');

  Future<void> _tail = Future<void>.value();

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

  /// The pointer, or null when nothing is installed. Throws [FormatException]
  /// when the file exists but cannot be read.
  CatalogueActivePointer? readPointer() {
    if (!pointerFile.existsSync()) return null;
    return CatalogueActivePointer.decode(pointerFile.readAsStringSync());
  }

  Directory releaseDirectory(String releaseId) => Directory('${releasesDirectory.path}/$releaseId');

  /// Pack ids whose files are all present, with the right lengths, in the
  /// installed release [releaseId]. Disk is the authority: the pointer's list
  /// is a record that [recover] reconciles.
  Set<String> installedPackIds(String releaseId) {
    final Directory directory = releaseDirectory(releaseId);
    final File manifestFile = File('${directory.path}/manifest.json');
    if (!manifestFile.existsSync()) return <String>{};
    try {
      final CatalogueManifest manifest = CatalogueManifest.decode(manifestFile.readAsBytesSync());
      return <String>{
        for (final CataloguePack pack in manifest.packs)
          if (manifest.filesOfPack(pack.packId).every((CatalogueInventoryEntry e) {
            final File file = File('${directory.path}/${e.path}');
            return file.existsSync() && file.lengthSync() == e.installedLength;
          }))
            pack.packId,
      };
    } on Object {
      return <String>{};
    }
  }

  /// Cleans what a killed or failed run left: temporary pointer files, release
  /// directories no pointer slot names, moved-aside packs, abandoned staging, a
  /// candidate whose directory is gone, and a pack list that disagrees with the
  /// disk. It never touches an active release, never deletes a pinned release,
  /// and deletes no release at all while the pointer is unreadable. An
  /// unreadable pointer is rebuilt when one or two release directories verify
  /// (the newest becomes active, the other the previous release); a pointer
  /// written by a newer build, or a disk where the choice is ambiguous, is left
  /// as it is. A rebuilt pointer prunes nothing in that same pass.
  Future<CatalogueRecoveryReport> recover() => _serial(_recover);

  /// Installs the release the source's `pointer.json` names as the pointer's
  /// candidate, plus the optional packs in [packIds]. When [packIds] is null the
  /// packs the active release holds are carried over where the new manifest
  /// still lists them and their dependencies are met; an explicit empty set
  /// installs none.
  Future<CatalogueInstallResult> install(CatalogueByteSource source, {Set<String>? packIds}) =>
      _serial(() => _install(source, packIds));

  /// Opens the candidate's core and, if it opens, makes it the active release
  /// (the former active becomes the previous one) and prunes. A candidate that
  /// cannot open stays a candidate and the active release keeps serving.
  Future<CatalogueConfirmation> confirm() => _serial(_confirm);

  /// Rolls back to an older release (spec section 7). While the previous
  /// release still exists on disk and opens, the pointer switches back to it.
  /// Otherwise, with a [source] that names an older release, that release is
  /// staged and verified like any install and becomes active only after its
  /// core opens. Either way the pointer never names a missing directory, and the
  /// release rolled away from is pruned once no reader pins it.
  Future<CatalogueRollbackResult> rollback({CatalogueByteSource? source}) => _serial(() => _rollback(source));

  /// Installs one optional pack into the active release from the source that
  /// published that exact release. Its dependencies come with it. The pack
  /// directory is staged, hash-checked and renamed into place whole, so a
  /// reader sees the pack complete or not at all.
  Future<CatalogueInstallResult> installPack(CatalogueByteSource source, String packId) =>
      _serial(() => _installPack(source, packId));

  /// Removes an installed pack's content. Identity metadata, the alias index and
  /// every saved reference stay; the pack's objects answer missing coverage.
  Future<void> removePack(String packId) => _serial(() => _removePack(packId));

  /// Deletes what pruning allows: the previous release unless [retainPrevious]
  /// or a reader pins it, and every release directory no slot names.
  Future<void> prune() => _serial(() async {
        await _prune();
      });

  // ---- recovery ----------------------------------------------------------

  Future<CatalogueRecoveryReport> _recover() async {
    if (!_base.existsSync()) return const CatalogueRecoveryReport();
    final List<String> temps = <String>[];
    final List<String> staging = <String>[];
    for (final FileSystemEntity entity in _base.listSync(followLinks: false)) {
      final String name = entity.path.split('/').last;
      if (entity is File && name.startsWith('active.json.') && name.endsWith('.tmp')) {
        entity.deleteSync();
        temps.add(name);
      }
    }
    if (stagingDirectory.existsSync()) {
      final DateTime cutoff = _clock().subtract(stagingMaxAge);
      for (final FileSystemEntity entity in stagingDirectory.listSync(followLinks: false)) {
        final String name = entity.path.split('/').last;
        if (entity is! Directory) continue;
        final File marker = File('${entity.path}/manifest.json');
        final DateTime touched = marker.existsSync() ? marker.lastModifiedSync() : entity.statSync().modified;
        // A pack's staging is spent once every pack directory has moved into its release.
        final bool spentPackStaging = name.contains('.pack-') && !_hasFiles(Directory('${entity.path}/packs'));
        if (name.startsWith('trash-') || spentPackStaging || touched.isBefore(cutoff)) {
          entity.deleteSync(recursive: true);
          staging.add(name);
        }
      }
    }
    CatalogueActivePointer? pointer;
    bool damaged = false;
    bool repairedPointer = false;
    try {
      pointer = readPointer();
    } on Object catch (error) {
      damaged = true;
      // A failed read of the file is not proof the file is damaged: leave it alone.
      if (error is! FileSystemException) {
        pointer = await _repairPointer();
        if (pointer != null) {
          damaged = false;
          repairedPointer = true;
        }
      }
    }
    String? clearedCandidate;
    bool repaired = false;
    if (pointer != null) {
      final CatalogueReleaseRef? candidate = pointer.candidateRef;
      if (candidate != null && !releaseDirectory(candidate.id).existsSync()) {
        pointer = pointer.copyWith(clearCandidate: true);
        await _writePointer(pointer);
        clearedCandidate = candidate.id;
      }
      final CatalogueReleaseRef? active = pointer.activeRef;
      if (active != null && releaseDirectory(active.id).existsSync()) {
        final List<String> onDisk = installedPackIds(active.id).toList()..sort();
        if (onDisk.join(',') != active.packs.join(',')) {
          pointer = pointer.copyWith(activeRef: active.copyWith(packs: onDisk));
          await _writePointer(pointer);
          repaired = true;
        }
      }
    }
    final List<String> orphans = damaged || repairedPointer ? <String>[] : await _prune();
    return CatalogueRecoveryReport(
      removedTemps: temps,
      removedOrphans: orphans,
      removedStaging: staging,
      clearedCandidate: clearedCandidate,
      repairedPacks: repaired,
      repairedPointer: repairedPointer,
    );
  }

  /// True when the pointer file is a well-formed pointer of a schema this build
  /// does not know: a newer build wrote it, so it is not damage and not ours to replace.
  bool _pointerIsFromNewerBuild() {
    try {
      final Object? raw = jsonDecode(pointerFile.readAsStringSync());
      if (raw is! Map<String, Object?> || raw['format'] != 'astr-catalogue-active') return false;
      final Object? version = raw['schema_version'];
      return version is int && version > 2;
    } on Object {
      return false;
    }
  }

  /// Release directories whose manifest decodes, names the directory's release
  /// and whose core files are whole and open as a release, newest first. Used
  /// only while the pointer is unreadable.
  Future<List<(CatalogueManifest, Uint8List)>> _verifiedReleases() async {
    final List<(CatalogueManifest, Uint8List)> verified = <(CatalogueManifest, Uint8List)>[];
    if (!releasesDirectory.existsSync()) return verified;
    for (final FileSystemEntity entity in releasesDirectory.listSync(followLinks: false)) {
      if (entity is! Directory) continue;
      final String name = entity.path.split('/').last;
      final File manifestFile = File('${entity.path}/manifest.json');
      try {
        if (!isValidCatalogueReleaseId(name) || !manifestFile.existsSync()) continue;
        final Uint8List bytes = manifestFile.readAsBytesSync();
        final CatalogueManifest manifest = CatalogueManifest.decode(bytes);
        if (manifest.releaseId != name) continue;
        final bool coreWhole = manifest.coreFiles.every((CatalogueInventoryEntry e) {
          final File file = File('${entity.path}/${e.path}');
          return file.existsSync() && file.lengthSync() == e.installedLength;
        });
        if (!coreWhole) continue;
        await validator?.call(entity, manifest.sha256, _clock().toUtc());
        verified.add((manifest, bytes));
      } on Object {
        continue;
      }
    }
    verified.sort(((CatalogueManifest, Uint8List) a, (CatalogueManifest, Uint8List) b) {
      final int byCreated = b.$1.createdAt.compareTo(a.$1.createdAt);
      return byCreated != 0 ? byCreated : b.$1.releaseId.compareTo(a.$1.releaseId);
    });
    return verified;
  }

  /// Rebuilds an unreadable pointer from the release directories that verify,
  /// or returns null and leaves the file as it is. Only one or two verified
  /// releases are adopted (active, then previous); more would be a guess about
  /// which one a staged candidate was, and a pointer a newer build wrote is
  /// never replaced.
  Future<CatalogueActivePointer?> _repairPointer() async {
    if (_pointerIsFromNewerBuild()) return null;
    final List<(CatalogueManifest, Uint8List)> verified = await _verifiedReleases();
    if (verified.isEmpty || verified.length > 2) return null;
    final DateTime now = _clock().toUtc();
    CatalogueReleaseRef refFor((CatalogueManifest, Uint8List) entry) => CatalogueReleaseRef(
          id: entry.$1.releaseId,
          manifestSha256: entry.$1.sha256,
          installedAt: now,
          confirmedAt: now,
          packs: (installedPackIds(entry.$1.releaseId).toList()..sort()),
        );
    final CatalogueActivePointer rebuilt = CatalogueActivePointer(
      activeRef: refFor(verified.first),
      previousRef: verified.length == 2 ? refFor(verified.last) : null,
    );
    await _writePointer(rebuilt);
    return rebuilt;
  }

  static bool _hasFiles(Directory directory) =>
      directory.existsSync() &&
      directory.listSync(recursive: true, followLinks: false).any((FileSystemEntity e) => e is File);

  // ---- prune -------------------------------------------------------------

  /// Returns the release directories it deleted.
  Future<List<String>> _prune() async {
    CatalogueActivePointer? pointer;
    try {
      pointer = readPointer();
    } on Object {
      return <String>[];
    }
    bool cleared = false;
    if (pointer != null &&
        !retainPrevious &&
        pointer.activeRef != null &&
        pointer.previousRef != null &&
        !_isPinned(pointer.previousRef!.id)) {
      pointer = pointer.copyWith(clearPrevious: true);
      await _writePointer(pointer);
      cleared = true;
      await _stage(CatalogueInstallStage.prunePointerCleared);
    }
    final Set<String> referenced = pointer?.referencedIds ?? <String>{};
    final List<String> deleted = <String>[];
    if (releasesDirectory.existsSync()) {
      for (final FileSystemEntity entity in releasesDirectory.listSync(followLinks: false)) {
        final String name = entity.path.split('/').last;
        if (referenced.contains(name) || _isPinned(name)) continue;
        entity.deleteSync(recursive: true);
        deleted.add(name);
      }
    }
    if (cleared || deleted.isNotEmpty) await _stage(CatalogueInstallStage.pruned);
    return deleted;
  }

  // ---- confirm -----------------------------------------------------------

  Future<CatalogueConfirmation> _confirm() async {
    final CatalogueActivePointer? pointer;
    try {
      pointer = readPointer();
    } on Object {
      return const CatalogueConfirmation(CatalogueConfirmState.noCandidate);
    }
    final CatalogueReleaseRef? candidate = pointer?.candidateRef;
    if (pointer == null || candidate == null) return const CatalogueConfirmation(CatalogueConfirmState.noCandidate);
    try {
      final Directory directory = releaseDirectory(candidate.id);
      if (!directory.existsSync()) throw const FileSystemException('the candidate directory is missing');
      await validator?.call(directory, candidate.manifestSha256, candidate.installedAt);
    } on Object catch (error) {
      return CatalogueConfirmation(CatalogueConfirmState.failed, releaseId: candidate.id, reason: '$error');
    }
    await _stage(CatalogueInstallStage.coreOpened);
    final CatalogueActivePointer next = CatalogueActivePointer(
      activeRef: candidate.copyWith(confirmedAt: _clock().toUtc()),
      previousRef: pointer.activeRef,
    );
    await _writePointer(next, tempStage: CatalogueInstallStage.confirmTempWritten, swapStage: CatalogueInstallStage.confirmed);
    await _prune();
    return CatalogueConfirmation(CatalogueConfirmState.confirmed, releaseId: candidate.id);
  }

  // ---- rollback and packs ------------------------------------------------

  Future<CatalogueRollbackResult> _rollback(CatalogueByteSource? source) async {
    await _recover();
    CatalogueActivePointer? pointer;
    try {
      pointer = readPointer();
    } on Object {
      pointer = null;
    }
    final CatalogueReleaseRef? previous = pointer?.previousRef;
    final String? waitingCandidate = pointer?.candidateRef?.id;
    String? previousProblem;
    if (pointer != null && pointer.activeRef != null && previous != null) {
      final Directory directory = releaseDirectory(previous.id);
      try {
        if (!directory.existsSync()) throw const FileSystemException('the previous release is gone');
        await validator?.call(directory, previous.manifestSha256, previous.installedAt);
        // Mode 1: switch back. The new pointer holds only the previous release, so a waiting
        // candidate is dropped on purpose: keeping it would let the next read re-activate the
        // release just rolled away from. The release rolled away from is pruned.
        await _writePointer(CatalogueActivePointer(activeRef: previous));
        await _prune();
        return CatalogueRollbackResult(
          mode: CatalogueRollbackMode.switched,
          releaseId: previous.id,
          activated: true,
          droppedCandidateId: waitingCandidate,
        );
      } on Object catch (error) {
        previousProblem = '$error';
      }
    }
    if (source == null) {
      if (previousProblem != null) {
        throw CatalogueInstallException(
            CatalogueInstallReason.stagingInvalid, 'the previous release does not open: $previousProblem');
      }
      throw const CatalogueInstallException(
          CatalogueInstallReason.noRollbackTarget, 'no previous release is kept and no source was given');
    }
    // Mode 2: release order is the manifest created_at (fixed UTC form, so text order is time
    // order). A release strictly later than the installed one is not a rollback. Checked before
    // anything is written or downloaded; equal times are allowed.
    final (String id, String createdAt)? installed = _activeCreatedAt(pointer);
    if (installed != null) {
      final (CatalogueManifest offered, _, _) = await _readBucketManifest(source);
      if (offered.createdAt.compareTo(installed.$2) > 0) {
        throw _notOlder(offered, installed);
      }
    }
    // Mode 2: stage the older release the source names, verified like any install,
    // and activate it only after its core opens. A previous copy that did not open
    // is replaced: it is dropped from the pointer first so its id can be installed again.
    if (previousProblem != null && pointer != null) {
      await _writePointer(pointer.copyWith(clearPrevious: true));
      await _prune();
    }
    final CatalogueInstallResult staged = await _install(source, null);
    // The source was read again by the install; if it moved on to a newer release in between,
    // the staged copy is discarded and the active release keeps serving.
    if (installed != null && staged.manifest.createdAt.compareTo(installed.$2) > 0) {
      CatalogueActivePointer? current;
      try {
        current = readPointer();
      } on Object {
        current = null;
      }
      if (current != null) await _writePointer(current.copyWith(clearCandidate: true));
      await _prune();
      throw _notOlder(staged.manifest, installed);
    }
    final CatalogueConfirmation confirmation = await _confirm();
    return CatalogueRollbackResult(
      mode: CatalogueRollbackMode.staged,
      releaseId: staged.releaseId,
      activated: confirmation.state == CatalogueConfirmState.confirmed,
      droppedCandidateId: waitingCandidate != null && waitingCandidate != staged.releaseId ? waitingCandidate : null,
    );
  }

  /// The active release's id and manifest created_at, or null when there is no
  /// active release or its manifest cannot be read: no order is known then, and a
  /// damaged release must never block the rollback that gets away from it.
  (String, String)? _activeCreatedAt(CatalogueActivePointer? pointer) {
    final CatalogueReleaseRef? active = pointer?.activeRef;
    if (active == null) return null;
    try {
      final CatalogueManifest manifest =
          CatalogueManifest.decode(File('${releaseDirectory(active.id).path}/manifest.json').readAsBytesSync());
      return (active.id, manifest.createdAt);
    } on Object {
      return null;
    }
  }

  CatalogueInstallException _notOlder(CatalogueManifest offered, (String, String) installed) =>
      CatalogueInstallException(
        CatalogueInstallReason.rollbackNotOlder,
        '${offered.releaseId} (created ${offered.createdAt}) is newer than the installed '
        '${installed.$1} (created ${installed.$2})',
      );

  Future<CatalogueInstallResult> _installPack(CatalogueByteSource source, String packId) async {
    await _recover();
    CatalogueActivePointer? pointer;
    try {
      pointer = readPointer();
    } on Object {
      pointer = null;
    }
    final CatalogueReleaseRef? active = pointer?.activeRef;
    if (pointer == null || active == null) {
      throw const CatalogueInstallException(CatalogueInstallReason.noActiveRelease, 'no release is installed');
    }
    final (CatalogueManifest manifest, Uint8List manifestBytes, String manifestPath) = await _readBucketManifest(source);
    // A pack is built for exactly one release; this source must be the one that published it.
    if (manifest.sha256 != active.manifestSha256 || manifest.releaseId != active.id) {
      throw CatalogueInstallException(CatalogueInstallReason.releaseMismatch,
          'the source names ${manifest.releaseId}, the installed release is ${active.id}');
    }
    if (manifest.packById(packId) == null) throw CatalogueInstallException(CatalogueInstallReason.unknownPack, packId);
    final Set<String> installedNow = installedPackIds(active.id);
    if (installedNow.contains(packId)) {
      throw CatalogueInstallException(CatalogueInstallReason.releaseConflict, 'pack $packId is already installed');
    }
    // The pack and any pack it needs that is not installed yet.
    final Set<String> need = <String>{};
    void collect(String id) {
      if (installedNow.contains(id) || !need.add(id)) return;
      for (final String dependency in manifest.packById(id)!.requires) {
        if (dependency != 'core') collect(dependency);
      }
    }

    collect(packId);
    final List<String> needSorted = need.toList()..sort();
    // Placed dependencies first: a kill part-way leaves only packs whose own dependencies are present.
    final List<String> placementOrder = <String>[];
    void place(String id) {
      if (!need.contains(id) || placementOrder.contains(id)) return;
      for (final String dependency in manifest.packById(id)!.requires) {
        if (dependency != 'core') place(dependency);
      }
      placementOrder.add(id);
    }

    needSorted.forEach(place);
    final List<CatalogueInventoryEntry> wanted = <CatalogueInventoryEntry>[
      for (final String id in needSorted) ...manifest.filesOfPack(id),
    ];
    final String baseDir = manifestPath.substring(0, manifestPath.lastIndexOf('/'));
    final String stagingName = '${manifest.releaseId}.${manifest.sha256.substring(0, 12)}.'
        'pack-${sha256Hex(utf8.encode(needSorted.join(','))).substring(0, 6)}';
    final Directory staging = Directory('${stagingDirectory.path}/$stagingName');
    _base.createSync(recursive: true);
    stagingDirectory.createSync(recursive: true);
    for (final FileSystemEntity other in stagingDirectory.listSync(followLinks: false)) {
      if (other.path != staging.path) other.deleteSync(recursive: true);
    }
    final int totalBytes = wanted.fold<int>(0, (int sum, CatalogueInventoryEntry e) => sum + e.length);
    await _checkSpace(totalBytes - (staging.existsSync() ? _stagedBytes(staging, wanted) : 0));
    final File marker = File('${staging.path}/manifest.json');
    if (staging.existsSync() && marker.existsSync()) {
      marker.setLastModifiedSync(_clock());
    } else {
      staging.createSync(recursive: true);
      await marker.writeAsBytes(manifestBytes, flush: true);
    }
    try {
      for (final CatalogueInventoryEntry entry in wanted) {
        await _fetch(source, '$baseDir/${entry.path}', entry, staging);
      }
      await _stage(CatalogueInstallStage.stagingComplete);
    } on CatalogueInstallException catch (e) {
      if (e.reason != CatalogueInstallReason.lowDisk &&
          e.reason != CatalogueInstallReason.sourceFailed &&
          e.reason != CatalogueInstallReason.storageFailed &&
          staging.existsSync()) {
        staging.deleteSync(recursive: true);
      }
      rethrow;
    }

    // Each pack directory moves in whole: a reader sees a pack complete or not at all.
    final Directory releasePacks = Directory('${releaseDirectory(active.id).path}/packs')..createSync(recursive: true);
    final List<String> placed = <String>[];
    try {
      for (final String id in placementOrder) {
        try {
          // A directory here is a damaged copy (its files failed the pack check): move it aside, never merge into it.
          final Directory damaged = Directory('${releasePacks.path}/$id');
          if (damaged.existsSync()) damaged.renameSync('${stagingDirectory.path}/trash-$id-${_nonce()}');
          Directory('${staging.path}/packs/$id').renameSync('${releasePacks.path}/$id');
        } on FileSystemException catch (e) {
          throw CatalogueInstallException(CatalogueInstallReason.storageFailed, 'could not place pack $id: ${e.message}');
        }
        placed.add(id);
        if (placed.length == 1) await _stage(CatalogueInstallStage.packPlaced);
      }
      try {
        await validator?.call(releaseDirectory(active.id), active.manifestSha256, active.installedAt);
      } on Object catch (error) {
        throw CatalogueInstallException(CatalogueInstallReason.stagingInvalid, '$error');
      }
    } on Object {
      // A pack that does not open as part of its release is moved aside, never left half-wired.
      for (final String id in placed) {
        final Directory dir = Directory('${releasePacks.path}/$id');
        if (dir.existsSync()) dir.renameSync('${stagingDirectory.path}/trash-$id-${_nonce()}');
      }
      rethrow;
    }
    final List<String> packs = installedPackIds(active.id).toList()..sort();
    await _writePointer(pointer.copyWith(activeRef: active.copyWith(packs: packs)));
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    return CatalogueInstallResult(
      releaseId: active.id,
      manifest: manifest,
      releaseDirectory: releaseDirectory(active.id),
      packs: packs,
      confirmed: true,
    );
  }

  Future<void> _removePack(String packId) async {
    await _recover();
    CatalogueActivePointer? pointer;
    try {
      pointer = readPointer();
    } on Object {
      pointer = null;
    }
    final CatalogueReleaseRef? active = pointer?.activeRef;
    if (pointer == null || active == null) {
      throw const CatalogueInstallException(CatalogueInstallReason.noActiveRelease, 'no release is installed');
    }
    final Set<String> installedNow = installedPackIds(active.id);
    if (!installedNow.contains(packId)) throw CatalogueInstallException(CatalogueInstallReason.unknownPack, packId);
    final CatalogueManifest manifest =
        CatalogueManifest.decode(File('${releaseDirectory(active.id).path}/manifest.json').readAsBytesSync());
    for (final String other in installedNow) {
      if (other != packId && manifest.packById(other)!.requires.contains(packId)) {
        throw CatalogueInstallException(CatalogueInstallReason.packRequired, '$other needs $packId');
      }
    }
    // Files cannot change under a reader that holds this release.
    if (_isPinned(active.id)) {
      throw CatalogueInstallException(CatalogueInstallReason.readersActive, '${active.id} is being read');
    }
    stagingDirectory.createSync(recursive: true);
    final Directory trash = Directory('${stagingDirectory.path}/trash-$packId-${_nonce()}');
    try {
      Directory('${releaseDirectory(active.id).path}/packs/$packId').renameSync(trash.path);
    } on FileSystemException catch (e) {
      throw CatalogueInstallException(CatalogueInstallReason.storageFailed, 'could not remove pack $packId: ${e.message}');
    }
    await _stage(CatalogueInstallStage.packTrashed);
    final List<String> packs = <String>[...installedNow]..remove(packId);
    await _writePointer(pointer.copyWith(activeRef: active.copyWith(packs: packs..sort())));
    if (trash.existsSync()) trash.deleteSync(recursive: true);
  }

  // ---- install -----------------------------------------------------------

  Future<CatalogueInstallResult> _install(CatalogueByteSource source, Set<String>? packIds) async {
    await _recover();
    final (CatalogueManifest manifest, Uint8List manifestBytes, String manifestPath) =
        await _readBucketManifest(source);
    CatalogueActivePointer? before;
    bool pointerLost = false;
    try {
      before = readPointer();
    } on Object catch (error) {
      // Recovery could not rebuild the pointer. Writing a fresh one and pruning
      // would delete whatever the old one named, so refuse unless nothing on
      // disk is a usable release and the file is not a newer build's.
      if (error is FileSystemException || _pointerIsFromNewerBuild() || (await _verifiedReleases()).isNotEmpty) {
        throw const CatalogueInstallException(CatalogueInstallReason.storageFailed,
            'the active pointer is unreadable; it is not replaced while an installed release may depend on it');
      }
      pointerLost = true;
      before = null;
    }
    final Set<String> chosen = packIds ?? _carriedPacks(manifest, before);
    final List<CatalogueInventoryEntry> wanted = _filesFor(manifest, chosen);
    final List<String> chosenSorted = chosen.toList()..sort();

    // The same exact candidate is already staged and recorded: nothing to redo.
    final CatalogueReleaseRef? waiting = before?.candidateRef;
    if (waiting != null && waiting.id == manifest.releaseId && waiting.manifestSha256 == manifest.sha256) {
      return CatalogueInstallResult(
        releaseId: manifest.releaseId,
        manifest: manifest,
        releaseDirectory: releaseDirectory(manifest.releaseId),
        packs: waiting.packs,
      );
    }
    final Directory target = releaseDirectory(manifest.releaseId);
    // With the pointer lost and no verified release, a directory under this id is damaged
    // leftovers no pointer names; it would block the same release forever.
    if (pointerLost && target.existsSync()) target.deleteSync(recursive: true);
    if (target.existsSync() || (before?.referencedIds.contains(manifest.releaseId) ?? false)) {
      throw CatalogueInstallException(
          CatalogueInstallReason.releaseConflict, '${manifest.releaseId} is already installed');
    }
    final String baseDir = manifestPath.substring(0, manifestPath.lastIndexOf('/'));

    // Staging is named for the exact manifest and pack choice: a later attempt
    // resumes only the same candidate. Any other staging directory is abandoned.
    final String stagingName = '${manifest.releaseId}.${manifest.sha256.substring(0, 12)}.'
        '${sha256Hex(utf8.encode(chosenSorted.join(','))).substring(0, 6)}';
    final Directory staging = Directory('${stagingDirectory.path}/$stagingName');
    _base.createSync(recursive: true);
    stagingDirectory.createSync(recursive: true);
    releasesDirectory.createSync(recursive: true);
    for (final FileSystemEntity other in stagingDirectory.listSync(followLinks: false)) {
      if (other.path != staging.path) other.deleteSync(recursive: true);
    }
    final File stagedManifest = File('${staging.path}/manifest.json');
    if (staging.existsSync() &&
        !(stagedManifest.existsSync() && sha256Hex(stagedManifest.readAsBytesSync()) == manifest.sha256)) {
      staging.deleteSync(recursive: true);
    }
    final int totalBytes = wanted.fold<int>(0, (int sum, CatalogueInventoryEntry e) => sum + e.length);
    final int alreadyStaged = staging.existsSync() ? _stagedBytes(staging, wanted) : 0;
    await _checkSpace(totalBytes - alreadyStaged);

    if (staging.existsSync()) {
      stagedManifest.setLastModifiedSync(_clock());
    } else {
      staging.createSync();
      final RandomAccessFile out = await stagedManifest.open(mode: FileMode.write);
      try {
        await out.writeFrom(manifestBytes);
        await out.flush();
      } finally {
        await out.close();
      }
    }
    try {
      for (final CatalogueInventoryEntry entry in wanted) {
        await _fetch(source, '$baseDir/${entry.path}', entry, staging);
      }
      await _stage(CatalogueInstallStage.stagingComplete);
      try {
        await validator?.call(staging, manifest.sha256, _clock().toUtc());
      } on Object catch (error) {
        throw CatalogueInstallException(CatalogueInstallReason.stagingInvalid, '$error');
      }
      await _stage(CatalogueInstallStage.stagingValidated);
    } on CatalogueInstallException catch (e) {
      // A source or disk that failed leaves the verified prefix to resume from.
      // Bytes that failed their hash, length or validation are not worth resuming.
      if (e.reason != CatalogueInstallReason.lowDisk &&
          e.reason != CatalogueInstallReason.sourceFailed &&
          e.reason != CatalogueInstallReason.storageFailed &&
          staging.existsSync()) {
        staging.deleteSync(recursive: true);
      }
      rethrow;
    }
    try {
      staging.renameSync(target.path);
    } on FileSystemException catch (e) {
      throw CatalogueInstallException(CatalogueInstallReason.storageFailed, 'could not place the release: ${e.message}');
    }
    await _stage(CatalogueInstallStage.releaseRenamed);

    final CatalogueReleaseRef candidate = CatalogueReleaseRef(
      id: manifest.releaseId,
      manifestSha256: manifest.sha256,
      installedAt: _clock().toUtc(),
      packs: List<String>.unmodifiable(chosenSorted),
    );
    final CatalogueActivePointer next = CatalogueActivePointer(
      activeRef: before?.activeRef,
      previousRef: before?.previousRef,
      candidateRef: candidate,
    );
    await _writePointer(next,
        tempStage: CatalogueInstallStage.pointerTempWritten, swapStage: CatalogueInstallStage.pointerSwapped);
    // A candidate this one replaced is now unreferenced.
    await _prune();
    return CatalogueInstallResult(
      releaseId: manifest.releaseId,
      manifest: manifest,
      releaseDirectory: target,
      packs: candidate.packs,
    );
  }

  /// Reads the bucket pointer and the manifest it names, and checks the
  /// manifest against the pointer's hash and the client's rules.
  Future<(CatalogueManifest, Uint8List, String)> _readBucketManifest(CatalogueByteSource source) async {
    final Uint8List pointerBytes = await _readAll(source, 'pointer.json', CatalogueReleaseLimits.manifestMaxBytes);
    final String manifestPath;
    final String expectedHash;
    try {
      final Object? pointer = jsonDecode(utf8.decode(pointerBytes));
      if (pointer is! Map<String, Object?> || pointer['format'] != 'astr-catalogue-pointer') {
        throw const FormatException('format');
      }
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
    return (manifest, manifestBytes, manifestPath);
  }

  Set<String> _carriedPacks(CatalogueManifest manifest, CatalogueActivePointer? before) {
    final CatalogueReleaseRef? active = before?.activeRef;
    if (active == null) return <String>{};
    final Set<String> carried = <String>{
      for (final String id in installedPackIds(active.id))
        if (manifest.packById(id) != null) id,
    };
    bool changed = true;
    while (changed) {
      changed = false;
      for (final String id in carried.toList()) {
        if (manifest.packById(id)!.requires.any((String need) => need != 'core' && !carried.contains(need))) {
          carried.remove(id);
          changed = true;
        }
      }
    }
    return carried;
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

  /// Bytes already on disk for [wanted], whether finished or partial.
  int _stagedBytes(Directory staging, List<CatalogueInventoryEntry> wanted) {
    int sum = 0;
    for (final CatalogueInventoryEntry entry in wanted) {
      final File done = File('${staging.path}/${entry.path}');
      final File part = File('${done.path}.part');
      final int have = done.existsSync() ? done.lengthSync() : (part.existsSync() ? part.lengthSync() : 0);
      sum += have > entry.length ? 0 : have;
    }
    return sum;
  }

  Future<void> _checkSpace(int remainingBytes) async {
    final int need = CatalogueSpaceBudget.required(remainingBytes < 0 ? 0 : remainingBytes);
    final CatalogueFreeSpace space = await _diskSpace.freeBytes(_base);
    switch (space) {
      case CatalogueFreeSpaceUnknown(:final String reason):
        throw CatalogueInstallException(CatalogueInstallReason.spaceUnknown, reason);
      case CatalogueFreeSpaceKnown(:final int bytes):
        if (bytes < need) {
          throw CatalogueInstallException(CatalogueInstallReason.lowDisk, 'needs $need bytes free, found $bytes');
        }
    }
  }

  Future<void> _stage(CatalogueInstallStage stage) async {
    await hooks.onStage?.call(stage);
  }

  Future<bool> _fileMatches(File file, CatalogueInventoryEntry entry) async {
    if (file.lengthSync() != entry.length) return false;
    final _DigestSink digestOut = _DigestSink();
    final ByteConversionSink hasher = sha256.startChunkedConversion(digestOut);
    await for (final List<int> chunk in file.openRead()) {
      hasher.add(chunk);
    }
    hasher.close();
    return digestOut.digest.toString() == entry.sha256;
  }

  /// Fetches one file into staging. A finished file is reverified and kept; a
  /// partial file is reconciled by hashing its prefix locally and asking the
  /// source only for the bytes after it; a partial file longer than the
  /// declared length is discarded.
  Future<void> _fetch(
      CatalogueByteSource source, String sourcePath, CatalogueInventoryEntry entry, Directory staging) async {
    final File finished = File('${staging.path}/${entry.path}');
    final File part = File('${finished.path}.part');
    if (finished.existsSync()) {
      if (await _fileMatches(finished, entry)) return;
      finished.deleteSync();
    }
    finished.parent.createSync(recursive: true);
    int count = 0;
    final _DigestSink digestOut = _DigestSink();
    final ByteConversionSink hasher = sha256.startChunkedConversion(digestOut);
    if (part.existsSync()) {
      if (part.lengthSync() > entry.length) {
        part.deleteSync();
      } else {
        await for (final List<int> chunk in part.openRead()) {
          hasher.add(chunk);
          count += chunk.length;
        }
      }
    }
    RandomAccessFile? out;
    try {
      out = await part.open(mode: FileMode.append);
      bool announced = false;
      int sinceFlush = 0;
      if (count < entry.length) {
        await for (final List<int> chunk in source.open(sourcePath, offset: count)) {
          // Stop at the declared length: a longer stream is refused before it can fill the disk.
          if (count + chunk.length > entry.length) {
            throw CatalogueInstallException(CatalogueInstallReason.lengthMismatch, entry.path);
          }
          await hooks.beforeWrite?.call(entry.path, count + chunk.length);
          hasher.add(chunk);
          await out.writeFrom(chunk);
          count += chunk.length;
          sinceFlush += chunk.length;
          if (!announced || sinceFlush >= flushEveryBytes) {
            await out.flush();
            sinceFlush = 0;
            if (!announced) {
              announced = true;
              if (count < entry.length) await _stage(CatalogueInstallStage.partialDownload);
            }
          }
        }
      }
      hasher.close();
      await out.flush();
    } on FileSystemException catch (e) {
      if (_isOutOfSpace(e)) throw CatalogueInstallException(CatalogueInstallReason.lowDisk, 'the volume filled while writing ${entry.path}');
      throw CatalogueInstallException(CatalogueInstallReason.storageFailed, '${entry.path}: ${e.message}');
    } finally {
      await out?.close();
    }
    if (count != entry.length) throw CatalogueInstallException(CatalogueInstallReason.lengthMismatch, entry.path);
    if (digestOut.digest.toString() != entry.sha256) {
      throw CatalogueInstallException(CatalogueInstallReason.hashMismatch, entry.path);
    }
    part.renameSync(finished.path);
  }

  static bool _isOutOfSpace(FileSystemException e) {
    final int? code = e.osError?.errorCode;
    return code == 28 || code == 112 || (e.osError?.message.toLowerCase().contains('no space left') ?? false);
  }

  Future<void> _writePointer(CatalogueActivePointer pointer,
      {CatalogueInstallStage? tempStage, CatalogueInstallStage? swapStage}) async {
    _base.createSync(recursive: true);
    final File temp = File('${_base.path}/active.json.${_nonce()}.tmp');
    try {
      final RandomAccessFile out = await temp.open(mode: FileMode.write);
      try {
        await out.writeString(pointer.encode());
        await out.flush();
      } finally {
        await out.close();
      }
      if (tempStage != null) await _stage(tempStage);
      temp.renameSync(pointerFile.path);
    } on FileSystemException catch (e) {
      if (temp.existsSync()) temp.deleteSync();
      throw CatalogueInstallException(
          _isOutOfSpace(e) ? CatalogueInstallReason.lowDisk : CatalogueInstallReason.storageFailed,
          'could not write the pointer: ${e.message}');
    }
    if (swapStage != null) await _stage(swapStage);
  }

  static final Random _random = Random.secure();

  static String _nonce() => _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0');

  Future<Uint8List> _readAll(CatalogueByteSource source, String path, int cap) async {
    final BytesBuilder builder = BytesBuilder(copy: false);
    await for (final List<int> chunk in source.open(path)) {
      builder.add(chunk);
      if (builder.length > cap) {
        throw CatalogueInstallException(CatalogueInstallReason.sourceFailed, '$path is larger than $cap bytes');
      }
    }
    return builder.takeBytes();
  }
}
