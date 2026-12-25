// A real release built by scripts/catalogue_release.py, published to a local fake
// bucket, installed through the production providers into a temporary application
// support root, and read back through the production repository and lookup
// providers (Phase 15, CAT-05, D-03 and D-06). The only overrides are the
// temporary storage root and the local byte source.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_disk_space.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_release_reader.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssObjectId;
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const String kSiriusId = '1GMVV6V4PFJQB';
const String kPackObjectId = '1FXTPACK00001';
const String kPackId = 'fixture-pack-1';

ProcessResult _python(List<String> args) =>
    Process.runSync('python3', <String>['scripts/catalogue_release.py', ...args]);

/// One Python-built, locally published fixture release and a temporary storage root.
final class _World {
  _World._(this.temp, this.bucket, this.root, this.summary);

  final Directory temp;
  final Directory bucket;
  final Directory root;
  final Map<String, Object?> summary;

  static _World create({String releaseId = 'fixture-2026-12-18.1', String? createdAt}) {
    final Directory temp = Directory.systemTemp.createTempSync('astr_catalogue_release_');
    final Directory release = Directory('${temp.path}/release-$releaseId');
    final ProcessResult built = _python(<String>[
      'build-fixture',
      '--out',
      release.path,
      '--release-id',
      releaseId,
      if (createdAt != null) ...<String>['--created-at', createdAt],
    ]);
    expect(built.exitCode, 0, reason: '${built.stderr}');
    final Directory bucket = Directory('${temp.path}/bucket');
    final ProcessResult published = _python(<String>[
      'publish-local',
      '--release',
      release.path,
      '--bucket',
      bucket.path,
      '--create-fake-bucket',
    ]);
    expect(published.exitCode, 0, reason: '${published.stderr}');
    final Directory root = Directory('${temp.path}/support')..createSync();
    return _World._(temp, bucket, root, jsonDecode(built.stdout as String) as Map<String, Object?>);
  }

  String get releaseId => summary['release_id']! as String;

  CatalogueByteSource get source => DirectoryCatalogueSource(bucket);

  ProviderContainer container({CatalogueDiskSpace? diskSpace, InstalledCatalogue? installed}) {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        catalogueRootResolverProvider.overrideWithValue(() async => root),
        // The host has no native free-space reader; a roomy volume stands in for it.
        catalogueDiskSpaceProvider.overrideWithValue(diskSpace ?? const FixedCatalogueDiskSpace(1 << 40)),
        if (installed != null) installedCatalogueProvider.overrideWithValue(installed),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  File get activePointer => File('${root.path}/catalogue/active.json');
  Directory get installedRelease => Directory('${root.path}/catalogue/releases/$releaseId');

  void dispose() => temp.deleteSync(recursive: true);
}


/// Re-chunks a source into small pieces so a file arrives in many writes, and
/// can fail part-way through one download. Records every (path, offset) opened.
final class _ChunkedSource implements CatalogueByteSource {
  _ChunkedSource(this.inner, {this.chunk = 16});

  final CatalogueByteSource inner;
  final int chunk;
  final List<(String, int)> opened = <(String, int)>[];

  /// Throw after this many chunks of the next download of a path ending [failPathEnd].
  int? failAfterChunks;
  String? failPathEnd;

  /// Append this many extra bytes to the file whose path ends [padPathEnd].
  int padBytes = 0;
  String? padPathEnd;

  @override
  Stream<List<int>> open(String path, {int offset = 0}) async* {
    opened.add((path, offset));
    int served = 0;
    await for (final List<int> data in inner.open(path, offset: offset)) {
      for (int i = 0; i < data.length; i += chunk) {
        if (failAfterChunks != null && path.endsWith(failPathEnd!) && served >= failAfterChunks!) {
          failAfterChunks = null;
          throw const SocketException('connection reset');
        }
        yield data.sublist(i, min(i + chunk, data.length));
        served++;
      }
    }
    if (padBytes > 0 && padPathEnd != null && path.endsWith(padPathEnd!)) {
      yield List<int>.filled(padBytes, 0x41);
    }
  }
}

/// Serves [first] until the second open of `pointer.json`, then [later]: a bucket
/// whose release moves on between the installer's two reads of it.
final class _MovingSource implements CatalogueByteSource {
  _MovingSource(this.first, this.later);

  final CatalogueByteSource first;
  final CatalogueByteSource later;
  int pointerReads = 0;
  late CatalogueByteSource _current = first;

  @override
  Stream<List<int>> open(String path, {int offset = 0}) {
    if (path == 'pointer.json') {
      pointerReads++;
      _current = pointerReads >= 2 ? later : first;
    }
    return _current.open(path, offset: offset);
  }
}

/// A write that fails because the volume is full.
FileSystemException _diskFull(String path) =>
    FileSystemException('write failed', path, const OSError('No space left on device', 28));

String _pointerText(_World world) => world.activePointer.readAsStringSync();

CatalogueActivePointer _pointer(_World world) => CatalogueActivePointer.decode(_pointerText(world));

List<String> _releaseNames(_World world) => Directory('${world.root.path}/catalogue/releases')
    .listSync()
    .map((FileSystemEntity e) => e.path.split('/').last)
    .toList()
  ..sort();

List<String> _stagingNames(_World world) => Directory('${world.root.path}/catalogue/staging')
    .listSync()
    .map((FileSystemEntity e) => e.path.split('/').last)
    .toList()
  ..sort();

/// The bytes the largest declared file of [world] holds, and its path.
String _largestFile(_World world) {
  final List<Object?> inventory = world.summary['inventory']! as List<Object?>;
  Map<String, Object?> best = inventory.first! as Map<String, Object?>;
  for (final Object? raw in inventory) {
    final Map<String, Object?> entry = raw! as Map<String, Object?>;
    if ((entry['length']! as int) > (best['length']! as int)) best = entry;
  }
  return best['path']! as String;
}


// ---- Task 2 support: user metadata, real child processes ---------------------

/// Real five-key identity notes and independent legacy saved-reference metadata,
/// in real Hive boxes, seeded before a case and compared byte for byte after it.
final class _UserMetadata {
  _UserMetadata._(this.directory, this.expected);

  final Directory directory;
  final Map<String, Map<String, String>> expected;

  static Future<_UserMetadata> seed(Directory directory) async {
    directory.createSync(recursive: true);
    Hive.init(directory.path);
    final Box<String> notesBox = await Hive.openBox<String>('notes');
    final CatalogueIdentityNotes notes = CatalogueIdentityNotes.open(box: notesBox);
    final IdentityRecord sirius = IdentityRecord.tryCreate(
      id: ObjectId.parse(kSiriusId),
      family: ObjectFamily.star,
      name: 'Sirius',
      aliases: <IdentityAlias>[IdentityAlias(namespaceWire: 'name', text: 'Sirius')],
    )!;
    final IdentityRecord packed = IdentityRecord.tryCreate(
      id: ObjectId.parse(kPackObjectId),
      family: ObjectFamily.deepSky,
      name: 'Fixture Pack Object',
      aliases: <IdentityAlias>[IdentityAlias(namespaceWire: 'ngc', text: 'NGC 99999')],
    )!;
    expect(await notes.write(sirius), NoteWriteOutcome.stored);
    expect(await notes.write(packed), NoteWriteOutcome.stored);
    await notes.flush();
    // Saved references are independent of the installer: a legacy-shaped list that
    // names a seed slug, a canonical id and a slug the seed no longer holds.
    final Box<String> legacy = await Hive.openBox<String>('legacy_saved_references');
    await legacy.put(
        'references',
        jsonEncode(<Object?>[
          <String, Object?>{
            'id': 'sirius',
            'saved': '2026-12-01T21:00:00.000Z',
            'meta': <String, Object?>{'note': 'first light', 'tags': <Object?>['bright']},
          },
          <String, Object?>{
            'id': kPackObjectId,
            'saved': '2026-12-02T20:00:00.000Z',
            'meta': <String, Object?>{'note': 'pack object'},
          },
          <String, Object?>{'id': 'retired-slug', 'saved': '2026-12-03T19:00:00.000Z', 'meta': <String, Object?>{}},
        ]));
    final Map<String, Map<String, String>> snapshot = _capture(notesBox, legacy);
    await Hive.close();
    return _UserMetadata._(directory, snapshot);
  }

  static Map<String, Map<String, String>> _capture(Box<String> notes, Box<String> legacy) =>
      <String, Map<String, String>>{
        'notes': <String, String>{for (final dynamic k in notes.keys) k as String: notes.get(k)!},
        'legacy': <String, String>{for (final dynamic k in legacy.keys) k as String: legacy.get(k)!},
      };

  /// Reopens both boxes and asserts every key and value is exactly what was seeded,
  /// and that the container still reads both five-key notes.
  Future<void> expectPreserved(String reason) async {
    Hive.init(directory.path);
    final Box<String> notesBox = await Hive.openBox<String>('notes');
    final Box<String> legacy = await Hive.openBox<String>('legacy_saved_references');
    try {
      expect(_capture(notesBox, legacy), expected, reason: reason);
      final CatalogueIdentityNotes notes = CatalogueIdentityNotes.open(box: notesBox);
      expect(notes.read(ObjectId.parse(kSiriusId))!.name, 'Sirius', reason: reason);
      expect(notes.read(ObjectId.parse(kPackObjectId))!.name, 'Fixture Pack Object', reason: reason);
      expect(notes.writeOrder.length, 2, reason: reason);
    } finally {
      await Hive.close();
    }
  }
}

String get _dartExecutable {
  final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final File sdk = File('$flutterRoot/bin/cache/dart-sdk/bin/dart');
    if (sdk.existsSync()) return sdk.path;
  }
  return 'dart';
}

const String _kWorkerPath = 'test/features/catalog/data/artifacts/catalogue_crash_worker.dart';

/// What one child process of catalogue_crash_worker.dart reported.
final class _WorkerRun {
  int? pid;
  String? held;
  bool killedByParent = false;
  bool done = false;
  int exitCode = 0;
  String stderrText = '';
  final List<String> seams = <String>[];
  Map<String, Object?>? before;
  Map<String, Object?>? after;
}

/// Starts the worker; when it reports it is holding [stop], kills that process
/// with SIGKILL (a real termination, no cleanup runs) and waits for it to die.
Future<_WorkerRun> _runWorker(String mode,
    {required Directory root, Directory? bucket, String? stop, Map<String, String> extra = const <String, String>{}}) async {
  final Process process = await Process.start(_dartExecutable, <String>[
    _kWorkerPath,
    mode,
    '--root',
    root.path,
    if (bucket != null) ...<String>['--bucket', bucket.path],
    if (stop != null) ...<String>['--stop', stop],
    for (final MapEntry<String, String> e in extra.entries) ...<String>['--${e.key}', e.value],
  ]);
  final _WorkerRun run = _WorkerRun();
  final Future<void> out = process.stdout.transform(utf8.decoder).transform(const LineSplitter()).forEach((String line) {
    if (line.startsWith('PID ')) {
      run.pid = int.parse(line.substring(4));
    } else if (line.startsWith('SEAM ')) {
      run.seams.add(line.substring(5));
    } else if (line.startsWith('HELD ')) {
      run.held = line.substring(5);
      run.killedByParent = Process.killPid(run.pid!, ProcessSignal.sigkill);
    } else if (line.startsWith('BEFORE ')) {
      run.before = jsonDecode(line.substring(7)) as Map<String, Object?>;
    } else if (line.startsWith('AFTER ')) {
      run.after = jsonDecode(line.substring(6)) as Map<String, Object?>;
    } else if (line == 'DONE') {
      run.done = true;
    }
  });
  final Future<String> err = process.stderr.transform(utf8.decoder).join();
  run.exitCode = await process.exitCode.timeout(const Duration(seconds: 120), onTimeout: () {
    process.kill(ProcessSignal.sigkill);
    return -999;
  });
  await out;
  run.stderrText = await err;
  return run;
}

