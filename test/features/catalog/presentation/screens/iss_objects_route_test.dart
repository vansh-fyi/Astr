// Phase 17 ISS-01 and Phase 18 plan 01 (CAT-03, CAT-04): the Objects search
// finds a Popular object or the International Space Station by an exact name
// and opens its page only when a row is tapped. One identity, one detail route,
// one Recents visit per route entry; typing, clearing and editing write none.
// Real router, Objects screen, detail screen, notifier and Recents providers
// over real Hive boxes; only the observer, the sky maths and the startup gates
// are replaced, and every provider of orbits or lookups is counted so that a
// call from raw input would fail here. Nothing touches a network.
import 'dart:async';
import 'dart:io';

import 'package:astr/app/router/app_router.dart';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/natural_satellite_data.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_active_satellites.dart';
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart' show CelestrakActiveCopy, ISavedActiveGroup;
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/identity/catalog_lookup.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_lookup.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_provider_registry.dart' show CatalogueSearchClearance;
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart'
    show catalogueActiveSatellitesSourceProvider, catalogueSearchClearanceProvider;
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/providers/startup_intro_provider.dart';
import 'package:astr/hive/hive.dart' show openCatalogueOwnedBoxes;
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:hive_ce/hive.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../../navigation/navigation_test.dart'
    show
        FakeAstrContextNotifier,
        FakeObservingEphemeris,
        MockAstronomyNotifier,
        MockInitializationNotifier,
        MockLocationService,
        MockSettingsNotifier,
        MockTosNotifier,
        MockVisibilityNotifier,
        MockWeatherNotifier;
import 'iss_tracking_route_cases.dart';

/// The sequence has already played.
class _IntroDone extends StartupIntroNotifier {
  @override
  bool build() => true;
}

/// A fixed projection for the station. The shipped station now asks for its
/// element set when its route opens, and this test is about the exact local
/// lookup, which asks no provider, so the projection is not the real one.
class _FixedIssTracking extends StateNotifier<IssTracking> implements IssTrackingController {
  // ignore: use_super_parameters
  _FixedIssTracking() : super(const IssTracking.pending());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The bundled repository, remembering every id a detail asked for.
class _RecordingRepository implements ICatalogRepository {
  final ICatalogRepository _inner = CatalogRepositoryImpl();
  final List<String> asked = <String>[];

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) {
    asked.add(id);
    return _inner.getObjectData(id);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) =>
      _inner.getObjectsByType(type);
  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() => _inner.getAllObjects();
  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) => _inner.getObjectById(id);
}

/// The exact lookup contract, recording what it is asked. The Objects search asks it for an explicit
/// designation only (`NORAD 25544` is `norad:25544`), never for raw text, a name or a bare number; it
/// answers `unavailable`, so a row can only come from the bundled Popular objects.
class _CountingLookup implements ICatalogLookup {
  final List<String> asked = <String>[];

  /// Everything the search asked that was not an explicit designation (`NORAD 25544`, `NGC 224`): raw
  /// text, a name or a bare number would show here.
  List<String> get calls => <String>[
        for (final String a in asked)
          if (!a.startsWith('id:') && !RegExp(r'^(norad|ngc|messier|ic|pgc|hip|satcat):').hasMatch(a)) a
      ];

  /// The identities asked for by ID. The Objects search never asks one; an opened detail route asks for
  /// the canonical ID it was entered with (18-10), so these are exactly the objects that were opened.
  List<String> get ids => <String>[
        for (final String a in asked)
          if (a.startsWith('id:')) a
      ];

  @override
  Future<CatalogLookup> resolveAlias(NamespacedAlias alias) async {
    asked.add('${alias.namespaceWire}:${alias.key}');
    return const CatalogUnavailable(FailureReason.persistenceFailure);
  }

  @override
  Future<CatalogLookup> resolveId(ObjectId id) async {
    asked.add('id:${id.value}');
    return const CatalogUnavailable(FailureReason.persistenceFailure);
  }
}

/// The Sky Map has saved no active satellites. The Objects search now reads that saved copy (D-08), which
/// goes through the orbit clients; this test is about the exact local lookup, which builds none, so the
/// copy is absent here and the orbit-client counter below still proves the lookup asks no provider.
class _NoSavedActive implements ISavedActiveGroup {
  const _NoSavedActive();

  @override
  Future<DateTime?> savedActiveGroupRequestedAt() async => null;

