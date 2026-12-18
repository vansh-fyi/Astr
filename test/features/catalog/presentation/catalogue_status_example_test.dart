import 'dart:convert';
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_disk_space.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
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

void main() {
  late DataEnvelope<CelestialObject> retained;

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
    await container
        .read(installedCatalogueProvider)
        .install(DirectoryCatalogueSource(Directory(bucket)));
    final DataEnvelope<CelestialObject> installed =
        await container.read(catalogRepositoryProvider).getObjectData(_id);
    expect(installed.availability, Availability.available);
    expect(installed.provenance?.release, _release);
    expect(installed.provenance?.hash, summary['manifest_sha256']);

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
    final ObjectId id = ObjectId.parse(_id);
    final RecentsVisitOutcome visit =
        await store.visit(id, sequence: store.nextVisitSequence());
    expect(visit, isA<RecentsVisited>());
    final CatalogueOwnedCache owned = CatalogueOwnedCache(
      store: store,
      fetchedBox: fetched,
      calculationBox: calculations,
    );
    final Provenance provenance = installed.provenance!;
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
        jsonEncode(<String, Object?>{'id': installed.payload!.id});
    expect(await owned.putFetched(ticket, key, record), RetainOutcome.retained);
    expect(owned.readFetched(ticket, key), record);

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
}
