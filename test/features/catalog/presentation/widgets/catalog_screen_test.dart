// The Objects screen as the owner left it after the Phase 18 UAT (see 18-UI-SPEC.md, "Post-UAT amendments"):
// the title Celestial Objects, the category tabs under the search field, the list of the chosen category, the tabs
// hidden while the field is focused or holds text, the Clear tile that stays while the field is focused, and the
// answers for typed text: matching rows, or "No results found". The repositories are fakes, so no network, disk,
// plugin or real timer is involved.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;

const CelestialObject _mars = CelestialObject(
    id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: '', magnitude: 1, ephemerisId: 4);
const CelestialObject _sirius =
    CelestialObject(id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46);

/// Lists one planet and one star, and nothing else.
class _Catalog implements ICatalogRepository {
  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) async =>
      Right<Failure, List<CelestialObject>>(<CelestialObject>[
        if (type == CelestialType.planet) _mars,
        if (type == CelestialType.star) _sirius,
      ]);

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async =>
      const Right<Failure, List<CelestialObject>>(<CelestialObject>[_mars, _sirius]);

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async =>
      const Left<Failure, CelestialObject>(CacheFailure('none'));

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) => throw UnimplementedError();
}

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final ProviderContainer container = ProviderContainer(overrides: <Override>[
    catalogRepositoryProvider.overrideWithValue(_Catalog()),
    astrContextProvider.overrideWith(() => FixedObserver(const GeoLocation(latitude: 28.6, longitude: 77.2))),
    // A row asks for its rise and set and its verdict: neither is the subject here.
    objectEventsStateProvider.overrideWith((Ref ref, ObjectEventsKey key) => const CurrentInput<ObjectEvents>.pending(null)),
    catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) => null),
    catalogueSearchRepositoryProvider.overrideWith((Ref ref) => CatalogueSearchRepository(
          locals: <CatalogueLocalSource>[PopularLocalSource(ref.watch(cataloguePopularIndexProvider))],
          remotes: const <CatalogueRemoteSource>[],
        )),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MaterialApp(home: CatalogScreen())));
  for (int i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The category tabs, by their first word. They scroll sideways, so only the first few are built at 390 wide.
Finder get _tabs => find.text('Planets');

void main() {
  setUpAll(tz_data.initializeTimeZones);

  testWidgets('the screen is titled Celestial Objects with the field and the category tabs under it', (WidgetTester tester) async {
    await _open(tester);

    expect(find.text('Celestial Objects'), findsOneWidget);
    expect(find.text('Explore the cosmos'), findsOneWidget);
    expect(find.text('Search the catalogue'), findsWidgets);
    for (final String tab in <String>['Planets', 'Satellites', 'Stars']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
  });

  testWidgets('an empty field lists the chosen category, and choosing another changes the list', (WidgetTester tester) async {
    await _open(tester);

    expect(find.text('Mars'), findsOneWidget, reason: 'Planets is the first category');
    expect(find.text('Sirius'), findsNothing);

    await tester.tap(find.text('Stars'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sirius'), findsOneWidget);
    expect(find.text('Mars'), findsNothing);
  });

  testWidgets('focusing the field hides the category tabs, and its Clear tile ends the focus', (WidgetTester tester) async {
    await _open(tester);
    expect(_tabs, findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(_tabs, findsNothing, reason: 'a focused field shows just the list');
    expect(find.bySemanticsLabel('Clear'), findsOneWidget, reason: 'the Clear tile stays while the field is focused, even empty');

    await tester.tap(find.bySemanticsLabel('Clear'));
    await tester.pump();
    expect(_tabs, findsOneWidget, reason: 'Clear on an empty field is the same as pressing outside it');
  });

  testWidgets('typing shows the matching rows, and hides the tabs', (WidgetTester tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'mars');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.widgetWithText(AstrListRow, 'Mars'), findsOneWidget);
    expect(find.text('Sirius'), findsNothing);
    expect(_tabs, findsNothing);
  });

  testWidgets('a query that matches nothing says only "No results found"', (WidgetTester tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(AstrStatus), findsOneWidget);
    expect(find.text('No results found'), findsOneWidget);
    // The scope line, per-source pills and the old "Search online" rows are gone.
    expect(find.textContaining('Searched'), findsNothing);
    expect(find.textContaining('Search online'), findsNothing);
    expect(find.textContaining('Nothing matched'), findsNothing);
  });
}