  @override
  Future<CelestrakActiveCopy?> savedActiveGroup() async => null;
}

final ObjectId _issId = ObjectId.parse(kIssObjectId);

void main() {
  setUpAll(tz_data.initializeTimeZones);

  group('identity', () {
    test('the station is one hosted Astr ID that no ledger line or moon holds', () {
      expect(_issId.scope, ObjectIdScope.hosted);
      expect(LegacyIdTable.genesis.entryFor(_issId), isNull);
      expect(File('docs/data/catalogue-id-ledger.jsonl').readAsStringSync(), isNot(contains(kIssObjectId)));
      expect(naturalSatelliteData.map((NaturalSatelliteData moon) => moon.idText), isNot(contains(kIssObjectId)));
    });

    test('the bundled catalogue answers it by id and lists it under Satellites after the Moon, but not in the seed', () async {
      final CatalogRepositoryImpl repository = CatalogRepositoryImpl();
      final DataEnvelope<CelestialObject> answer = await repository.getObjectData(kIssObjectId);
      expect(answer.availability, Availability.available);
      expect(answer.payload!.id, kIssObjectId);
      expect(answer.payload!.name, 'International Space Station');
      expect(answer.payload!.type, CelestialType.satellite);

      final List<CelestialObject> all = (await repository.getAllObjects()).getOrElse((_) => <CelestialObject>[]);
      expect(all, hasLength(138));
      expect(all.map((CelestialObject o) => o.id), isNot(contains(kIssObjectId)), reason: 'it is not a seed row');

      // It is listed under Satellites: the Moon first, then the station (owner-directed, Phase 18 UAT).
      final List<CelestialObject> satellites =
          (await repository.getObjectsByType(CelestialType.satellite)).getOrElse((_) => <CelestialObject>[]);
      expect(satellites.take(2).map((CelestialObject o) => o.id), <String>['moon', kIssObjectId]);
    });

    test('the lookup contract answers NORAD 25544 and the id with that one identity', () async {
      final Directory root = Directory.systemTemp.createTempSync('astr-iss-lookup-');
      addTearDown(() => root.deleteSync(recursive: true));
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        catalogueRootResolverProvider.overrideWithValue(() async => root),
      ]);
      addTearDown(container.dispose);
      final ICatalogLookup lookup = container.read(catalogLookupProvider);
      final NamespacedAlias norad = NamespacedAlias.tryCreate(
          namespaceWire: 'norad', text: '25544', key: '25544', normaliserVersion: 'alias-1')!;

      for (final CatalogLookup answer in <CatalogLookup>[await lookup.resolveAlias(norad), await lookup.resolveId(_issId)]) {
        final CatalogObject object = (answer as CatalogResolved).object;
        expect(object.id, _issId);
        expect(object.family, ObjectFamily.artificialSatellite);
        expect(object.displayName, 'International Space Station');
      }
    });

    test('the three names are one match, whatever the case and the spacing', () {
      for (final String name in <String>[
        'ISS', 'iss', 'Iss', '  ISS  ', 'iss\n',
        'International Space Station', 'international space station', '  INTERNATIONAL   Space Station ',
        'NORAD 25544', 'norad 25544', ' Norad  25544\t',
      ]) {
        expect(exactIssMatch(name), (id: kIssObjectId, name: 'International Space Station', designation: 'NORAD 25544'),
            reason: '"$name"');
      }
    });

    test('nothing else is a match: no part, longer text, bare or other number', () {
      for (final String other in <String>[
        '', ' ', 'IS', 'I SS', 'ISSS', 'İSS', 'The ISS', 'ISS Zarya', 'ISS (ZARYA)', 'Vega',
        'Space Station', 'International Space', 'InternationalSpaceStation', 'International Space Stations',
        '25544', 'NORAD', 'NORAD25544', 'NORAD-25544', 'NORAD 025544', 'NORAD 25545', 'SATCAT 25544',
      ]) {
        expect(exactIssMatch(other), isNull, reason: '"$other"');
      }
    });
  });

  group('the Objects route', () {
    late Directory hiveDirectory;
    late _RecordingRepository repository;
    late _CountingLookup lookup;
    late int orbitClients;

    setUp(() {
      hiveDirectory = Directory.systemTemp.createTempSync('astr-iss-route-');
      repository = _RecordingRepository();
      lookup = _CountingLookup();
      orbitClients = 0;
    });
    tearDown(() => hiveDirectory.deleteSync(recursive: true));

    ProviderContainer container(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

    /// Lets real file and Hive work finish, then the frames that depend on it.
    Future<void> settleIo(WidgetTester tester) async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    /// Runs [action] to completion while real time passes and frames pump.
    Future<void> drive(WidgetTester tester, Future<void> action) async {
      bool done = false;
      unawaited(action.then((_) => done = true));
      for (int i = 0; i < 400 && !done; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(done, isTrue, reason: 'the storage work finished');
    }

    /// The app's router at `/catalog`, on a phone-sized view.
    Future<void> app(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.runAsync(() async {
        Hive.init(hiveDirectory.path);
        await openCatalogueOwnedBoxes();
      });
      final ProviderContainer scope = ProviderContainer(overrides: <Override>[
        // Rows are identity only in this route: the visibility tag has its own cases (18-12).
        catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) => null),
        // A name is asked of every service in the background; this route asks none.
        catalogueSearchClearanceProvider.overrideWithValue(const CatalogueSearchClearance.none()),
        locationServiceProvider.overrideWithValue(MockLocationService()),
        astrContextProvider.overrideWith(FakeAstrContextNotifier.new),
        weatherProvider.overrideWith(MockWeatherNotifier.new),
        astronomyProvider.overrideWith(MockAstronomyNotifier.new),
        observingEphemerisProvider.overrideWithValue(FakeObservingEphemeris()),
        visibilityProvider.overrideWith((Ref ref) => MockVisibilityNotifier()),
        bortleProvider.overrideWithValue(BortleScale.class4),
        settingsNotifierProvider.overrideWith(MockSettingsNotifier.new),
        tosNotifierProvider.overrideWith(MockTosNotifier.new),
        initializationNotifierProvider.overrideWith(MockInitializationNotifier.new),
        startupIntroProvider.overrideWith(_IntroDone.new),
        catalogRepositoryProvider.overrideWithValue(repository),
        catalogLookupProvider.overrideWithValue(lookup),
        catalogueActiveSatellitesSourceProvider
            .overrideWithValue(ActiveSatellitesLocalSource(saved: const _NoSavedActive())),
        orbitProviderClientsProvider.overrideWith((Ref ref) {
          orbitClients++;
          throw StateError('The exact local lookup asks no provider');
        }),
        issTrackingProvider(_issId).overrideWith((Ref ref) => _FixedIssTracking()),
      ]);
      addTearDown(scope.dispose);
      scope.read(goRouterProvider).go('/catalog');
      await tester.pumpWidget(UncontrolledProviderScope(
        container: scope,
        child: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? child) =>
                MaterialApp.router(routerConfig: ref.watch(goRouterProvider))),
      ));
      await settleIo(tester);
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await settleIo(tester);
    }

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Back').evaluate().isEmpty
          ? find.bySemanticsLabel('Back')
          : find.byTooltip('Back'));
      await settleIo(tester);
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await drive(tester, Hive.close());
    }

    ObjectDetailScreen detail(WidgetTester tester) =>
        tester.widget<ObjectDetailScreen>(find.byType(ObjectDetailScreen));

    Finder issRow() => find.widgetWithText(AstrListRow, 'International Space Station');

    ObjectId canonical(String slug) => LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, slug)!;

    testWidgets('typing ISS shows its row and opens nothing; a tap opens the canonical route with one visit',
        (WidgetTester tester) async {
      await app(tester);
      expect(find.byType(CatalogScreen), findsOneWidget);
      expect(repository.asked, isEmpty);

      await type(tester, 'ISS');
      // D-02: a match is only a row. Typing opened nothing and wrote nothing.
      expect(find.byType(ObjectDetailScreen), findsNothing);
      expect(issRow(), findsOneWidget);
      expect(find.text('NORAD 25544 · Satellite'), findsOneWidget);
      expect(repository.asked, isEmpty);
      expect(lookup.ids, isEmpty, reason: 'typing asks for no identity by ID');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, isEmpty);

      await tester.tap(issRow());
      await settleIo(tester);
      expect(find.byType(ObjectDetailScreen), findsOneWidget);
      expect(detail(tester).objectId, kIssObjectId);
      expect(repository.asked, <String>[kIssObjectId], reason: 'the raw text is never asked for');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[_issId]);
      expect(container(tester).read(catalogueIdentityNotesProvider)!.read(_issId)!.name, 'International Space Station');

      // Back keeps the Objects screen, its text and the row.
      await back(tester);
      expect(find.byType(ObjectDetailScreen), findsNothing);
      expect(issRow(), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'ISS');

      // Editing the spacing of a name that matches opens nothing and writes nothing.
      await type(tester, 'iss ');
      expect(find.byType(ObjectDetailScreen), findsNothing);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[_issId]);

      await tester.tap(issRow());
      await settleIo(tester);
      expect(detail(tester).objectId, kIssObjectId);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[_issId],
          reason: 'a second visit keeps one slot');
      expect(lookup.calls, isEmpty);
      expect(orbitClients, 0);
      await finish(tester);
    });

    testWidgets('the long name and the NORAD number are the same row, the same page and one slot',
        (WidgetTester tester) async {
      await app(tester);
      final List<String> names = <String>['  international space station  ', 'NORAD 25544', 'International Space Station', 'norad 25544'];
      for (final String name in names) {
        await type(tester, '');
        await type(tester, name);
        expect(find.byType(ObjectDetailScreen), findsNothing, reason: name);
        expect(issRow(), findsOneWidget, reason: name);
        await tester.tap(issRow());
        await settleIo(tester);
        expect(detail(tester).objectId, kIssObjectId, reason: name);
        expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[_issId], reason: name);
        await back(tester);
        expect(issRow(), findsOneWidget, reason: name);
      }
      expect(repository.asked.toSet(), <String>{kIssObjectId}, reason: 'the raw text is never asked for');
      expect(lookup.calls, isEmpty);
      expect(orbitClients, 0);
      await finish(tester);
    });

    testWidgets('an unrelated query shows no station row, opens nothing and asks nothing', (WidgetTester tester) async {
      await app(tester);
      for (final String query in <String>['ISS Zarya', '25544', 'IS', 'Space Station', 'NORAD 25545', 'NORAD', 'Intern']) {
        await type(tester, query);
        expect(find.byType(ObjectDetailScreen), findsNothing, reason: query);
        expect(issRow(), findsNothing, reason: query);
        if (query == '25544') {
          // A bare number is never guessed: the person is asked what it is, and nothing is opened or asked.
          expect(find.text('Choose what 25544 is'), findsOneWidget, reason: query);
        } else if (query == 'NORAD') {
          // With all 88 constellations listed, Dorado is a spelling away: a suggestion a tap alone would open.
          expect(find.text('Did you mean'), findsOneWidget, reason: query);
          expect(find.text('Dorado'), findsOneWidget, reason: query);
        } else {
          expect(find.text('No results found'), findsOneWidget, reason: query);
        }
      }
      expect(repository.asked, isEmpty);
      expect(lookup.calls, isEmpty);
      expect(orbitClients, 0);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, isEmpty);
      expect(find.byType(AstrGlassTextField), findsOneWidget);
      await finish(tester);
    });

    /// The titles of the rows on screen, top to bottom.
    List<String> rowTitles(WidgetTester tester) =>
        tester.widgetList<AstrListRow>(find.byType(AstrListRow)).map((AstrListRow row) => row.title).toList();

    Finder heading(String label) => find.descendant(of: find.byType(AstrSectionHeader), matching: find.text(label));

    /// Opens [name] from its row for [query], then comes back to the list.
    Future<void> visit(WidgetTester tester, String query, String name) async {
      await type(tester, query);
      await tester.tap(find.widgetWithText(AstrListRow, name));
      await settleIo(tester);
      expect(find.byType(ObjectDetailScreen), findsOneWidget, reason: query);
      await back(tester);
    }

    /// Taps the field so it has focus: the Recents show (when there are any), with no heading.
    Future<void> focusField(WidgetTester tester) async {
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await settleIo(tester);
    }

    testWidgets('a focused empty field lists Recents, newest first, with no heading; the category list before the first visit',
        (WidgetTester tester) async {
      await app(tester);
      // Before any visit a focused field still shows the category list: there are no Recents to show.
      await focusField(tester);
      expect(heading('Recents'), findsNothing);
      expect(rowTitles(tester).first, 'Mercury', reason: 'the first row of the first category, Planets');

      await visit(tester, 'ISS', 'International Space Station');
      await visit(tester, 'NGC 224', 'Andromeda Galaxy (M31)');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents,
          <ObjectId>[canonical('andromeda-galaxy'), _issId]);

      // Clearing the field and focusing it shows Recents, newest first, and no heading.
      await type(tester, '');
      await focusField(tester);
      expect(heading('Recents'), findsNothing, reason: 'the list is the Recents, unlabelled (owner-directed)');
      expect(rowTitles(tester).take(2), <String>['Andromeda Galaxy (M31)', 'International Space Station']);
      expect(find.byType(ObjectDetailScreen), findsNothing, reason: 'clearing is not a visit');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents,
          <ObjectId>[canonical('andromeda-galaxy'), _issId]);

      // A Recents row opens its object and moves it to the top: one slot each.
      await tester.tap(find.widgetWithText(AstrListRow, 'International Space Station').first);
      await settleIo(tester);
      expect(detail(tester).objectId, kIssObjectId);
      await back(tester);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents,
          <ObjectId>[_issId, canonical('andromeda-galaxy')]);
      await focusField(tester);
      expect(rowTitles(tester).take(2), <String>['International Space Station', 'Andromeda Galaxy (M31)']);
      expect(lookup.calls, isEmpty);
      expect(orbitClients, 0);
      await finish(tester);
    });

    testWidgets('the three station names are one Recent that survives a restart', (WidgetTester tester) async {
      await app(tester);
      for (final String name in <String>['ISS', 'International Space Station', 'NORAD 25544']) {
        await visit(tester, name, 'International Space Station');
      }
      await visit(tester, 'M42', 'Orion Nebula (M42)');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents,
          <ObjectId>[canonical('orion-nebula'), _issId], reason: 'three aliases, one slot');
      await finish(tester);

      // A new run over the same storage lists them again when the field is focused.
      await app(tester);
      await focusField(tester);
      expect(heading('Recents'), findsNothing);
      expect(rowTitles(tester).take(2), <String>['Orion Nebula (M42)', 'International Space Station']);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents,
          <ObjectId>[canonical('orion-nebula'), _issId]);
      await finish(tester);
    });

    // Phase 18 plan 01, the tracer: one Popular object from a text edit to the
    // observer's detail, through the app's own router and providers.
    testWidgets('M31 and NGC 224 show the Andromeda Galaxy at once; a tap opens its detail with one visit',
        (WidgetTester tester) async {
      await app(tester);
      final ObjectId andromeda = canonical('andromeda-galaxy');

      for (final String text in <String>['M31', 'm 31', 'NGC 224', 'ngc224']) {
        await type(tester, '');
        // The row is there in the frame after the edit: no wait on a network or a disk.
        await tester.enterText(find.byType(TextField), text);
        await tester.pump();
        expect(find.widgetWithText(AstrListRow, 'Andromeda Galaxy (M31)'), findsOneWidget, reason: text);
        expect(find.byType(ObjectDetailScreen), findsNothing, reason: text);
        expect(repository.asked, isEmpty, reason: text);
        expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, isEmpty, reason: 'editing is not a visit: $text');
      }
      expect(find.text('NGC 224 · Galaxy'), findsOneWidget);

      // Clearing is not a visit either.
      await type(tester, '');
      expect(find.byType(ObjectDetailScreen), findsNothing);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, isEmpty);

      await type(tester, 'NGC 224');
      await tester.tap(find.widgetWithText(AstrListRow, 'Andromeda Galaxy (M31)'));
      await settleIo(tester);
      expect(find.byType(ObjectDetailScreen), findsOneWidget);
      expect(container(tester).read(goRouterProvider).routerDelegate.currentConfiguration.last.matchedLocation, '/catalog/${andromeda.value}',
          reason: 'the canonical ID is the URI');
      // The route takes the canonical ID and maps it to the seed key the repository reads.
      expect(detail(tester).objectId, 'andromeda-galaxy');
      expect(repository.asked, <String>['andromeda-galaxy'], reason: 'the raw text is never asked for');
      // The observer's existing readout settles over the fixture observer.
      expect(tester.widget<AstrEventTimes>(find.byType(AstrEventTimes)).state, AstrDataState.data);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[andromeda],
          reason: 'one route entry is one visit');
      expect(lookup.calls, isEmpty);
      expect(orbitClients, 0);
      await finish(tester);
    });

  });

  // Phase 17 plan 09: the tracking on the same route, over the production graph.
  defineIssTrackingRouteTests();
}
