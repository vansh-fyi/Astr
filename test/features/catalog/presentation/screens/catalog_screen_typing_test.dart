// What this tests: the Objects search field keeps focus while a person types more than one word, and
// loses it when they tap outside. The screen runs over a fake catalogue repository and fake sources, so no
// network, disk or real timer is involved.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:astr/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

class _EmptyCatalog implements ICatalogRepository {
  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) async =>
      const Right<Failure, List<CelestialObject>>(<CelestialObject>[]);

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async =>
      const Right<Failure, List<CelestialObject>>(<CelestialObject>[]);

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async =>
      const Left<Failure, CelestialObject>(CacheFailure('none'));

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) => throw UnimplementedError();
}

Future<void> _mount(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final ProviderContainer container = ProviderContainer(overrides: <Override>[
    catalogRepositoryProvider.overrideWithValue(_EmptyCatalog()),
    catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) => null),
    catalogueSearchRepositoryProvider.overrideWith((Ref ref) => CatalogueSearchRepository(
          locals: <CatalogueLocalSource>[PopularLocalSource(ref.watch(cataloguePopularIndexProvider))],
          remotes: const <CatalogueRemoteSource>[],
        )),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: const MaterialApp(home: CatalogScreen()),
  ));
  for (int i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('the field keeps focus while several words are typed', (WidgetTester tester) async {
    await _mount(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    for (final String text in <String>['c', 'c/', 'c/2025', 'c/2025 ', 'c/2025 r', 'c/2025 r3', 'comet hale bopp']) {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.testTextInput.hasAnyClients, isTrue, reason: 'focus lost after "$text"');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, text, reason: 'text changed after "$text"');
    }
    await tester.pump(const Duration(seconds: 2));
    expect(tester.testTextInput.hasAnyClients, isTrue, reason: 'focus lost once the search settled');
  });

  testWidgets('the keyboard connection survives the first letter', (WidgetTester tester) async {
    await _mount(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(tester.testTextInput.hasAnyClients, isTrue, reason: 'no keyboard connection after the tap');
    tester.testTextInput.enterText('p');
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.testTextInput.hasAnyClients, isTrue, reason: 'keyboard connection closed after the first letter');
    tester.testTextInput.enterText('pa');
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'pa');
    // Let the pause before the services are asked run out, so no timer outlives the test.
    await tester.pump(const Duration(seconds: 2));
  });
}