/// A slot of the pointer as the worker printed it: its release id, or null.
String? _slot(Map<String, Object?> files, String slot) {
  final Object? pointer = files['pointer'];
  if (pointer is! Map<String, Object?>) return null;
  final Object? entry = pointer[slot];
  return entry is Map<String, Object?> ? entry['release'] as String? : null;
}

List<String> _strings(Object? raw) => <String>[for (final Object? s in raw! as List<Object?>) s! as String];

/// One persisted seam of an A-to-B upgrade and what must be true around a kill there.
final class _Seam {
  const _Seam(
    this.name, {
    required this.served,
    required this.activeBefore,
    required this.releasesBefore,
    required this.releasesAfter,
    this.candidateBefore,
    this.previousBefore,
    this.stagingBefore = 0,
    this.tempsBefore = 0,
    this.stagingAfter = 0,
  });

  final String name;

  /// The release a fresh process serves after recovery: 'A' or 'B'.
  final String served;
  final String activeBefore;
  final String? candidateBefore;
  final String? previousBefore;
  final List<String> releasesBefore;
  final int stagingBefore;
  final int tempsBefore;
  final List<String> releasesAfter;
  final int stagingAfter;
}

/// Applies the set/delete/append operations a shared vector names to a deep copy of [base].
Object? _applyPatch(Object? base, List<Object?> operations) {
  Object? document = jsonDecode(jsonEncode(base));
  for (final Object? raw in operations) {
    final Map<String, Object?> op = raw! as Map<String, Object?>;
    final List<Object?> path = op['path']! as List<Object?>;
    final Object? value = jsonDecode(jsonEncode(op['value']));
    if (path.isEmpty) {
      document = value;
      continue;
    }
    Object? parent = document;
    for (final Object? step in path.sublist(0, path.length - 1)) {
      parent = parent is List<Object?> ? parent[step! as int] : (parent! as Map<String, Object?>)[step! as String];
    }
    final Object last = path.last!;
    switch (op['op']) {
      case 'set':
        if (parent is List<Object?>) {
          parent[last as int] = value;
        } else {
          (parent! as Map<String, Object?>)[last as String] = value;
        }
      case 'delete':
        if (parent is List<Object?>) {
          parent.removeAt(last as int);
        } else {
          (parent! as Map<String, Object?>).remove(last);
        }
      case 'append':
        final Object? target =
            parent is List<Object?> ? parent[last as int] : (parent! as Map<String, Object?>)[last as String];
        (target! as List<Object?>).add(value);
      default:
        throw StateError('unknown operation ${op['op']}');
    }
  }
  return document;
}

