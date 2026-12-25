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

  group('the full catalogue row', () {
    Future<SkySearchIndex> index(WidgetTester tester) async {
      final SkyCatalogue catalogue = (await tester.runAsync(
          () => SkyCatalogue.open(rootBundle, DateTime.utc(2026, 12, 8))))!;
      return SkySearchIndex(catalogue);
    }

    /// Opens the sheet and returns what it closes with.
    Future<void> open(WidgetTester tester, SkySearchIndex index,
        void Function(SkySearchOutcome? outcome) done) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (BuildContext context) {
          return Scaffold(
              body: TextButton(
            onPressed: () async {
              done(await showModalBottomSheet<SkySearchOutcome>(
                context: context,
                isScrollControlled: true,
                builder: (_) => SkySearchSheet(index: index),
              ));
            },
            child: const Text('Open'),
          ));
        }),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('is absent for an empty field and shown for any text, with or without Map results',
        (WidgetTester tester) async {
      final SkySearchIndex search = await index(tester);
      await open(tester, search, (SkySearchOutcome? _) {});
      expect(find.text('Search the full catalogue'), findsNothing);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pumpAndSettle();
      expect(find.text('Search the full catalogue'), findsNothing,
          reason: 'blank text is empty text');

      await tester.enterText(find.byType(TextField), 'Jupi');
      await tester.pumpAndSettle();
      expect(find.text('Jupiter'), findsOneWidget);
      expect(find.text('Search the full catalogue'), findsOneWidget);
      expect(find.text('Opens Objects with "Jupi"'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzzzqx');
      await tester.pumpAndSettle();
      expect(find.text('No matching objects'), findsOneWidget);
      expect(find.text('Search the full catalogue'), findsOneWidget,
          reason: 'the footer is there when the Map found nothing');
      // The footer is after the results list.
      expect(tester.getTopLeft(find.text('Search the full catalogue')).dy,
          greaterThan(tester.getTopLeft(find.text('No matching objects')).dy));
    });

    testWidgets('closes the sheet with a distinct outcome carrying the raw text, and leaves the history alone',
        (WidgetTester tester) async {
      final SkySearchIndex search = await index(tester);
      await search.remember(search.search('Sirius').first);
      final List<String> before =
          search.recents.map((SkySearchTarget t) => t.id).toList();
      SkySearchOutcome? outcome;
      await open(tester, search, (SkySearchOutcome? o) => outcome = o);
      const String typed = '  C/2025 R3 & "x" 50%+ ';
      await tester.enterText(find.byType(TextField), typed);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search the full catalogue'));
      await tester.pumpAndSettle();
      expect(outcome, isA<SkySearchCatalogue>());
      expect((outcome! as SkySearchCatalogue).text, typed,
          reason: 'the raw text, never rewritten');
      expect(outcome, isNot(isA<SkySearchTarget>()));
      expect(find.byType(SkySearchSheet), findsNothing);
      expect(search.recents.map((SkySearchTarget t) => t.id), before,
          reason: 'the Map remembers nothing for a hand-over');
    });

    testWidgets('a Map pick still closes with its target', (WidgetTester tester) async {
      final SkySearchIndex search = await index(tester);
      SkySearchOutcome? outcome;
      await open(tester, search, (SkySearchOutcome? o) => outcome = o);
      await tester.enterText(find.byType(TextField), 'Jupi');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jupiter'));
      await tester.pumpAndSettle();
      expect(outcome, isA<SkySearchTarget>());
      expect((outcome! as SkySearchTarget).name, 'Jupiter');
    });
  });
}
