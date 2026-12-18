// A real release built by scripts/catalogue_release.py, published to a local fake
// bucket, installed through the production providers into a temporary application
// support root, and read back through the production repository and lookup
// providers (Phase 15, CAT-05, D-03 and D-06). The only overrides are the
// temporary storage root and the local byte source.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_release_reader.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/capability.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

  static _World create({String releaseId = 'fixture-2026-12-18.1'}) {
    final Directory temp = Directory.systemTemp.createTempSync('astr_catalogue_release_');
    final Directory release = Directory('${temp.path}/release-$releaseId');
    final ProcessResult built = _python(<String>['build-fixture', '--out', release.path, '--release-id', releaseId]);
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

  ProviderContainer container() {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[catalogueRootResolverProvider.overrideWithValue(() async => root)],
    );
    addTearDown(container.dispose);
    return container;
  }

  File get activePointer => File('${root.path}/catalogue/active.json');
  Directory get installedRelease => Directory('${root.path}/catalogue/releases/$releaseId');

  void dispose() => temp.deleteSync(recursive: true);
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