void main() {
  late _World world;

  setUp(() {
    world = _World.create();
    addTearDown(world.dispose);
  });

  group('the Python release round-trips through the Dart manifest decoder and installer', () {
    test('version, identities, lengths, coverage and file hashes survive install', () async {
      final ProviderContainer container = world.container();
      final CatalogueInstallResult result =
          await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final CatalogueManifest manifest = result.manifest;

      expect(manifest.releaseId, world.releaseId);
      expect(manifest.sha256, world.summary['manifest_sha256']);
      expect(manifest.schemaVersion, world.summary['schema_version']);
      expect(manifest.identityVersion, world.summary['identity_version']);
      expect(manifest.normaliserVersion, world.summary['normaliser_version']);
      expect(manifest.coverage.complete, isFalse);
      expect(manifest.coverage.objects, 2);
      expect(manifest.coverage.packObjects, <String, int>{kPackId: 1});
      final Map<String, Object?> coverage = world.summary['coverage']! as Map<String, Object?>;
      expect(manifest.coverage.aliases, coverage['aliases']);
      expect(manifest.coverage.withDetailInCore, coverage['with_detail_in_core']);
      final Map<String, Object?> sizes = world.summary['sizes']! as Map<String, Object?>;
      expect(manifest.storedBytes, sizes['stored_bytes']);
      expect(manifest.installedBytes, sizes['installed_bytes']);
      expect(manifest.publishable, isFalse);
      expect(manifest.sources.single.fixture, isTrue);
      expect(manifest.sources.single.cleared, isFalse);

      final List<Object?> inventory = world.summary['inventory']! as List<Object?>;
      expect(manifest.inventory.length, inventory.length);
      for (final Object? raw in inventory) {
        final Map<String, Object?> expected = raw! as Map<String, Object?>;
        final CatalogueInventoryEntry entry =
            manifest.inventory.singleWhere((CatalogueInventoryEntry e) => e.path == expected['path']);
        expect(entry.role.wire, expected['role']);
        expect(entry.length, expected['length']);
        expect(entry.sha256, expected['sha256']);
        final File installed = File('${result.releaseDirectory.path}/${entry.path}');
        expect(installed.lengthSync(), entry.length);
        expect(sha256Hex(installed.readAsBytesSync()), entry.sha256);
      }
    });

    test('the active pointer is written atomically and nothing is left staged', () async {
      final ProviderContainer container = world.container();
      await container.read(installedCatalogueProvider).install(world.source);
      final CatalogueActivePointer pointer = CatalogueActivePointer.decode(world.activePointer.readAsStringSync());
      expect(pointer.active, world.releaseId);
      expect(pointer.previous, isNull);
      expect(pointer.manifestSha256, world.summary['manifest_sha256']);
      final List<String> names = Directory('${world.root.path}/catalogue')
          .listSync()
          .map((FileSystemEntity e) => e.path.split('/').last)
          .toList()
        ..sort();
      expect(names, <String>['active.json', 'releases', 'staging']);
      expect(Directory('${world.root.path}/catalogue/staging').listSync(), isEmpty);
    });
  });

  group('the production repository serves an installed object with its release', () {
    test('reads the seed-held identity and the pack-only object by canonical id', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final DataEnvelope<CelestialObject> sirius = await repository.getObjectData(kSiriusId);
      expect(sirius.availability, Availability.available);
      expect(sirius.payload!.id, kSiriusId);
      expect(sirius.payload!.name, 'Sirius');
      expect(sirius.provenance!.release, world.releaseId);
      expect(sirius.provenance!.provider, 'astr-catalogue-release');
      expect(sirius.provenance!.hash, world.summary['manifest_sha256']);
      expect(sirius.provenance!.fetchedAt, isNotNull);

      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.available);
      expect(packed.payload!.id, kPackObjectId);
      expect(packed.payload!.name, 'Fixture Pack Object');
      expect(packed.payload!.magnitude, 11.5);
      expect(packed.provenance!.release, world.releaseId);

      // The bundled seed is untouched: the legacy slug is still answered by the seed.
      final DataEnvelope<CelestialObject> seeded = await repository.getObjectData('sirius');
      expect(seeded.availability, Availability.available);
      expect(seeded.provenance!.provider, 'bundled-seed');
    });

    test('an id outside the installed coverage is a missing-coverage answer, never confirmed absence', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final DataEnvelope<CelestialObject> unknown = await repository.getObjectData('2KXNBKFEJPQQE');
      expect(unknown.availability, Availability.missingCoverage);
      expect(unknown.availability, isNot(Availability.confirmedAbsence));
    });

    test('an absent optional pack keeps the verified identity and reports missing coverage with the release', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source);

      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.missingCoverage);
      expect(packed.payload, isNull);
      expect(packed.provenance!.release, world.releaseId);
      expect(packed.message, contains(kPackId));
    });

    test('with nothing installed the bundled seed answers, offline and without a release', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);

      final DataEnvelope<CelestialObject> seeded = await repository.getObjectData('sirius');
      expect(seeded.availability, Availability.available);
      final DataEnvelope<CelestialObject> byCanonicalId = await repository.getObjectData(kSiriusId);
      expect(byCanonicalId.availability, Availability.available);
      expect(byCanonicalId.provenance!.provider, 'bundled-seed');
      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.missingCoverage);
    });
  });

  group('the production lookup provider resolves a pack-only object', () {
    NamespacedAlias alias(String namespace, String text, {String? key}) => NamespacedAlias.tryCreate(
          namespaceWire: namespace,
          text: text,
          key: key ?? normaliseAliasKey(namespace, text),
          normaliserVersion: kCatalogueNormaliserVersion,
        )!;

    test('an exact canonical name, its namespaced alias and its id resolve one object with no seed match', () async {
      final ProviderContainer container = world.container();
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      for (final NamespacedAlias query in <NamespacedAlias>[
        alias('name', 'Fixture Pack Object'),
        alias('name', '  fixture   PACK object '),
        alias('ngc', 'ngc 99999'),
        alias('ngc', 'NGC 099999')
      ]) {
        final CatalogLookup result = await lookup.resolveAlias(query);
        expect(result, isA<CatalogResolved>(), reason: '${query.namespaceWire} ${query.text}');
        final CatalogResolved resolved = result as CatalogResolved;
        expect(resolved.object.id.value, kPackObjectId);
        expect(resolved.object.displayName, 'Fixture Pack Object');
        expect(resolved.provenance.release, world.releaseId);
        expect(resolved.freshness, ResolutionFreshness.current);
        expect(resolved.object.capabilities.statusOf(ObjectCapability.position), isA<CapabilitySupported>());
      }
      final CatalogLookup byId = await lookup.resolveId(ObjectId.parse(kPackObjectId));
      expect(byId, isA<CatalogResolved>());
      expect((byId as CatalogResolved).object.aliases.map((NamespacedAlias a) => a.namespaceWire),
          containsAll(<String>['name', 'ngc']));
    });

    test('the moon listing sits over an installed version 1 release without changing its capabilities', () async {
      final ProviderContainer container = world.container();
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final CatalogResolved packed = await lookup.resolveId(ObjectId.parse(kPackObjectId)) as CatalogResolved;
      expect(packed.provenance.release, world.releaseId);
      expect(packed.object.capabilities.statusOf(ObjectCapability.position), isA<CapabilitySupported>());
      final CatalogResolved io = await lookup.resolveAlias(alias('name', 'Io')) as CatalogResolved;
      expect(io.object.subtype, 'naturalSatellite');
      expect(await lookup.resolveId(io.object.id), io);
      expect(io.object.capabilities.statusOf(ObjectCapability.position), isA<CapabilityUnsupported>());
    });

    test('the same alias key in another namespace does not match', () async {
      final ProviderContainer container = world.container();
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final CatalogLookup result = await lookup.resolveAlias(alias('ic', 'NGC 99999'));
      expect(result, isA<CatalogNotFound>());
      expect((result as CatalogNotFound).isConfirmedMiss, isFalse);
    });

    test('a missing pack resolves the verified identity as partial, never as a confirmed miss', () async {
      final ProviderContainer container = world.container();
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await container.read(installedCatalogueProvider).install(world.source);

      final CatalogLookup result = await lookup.resolveAlias(alias('ngc', 'NGC 99999'));
      expect(result, isA<CatalogResolved>());
      final CatalogResolved resolved = result as CatalogResolved;
      expect(resolved.freshness, ResolutionFreshness.partial);
      expect(resolved.object.id.value, kPackObjectId);
      expect(resolved.provenance.release, world.releaseId);
      expect(resolved.object.capabilities.statusOf(ObjectCapability.position), isA<CapabilityUnsupported>());
    });

    test('legacy seed aliases still resolve through the legacy adapter', () async {
      final ProviderContainer container = world.container();
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final CatalogLookup result = await lookup.resolveAlias(alias('legacy_seed', 'orion', key: 'orion'));
      expect(result, isA<CatalogResolved>());
      expect((result as CatalogResolved).object.displayName, 'Orion');
    });
  });

  group('a missing, corrupt or incomplete install leaves the bundled detail usable', () {
    test('a corrupt file in the bucket is refused before anything is activated', () async {
      final File blocks = File('${world.bucket.path}/releases/${world.releaseId}/core/detail.blocks');
      final Uint8List bytes = blocks.readAsBytesSync()..[5] ^= 1;
      blocks.writeAsBytesSync(bytes);
      final ProviderContainer container = world.container();

      await expectLater(
        container.read(installedCatalogueProvider).install(world.source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.hashMismatch)),
      );
      expect(world.activePointer.existsSync(), isFalse);
      expect(Directory('${world.root.path}/catalogue/staging').listSync(), isEmpty);
      final DataEnvelope<CelestialObject> seeded =
          await container.read(catalogRepositoryProvider).getObjectData('sirius');
      expect(seeded.availability, Availability.available);
    });

    test('a truncated file is refused by length', () async {
      final File blocks = File('${world.bucket.path}/releases/${world.releaseId}/index/alias.blocks');
      blocks.writeAsBytesSync(blocks.readAsBytesSync().sublist(0, 20));
      final ProviderContainer container = world.container();
      await expectLater(
        container.read(installedCatalogueProvider).install(world.source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lengthMismatch)),
      );
      expect(world.activePointer.existsSync(), isFalse);
    });

    test('a manifest that does not match the bucket pointer is refused', () async {
      final File pointer = File('${world.bucket.path}/pointer.json');
      final Map<String, Object?> json = jsonDecode(pointer.readAsStringSync()) as Map<String, Object?>;
      json['manifest_sha256'] = '0' * 64;
      pointer.writeAsStringSync(jsonEncode(json));
      final ProviderContainer container = world.container();
      await expectLater(
        container.read(installedCatalogueProvider).install(world.source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.manifestHashMismatch)),
      );
    });

    test('a release for another client format is refused with its manifest reason', () async {
      final File manifestFile = File('${world.bucket.path}/releases/${world.releaseId}/manifest.json');
      final Map<String, Object?> manifest = jsonDecode(manifestFile.readAsStringSync()) as Map<String, Object?>;
      manifest['supported_client'] = <String, Object?>{'min': 2, 'max': 3};
      final Uint8List edited = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
      manifestFile.writeAsBytesSync(edited);
      final File pointer = File('${world.bucket.path}/pointer.json');
      final Map<String, Object?> pointerJson = jsonDecode(pointer.readAsStringSync()) as Map<String, Object?>;
      pointerJson['manifest_sha256'] = sha256Hex(edited);
      pointer.writeAsStringSync(jsonEncode(pointerJson));
      final ProviderContainer container = world.container();
      await expectLater(
        container.read(installedCatalogueProvider).install(world.source),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.manifestReason,
            'manifestReason', CatalogueManifestReason.clientIncompatible)),
      );
      expect(world.activePointer.existsSync(), isFalse);
    });

    test(
        'a corrupt block in an installed release falls back to the seed for a seed identity and is never absence for a pack object',
        () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      // Sirius sorts after the fixture object, so it is the second core block: the open-time probe
      // passes and the damage is found when the block is read.
      final File blocks = File('${world.installedRelease.path}/core/detail.blocks');
      final Uint8List bytes = blocks.readAsBytesSync();
      bytes[bytes.length - 8] ^= 1;
      blocks.writeAsBytesSync(bytes);
      container.read(installedCatalogueProvider).invalidate();

      final DataEnvelope<CelestialObject> sirius = await repository.getObjectData(kSiriusId);
      expect(sirius.availability, Availability.available);
      expect(sirius.provenance!.provider, 'bundled-seed');
      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.available);
      expect(packed.provenance!.release, world.releaseId);

      // Damage in the pack's own block is found when that block is read, and is never absence.
      final File packBlocks = File('${world.installedRelease.path}/packs/$kPackId/detail.blocks');
      final Uint8List packBytes = packBlocks.readAsBytesSync();
      packBytes[packBytes.length - 6] ^= 1;
      packBlocks.writeAsBytesSync(packBytes);
      final DataEnvelope<CelestialObject> damaged = await repository.getObjectData(kPackObjectId);
      expect(damaged.availability, Availability.corrupt);
      expect(damaged.availability, isNot(Availability.confirmedAbsence));
      expect(damaged.payload, isNull);
      expect(damaged.provenance!.release, world.releaseId);
    });

    test('a block file removed after the release opened is unreadable, never a thrown file error (WR-01)', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      expect(await container.read(installedCatalogueProvider).activeReader(), isNotNull);

      // The reader is cached and validated; the file goes away underneath it.
      File('${world.installedRelease.path}/core/detail.blocks').deleteSync();
      File('${world.installedRelease.path}/packs/$kPackId/detail.blocks').deleteSync();

      final DataEnvelope<CelestialObject> sirius = await repository.getObjectData(kSiriusId);
      expect(sirius.availability, Availability.available);
      expect(sirius.provenance!.provider, 'bundled-seed');
      // The space station is bundled with no seed slug (Phase 17): it stays usable too.
      final DataEnvelope<CelestialObject> station = await repository.getObjectData(kIssObjectId);
      expect(station.availability, Availability.available);
      expect(station.provenance!.provider, 'bundled-seed');
      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.corrupt);
      expect(packed.availability, isNot(Availability.confirmedAbsence));
    });

    test('damage found when the release is opened leaves every bundled id usable', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final File fences = File('${world.installedRelease.path}/core/detail.fences.json');
      final Uint8List bytes = fences.readAsBytesSync();
      bytes[bytes.length ~/ 2] ^= 1;
      fences.writeAsBytesSync(bytes);
      container.read(installedCatalogueProvider).invalidate();

      expect(await container.read(installedCatalogueProvider).activeReader(), isNull);
      expect((await repository.getObjectData('sirius')).availability, Availability.available);
      expect((await repository.getObjectData(kSiriusId)).provenance!.provider, 'bundled-seed');
      expect((await repository.getObjectData(kPackObjectId)).availability, Availability.missingCoverage);
    });

    test('a failed upgrade keeps the previous release active and readable', () async {
      final ProviderContainer container = world.container();
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final File blocks = File('${second.bucket.path}/releases/${second.releaseId}/core/detail.blocks');
      blocks.writeAsBytesSync(blocks.readAsBytesSync()..[3] ^= 1);
      await expectLater(
        container.read(installedCatalogueProvider).install(second.source, packIds: <String>{kPackId}),
        throwsA(isA<CatalogueInstallException>()),
      );

      final CatalogueActivePointer pointer = CatalogueActivePointer.decode(world.activePointer.readAsStringSync());
      expect(pointer.active, world.releaseId);
      expect((await repository.getObjectData(kPackObjectId)).provenance!.release, world.releaseId);
    });
  });

  group('bounded reads', () {
    test('a cursor issued for another release, normaliser or scope is rejected', () async {
      final ProviderContainer container = world.container();
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final CatalogueReleaseReader reader = (await container.read(installedCatalogueProvider).activeReader())!;

      CatalogueCursor cursor(
              {String? release,
              String normaliser = 'alias-1',
              String ns = 'name',
              String key = 'sirius',
              int block = 0}) =>
          CatalogueCursor(
            releaseId: release ?? world.releaseId,
            normaliserVersion: normaliser,
            namespace: ns,
            key: key,
            blockIndex: block,
            rowIndex: 0,
          );
      Matcher refusedAs(CatalogueCursorReason reason) =>
          throwsA(isA<CatalogueCursorException>().having((CatalogueCursorException e) => e.reason, 'reason', reason));

      expect(() => reader.findAliases('name', 'sirius', cursor: cursor(release: 'another-release')),
          refusedAs(CatalogueCursorReason.wrongRelease));
      expect(() => reader.findAliases('name', 'sirius', cursor: cursor(normaliser: 'alias-9')),
          refusedAs(CatalogueCursorReason.wrongNormaliser));
      expect(() => reader.findAliases('name', 'sirius', cursor: cursor(ns: 'ngc')),
          refusedAs(CatalogueCursorReason.wrongScope));
      expect(() => reader.findAliases('name', 'sirius', cursor: cursor(key: 'vega')),
          refusedAs(CatalogueCursorReason.wrongScope));
      expect(() => reader.findAliases('name', 'sirius', cursor: cursor(block: 99)),
          refusedAs(CatalogueCursorReason.malformed));
      final CatalogueAliasPage page =
          await reader.findAliases('name', 'sirius', cursor: reader.cursorAt('name', 'sirius', 0, 0));
      expect(page.entries.map((CatalogueAliasEntry e) => e.id), <String>[kSiriusId]);
    });

    test('a lookup returns only the matching alias rows and no whole-catalogue decode is needed', () async {
      final ProviderContainer container = world.container();
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final CatalogueReleaseReader reader = (await container.read(installedCatalogueProvider).activeReader())!;

      final CatalogueAliasPage hit = await reader.findAliases('ngc', 'NGC99999');
      expect(hit.entries.single.id, kPackObjectId);
      expect(hit.truncated, isFalse);
      final CatalogueAliasPage miss = await reader.findAliases('ngc', 'NGC1');
      expect(miss.entries, isEmpty);
      expect(await reader.readIdentity('3ZZZZZZZZZZZZ'), isNull);
    });

    test('a prefix range reads only the blocks that can hold it, exact key first, and refuses a foreign cursor', () async {
      final ProviderContainer container = world.container();
      await container.read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final CatalogueReleaseReader reader = (await container.read(installedCatalogueProvider).activeReader())!;
      expect(reader.complete, isFalse, reason: 'the fixture release declares itself incomplete');
      expect(reader.releaseId, world.releaseId);

      final int before = reader.blockReads;
      final CatalogueAliasPage names = await reader.findAliasPrefix('name', 's');
      expect(names.entries.map((CatalogueAliasEntry e) => e.id), <String>[kSiriusId]);
      expect(names.truncated, isFalse);
      expect(names.bytesRead, greaterThan(0));
      expect(names.bytesRead, lessThanOrEqualTo(CatalogueReleaseLimits.lookupResponseMaxBytes));
      expect(reader.blockReads - before, lessThanOrEqualTo(2), reason: 'a bounded range, not a scan');

      expect((await reader.findAliasPrefix('name', 'fixture')).entries.single.id, kPackObjectId);
      expect((await reader.findAliasPrefix('ngc', 'NGC9')).entries.single.text, 'NGC 99999');
      expect((await reader.findAliasPrefix('name', 'zzz')).entries, isEmpty, reason: 'a valid empty range is a miss in this release only');
      expect((await reader.findAliasPrefix('hip', 'a')).entries, isEmpty);
      expect(() => reader.findAliasPrefix('name', ''), throwsA(isA<CatalogueReadException>()));

      Matcher refusedAs(CatalogueCursorReason reason) =>
          throwsA(isA<CatalogueCursorException>().having((CatalogueCursorException e) => e.reason, 'reason', reason));
      expect(() => reader.findAliasPrefix('name', 's', cursor: reader.cursorAt('name', 'v', 0, 0)),
          refusedAs(CatalogueCursorReason.wrongScope));
      expect(() => reader.findAliasPrefix('ngc', 's', cursor: reader.cursorAt('name', 's', 0, 0)),
          refusedAs(CatalogueCursorReason.wrongScope));
      final CatalogueCursor foreign = CatalogueCursor(
          releaseId: 'another-release', normaliserVersion: 'alias-1', namespace: 'name', key: 's', blockIndex: 0, rowIndex: 0);
      expect(() => reader.findAliasPrefix('name', 's', cursor: foreign), refusedAs(CatalogueCursorReason.wrongRelease));
    });
  });

  group('an unreadable active pointer never costs an installed release (CR-01)', () {
    late _World second;

    setUp(() async {
      second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
    });

    test('a damaged pointer is rebuilt from the release that verifies, and the upgrade then stages beside it', () async {
      world.activePointer.writeAsStringSync('{"format": "astr-catalogue-active", "schema_ver');
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      final CatalogueRecoveryReport report = await installed.recover();
      expect(report.repairedPointer, isTrue);
      expect(report.removedOrphans, isEmpty, reason: 'a rebuilt pointer prunes nothing in the same pass');
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).activeRef!.confirmedAt, isNotNull);
      expect(_pointer(world).packs, <String>[kPackId]);
      expect(_releaseNames(world), <String>[world.releaseId]);
      expect((await installed.status()).servedRelease, world.releaseId);

      // Damage it again and install straight away: recovery inside the install repairs first.
      world.activePointer.writeAsStringSync('not a pointer');
      final CatalogueInstallResult staged = await installed.install(second.source, confirmNow: false);
      expect(staged.releaseId, second.releaseId);
      expect(_pointer(world).active, world.releaseId, reason: 'the release the damaged pointer named is kept');
      expect(_pointer(world).candidate, second.releaseId);
      expect(_releaseNames(world), <String>[world.releaseId, second.releaseId]..sort());
    });

    test('a pointer a newer build wrote is not replaced, and an install is refused with a typed reason', () async {
      const String newer = '{"format":"astr-catalogue-active","schema_version":3,"active":{}}';
      world.activePointer.writeAsStringSync(newer);
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      await expectLater(
        installed.install(second.source),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.storageFailed)),
      );
      expect(_pointerText(world), newer, reason: 'the unreadable pointer is untouched');
      expect(_releaseNames(world), <String>[world.releaseId], reason: 'nothing was pruned');
      expect(world.installedRelease.existsSync(), isTrue);
      final CatalogueRecoveryReport report = await installed.recover();
      expect(report.repairedPointer, isFalse);
      expect(report.removedOrphans, isEmpty);
      expect(_pointerText(world), newer);
      expect(_releaseNames(world), <String>[world.releaseId]);
    });

    test('an ambiguous disk is not guessed at: three verified releases leave the pointer and the releases alone', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        retainPrevious: true,
      );
      await installed.install(second.source);
      final _World third = _World.create(releaseId: 'fixture-2026-12-18.3');
      addTearDown(third.dispose);
      final Directory thirdSource = Directory('${third.bucket.path}/releases/${third.releaseId}');
      final Directory thirdDir = Directory('${world.root.path}/catalogue/releases/${third.releaseId}');
      for (final FileSystemEntity e in thirdSource.listSync(recursive: true, followLinks: false)) {
        final String relative = e.path.substring(thirdSource.path.length);
        if (e is Directory) {
          Directory('${thirdDir.path}$relative').createSync(recursive: true);
        } else if (e is File) {
          File('${thirdDir.path}$relative')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(e.readAsBytesSync());
        }
      }
      world.activePointer.writeAsStringSync('garbage');
      final List<String> before = _releaseNames(world);
      expect(before.length, 3);
      final CatalogueRecoveryReport report = await installed.recover();
      expect(report.repairedPointer, isFalse);
      expect(_pointerText(world), 'garbage');
      expect(_releaseNames(world), before);
      await expectLater(
        installed.install(second.source),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.storageFailed)),
      );
      expect(_releaseNames(world), before);
    });

    test('a damaged pointer with no usable release does not block installing', () async {
      world.installedRelease.deleteSync(recursive: true);
      world.activePointer.writeAsStringSync('garbage');
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      final CatalogueInstallResult result = await installed.install(second.source);
      expect(result.confirmed, isTrue);
      expect(_pointer(world).active, second.releaseId);
    });

    test('the same release id can be installed again once its damaged leftovers are the only copy', () async {
      File('${world.installedRelease.path}/core/detail.blocks').writeAsBytesSync(<int>[1, 2, 3]);
      world.activePointer.writeAsStringSync('garbage');
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      final CatalogueInstallResult result = await installed.install(world.source);
      expect(result.releaseId, world.releaseId);
      expect(result.confirmed, isTrue);
      expect(_pointer(world).active, world.releaseId);
    });
  });

  group('device upgrade through a bounded candidate (D-06, D-08)', () {
    NamespacedAlias alias(String namespace, String text) => NamespacedAlias.tryCreate(
          namespaceWire: namespace,
          text: text,
          key: normaliseAliasKey(namespace, text),
          normaliserVersion: kCatalogueNormaliserVersion,
        )!;

    test('upgrades A to B: the prior release serves, with its bytes, until B opens', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await installed.install(world.source, packIds: <String>{kPackId});

      // Before activation, a pack-only id and a namespaced alias resolve from release A.
      expect((await repository.getObjectData(kPackObjectId)).provenance!.release, world.releaseId);
      final CatalogLookup beforeAlias = await lookup.resolveAlias(alias('ngc', 'NGC 99999'));
      expect((beforeAlias as CatalogResolved).provenance.release, world.releaseId);
      final CatalogueReleaseReader readerA = (await installed.activeReader())!;
      final CatalogueCursor cursorA = readerA.cursorAt('ngc', 'NGC99999', 0, 0);

      // B is staged as a candidate. It does not serve, and A is still whole on disk.
      final CatalogueInstallResult staged = await installed.install(second.source, confirmNow: false);
      expect(staged.confirmed, isFalse);
      expect(staged.packs, <String>[kPackId], reason: 'the active release held the pack, so B carries it over');
      CatalogueActivePointer pointer = _pointer(world);
      expect(pointer.active, world.releaseId);
      expect(pointer.candidate, second.releaseId);
      expect(pointer.previous, isNull);
      expect(_releaseNames(world), <String>[world.releaseId, second.releaseId]..sort());
      expect(_stagingNames(world), isEmpty);
      final CatalogueReleaseReader priorStillOpens = await CatalogueReleaseReader.open(
        world.installedRelease,
        expectedManifestSha256: pointer.manifestSha256!,
        installedAt: pointer.installedAt!,
      );
      expect((await priorStillOpens.readIdentity(kSiriusId))!.name, 'Sirius');

      // The first read opens B's core. Only then is it recorded, and only then may A's bytes go.
      final DataEnvelope<CelestialObject> afterRead = await repository.getObjectData(kPackObjectId);
      expect(afterRead.availability, Availability.available);
      expect(afterRead.provenance!.release, second.releaseId);
      pointer = _pointer(world);
      expect(pointer.active, second.releaseId);
      expect(pointer.activeRef!.confirmedAt, isNotNull);
      expect(pointer.candidate, isNull);
      expect(pointer.previous, isNull, reason: 'confirmation permits pruning (D-08)');
      expect(_releaseNames(world), <String>[second.releaseId]);

      // The alias and the id still resolve, now from B, with one release-pinned cursor.
      final CatalogLookup afterAlias = await lookup.resolveAlias(alias('ngc', 'NGC 99999'));
      expect((afterAlias as CatalogResolved).provenance.release, second.releaseId);
      expect(afterAlias.freshness, ResolutionFreshness.current);
      final CatalogueReleaseReader readerB = (await installed.activeReader())!;
      expect(() => readerB.findAliases('ngc', 'NGC99999', cursor: cursorA),
          throwsA(isA<CatalogueCursorException>().having((CatalogueCursorException e) => e.reason, 'reason', CatalogueCursorReason.wrongRelease)));

      // After a reopen the index is read in bounded steps and B's own cursor is accepted.
      installed.invalidate();
      final CatalogueReleaseReader reopened = (await installed.activeReader())!;
      expect(reopened.blockReads, lessThanOrEqualTo(1), reason: 'opening reads only the first core block');
      final CatalogueAliasPage page =
          await reopened.findAliases('ngc', 'NGC99999', cursor: reopened.cursorAt('ngc', 'NGC99999', 0, 0));
      expect(page.entries.single.id, kPackObjectId);
      // The fixture's alias index is a few blocks; a lookup reads the blocks that can hold the key and stops.
      expect(reopened.blockReads, lessThanOrEqualTo(3), reason: "the probe plus at most the key's own alias blocks");
      final int beforeMiss = reopened.blockReads;
      await reopened.findAliases('ngc', 'NGC1');
      expect(reopened.blockReads - beforeMiss, lessThanOrEqualTo(2), reason: 'a miss is a bounded read too');
      expect((await repository.getObjectData(kSiriusId)).provenance!.release, second.releaseId);
    });

    test('a candidate that cannot open leaves the prior release serving, stale, with its own provenance', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await installed.install(world.source, packIds: <String>{kPackId});
      await installed.install(second.source, confirmNow: false);
      final File fences = File('${world.root.path}/catalogue/releases/${second.releaseId}/core/detail.fences.json');
      final Uint8List bytes = fences.readAsBytesSync();
      bytes[bytes.length ~/ 2] ^= 1;
      fences.writeAsBytesSync(bytes);

      final DataEnvelope<CelestialObject> served = await repository.getObjectData(kPackObjectId);
      expect(served.availability, Availability.stale);
      expect(served.availability, isNot(Availability.confirmedAbsence));
      expect(served.payload!.name, 'Fixture Pack Object');
      expect(served.provenance!.release, world.releaseId, reason: 'stale data keeps its own release identity');
      expect(served.message, contains(second.releaseId));
      final CatalogLookup resolved = await lookup.resolveAlias(alias('ngc', 'NGC 99999'));
      expect((resolved as CatalogResolved).freshness, ResolutionFreshness.stale);
      expect(resolved.provenance.release, world.releaseId);

      final CatalogueStatus status = await installed.status();
      expect(status.servedRelease, world.releaseId);
      expect(status.isStale, isTrue);
      expect(status.candidateRelease, second.releaseId);
      final CatalogueActivePointer pointer = _pointer(world);
      expect(pointer.active, world.releaseId);
      expect(_releaseNames(world), <String>[world.releaseId, second.releaseId]..sort(),
          reason: 'the prior bytes are never deleted while the candidate has not opened');
    });

    test('free-space preflight refuses an install that does not fit and deletes nothing', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      final int stored = (world.summary['sizes']! as Map<String, Object?>)['stored_bytes']! as int;
      final int need = CatalogueSpaceBudget.required(stored);

      final ProviderContainer tight = world.container(diskSpace: FixedCatalogueDiskSpace(need - 1));
      await expectLater(
        tight.read(installedCatalogueProvider).install(second.source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lowDisk)),
      );
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId]);
      expect(_stagingNames(world), isEmpty, reason: 'the preflight runs before anything is staged');
      expect((await tight.read(catalogRepositoryProvider).getObjectData(kPackObjectId)).provenance!.release,
          world.releaseId);

      // The same install fits at exactly the stated need.
      final ProviderContainer enough = world.container(diskSpace: FixedCatalogueDiskSpace(need));
      final CatalogueInstallResult result = await enough.read(installedCatalogueProvider).install(second.source);
      expect(result.confirmed, isTrue);
    });

    test('unknown free space is a typed refusal and the active release stays readable', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final ProviderContainer unknown = world.container(diskSpace: const UnknownCatalogueDiskSpace('no reader'));
      await expectLater(
        unknown.read(installedCatalogueProvider).install(second.source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.spaceUnknown)),
      );
      expect((await unknown.read(catalogRepositoryProvider).getObjectData(kPackObjectId)).provenance!.release,
          world.releaseId);
      expect((await unknown.read(catalogRepositoryProvider).getObjectData('sirius')).availability, Availability.available);
    });

    test('a write that runs out of space mid-file stops the install, keeps the active release and resumes later', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});

      final String big = _largestFile(second);
      int writes = 0;
      final InstalledCatalogue failing = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        hooks: CatalogueInstallHooks(beforeWrite: (String path, int bytesAfterWrite) async {
          if (path == big && ++writes == 3) throw _diskFull(path);
        }),
      );
      final _ChunkedSource source = _ChunkedSource(second.source);
      await expectLater(
        failing.install(source, packIds: <String>{kPackId}),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lowDisk)),
      );
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId], reason: 'known-good is never deleted to make room');
      expect(Directory('${world.root.path}/catalogue/staging').listSync().length, 1, reason: 'the verified prefix is kept');

      // The volume has room again: the same candidate resumes after its verified prefix.
      source.opened.clear();
      final InstalledCatalogue retry = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      final CatalogueInstallResult result = await retry.install(source, packIds: <String>{kPackId});
      expect(result.confirmed, isTrue);
      final (String, int) resumed = source.opened.singleWhere(((String, int) o) => o.$1.endsWith(big));
      expect(resumed.$2, greaterThan(0), reason: 'only the bytes after the kept prefix were requested again');
      expect(_pointer(world).active, second.releaseId);
      expect(_releaseNames(world), <String>[second.releaseId]);
      expect(_stagingNames(world), isEmpty);
    });

    test('a stream longer than its declared length is refused before it writes past it', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final String big = _largestFile(second);
      final Map<String, Object?> largest = (second.summary['inventory']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .singleWhere((Map<String, Object?> e) => e['path'] == big);
      final int declared = largest['length']! as int;
      int largestWrite = 0;
      final InstalledCatalogue installed = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        hooks: CatalogueInstallHooks(beforeWrite: (String path, int bytesAfterWrite) async {
          if (path == big) largestWrite = max(largestWrite, bytesAfterWrite);
        }),
      );
      final _ChunkedSource source = _ChunkedSource(second.source, chunk: 64)
        ..padBytes = 4096
        ..padPathEnd = big;
      await expectLater(
        installed.install(source),
        throwsA(isA<CatalogueInstallException>()
            .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lengthMismatch)),
      );
      expect(largestWrite, lessThanOrEqualTo(declared));
      expect(world.activePointer.existsSync(), isFalse);
      expect(_stagingNames(world), isEmpty, reason: 'bytes that failed the declared length are not worth resuming');
    });

    test('an interrupted download resumes only the same exact candidate', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      final _World third = _World.create(releaseId: 'fixture-2026-12-18.3');
      addTearDown(second.dispose);
      addTearDown(third.dispose);
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source, packIds: <String>{kPackId});
      final String big = _largestFile(second);

      final _ChunkedSource source = _ChunkedSource(second.source)
        ..failAfterChunks = 4
        ..failPathEnd = big;
      await expectLater(installed.install(source), throwsA(isA<SocketException>()));
      expect(_pointer(world).active, world.releaseId);
      expect(_stagingNames(world).single, startsWith(second.releaseId));
      final File part = File('${world.root.path}/catalogue/staging/${_stagingNames(world).single}/$big.part');
      expect(part.existsSync(), isTrue);
      expect(part.lengthSync(), 4 * 16, reason: 'exactly the flushed prefix');

      // A different release is a different candidate: the old staging is abandoned, not mixed in.
      final CatalogueInstallResult other = await installed.install(_ChunkedSource(third.source), confirmNow: false);
      expect(other.releaseId, third.releaseId);
      expect(_stagingNames(world), isEmpty);
      expect(_pointer(world).candidate, third.releaseId);
    });

    test('a native free-space channel answers known, unknown and missing-plugin cases', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const MethodChannel channel = MethodChannel(kCatalogueStorageChannel);
      final TestDefaultBinaryMessenger messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const PlatformCatalogueDiskSpace platform = PlatformCatalogueDiskSpace();
      final Directory missing = Directory('${world.root.path}/never/created');

      // No plugin registered (desktop host, web): unknown, never a guess.
      messenger.setMockMethodCallHandler(channel, null);
      expect(await platform.freeBytes(world.root), isA<CatalogueFreeSpaceUnknown>());

      final List<Map<Object?, Object?>> calls = <Map<Object?, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        expect(call.method, 'freeBytes');
        calls.add(call.arguments as Map<Object?, Object?>);
        return 123456789;
      });
      final CatalogueFreeSpace known = await platform.freeBytes(missing);
      expect((known as CatalogueFreeSpaceKnown).bytes, 123456789);
      expect(calls.single['path'], world.root.path, reason: 'the nearest existing ancestor names the volume');

      messenger.setMockMethodCallHandler(channel, (MethodCall call) async => throw PlatformException(code: 'unreadable'));
      expect(await platform.freeBytes(world.root), isA<CatalogueFreeSpaceUnknown>());
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async => 'lots');
      expect(await platform.freeBytes(world.root), isA<CatalogueFreeSpaceUnknown>());
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async => -1);
      expect(await platform.freeBytes(world.root), isA<CatalogueFreeSpaceUnknown>());

      // The production provider wires this platform reader unless a test replaces it.
      final ProviderContainer production = ProviderContainer(
          overrides: <Override>[catalogueRootResolverProvider.overrideWithValue(() async => world.root)]);
      addTearDown(production.dispose);
      expect(production.read(catalogueDiskSpaceProvider), isA<PlatformCatalogueDiskSpace>());
    });
  });


  group('real killed-process recovery (D-07)', () {
    // For each persisted seam of an upgrade from A to B: where the pointer and
    // directories stand when the process dies, and what a fresh process serves.
    final List<_Seam> seams = <_Seam>[
      _Seam('partialDownload', served: 'A', activeBefore: 'A', releasesBefore: <String>['A'], stagingBefore: 1, releasesAfter: <String>['A'], stagingAfter: 1),
      _Seam('stagingComplete', served: 'A', activeBefore: 'A', releasesBefore: <String>['A'], stagingBefore: 1, releasesAfter: <String>['A'], stagingAfter: 1),
      _Seam('stagingValidated', served: 'A', activeBefore: 'A', releasesBefore: <String>['A'], stagingBefore: 1, releasesAfter: <String>['A'], stagingAfter: 1),
      _Seam('releaseRenamed', served: 'A', activeBefore: 'A', releasesBefore: <String>['A', 'B'], releasesAfter: <String>['A']),
      _Seam('pointerTempWritten', served: 'A', activeBefore: 'A', releasesBefore: <String>['A', 'B'], tempsBefore: 1, releasesAfter: <String>['A']),
      _Seam('pointerSwapped', served: 'B', activeBefore: 'A', candidateBefore: 'B', releasesBefore: <String>['A', 'B'], releasesAfter: <String>['B']),
      _Seam('coreOpened', served: 'B', activeBefore: 'A', candidateBefore: 'B', releasesBefore: <String>['A', 'B'], releasesAfter: <String>['B']),
      _Seam('confirmTempWritten', served: 'B', activeBefore: 'A', candidateBefore: 'B', releasesBefore: <String>['A', 'B'], tempsBefore: 1, releasesAfter: <String>['B']),
      _Seam('confirmed', served: 'B', activeBefore: 'B', previousBefore: 'A', releasesBefore: <String>['A', 'B'], releasesAfter: <String>['B']),
      _Seam('prunePointerCleared', served: 'B', activeBefore: 'B', releasesBefore: <String>['A', 'B'], releasesAfter: <String>['B']),
      _Seam('pruned', served: 'B', activeBefore: 'B', releasesBefore: <String>['B'], releasesAfter: <String>['B']),
    ];

    for (final _Seam seam in seams) {
      test('SIGKILL at ${seam.name}: a fresh process serves ${seam.served}, user metadata is exact, and the install finishes', () async {
        final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
        addTearDown(second.dispose);
        String id(String letter) => letter == 'A' ? world.releaseId : second.releaseId;
        await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
        final _UserMetadata metadata = await _UserMetadata.seed(Directory('${world.temp.path}/hive'));

        // The child runs the production transaction and is killed at the seam.
        final _WorkerRun killed = await _runWorker('install', root: world.root, bucket: second.bucket, stop: seam.name);
        expect(killed.held, seam.name, reason: 'the child must reach the seam; stderr: ${killed.stderrText}');
        expect(killed.seams.last, seam.name);
        expect(killed.killedByParent, isTrue);
        expect(killed.done, isFalse, reason: 'a killed process never finishes');
        expect(killed.exitCode, isNot(0));
        expect(Process.killPid(killed.pid!, ProcessSignal.sigkill), isFalse, reason: 'the process is really gone');

        // A new process reopens the root. First the raw files: the prior release is still whole.
        final _WorkerRun reopened = await _runWorker('reopen', root: world.root);
        expect(reopened.done, isTrue, reason: reopened.stderrText);
        final Map<String, Object?> before = reopened.before!;
        expect(before['prior_readable'], isTrue, reason: 'whatever the pointer names opens by itself');
        expect(_slot(before, 'active'), id(seam.activeBefore));
        expect(_slot(before, 'candidate'), seam.candidateBefore == null ? isNull : id(seam.candidateBefore!));
        expect(_slot(before, 'previous'), seam.previousBefore == null ? isNull : id(seam.previousBefore!));
        expect(_strings(before['releases']), seam.releasesBefore.map(id).toList()..sort());
        expect(_strings(before['staging']).length, seam.stagingBefore);
        expect(_strings(before['temps']).length, seam.tempsBefore);

        // Then what recovery, confirmation and pruning made of it.
        final Map<String, Object?> after = reopened.after!;
        final Map<String, Object?> status = after['status']! as Map<String, Object?>;
        final Map<String, Object?> files = after['files']! as Map<String, Object?>;
        expect(status['served'], id(seam.served));
        expect(status['stale'], isFalse, reason: 'a candidate that opens is not stale');
        expect(status['packs'], <String>[kPackId], reason: 'no invalid mix: the pack travels with its release');
        expect(_strings(files['releases']), seam.releasesAfter.map(id).toList()..sort());
        expect(_strings(files['staging']).length, seam.stagingAfter);
        expect(_strings(files['temps']), isEmpty);
        expect(_slot(files, 'active'), id(seam.served));
        expect(_slot(files, 'candidate'), isNull);
        expect(_slot(files, 'previous'), isNull);
        final Map<String, Object?> reads = after['reads']! as Map<String, Object?>;
        for (final String object in <String>[kSiriusId, kPackObjectId]) {
          final Map<String, Object?> read = reads[object]! as Map<String, Object?>;
          expect(read['availability'], 'available', reason: object);
          expect(read['release'], id(seam.served), reason: '$object comes from one coherent release');
        }
        await metadata.expectPreserved('after the kill at ${seam.name}');

        // The production providers in this process agree, and the bundled seed still answers.
        final ProviderContainer container = world.container();
        final ICatalogRepository repository = container.read(catalogRepositoryProvider);
        expect((await repository.getObjectData(kPackObjectId)).provenance!.release, id(seam.served));
        expect((await repository.getObjectData('sirius')).availability, Availability.available);
        container.dispose();

        // Running the same install again resumes or recognises the same candidate and completes.
        final _WorkerRun finished = await _runWorker('finish', root: world.root, bucket: second.bucket);
        expect(finished.done, isTrue, reason: finished.stderrText);
        final Map<String, Object?> finalFiles = (finished.after!['files']! as Map<String, Object?>);
        expect(_slot(finalFiles, 'active'), second.releaseId);
        expect(_strings(finalFiles['releases']), <String>[second.releaseId]);
        expect(_strings(finalFiles['staging']), isEmpty);
        expect(_strings(finalFiles['temps']), isEmpty);
        expect((finished.after!['status']! as Map<String, Object?>)['stale'], isFalse);
        await metadata.expectPreserved('after finishing the install that was killed at ${seam.name}');
      }, timeout: const Timeout(Duration(minutes: 3)));
    }

    test('SIGKILL during a pack install leaves the release whole, and the pack list matches the files', () async {
      for (final String seam in <String>['partialDownload', 'stagingComplete', 'packPlaced']) {
        final _World solo = _World.create(releaseId: 'fixture-2026-12-18.1');
        addTearDown(solo.dispose);
        await solo.container().read(installedCatalogueProvider).install(solo.source, packIds: <String>{});
        final _UserMetadata metadata = await _UserMetadata.seed(Directory('${solo.temp.path}/hive'));

        final _WorkerRun killed =
            await _runWorker('install-pack', root: solo.root, bucket: solo.bucket, stop: seam, extra: <String, String>{'pack': kPackId});
        expect(killed.held, seam, reason: killed.stderrText);
        expect(killed.done, isFalse);

        final _WorkerRun reopened = await _runWorker('reopen', root: solo.root);
        final Map<String, Object?> status = reopened.after!['status']! as Map<String, Object?>;
        final Map<String, Object?> reads = reopened.after!['reads']! as Map<String, Object?>;
        expect(status['served'], solo.releaseId, reason: seam);
        final Map<String, Object?> packRead = reads[kPackObjectId]! as Map<String, Object?>;
        if (seam == 'packPlaced') {
          // The pack directory was renamed in whole before the kill: it is complete, and recovery fixes the list.
          expect(status['packs'], <String>[kPackId]);
          expect(packRead['availability'], 'available');
          expect((((reopened.after!['files']! as Map<String, Object?>)['pointer']! as Map<String, Object?>)['active']! as Map<String, Object?>)['packs'],
              <String>[kPackId]);
        } else {
          expect(status['packs'], isEmpty);
          expect(packRead['availability'], 'missingCoverage', reason: 'an absent pack is missing coverage, never absence');
          expect(_strings((reopened.after!['files']! as Map<String, Object?>)['staging']).length, 1, reason: 'the verified prefix waits for a retry');
        }
        expect((reads[kSiriusId]! as Map<String, Object?>)['availability'], 'available');
        await metadata.expectPreserved('pack install killed at $seam');

        final _WorkerRun finished = await _runWorker('install-pack', root: solo.root, bucket: solo.bucket, extra: <String, String>{'pack': kPackId});
        if (seam == 'packPlaced') {
          expect(finished.done, isFalse, reason: 'the pack is already installed, so the retry is refused as a conflict');
        } else {
          expect(finished.done, isTrue, reason: finished.stderrText);
        }
        final _WorkerRun last = await _runWorker('reopen', root: solo.root);
        expect((last.after!['status']! as Map<String, Object?>)['packs'], <String>[kPackId]);
        expect(_strings((last.after!['files']! as Map<String, Object?>)['staging']), isEmpty);
        await metadata.expectPreserved('pack install finished after $seam');
      }
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('SIGKILL during a pack removal never leaves a half-removed pack, and keeps identity and references', () async {
      final _World solo = _World.create(releaseId: 'fixture-2026-12-18.1');
      addTearDown(solo.dispose);
      await solo.container().read(installedCatalogueProvider).install(solo.source, packIds: <String>{kPackId});
      final _UserMetadata metadata = await _UserMetadata.seed(Directory('${solo.temp.path}/hive'));

      final _WorkerRun killed =
          await _runWorker('remove-pack', root: solo.root, stop: 'packTrashed', extra: <String, String>{'pack': kPackId});
      expect(killed.held, 'packTrashed', reason: killed.stderrText);
      expect(killed.done, isFalse);

      final _WorkerRun reopened = await _runWorker('reopen', root: solo.root);
      final Map<String, Object?> status = reopened.after!['status']! as Map<String, Object?>;
      final Map<String, Object?> files = reopened.after!['files']! as Map<String, Object?>;
      expect(status['served'], solo.releaseId);
      expect(status['packs'], isEmpty);
      expect(_strings(files['staging']), isEmpty, reason: 'the moved-aside pack bytes are deleted');
      expect((((files['pointer']! as Map<String, Object?>)['active']! as Map<String, Object?>)['packs']), isEmpty);
      final Map<String, Object?> reads = reopened.after!['reads']! as Map<String, Object?>;
      expect((reads[kPackObjectId]! as Map<String, Object?>)['availability'], 'missingCoverage');
      expect((reads[kSiriusId]! as Map<String, Object?>)['availability'], 'available');
      await metadata.expectPreserved('pack removal killed after the pack was moved aside');
    }, timeout: const Timeout(Duration(minutes: 3)));
  });

  group('the five install failures keep the prior release and every user note (D-07)', () {
    // Each case starts from A active, with notes and legacy saved references seeded,
    // injects one failure into the upgrade to B, and asserts the pointer file is
    // byte-identical, A still answers with its own provenance, and metadata is exact.
    Future<void> expectPriorKept(_World world, _UserMetadata metadata, String pointerBefore, String reason) async {
      expect(_pointerText(world), pointerBefore, reason: '$reason: the pointer file is untouched');
      expect(_releaseNames(world), <String>[world.releaseId], reason: reason);
      final ProviderContainer container = world.container();
      final DataEnvelope<CelestialObject> served = await container.read(catalogRepositoryProvider).getObjectData(kPackObjectId);
      expect(served.availability, Availability.available, reason: reason);
      expect(served.provenance!.release, world.releaseId, reason: reason);
      expect((await container.read(catalogRepositoryProvider).getObjectData('sirius')).availability, Availability.available);
      await metadata.expectPreserved(reason);
    }

    late _World second;
    late _UserMetadata metadata;
    late String pointerBefore;

    setUp(() async {
      second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      await world.container().read(installedCatalogueProvider).install(world.source, packIds: <String>{kPackId});
      metadata = await _UserMetadata.seed(Directory('${world.temp.path}/hive'));
      pointerBefore = _pointerText(world);
    });

    test('1 interrupted download', () async {
      final _ChunkedSource source = _ChunkedSource(second.source)
        ..failAfterChunks = 3
        ..failPathEnd = _largestFile(second);
      await expectLater(world.container().read(installedCatalogueProvider).install(source), throwsA(isA<SocketException>()));
      await expectPriorKept(world, metadata, pointerBefore, 'interrupted download');
    });

    test('2 corrupt hash', () async {
      final File blocks = File('${second.bucket.path}/releases/${second.releaseId}/core/detail.blocks');
      blocks.writeAsBytesSync(blocks.readAsBytesSync()..[3] ^= 1);
      await expectLater(
        world.container().read(installedCatalogueProvider).install(second.source),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.hashMismatch)),
      );
      await expectPriorKept(world, metadata, pointerBefore, 'corrupt hash');
    });

    test('3 unsupported schema, and an incompatible client range', () async {
      final String original =
          File('${second.bucket.path}/releases/${second.releaseId}/manifest.json').readAsStringSync();
      for (final (String key, Object? value, CatalogueManifestReason reason) edit in <(String, Object?, CatalogueManifestReason)>[
        ('schema_version', 7, CatalogueManifestReason.unsupportedSchema),
        ('supported_client', <String, Object?>{'min': 2, 'max': 3}, CatalogueManifestReason.clientIncompatible),
      ]) {
        final File manifestFile = File('${second.bucket.path}/releases/${second.releaseId}/manifest.json');
        final Map<String, Object?> manifest = jsonDecode(original) as Map<String, Object?>;
        manifest[edit.$1] = edit.$2;
        final Uint8List edited = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
        manifestFile.writeAsBytesSync(edited);
        final File pointer = File('${second.bucket.path}/pointer.json');
        final Map<String, Object?> pointerJson = jsonDecode(pointer.readAsStringSync()) as Map<String, Object?>;
        pointerJson['manifest_sha256'] = sha256Hex(edited);
        pointer.writeAsStringSync(jsonEncode(pointerJson));
        await expectLater(
          world.container().read(installedCatalogueProvider).install(second.source),
          throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.manifestReason, 'manifestReason', edit.$3)),
        );
        await expectPriorKept(world, metadata, pointerBefore, 'manifest edit ${edit.$1}');
      }
    });

    test('4 low disk, by preflight and by a full volume mid-write', () async {
      await expectLater(
        world.container(diskSpace: const FixedCatalogueDiskSpace(1024 * 1024)).read(installedCatalogueProvider).install(second.source),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lowDisk)),
      );
      await expectPriorKept(world, metadata, pointerBefore, 'low disk preflight');

      final String big = _largestFile(second);
      final InstalledCatalogue failing = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        hooks: CatalogueInstallHooks(beforeWrite: (String path, int bytes) async {
          if (path == big && bytes > 16) throw _diskFull(path);
        }),
      );
      await expectLater(
        failing.install(_ChunkedSource(second.source)),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.lowDisk)),
      );
      // The kept prefix lives in staging, which is not a release: the pointer and releases are as before.
      await expectPriorKept(world, metadata, pointerBefore, 'low disk mid-write');
    });

    test('5 rollback: both modes keep a usable release and the metadata', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        retainPrevious: true,
      );
      await installed.install(second.source);
      expect(_pointer(world).active, second.releaseId);
      expect(_pointer(world).previous, world.releaseId);

      // Mode 1: the previous release still exists, so the pointer switches back.
      final CatalogueRollbackResult switched = await installed.rollback();
      expect(switched.mode, CatalogueRollbackMode.switched);
      expect(switched.activated, isTrue);
      expect(switched.droppedCandidateId, isNull, reason: 'no candidate was waiting');
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).previous, isNull);
      expect(_releaseNames(world), <String>[world.releaseId], reason: 'the release rolled away from is pruned');
      expect((await installed.activeReader())!.manifest.releaseId, world.releaseId);

      // Mode 2: no previous release remains, so an older verified release is staged from the source.
      final InstalledCatalogue pruning = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await pruning.install(second.source);
      expect(_pointer(world).previous, isNull, reason: 'D-08: the previous release is deleted after confirmation');
      expect(_releaseNames(world), <String>[second.releaseId]);
      await expectLater(
        pruning.rollback(),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.noRollbackTarget)),
      );
      expect(_pointer(world).active, second.releaseId, reason: 'a refused rollback changes nothing');
      final CatalogueRollbackResult staged = await pruning.rollback(source: world.source);
      expect(staged.mode, CatalogueRollbackMode.staged);
      expect(staged.activated, isTrue);
      expect(staged.droppedCandidateId, isNull, reason: 'no other candidate was waiting');
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).candidate, isNull);
      expect(_pointer(world).previous, isNull);
      expect(_releaseNames(world), <String>[world.releaseId], reason: 'no dangling pointer and no stray release');
      expect(_stagingNames(world), isEmpty);
      expect((await pruning.status()).servedRelease, world.releaseId);
      await metadata.expectPreserved('rollback in both modes');
    });

    test('a previous release that no longer opens is refused, not switched to', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
        rootResolver: () async => world.root,
        diskSpace: const FixedCatalogueDiskSpace(1 << 40),
        retainPrevious: true,
      );
      await installed.install(second.source);
      final File blocks = File('${world.installedRelease.path}/core/detail.blocks');
      blocks.writeAsBytesSync(blocks.readAsBytesSync()..[2] ^= 1);
      await expectLater(
        installed.rollback(),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.stagingInvalid)),
      );
      expect(_pointer(world).active, second.releaseId);
      expect((await installed.status()).servedRelease, second.releaseId);
      // The bucket still offers A: a staged rollback replaces the damaged previous copy.
      await installed.recover();
      final CatalogueRollbackResult staged = await installed.rollback(source: world.source);
      expect(staged.activated, isTrue);
      expect(_pointer(world).active, world.releaseId);
      await metadata.expectPreserved('rollback past a damaged previous release');
    });
  });

  group('rollback ordering and release roll-in (WR-04)', () {
    late _World second;
    late _World newer;

    InstalledCatalogue keeping() => InstalledCatalogue(
          rootResolver: () async => world.root,
          diskSpace: const FixedCatalogueDiskSpace(1 << 40),
          retainPrevious: true,
        );

    Matcher refusedAsNewer() => throwsA(isA<CatalogueInstallException>()
        .having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.rollbackNotOlder));

    setUp(() {
      // Equal created_at to the base release, and a strictly later one.
      second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      newer = _World.create(releaseId: 'fixture-2026-12-20.1', createdAt: '2026-12-20T00:00:00Z');
      addTearDown(newer.dispose);
    });

    test('mode 1 reports the candidate it drops and does not bring it back', () async {
      final InstalledCatalogue installed = keeping();
      await installed.install(world.source);
      await installed.install(second.source);
      await installed.install(newer.source, confirmNow: false);
      expect(_pointer(world).active, second.releaseId);
      expect(_pointer(world).previous, world.releaseId);
      expect(_pointer(world).candidate, newer.releaseId);

      final CatalogueRollbackResult result = await installed.rollback();
      expect(result.mode, CatalogueRollbackMode.switched);
      expect(result.releaseId, world.releaseId);
      expect(result.activated, isTrue);
      expect(result.droppedCandidateId, newer.releaseId);
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).previous, isNull);
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId]);
      // A read does not re-activate the release that was rolled away from.
      expect((await installed.status()).servedRelease, world.releaseId);
      expect((await installed.activeReader())!.manifest.releaseId, world.releaseId);
      expect(_pointer(world).active, world.releaseId);
    });

    test('mode 2 refuses a strictly newer release and changes nothing', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source);
      await installed.install(second.source, confirmNow: false);
      final String pointerBefore = _pointerText(world);
      final List<String> releasesBefore = _releaseNames(world);
      final List<String> stagingBefore = _stagingNames(world);

      await expectLater(installed.rollback(source: newer.source), refusedAsNewer());

      expect(_pointerText(world), pointerBefore, reason: 'the pointer file is byte-identical');
      expect(_releaseNames(world), releasesBefore);
      expect(_stagingNames(world), stagingBefore);
      expect(_pointer(world).active, world.releaseId, reason: 'the active release keeps serving');
      expect(_pointer(world).candidate, second.releaseId, reason: 'the waiting candidate is untouched');
    });

    test('mode 2 accepts an older release', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(newer.source);
      expect(_pointer(world).active, newer.releaseId);

      final CatalogueRollbackResult result = await installed.rollback(source: world.source);
      expect(result.mode, CatalogueRollbackMode.staged);
      expect(result.activated, isTrue);
      expect(result.releaseId, world.releaseId);
      expect(result.droppedCandidateId, isNull);
      expect(_pointer(world).active, world.releaseId);
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId]);
      expect(_stagingNames(world), isEmpty);
    });

    test('mode 2 accepts a release created at the same time', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source);
      final CatalogueRollbackResult result = await installed.rollback(source: second.source);
      expect(result.mode, CatalogueRollbackMode.staged);
      expect(result.activated, isTrue);
      expect(_pointer(world).active, second.releaseId);
    });

    test('mode 2 discards a release that turns newer between the two source reads', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source);
      final _MovingSource moving = _MovingSource(second.source, newer.source);

      await expectLater(installed.rollback(source: moving), refusedAsNewer());

      expect(moving.pointerReads, 2, reason: 'the ordering check and the install each read the source');
      expect(_pointer(world).active, world.releaseId, reason: 'the active release keeps serving');
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId]);
      expect(_stagingNames(world), isEmpty);
    });

    test('a newer release replaces an unconfirmed candidate', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source);
      await installed.install(second.source, confirmNow: false);
      expect(_pointer(world).candidate, second.releaseId);
      await installed.install(newer.source, confirmNow: false);

      expect(_pointer(world).candidate, newer.releaseId);
      expect(_releaseNames(world)..sort(), <String>[world.releaseId, newer.releaseId]..sort());
      expect((await installed.status()).servedRelease, newer.releaseId, reason: 'a read confirms the new candidate');
      expect(_pointer(world).active, newer.releaseId);
    });

    test('a release rolled away from can be installed again', () async {
      final InstalledCatalogue installed = keeping();
      await installed.install(world.source);
      await installed.install(second.source);
      await installed.rollback();
      expect(_pointer(world).active, world.releaseId);

      final CatalogueInstallResult again = await installed.install(second.source);
      expect(again.confirmed, isTrue);
      expect(_pointer(world).active, second.releaseId);
      expect(_pointer(world).previous, world.releaseId);
      expect(_releaseNames(world)..sort(), <String>[world.releaseId, second.releaseId]..sort());
    });

    test('mode 2 is not blocked by a damaged active manifest', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(world.source);
      File('${world.installedRelease.path}/manifest.json').writeAsBytesSync(Uint8List.fromList(<int>[1, 2, 3]));

      final CatalogueRollbackResult result = await installed.rollback(source: newer.source);
      expect(result.mode, CatalogueRollbackMode.staged);
      expect(result.releaseId, newer.releaseId);
      expect(result.activated, isTrue);
      expect(_pointer(world).active, newer.releaseId);
    });

    test('mode 2 reports a different candidate it replaces', () async {
      final InstalledCatalogue installed = InstalledCatalogue(
          rootResolver: () async => world.root, diskSpace: const FixedCatalogueDiskSpace(1 << 40));
      await installed.install(newer.source);
      await installed.install(second.source, confirmNow: false);
      expect(_pointer(world).candidate, second.releaseId);

      final CatalogueRollbackResult result = await installed.rollback(source: world.source);
      expect(result.activated, isTrue);
      expect(result.releaseId, world.releaseId);
      expect(result.droppedCandidateId, second.releaseId);
      expect(_pointer(world).candidate, isNull);
      expect(_releaseNames(world), <String>[world.releaseId]);
    });
  });

  group('optional packs and concurrent readers', () {
    test('a pack installs into the active release whole, and its objects become available', () async {
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await installed.install(world.source, packIds: <String>{});
      expect((await repository.getObjectData(kPackObjectId)).availability, Availability.missingCoverage);
      expect(_pointer(world).packs, isEmpty);

      final CatalogueInstallResult result = await installed.installPack(world.source, kPackId);
      expect(result.packs, <String>[kPackId]);
      expect(_pointer(world).packs, <String>[kPackId]);
      expect(_pointer(world).active, world.releaseId, reason: 'a pack belongs to its release; the active release is unchanged');
      final DataEnvelope<CelestialObject> packed = await repository.getObjectData(kPackObjectId);
      expect(packed.availability, Availability.available);
      expect(packed.provenance!.release, world.releaseId);
      expect(_stagingNames(world), isEmpty);

      await expectLater(
        installed.installPack(world.source, kPackId),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.releaseConflict)),
      );
      await expectLater(
        installed.installPack(world.source, 'no-such-pack'),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.unknownPack)),
      );
    });

    test('a damaged pack directory is moved aside, and a failed rename is a typed storage failure (WR-05)', () async {
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      await installed.install(world.source, packIds: <String>{});
      final Directory packDir = Directory('${world.installedRelease.path}/packs/$kPackId')..createSync(recursive: true);
      File('${packDir.path}/stray.bin').writeAsBytesSync(<int>[1, 2, 3]);

      final CatalogueInstallResult result = await installed.installPack(world.source, kPackId);
      expect(result.packs, <String>[kPackId]);
      expect(File('${packDir.path}/stray.bin').existsSync(), isFalse, reason: 'the damaged copy is not merged into');
      expect(_stagingNames(world).where((String n) => !n.startsWith('trash-')), isEmpty);

      // A rename the volume refuses is a typed reason, not a raw FileSystemException.
      if (Platform.isWindows) return;
      final Directory packs = Directory('${world.installedRelease.path}/packs');
      Process.runSync('chmod', <String>['555', packs.path]);
      addTearDown(() => Process.runSync('chmod', <String>['755', packs.path]));
      try {
        await expectLater(
          installed.removePack(kPackId),
          throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.storageFailed)),
        );
      } finally {
        Process.runSync('chmod', <String>['755', packs.path]);
      }
      expect(_pointer(world).packs, <String>[kPackId], reason: 'the pointer still lists the pack that stayed');
    });

    test('a pack from a source that names another release is refused', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      await installed.install(world.source, packIds: <String>{});
      await expectLater(
        installed.installPack(second.source, kPackId),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.releaseMismatch)),
      );
      expect(_pointer(world).packs, isEmpty);
      expect(_stagingNames(world), isEmpty);
    });

    test('an optional pack carries over an upgrade, and an explicit empty choice drops it', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      final _World third = _World.create(releaseId: 'fixture-2026-12-18.3');
      addTearDown(second.dispose);
      addTearDown(third.dispose);
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await installed.install(world.source, packIds: <String>{kPackId});
      await installed.install(second.source);
      expect(_pointer(world).packs, <String>[kPackId]);
      expect((await repository.getObjectData(kPackObjectId)).provenance!.release, second.releaseId);
      await installed.install(third.source, packIds: <String>{});
      expect(_pointer(world).packs, isEmpty);
      final DataEnvelope<CelestialObject> dropped = await repository.getObjectData(kPackObjectId);
      expect(dropped.availability, Availability.missingCoverage);
      expect(dropped.provenance!.release, third.releaseId);
    });

    test('removing a pack keeps identity, aliases and saved references and reports missing coverage with its reason', () async {
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      await installed.install(world.source, packIds: <String>{kPackId});
      final _UserMetadata metadata = await _UserMetadata.seed(Directory('${world.temp.path}/hive'));

      await installed.removePack(kPackId);
      expect(_pointer(world).packs, isEmpty);
      expect(Directory('${world.installedRelease.path}/packs/$kPackId').existsSync(), isFalse);
      expect(_stagingNames(world), isEmpty);

      // The pack-only id still resolves from the verified core metadata; only the payload is missing.
      final DataEnvelope<CelestialObject> detail = await repository.getObjectData(kPackObjectId);
      expect(detail.availability, Availability.missingCoverage);
      expect(detail.availability, isNot(Availability.confirmedAbsence));
      expect(detail.payload, isNull);
      expect(detail.provenance!.release, world.releaseId, reason: 'the release scope is named');
      expect(detail.message, contains(kPackId), reason: 'and so is the reason');
      final CatalogLookup byAlias = await lookup.resolveAlias(NamespacedAlias.tryCreate(
          namespaceWire: 'ngc', text: 'NGC 99999', key: normaliseAliasKey('ngc', 'NGC 99999'), normaliserVersion: kCatalogueNormaliserVersion)!);
      expect(byAlias, isA<CatalogResolved>());
      expect((byAlias as CatalogResolved).freshness, ResolutionFreshness.partial);
      expect(byAlias.object.id.value, kPackObjectId);
      expect((await lookup.resolveId(ObjectId.parse(kPackObjectId))), isA<CatalogResolved>());

      // An alias the release does not index is a miss in an incomplete scope, never confirmed absence.
      final CatalogLookup unknown = await lookup.resolveAlias(NamespacedAlias.tryCreate(
          namespaceWire: 'ngc', text: 'NGC 1', key: normaliseAliasKey('ngc', 'NGC 1'), normaliserVersion: kCatalogueNormaliserVersion)!);
      expect(unknown, isA<CatalogNotFound>());
      expect((unknown as CatalogNotFound).isConfirmedMiss, isFalse);
      await metadata.expectPreserved('pack removal');

      // Removing a pack that is not installed is refused, not silently ignored.
      await expectLater(
        installed.removePack(kPackId),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.unknownPack)),
      );
    });

    test('a reader pinned to A keeps reading A while B is confirmed, and A goes when the reader closes', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      await installed.install(world.source, packIds: <String>{kPackId});
      final CatalogueReaderLease lease = (await installed.lease())!;
      expect(lease.reader.manifest.releaseId, world.releaseId);

      await installed.install(second.source);
      expect(_pointer(world).active, second.releaseId);
      expect(_pointer(world).previous, world.releaseId, reason: 'a pinned release is not pruned');
      expect(_releaseNames(world), <String>[world.releaseId, second.releaseId]..sort());
      // The pinned reader still reads its own release, whole, pack included.
      expect((await lease.reader.readIdentity(kSiriusId))!.name, 'Sirius');
      expect((await lease.reader.readPackDetail(kPackId, kPackObjectId))!['type'], isNotNull);
      expect((await (await installed.activeReader())!.readIdentity(kSiriusId))!.name, 'Sirius');

      lease.close();
      lease.close();
      await (await installed.installer()).prune();
      expect(_pointer(world).previous, isNull);
      expect(_releaseNames(world), <String>[second.releaseId]);
    });

    test('removing a pack is refused while a reader pins the release, and allowed after', () async {
      final InstalledCatalogue installed = world.container().read(installedCatalogueProvider);
      await installed.install(world.source, packIds: <String>{kPackId});
      final CatalogueReaderLease lease = (await installed.lease())!;
      await expectLater(
        installed.removePack(kPackId),
        throwsA(isA<CatalogueInstallException>().having((CatalogueInstallException e) => e.reason, 'reason', CatalogueInstallReason.readersActive)),
      );
      expect(Directory('${world.installedRelease.path}/packs/$kPackId').existsSync(), isTrue);
      expect((await lease.reader.readPackDetail(kPackId, kPackObjectId)), isNotNull);
      lease.close();
      await installed.removePack(kPackId);
      expect(_pointer(world).packs, isEmpty);
    });

    test('many concurrent reads during an upgrade each answer from one whole release, never corrupt', () async {
      final _World second = _World.create(releaseId: 'fixture-2026-12-18.2');
      addTearDown(second.dispose);
      final ProviderContainer container = world.container();
      final InstalledCatalogue installed = container.read(installedCatalogueProvider);
      final ICatalogRepository repository = container.read(catalogRepositoryProvider);
      await installed.install(world.source, packIds: <String>{kPackId});

      final List<Future<DataEnvelope<CelestialObject>>> reads = <Future<DataEnvelope<CelestialObject>>>[];
      final Future<CatalogueInstallResult> upgrade = installed.install(second.source);
      for (int i = 0; i < 40; i++) {
        reads.add(repository.getObjectData(i.isEven ? kPackObjectId : kSiriusId));
        if (i % 8 == 0) await Future<void>.delayed(Duration.zero);
      }
      await upgrade;
      for (final DataEnvelope<CelestialObject> read in await Future.wait(reads)) {
        expect(read.availability, Availability.available);
        expect(<String?>[world.releaseId, second.releaseId], contains(read.provenance!.release));
      }
      expect(_pointer(world).active, second.releaseId);
      expect(_releaseNames(world), <String>[second.releaseId]);
    });
  });

  group('shared release vectors (docs/data/catalogue-release-vectors.json)', () {
    final Map<String, Object?> vectors =
        jsonDecode(File('docs/data/catalogue-release-vectors.json').readAsStringSync()) as Map<String, Object?>;

    test('every alias key vector matches the Python normaliser', () {
      for (final Object? raw in vectors['alias_keys']! as List<Object?>) {
        final Map<String, Object?> v = raw! as Map<String, Object?>;
        expect(normaliseAliasKey(v['ns']! as String, v['text']! as String), v['key'],
            reason: '${v['ns']} ${jsonEncode(v['text'])}');
      }
    });

    test('canonical JSON bytes and hashes match the Python encoder', () {
      for (final Object? raw in vectors['canonical_json']! as List<Object?>) {
        final Map<String, Object?> v = raw! as Map<String, Object?>;
        final Uint8List encoded = canonicalJsonBytes(v['input']);
        expect(utf8.decode(encoded), v['utf8']);
        expect(sha256Hex(encoded), v['sha256']);
      }
      expect(() => canonicalJsonBytes(<String, Object?>{'a': 1.5}), throwsArgumentError);
    });

    test('every cursor vector is accepted or refused with the shared reason', () {
      final Map<String, Object?> cursors = vectors['cursors']! as Map<String, Object?>;
      final Map<String, Object?> context = cursors['context']! as Map<String, Object?>;
      for (final Object? raw in cursors['cases']! as List<Object?>) {
        final Map<String, Object?> v = raw! as Map<String, Object?>;
        CatalogueCursor decode() => CatalogueCursor.decode(
              v['token']! as String,
              releaseId: context['release']! as String,
              normaliserVersion: context['normaliser']! as String,
              namespace: context['ns']! as String,
              key: context['key']! as String,
            );
        if (v['reason'] == null) {
          final CatalogueCursor cursor = decode();
          expect(cursor.blockIndex, v['block'], reason: '${v['name']}');
          expect(cursor.rowIndex, v['row'], reason: '${v['name']}');
        } else {
          expect(
            decode,
            throwsA(isA<CatalogueCursorException>()
                .having((CatalogueCursorException e) => e.reason.wire, 'reason', v['reason'])),
            reason: '${v['name']}',
          );
        }
      }
    });

    test('a cursor token round-trips and equals the Python token', () {
      final Map<String, Object?> encode =
          (vectors['cursors']! as Map<String, Object?>)['encode']! as Map<String, Object?>;
      final Map<String, Object?> input = encode['input']! as Map<String, Object?>;
      final CatalogueCursor cursor = CatalogueCursor(
        releaseId: input['release']! as String,
        normaliserVersion: input['normaliser']! as String,
        namespace: input['ns']! as String,
        key: input['key']! as String,
        blockIndex: input['block']! as int,
        rowIndex: input['row']! as int,
      );
      expect(cursor.toToken(), encode['token']);
      expect(utf8.decode(canonicalJsonBytes(input)), encode['json']);
    });

    test('the same text in two namespaces gives two keys', () {
      expect(normaliseAliasKey('name', 'NGC 224'), isNot(normaliseAliasKey('ngc', 'NGC 224')));
    });

    test('every path vector is accepted or refused as the Python rules do', () {
      for (final Object? raw in vectors['paths']! as List<Object?>) {
        final Map<String, Object?> v = raw! as Map<String, Object?>;
        expect(isValidCataloguePath(v['input']), v['valid'], reason: jsonEncode(v['input']));
      }
    });

    test('every manifest vector is accepted, or refused with the shared reason', () {
      final Object? base = vectors['manifest_base'];
      final int clientFormat = vectors['client_format']! as int;
      for (final Object? raw in vectors['manifests']! as List<Object?>) {
        final Map<String, Object?> v = raw! as Map<String, Object?>;
        final Object? manifest = _applyPatch(base, v['patch']! as List<Object?>);
        final Uint8List bytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
        final Object? expected = v['reason'];
        if (expected == null) {
          expect(CatalogueManifest.decode(bytes, clientFormat: clientFormat).releaseId, isNotEmpty,
              reason: '${v['name']}');
        } else {
          expect(
            () => CatalogueManifest.decode(bytes, clientFormat: clientFormat),
            throwsA(isA<CatalogueManifestException>()
                .having((CatalogueManifestException e) => e.reason.wire, 'reason', expected)),
            reason: '${v['name']}',
          );
        }
      }
    });
  });
}
