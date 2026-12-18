// A host Dart process that runs the production install transaction against a
// real storage root and stops at a named persisted seam so its parent can kill
// it with SIGKILL (Phase 15 plan 05, D-07). It is not a test: `flutter test`
// does not collect it, and the parent in catalogue_release_test.dart starts it
// with `dart <this file> <mode> --root R --bucket B [--stop SEAM] [...]`.
//
// Output protocol, one line each on stdout:
//   PID <n>            the VM's own process id, so the parent kills the right process
//   SEAM <stage>       every persisted seam reached, in order
//   HELD <stage>       the requested seam was reached; the process now waits to be killed
//   BEFORE <json>      `reopen`: the raw files before anything is repaired
//   AFTER <json>       `reopen` and `finish`: status, files and reads after recovery
//   DONE               the run finished without being stopped
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_disk_space.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_release_reader.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';

const String _kSiriusId = '1GMVV6V4PFJQB';
const String _kPackObjectId = '1FXTPACK00001';

/// Re-chunks a directory source into small pieces so a file is written in many
/// flushed steps and a seam can fall inside a partial file.
final class _ChunkedSource implements CatalogueByteSource {
  const _ChunkedSource(this.inner, this.chunk);

  final CatalogueByteSource inner;
  final int chunk;

  @override
  Stream<List<int>> open(String path, {int offset = 0}) async* {
    await for (final List<int> data in inner.open(path, offset: offset)) {
      for (int i = 0; i < data.length; i += chunk) {
        yield data.sublist(i, min(i + chunk, data.length));
      }
    }
  }
}

void _say(String line) {
  stdout.writeln(line);
}

Map<String, String> _options(List<String> args) {
  final Map<String, String> options = <String, String>{};
  for (int i = 1; i < args.length; i += 2) {
    options[args[i].replaceFirst('--', '')] = args[i + 1];
  }
  return options;
}

List<String> _names(Directory directory) => directory.existsSync()
    ? (directory.listSync(followLinks: false).map((FileSystemEntity e) => e.path.split('/').last).toList()..sort())
    : <String>[];

Future<Map<String, Object?>> _files(Directory root) async {
  final File pointer = File('${root.path}/catalogue/active.json');
  return <String, Object?>{
    'pointer': pointer.existsSync() ? jsonDecode(pointer.readAsStringSync()) : null,
    'releases': _names(Directory('${root.path}/catalogue/releases')),
    'staging': _names(Directory('${root.path}/catalogue/staging')),
    'temps': <String>[
      for (final String name in _names(Directory('${root.path}/catalogue')))
        if (name.startsWith('active.json.')) name,
    ],
  };
}

/// Reads two objects through the installed read path and reports what served them.
Future<Map<String, Object?>> _reads(InstalledCatalogue installed) async {
  final Map<String, Object?> reads = <String, Object?>{};
  for (final String id in <String>[_kSiriusId, _kPackObjectId]) {
    final DataEnvelope<CelestialObject>? envelope = await installed.objectData(ObjectId.parse(id));
    reads[id] = envelope == null
        ? null
        : <String, Object?>{
            'availability': envelope.availability.name,
            'release': envelope.provenance?.release,
            'name': envelope.payload?.name,
          };
  }
  return reads;
}

Future<void> main(List<String> args) async {
  final String mode = args.first;
  final Map<String, String> options = _options(args);
  final Directory root = Directory(options['root']!);
  final String? stop = options['stop'];
  _say('PID $pid');

  final CatalogueInstallHooks hooks = CatalogueInstallHooks(onStage: (CatalogueInstallStage stage) async {
    _say('SEAM ${stage.name}');
    await stdout.flush();
    if (stage.name == stop) {
      _say('HELD ${stage.name}');
      await stdout.flush();
      // Waits here, alive, until the parent kills this process.
      await Future<void>.delayed(const Duration(hours: 1));
    }
  });
  InstalledCatalogue open({bool withHooks = true}) => InstalledCatalogue(
        rootResolver: () async => root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        hooks: withHooks ? hooks : const CatalogueInstallHooks(),
        retainPrevious: options['retain'] == 'true',
      );
  CatalogueByteSource source() => _ChunkedSource(DirectoryCatalogueSource(Directory(options['bucket']!)), 32);
  final Set<String>? packs = options['packs'] == null
      ? null
      : <String>{for (final String p in options['packs']!.split(',')) if (p.isNotEmpty) p};

  switch (mode) {
    case 'install':
    case 'finish':
      final InstalledCatalogue installed = open();
      try {
        await installed.install(source(), packIds: packs);
      } on CatalogueInstallException catch (e) {
        // A finishing run after the install already took effect has nothing left to do.
        if (mode != 'finish' || e.reason != CatalogueInstallReason.releaseConflict) rethrow;
        _say('NOTE already installed');
      }
      if (mode == 'finish') {
        final CatalogueStatus status = await installed.status();
        _say('AFTER ${jsonEncode(<String, Object?>{'status': status.toJson(), 'files': await _files(root), 'reads': await _reads(installed)})}');
      }
    case 'reopen':
      // A new process looking at what the killed one left. First the raw files,
      // and whether the previously active release still opens by itself.
      final Map<String, Object?> before = await _files(root);
      bool priorReadable = false;
      final Object? pointer = before['pointer'];
      if (pointer is Map<String, Object?> && pointer['schema_version'] == 2 && pointer['active'] != null) {
        final CatalogueReleaseRef active = CatalogueReleaseRef.fromJson(pointer['active']);
        try {
          await CatalogueReleaseReader.open(
            Directory('${root.path}/catalogue/releases/${active.id}'),
            expectedManifestSha256: active.manifestSha256,
            installedAt: active.installedAt,
          );
          priorReadable = true;
        } on Object {
          priorReadable = false;
        }
      }
      _say('BEFORE ${jsonEncode(<String, Object?>{...before, 'prior_readable': priorReadable})}');
      final InstalledCatalogue installed = open(withHooks: false);
      final CatalogueStatus status = await installed.status();
      _say('AFTER ${jsonEncode(<String, Object?>{'status': status.toJson(), 'files': await _files(root), 'reads': await _reads(installed)})}');
    case 'install-pack':
      await open().installPack(source(), options['pack']!);
    case 'remove-pack':
      await open().removePack(options['pack']!);
    case 'rollback':
      await open().rollback(source: options['bucket'] == null ? null : source());
    default:
      stderr.writeln('unknown mode $mode');
      exit(64);
  }
  _say('DONE');
  await stdout.flush();
  exit(0);
}
