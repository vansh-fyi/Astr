import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_disk_space.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_release_reader.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/identity_record.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import '../../../../website/content/flutter/catalogue_status_example.dart';

const String _release = 'fixture-2026-12-18.1';
const String _id = '1GMVV6V4PFJQB';
const String _note = 'Offline · Showing release $_release';
const String _packId = 'fixture-pack-1';
const String _packObjectId = '1FXTPACK00001';
const String _nextRelease = 'fixture-2026-12-18.2';

final class _CompleteFixtureSource implements CatalogObjectSource {
  const _CompleteFixtureSource(this.object);

  final CelestialObject object;

  @override
  String get provider => 'complete-fixture';
  @override
  int get schemaVersion => 1;
  @override
  bool get isComplete => true;
  @override
  Future<CelestialObject?> find(String id) async =>
      id == object.id ? object : null;
}

final class _InterruptedSource implements CatalogueByteSource {
  const _InterruptedSource(this.source);

  final CatalogueByteSource source;

  @override
  Stream<List<int>> open(String path, {int offset = 0}) async* {
    if (!path.endsWith('detail.blocks')) {
      yield* source.open(path, offset: offset);
      return;
    }
    final List<int> first = await source.open(path, offset: offset).first;
    yield first.take(8).toList();
    throw const CatalogueInstallException(CatalogueInstallReason.sourceFailed);
  }
}

DirectoryCatalogueSource _buildAndPublish(Directory temp, String id) {
  final String release = '${temp.path}/release-$id';
  final Directory bucket = Directory('${temp.path}/bucket-$id');
  final ProcessResult built = Process.runSync('python3', <String>[
    'scripts/catalogue_release.py',
    'build-fixture',
    '--out',
    release,
    '--release-id',
    id,
  ]);
  expect(built.exitCode, 0, reason: '${built.stderr}');
  final ProcessResult published = Process.runSync('python3', <String>[
    'scripts/catalogue_release.py',
    'publish-local',
    '--release',
    release,
    '--bucket',
    bucket.path,
    '--create-fake-bucket',
  ]);
  expect(published.exitCode, 0, reason: '${published.stderr}');
  return DirectoryCatalogueSource(bucket);
}

Future<CatalogueInstallException> _installFailure(
    Future<Object?> attempt) async {
  try {
    await attempt;
  } on CatalogueInstallException catch (failure) {
    return failure;
  }
  throw StateError('Expected a typed install refusal');
}

