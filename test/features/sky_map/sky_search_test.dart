import 'dart:io';

import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/sky_map/sky_catalogue.dart';
import 'package:astr/features/sky_map/sky_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('search matches designations and remembers ten unique targets on disk',
      () async {
    final Directory folder =
        await Directory.systemTemp.createTemp('sky-search-');
    Hive.init(folder.path);
    addTearDown(() async {
      await Hive.close();
      await folder.delete(recursive: true);
    });
    await Hive.openBox<String>('prefs');
    final SkyCatalogue catalogue =
        await SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8));
    final SkySearchIndex index = SkySearchIndex(
      catalogue,
      deepSky: (await CatalogRepositoryImpl().getAllObjects()).getOrElse(
        (_) => throw StateError('Bundled catalogue unavailable'),
      ),
    );
    for (final String name in <String>[
      'ISS',
      'International Space Station',
      'norad 25544',
      '25544'
    ]) {
      expect(index.search(name).first.id, kIssObjectId);
    }
    await index.remember(index.search('ISS').first);
    expect(SkySearchIndex(catalogue).recents.first.id, kIssObjectId);
    expect(index.search('M31').first.name, 'Andromeda Galaxy (M31)');
    expect(index.search('M31').first.direction, isNotNull);
    expect(index.search('hip-32349').first.name, 'Sirius');
    expect(index.search('UMa').first.name, 'Ursa Major');
    final List<SkySearchTarget> entries = index.search('HIP').take(11).toList();
    for (final SkySearchTarget entry in entries) {
      await index.remember(entry);
    }
    await index.remember(entries[5]);
    await Hive.close();
    await Hive.openBox<String>('prefs');
    final List<SkySearchTarget> recents = SkySearchIndex(catalogue).recents;
    expect(recents.length, 10);
    expect(recents.first.id, entries[5].id);
    expect(recents.map((SkySearchTarget t) => t.id).toSet(), hasLength(10));
    expect(recents.map((SkySearchTarget t) => t.id),
        isNot(contains(entries.first.id)));
  });

  testWidgets('search sheet shows recents and returns the chosen target',
      (WidgetTester tester) async {
    final SkyCatalogue catalogue = (await tester.runAsync(
        () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
    final SkySearchIndex index = SkySearchIndex(catalogue);
    await index.remember(index.search('Sirius').first);
    SkySearchTarget? selected;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (BuildContext context) {
        return Scaffold(
            body: TextButton(
          onPressed: () async {
            selected = await showModalBottomSheet<SkySearchTarget>(
              context: context,
              isScrollControlled: true,
              builder: (_) => SkySearchSheet(index: index),
            );
          },
          child: const Text('Open'),
        ));
      }),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Recents'), findsOneWidget);
    expect(find.text('Sirius'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Jupi');
    await tester.pumpAndSettle();
    expect(find.text('Sirius'), findsNothing);
    await tester.tap(find.text('Jupiter'));
    await tester.pumpAndSettle();
    expect(selected?.name, 'Jupiter');
  });
}