void main() {
  late DataEnvelope<CelestialObject> retained;
  late DataEnvelope<CelestialObject> stale;
  late DataEnvelope<CelestialObject> prior;
  late DataEnvelope<CelestialObject> missing;
  late DataEnvelope<CelestialObject> absence;
  late DataEnvelope<CelestialObject> savedDetail;
  late String evictedName;
  final Map<String, CatalogueInstallException> failures =
      <String, CatalogueInstallException>{};

  setUpAll(() async {
    final Directory temp =
        Directory.systemTemp.createTempSync('astr_catalogue_example_');
    addTearDown(() => temp.deleteSync(recursive: true));
    final String release = '${temp.path}/release';
    final String bucket = '${temp.path}/bucket';
    final ProcessResult built = Process.runSync('python3', <String>[
      'scripts/catalogue_release.py',
      'build-fixture',
      '--out',
      release,
      '--release-id',
      _release,
    ]);
    expect(built.exitCode, 0, reason: '${built.stderr}');
    final Map<String, Object?> summary =
        jsonDecode(built.stdout as String) as Map<String, Object?>;
    final ProcessResult published = Process.runSync('python3', <String>[
      'scripts/catalogue_release.py',
      'publish-local',
      '--release',
      release,
      '--bucket',
      bucket,
      '--create-fake-bucket',
    ]);
    expect(published.exitCode, 0, reason: '${published.stderr}');
    final ProviderContainer container = ProviderContainer(overrides: <Override>[
      catalogueRootResolverProvider.overrideWithValue(() async => temp),
      catalogueDiskSpaceProvider
          .overrideWithValue(const FixedCatalogueDiskSpace(1 << 40)),
    ]);
    addTearDown(container.dispose);
    final InstalledCatalogue installer =
        container.read(installedCatalogueProvider);
    final ICatalogRepository repository =
        container.read(catalogRepositoryProvider);
    final CatalogueByteSource source =
        DirectoryCatalogueSource(Directory(bucket));
    await installer.install(source, packIds: <String>{_packId});
    final DataEnvelope<CelestialObject> installed =
        await container.read(catalogRepositoryProvider).getObjectData(_id);
    expect(installed.availability, Availability.available);
    expect(installed.provenance?.release, _release);
    expect(installed.provenance?.hash, summary['manifest_sha256']);
    prior = installed;
    absence = await CatalogRepositoryImpl(
            source: _CompleteFixtureSource(installed.payload!))
        .getObjectData(_packObjectId);
    expect(absence.availability, Availability.confirmedAbsence);
    expect(absence.provenance?.provider, 'complete-fixture');
    savedDetail = await repository.getObjectData(_packObjectId);
    expect(savedDetail.provenance?.release, _release);
    expect(savedDetail.payload?.name, 'Fixture Pack Object');
    await installer.removePack(_packId);
    missing = await repository.getObjectData(_packObjectId);
    expect(missing.availability, Availability.missingCoverage);
    expect(missing.provenance?.release, _release);

    // Seed a real recent with a test-only retained detail record. Installed
    // release files are independently owned; the example still reads the
    // typed release envelope, including the manifest's original provenance.
    Hive.init('${temp.path}/owned');
    addTearDown(Hive.close);
    final Box<String> ledger = await Hive.openBox<String>('ledger');
    final Box<String> fetched = await Hive.openBox<String>('fetched');
    final Box<String> calculations = await Hive.openBox<String>('calculations');
    final CatalogueRecentsStore store = CatalogueRecentsStore.open(
      ledgerBox: ledger,
      payloadBox: fetched,
      calculationBox: calculations,
    );
    addTearDown(store.dispose);
    final ObjectId id = ObjectId.parse(_packObjectId);
    final RecentsVisitOutcome visit =
        await store.visit(id, sequence: store.nextVisitSequence());
    expect(visit, isA<RecentsVisited>());
    final CatalogueOwnedCache owned = CatalogueOwnedCache(
      store: store,
      fetchedBox: fetched,
      calculationBox: calculations,
    );
    final Provenance provenance = savedDetail.provenance!;
    final FetchedPayloadKey key = FetchedPayloadKey.tryCreate(
      kind: 'detail',
      source: provenance.provider,
      release: provenance.release!,
      solution: 'fixture',
      schema: provenance.schemaVersion.toString(),
    )!;
    final OwnershipToken ticket =
        owned.ticketFor((visit as RecentsVisited).token)!;
    final String record =
        jsonEncode(<String, Object?>{'id': savedDetail.payload!.id});
    expect(await owned.putFetched(ticket, key, record), RetainOutcome.retained);
    expect(owned.readFetched(ticket, key), record);
    final Box<String> notesBox = await Hive.openBox<String>('notes');
    final Box<String> references = await Hive.openBox<String>('references');
    await references.put('saved-target', id.value);
    final CatalogueIdentityNotes notes = CatalogueIdentityNotes.open(
      box: notesBox,
      protectedIds: () =>
          <ObjectId>{ObjectId.parse(references.get('saved-target')!)},
    );
    await notes.write(IdentityRecord.tryCreate(
      id: id,
      family: ObjectFamily.deepSky,
      name: savedDetail.payload!.name,
    )!);
    final Random random = Random(15);
    for (int i = 0; i < 40; i++) {
      await store.visit(ObjectId.mintDevice(random),
          sequence: store.nextVisitSequence());
    }
    expect(owned.readFetched(ticket, key), isNull);
    expect(references.get('saved-target'), id.value);
    evictedName = notes.read(id)!.name;
    expect(evictedName, savedDetail.payload!.name);
    expect((await repository.getObjectData(_packObjectId)).provenance?.release,
        _release);
    final CatalogLookup discovered =
        await container.read(catalogLookupProvider).resolveId(id);
    expect(discovered, isA<CatalogResolved>());
    expect((discovered as CatalogResolved).object.id, id);
    expect(discovered.freshness, ResolutionFreshness.partial);

    final DirectoryCatalogueSource next = _buildAndPublish(temp, _nextRelease);
    failures['Update interrupted'] = await _installFailure(
      installer.install(_InterruptedSource(next)),
    );
    expect(failures['Update interrupted']?.reason,
        CatalogueInstallReason.sourceFailed);

    final File block =
        File('${next.root.path}/releases/$_nextRelease/core/detail.blocks');
    final List<int> blockBytes = block.readAsBytesSync();
    block.writeAsBytesSync(
        List<int>.of(blockBytes)..[blockBytes.length - 1] ^= 1);
    failures['Update could not be verified'] =
        await _installFailure(installer.install(next));
    expect(failures['Update could not be verified']?.reason,
        CatalogueInstallReason.hashMismatch);
    block.writeAsBytesSync(blockBytes);

    final File manifest =
        File('${next.root.path}/releases/$_nextRelease/manifest.json');
    final File pointer = File('${next.root.path}/pointer.json');
    final String manifestText = manifest.readAsStringSync();
    final String pointerText = pointer.readAsStringSync();
    final Map<String, Object?> incompatible = jsonDecode(manifestText)
        as Map<String, Object?>
      ..['supported_client'] = <String, int>{'min': 2, 'max': 3};
    final List<int> incompatibleBytes = utf8.encode(jsonEncode(incompatible));
    manifest.writeAsBytesSync(incompatibleBytes);
    final Map<String, Object?> badPointer = jsonDecode(pointerText)
        as Map<String, Object?>
      ..['manifest_sha256'] = sha256Hex(incompatibleBytes);
    pointer.writeAsStringSync(jsonEncode(badPointer));
    failures['Update needs a newer app'] =
        await _installFailure(installer.install(next));
    expect(failures['Update needs a newer app']?.manifestReason,
        CatalogueManifestReason.clientIncompatible);
    manifest.writeAsStringSync(manifestText);
    pointer.writeAsStringSync(pointerText);

    final ProviderContainer tight = ProviderContainer(overrides: <Override>[
      catalogueRootResolverProvider.overrideWithValue(() async => temp),
      catalogueDiskSpaceProvider
          .overrideWithValue(const FixedCatalogueDiskSpace(0)),
    ]);
    addTearDown(tight.dispose);
    failures['Free space to update'] = await _installFailure(
      tight.read(installedCatalogueProvider).install(next),
    );
    expect(failures['Free space to update']?.reason,
        CatalogueInstallReason.lowDisk);
    prior = await repository.getObjectData(_id);
    expect(prior.availability, Availability.available);
    expect(prior.provenance, installed.provenance);

    final CatalogueInstallResult candidate =
        await installer.install(next, confirmNow: false);
    final File fences =
        File('${candidate.releaseDirectory.path}/core/detail.fences.json');
    fences.writeAsBytesSync(fences.readAsBytesSync()..[3] ^= 1);
    stale = await repository.getObjectData(_id);
    expect(stale.availability, Availability.stale);
    expect(stale.provenance, installed.provenance);

    // Attach the offline refresh outcome to the verified on-device value.
    retained = installed.copyWith(reason: FailureReason.offline);
  });

  testWidgets(
      'retains verified catalogue detail with spoken offline provenance and Retry',
      (WidgetTester tester) async {
    int retries = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CatalogueStatusExample(
            envelope: retained, onRetry: () => retries++),
      ),
    ));
    expect(find.text('Sirius'), findsOneWidget);
    expect(find.text(_id), findsOneWidget);
    expect(find.text('-1.46'), findsOneWidget);
    expect(find.text(_note), findsOneWidget);
    expect(find.bySemanticsLabel(_note), findsOneWidget);
    final Finder retry = find.bySemanticsLabel('Retry');
    expect(retry, findsOneWidget);
    await tester.tap(retry);
    expect(retries, 1);
  });

  for (final (String label, bool retry) in <(String, bool)>[
    ('Update interrupted', true),
    ('Update could not be verified', true),
    ('Update needs a newer app', false),
    ('Free space to update', false),
    ('Update pending', true),
    ('Detail saved on this device', false),
  ]) {
    testWidgets('shows $label with verified provenance',
        (WidgetTester tester) async {
      final bool showingSavedDetail = label == 'Detail saved on this device';
      final DataEnvelope<CelestialObject> envelope = showingSavedDetail
          ? savedDetail
          : label == 'Update pending'
              ? stale
              : prior;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: CatalogueStatusExample(
        envelope: envelope,
        updateFailure: failures[label],
        locallyRetained: showingSavedDetail,
        onRetry: () {},
      ))));
      expect(find.text(envelope.payload!.name), findsOneWidget);
      expect(find.bySemanticsLabel('$label · Showing release $_release'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Retry'),
          retry ? findsOneWidget : findsNothing);
    });
  }

  // Every install refusal has its own explicit note (WR-08). A new reason must
  // get a decision here before it can ship.
  const Map<CatalogueInstallReason, (String, bool)> notes =
      <CatalogueInstallReason, (String, bool)>{
    CatalogueInstallReason.sourceFailed: ('Update interrupted', true),
    CatalogueInstallReason.pointerInvalid: (
      'Update could not be verified',
      true
    ),
    CatalogueInstallReason.manifestHashMismatch: (
      'Update could not be verified',
      true
    ),
    CatalogueInstallReason.manifestRejected: (
      'Update could not be verified',
      true
    ),
    CatalogueInstallReason.lengthMismatch: (
      'Update could not be verified',
      true
    ),
    CatalogueInstallReason.hashMismatch: ('Update could not be verified', true),
    CatalogueInstallReason.stagingInvalid: (
      'Update could not be verified',
      true
    ),
    CatalogueInstallReason.lowDisk: ('Free space to update', false),
    CatalogueInstallReason.spaceUnknown: (
      'Free space could not be checked. The installed release stays available.',
      false
    ),
    CatalogueInstallReason.storageFailed: (
      'Update could not be saved. The installed release stays available.',
      true
    ),
    CatalogueInstallReason.releaseConflict: (
      'This release is already installed',
      false
    ),
    CatalogueInstallReason.readersActive: (
      'Update paused while the catalogue is in use',
      true
    ),
    CatalogueInstallReason.noRollbackTarget: (
      'No earlier release is available',
      false
    ),
    CatalogueInstallReason.rollbackNotOlder: (
      'That release is newer than the installed one',
      false
    ),
    CatalogueInstallReason.unknownPack: (
      'That pack is not in this release',
      false
    ),
    CatalogueInstallReason.packDependencyMissing: (
      'That pack needs another pack first',
      false
    ),
    CatalogueInstallReason.packRequired: ('Another pack needs this one', false),
    CatalogueInstallReason.releaseMismatch: (
      'That pack is for a different release',
      false
    ),
    CatalogueInstallReason.noActiveRelease: (
      'No release is installed yet',
      false
    ),
  };

  test('every install reason has a decided note', () {
    expect(notes.keys.toSet(), CatalogueInstallReason.values.toSet());
  });

  for (final CatalogueInstallReason reason in CatalogueInstallReason.values) {
    testWidgets('says the right thing for ${reason.name}',
        (WidgetTester tester) async {
      final (String lead, bool retry) = notes[reason]!;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: CatalogueStatusExample(
        envelope: prior,
        updateFailure: CatalogueInstallException(reason),
        onRetry: () {},
      ))));
      expect(find.bySemanticsLabel('$lead · Showing release $_release'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Retry'),
          retry ? findsOneWidget : findsNothing);
    });
  }

  for (final (CatalogueManifestReason manifestReason, String lead, bool retry)
      in <(CatalogueManifestReason, String, bool)>[
    (CatalogueManifestReason.malformed, 'Update could not be verified', true),
    (
      CatalogueManifestReason.clientIncompatible,
      'Update needs a newer app',
      false
    ),
    (
      CatalogueManifestReason.unsupportedSchema,
      'Update needs a newer app',
      false
    ),
  ]) {
    testWidgets('says the right thing for a rejected manifest: $manifestReason',
        (WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: CatalogueStatusExample(
        envelope: prior,
        updateFailure: CatalogueInstallException(
            CatalogueInstallReason.manifestRejected, null, manifestReason),
        onRetry: () {},
      ))));
      expect(find.bySemanticsLabel('$lead · Showing release $_release'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Retry'),
          retry ? findsOneWidget : findsNothing);
    });
  }

  for (final String label in <String>[
    'Detail unavailable offline',
    'Object not found',
    'Fixture Pack Object detail cleared',
  ]) {
    testWidgets('distinguishes $label from the other missing-detail states',
        (WidgetTester tester) async {
      final bool evicted = label.endsWith('cleared');
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: CatalogueStatusExample(
        envelope: evicted
            ? const DataEnvelope<CelestialObject>.failed(FailureReason.offline)
            : label == 'Object not found'
                ? absence
                : missing,
        evictedObjectName: evicted ? evictedName : null,
        onRetry: () {},
      ))));
      expect(find.text(label), findsOneWidget);
      expect(find.bySemanticsLabel('Retry'),
          evicted ? findsOneWidget : findsNothing);
      if (evicted) {
        expect(find.textContaining('still find it in search'), findsOneWidget);
      } else if (label == 'Detail unavailable offline') {
        expect(find.textContaining('Release $_release'), findsOneWidget);
      }
    });
  }
}
