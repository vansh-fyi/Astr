// Phase 19 acceptance (plan 19-25, D-09, UX-02) of Objects and object detail: the state cells that the audit in
// .planning/ui-reviews/phase-19/astr-19-25-evidence.md found uncovered by the Phase 18 tests. Nothing here changes
// a screen; the Phase 18 look is intended (18-POST-UAT-CHANGES.md) and these tests only pin what it already says.
//
//   1. Object detail, polar or no rise and set: both cells are `--:--` with exactly one short pill, never a time.
//   2. An Objects row, the same polar day, in the row's own words.
//   3. The Objects screen: loading, error, empty, and the search outcomes "No connection" and "Couldn't search
//      right now", which no earlier test reached (CatalogueBodyKind had no test).
//   4. The night-keyed visibility (D-11): a selected night at plus 10 is rated from the same sample set Home reads,
//      and a change of night or place shows no earlier tag in the same frame.
//
// Every source is a fake: no network, disk, plugin or real timer is involved.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_guidance.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_nav.dart' show AstrNavBar;
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/repositories/catalogue_search_repository.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/catalogue_search.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_search_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/catalog/presentation/widgets/object_list_item.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/hourly_forecast.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart' show SkySampleSet;
import 'package:astr/features/dashboard/presentation/providers/night_window_provider.dart' show selectedNightFrameProvider;
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart' show skySamplesResultFamily, skySamplesResultProvider;
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart' show weatherSupportedWindowProvider;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either, Left, Right;
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;
import '../providers/catalogue_visibility_provider_test.dart' show VisibilityRig, VisibilityTargets, VisibilityWeather;
import '../providers/object_input_state_test.dart' show ObjectSky, computedDay, crossing;
import 'object_detail_screen_test.dart' show FixedDetail, graphData, placedAt, tObject;

/// Longyearbyen, 78.2 N: the Sun does not rise from late October to mid-February.
const GeoLocation _longyearbyen = GeoLocation(latitude: 78.22, longitude: 15.65);

/// The Sun's own day on 21 December 2026 at [_longyearbyen]: civil midday there is 11:00 UTC.
final DateTime _polarDay = DateTime.utc(2026, 12, 21, 11);

void main() {
  setUpAll(tz_data.initializeTimeZones);

  // ---- 1 and 2. Polar day or night for rise and set ------------------------------------------------------------

  group('object detail: a polar day reads --:-- with one short pill', () {
    /// The detail screen for [object] with every region but the events fixed, so the page asks for nothing else.
    Future<void> pumpDetail(
      WidgetTester tester, {
      CelestialObject object = tObject,
      GeoLocation place = _longyearbyen,
      DateTime? selected,
      DateTime? now,
      FutureOr<CurrentInput<ObjectEvents>> Function(ObserverInputKey? key)? events,
      IQualifiedObservingEphemeris? ephemeris,
      Size size = const Size(390, 2400),
      TextScaler scaler = TextScaler.noScaling,
      CatalogueVisibilityRead visibility = const CatalogueVisibilityRead.pending(),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(place, date: selected ?? _polarDay, current: false)),
          objectDetailNotifierProvider(object.id).overrideWith((Ref ref) => FixedDetail(ObjectDetailState(object: object))),
          if (now != null) observerClockProvider.overrideWithValue(() => now),
          catalogueVisibilityProvider.overrideWith((Ref ref, CatalogueVisibilityRequest request) => visibility),
          if (ephemeris != null)
            qualifiedObservingEphemerisProvider.overrideWithValue(ephemeris)
          else
            objectEventsResultProvider(ObjectEventsKey(object)).overrideWith((Ref ref) async =>
                events!(ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(object))))),
          catalogueObjectPositionResultProvider(CatalogueObjectKey(object)).overrideWith((Ref ref) async =>
              placedAt(ref.watch(catalogueObjectPositionInputKeyProvider(CatalogueObjectKey(object))))),
          visibilityGraphResultProvider(object.id).overrideWith((Ref ref) async => CurrentInput<VisibilityGraphData>.ready(
              ref.watch(visibilityGraphInputKeyProvider(object.id)), graphData(),
              availability: Availability.available)),
        ],
        child: MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(disableAnimations: true, textScaler: scaler),
              child: ObjectDetailScreen(objectId: object.id)),
        ),
      ));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    String cell(WidgetTester tester, String label) {
      final AstrTimeCell c = tester.widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)));
      return c.state == AstrDataState.loading ? 'Loading' : c.time ?? '--:--';
    }

    String? spoken(WidgetTester tester, String label) =>
        tester.widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell))).spoken;

    /// The pills under the rise and set cells: the page's one explanation of them.
    Finder pills() => find.descendant(
        of: find.byType(AstrEventTimes), matching: find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));

    void noInventedTime(WidgetTester tester) {
      for (final String label in <String>['RISES', 'SETS']) {
        expect(cell(tester, label), '--:--', reason: label);
      }
      expect(find.descendant(of: find.byType(AstrEventTimes), matching: find.textContaining(RegExp(r'\d\d:\d\d'))), findsNothing,
          reason: 'no time is drawn anywhere under the cells');
      expect(find.byType(AstrStatus), findsNothing, reason: 'no status block in place of the cells');
      expect(find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry'), findsNothing,
          reason: 'a confirmed answer is not retried');
    }

    testWidgets('a confirmed whole day below the horizon: --:-- in both cells and one pill that says so for today',
        (WidgetTester tester) async {
      await pumpDetail(tester,
          now: _polarDay,
          ephemeris: ObjectSky()..outcome = computedDay(_polarDay, whole: AstronomyHorizonState.alwaysBelow));
      noInventedTime(tester);
      expect(spoken(tester, 'RISES'), 'Stays below the horizon');
      expect(spoken(tester, 'SETS'), 'Stays below the horizon');
      expect(pills(), findsOneWidget, reason: 'exactly one short pill under the cells');
      expect(tester.widget<AstrPill>(pills()).text, 'Mars stays below the horizon all day');
      expect(find.text('Mars'), findsOneWidget, reason: 'the identity stays');
    });

    testWidgets('the same polar day on another date says so for the date, not for today', (WidgetTester tester) async {
      await pumpDetail(tester,
          now: _polarDay.add(const Duration(days: 30)),
          ephemeris: ObjectSky()..outcome = computedDay(_polarDay, whole: AstronomyHorizonState.alwaysBelow));
      noInventedTime(tester);
      expect(pills(), findsOneWidget);
      expect(tester.widget<AstrPill>(pills()).text, 'Mars stays below the horizon all day on this date');
    });

    testWidgets('neither a rise nor a set on a day that is not a whole-day state is two --:-- and one pill',
        (WidgetTester tester) async {
      await pumpDetail(tester,
          now: _polarDay,
          ephemeris: ObjectSky()..outcome = computedDay(_polarDay));
      noInventedTime(tester);
      expect(spoken(tester, 'RISES'), 'No rise today');
      expect(spoken(tester, 'SETS'), 'No set today');
      expect(pills(), findsOneWidget);
      expect(tester.widget<AstrPill>(pills()).text, "Mars doesn't rise or set today");
    });

    testWidgets('at 320 wide and 200 percent text the polar day still reads whole, with the pill inside the column',
        (WidgetTester tester) async {
      await pumpDetail(tester,
          now: _polarDay,
          size: const Size(320, 2600),
          scaler: const TextScaler.linear(2),
          ephemeris: ObjectSky()..outcome = computedDay(_polarDay, whole: AstronomyHorizonState.alwaysBelow));
      expect(tester.takeException(), isNull);
      noInventedTime(tester);
      expect(pills(), findsOneWidget);
      final Rect pill = tester.getRect(pills());
      expect(pill.left, greaterThanOrEqualTo(0));
      expect(pill.right, lessThanOrEqualTo(320));
    });
  });

  group('object detail: narrow width and 200 percent text (OPEN-10)', () {
    const CelestialObject longName = CelestialObject(
        id: 'ngc7000',
        name: 'NGC 7000, the North America Nebula in Cygnus, an emission nebula that needs a long name to wrap',
        type: CelestialType.nebula,
        iconPath: '',
        magnitude: 4);

    /// A rated read whose reason and note are as long as the real ones, so the card has to wrap at 320.
    const CatalogueVisibilityRead rated = CatalogueVisibilityRead.settled(
      tag: CatalogueVisibilityTag('Excellent', window: 'from 22:55'),
      guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
          verdict: 'Best at 22:55',
          reason: "Magnitude 4.0 against tonight's limit of about 6.2 here. Peaks at 50°.",
          note: 'Cloud forecast saved 3 h ago · Clouds may have changed',
          mark: CatalogueGuidanceMark.clock),
    );

    testWidgets('the title, the guidance card and the rise and set cells wrap inside 320 wide at 200 percent text',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(_longyearbyen, date: _polarDay, current: false)),
          objectDetailNotifierProvider(longName.id).overrideWith((Ref ref) => FixedDetail(const ObjectDetailState(object: longName))),
          catalogueVisibilityProvider.overrideWith((Ref ref, CatalogueVisibilityRequest request) => rated),
          objectEventsResultProvider(const ObjectEventsKey(longName)).overrideWith((Ref ref) async => CurrentInput<ObjectEvents>.ready(
              ref.watch(objectEventsInputKeyProvider(const ObjectEventsKey(longName))),
              ObjectEvents(computedDay(_polarDay,
                  rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 12, 21, 7, 30)),
                  set: crossing(AstronomyCrossingKind.set, DateTime.utc(2026, 12, 21, 15)))),
              availability: Availability.available)),
          catalogueObjectPositionResultProvider(const CatalogueObjectKey(longName)).overrideWith((Ref ref) async =>
              placedAt(ref.watch(catalogueObjectPositionInputKeyProvider(const CatalogueObjectKey(longName))))),
          visibilityGraphResultProvider(longName.id).overrideWith((Ref ref) async => CurrentInput<VisibilityGraphData>.ready(
              ref.watch(visibilityGraphInputKeyProvider(longName.id)), graphData(),
              availability: Availability.available)),
        ],
        child: MaterialApp(
          home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(2)),
              child: ObjectDetailScreen(objectId: longName.id)),
        ),
      ));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull, reason: 'no overflow anywhere on the page');
      expect(find.textContaining('NGC 7000, the North America Nebula'), findsWidgets, reason: 'the whole title is drawn');
      expect(find.text('Best at 22:55'), findsOneWidget);
      final Rect card = tester.getRect(find.byType(AstrGuidanceCard));
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(320));
      for (final Finder pill in <Finder>[find.text('Cloud forecast saved 3 h ago · Clouds may have changed')]) {
        expect(tester.getRect(pill).right, lessThanOrEqualTo(320), reason: 'the note wraps inside the column');
      }
      for (final String label in <String>['RISES', 'SETS']) {
        expect(tester.getRect(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell))).right, lessThanOrEqualTo(320),
            reason: label);
      }
      expect(find.byType(SingleChildScrollView).evaluate().where((Element e) {
        final Widget w = e.widget;
        return w is SingleChildScrollView && w.scrollDirection == Axis.horizontal;
      }), isEmpty, reason: 'nothing scrolls sideways');
    });
  });

  group("an Objects row: a polar day is the row's own words", () {
    const CelestialObject star = CelestialObject(id: 'star', name: 'Star', type: CelestialType.star, iconPath: '', magnitude: 1.2);

    Future<void> pumpRow(WidgetTester tester, AstronomyOutcome<DailyAstronomyEvents> outcome, {Size size = const Size(390, 600), double scale = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(_longyearbyen, date: _polarDay, current: false)),
          objectEventsResultProvider(const ObjectEventsKey(star)).overrideWith((Ref ref) async => CurrentInput<ObjectEvents>.ready(
              ref.watch(objectEventsInputKeyProvider(const ObjectEventsKey(star))), ObjectEvents(outcome),
              availability: Availability.available)),
        ],
        child: MaterialApp(
            home: MediaQuery(
                data: MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(scale)),
                child: Scaffold(body: ObjectListItem(object: star, onTap: () {})))),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('a whole day below the horizon reads Stays below the horizon, never a time', (WidgetTester tester) async {
      await pumpRow(tester, computedDay(_polarDay, whole: AstronomyHorizonState.alwaysBelow));
      expect(find.text('Stays below the horizon'), findsOneWidget);
      expect(find.textContaining('--:--'), findsNothing);
      expect(find.textContaining(RegExp(r'\d\d:\d\d')), findsNothing);
    });

    testWidgets('a long name and the verdict at the end wrap inside 320 wide at 200 percent text, every line drawn',
        (WidgetTester tester) async {
      const CelestialObject longName = CelestialObject(
          id: 'ngc7000',
          name: 'NGC 7000, the North America Nebula in Cygnus, an emission nebula that needs a long name to wrap',
          type: CelestialType.nebula,
          iconPath: '',
          magnitude: 4);
      tester.view.physicalSize = const Size(320, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(_longyearbyen, date: _polarDay, current: false)),
          objectEventsResultProvider(const ObjectEventsKey(longName)).overrideWith((Ref ref) async => CurrentInput<ObjectEvents>.ready(
              ref.watch(objectEventsInputKeyProvider(const ObjectEventsKey(longName))),
              ObjectEvents(computedDay(_polarDay,
                  rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 12, 21, 7, 30)),
                  set: crossing(AstronomyCrossingKind.set, DateTime.utc(2026, 12, 21, 15)))),
              availability: Availability.available)),
          catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) => const CatalogueVisibilityTag('Too cloudy')),
        ],
        child: MaterialApp(
            home: MediaQuery(
                data: const MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(2)),
                child: Scaffold(body: ObjectListItem(object: longName, onTap: () {})))),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.text(longName.name), findsOneWidget, reason: 'the whole name, not cut short');
      expect(find.text('Too cloudy'), findsOneWidget, reason: 'the verdict at the end is drawn');
      final Rect row = tester.getRect(find.byType(AstrListRow));
      expect(row.right, lessThanOrEqualTo(320));
      expect(tester.getRect(find.text('Too cloudy')).right, lessThanOrEqualTo(row.right));
    });

    testWidgets('the polar line wraps at 320 wide and 200 percent text with no overflow', (WidgetTester tester) async {
      await pumpRow(tester, computedDay(_polarDay, whole: AstronomyHorizonState.alwaysBelow), size: const Size(320, 800), scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Stays below the horizon'), findsOneWidget);
    });
  });

  // ---- 3. The Objects screen ---------------------------------------------------------------------------------

  group('the Objects screen: loading, error, empty and the search outcomes', () {
    const CelestialObject mars = CelestialObject(
        id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: '', magnitude: 1, ephemerisId: 4);

    Future<void> mount(
      WidgetTester tester, {
      required ICatalogRepository repository,
      AsyncValue<List<CelestialObject>>? popular,
      List<CatalogueRemoteSource> remotes = const <CatalogueRemoteSource>[],
      _Clock? clock,
      Size size = const Size(390, 844),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ProviderContainer container = ProviderContainer(overrides: <Override>[
        catalogRepositoryProvider.overrideWithValue(repository),
        astrContextProvider.overrideWith(() => FixedObserver(const GeoLocation(latitude: 28.6, longitude: 77.2))),
        // The rows of this group are not the subject: the verdict and the rise and set have their own cases.
        objectEventsStateProvider.overrideWith((Ref ref, ObjectEventsKey key) => const CurrentInput<ObjectEvents>.pending(null)),
        catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) => null),
        if (popular != null)
          cataloguePopularProvider.overrideWith((Ref ref) => popular.when(
                data: Future<List<CelestialObject>>.value,
                loading: () => Completer<List<CelestialObject>>().future,
                error: (Object e, StackTrace _) => Future<List<CelestialObject>>.error(e),
              )),
        if (clock != null) catalogueSearchClockProvider.overrideWithValue(clock),
        catalogueOnlineAvailabilityProvider.overrideWithValue(const <ObjectFamily, bool>{
          ObjectFamily.star: true,
          ObjectFamily.smallBody: true,
          ObjectFamily.artificialSatellite: true,
        }),
        catalogueSearchRepositoryProvider.overrideWith((Ref ref) => CatalogueSearchRepository(
              locals: <CatalogueLocalSource>[PopularLocalSource(ref.watch(cataloguePopularIndexProvider))],
              remotes: remotes,
            )),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
              home: MediaQuery(
                  data: MediaQueryData(disableAnimations: true, textScaler: TextScaler.linear(scale)), child: const CatalogScreen()))));
      for (int i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('loading: the category list is "Loading objects" while the repository has not answered',
        (WidgetTester tester) async {
      await mount(tester, repository: _Catalog.pending());
      expect(find.text('Loading objects'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing);
      expect(find.text('Celestial Objects'), findsOneWidget, reason: 'the header stays while the list loads');
    });

    testWidgets('loading: the Popular metadata not yet read is the same "Loading objects"', (WidgetTester tester) async {
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]), popular: const AsyncLoading<List<CelestialObject>>());
      expect(find.text('Loading objects'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing);
    });

    testWidgets('error: a category list that cannot be read is "Objects unavailable" with the reason', (WidgetTester tester) async {
      await mount(tester, repository: _Catalog.failing('Catalogue could not be read'));
      expect(find.text('Objects unavailable'), findsOneWidget);
      expect(find.text('Catalogue could not be read'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing, reason: 'a failure is never an empty list');
      expect(find.text('No objects found'), findsNothing);
    });

    testWidgets('error: Popular metadata that cannot be read is "Objects unavailable", not an empty search', (WidgetTester tester) async {
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          popular: const AsyncError<List<CelestialObject>>('Popular objects could not be read', StackTrace.empty));
      expect(find.text('Objects unavailable'), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing);
    });

    testWidgets('empty: a category the catalogue lists nothing for is "No objects found", not a failure', (WidgetTester tester) async {
      await mount(tester, repository: _Catalog(const <CelestialObject>[]));
      expect(find.text('No objects found'), findsOneWidget);
      expect(find.text('Objects unavailable'), findsNothing);
    });

    testWidgets('data: a category with objects lists them and no status', (WidgetTester tester) async {
      await mount(tester, repository: _Catalog(const <CelestialObject>[mars]));
      expect(find.widgetWithText(AstrListRow, 'Mars'), findsOneWidget);
      expect(find.byType(AstrStatus), findsNothing);
    });

    /// Types [text] and lets the 600 ms pause pass, so every service is asked once.
    Future<void> ask(WidgetTester tester, _Clock clock, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      clock.advance(const Duration(milliseconds: 600));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    List<_Remote> services(FailureReason reason, CatalogueSourceState state) => <_Remote>[
          for (final String id in <String>['sesame', 'jpl_sbdb', 'celestrak_satcat'])
            _Remote(id)..answer = (CatalogueSearchQuery q) => _failed(id, q, state, reason),
        ];

    testWidgets('offline: with every service offline and no local match the one status is "No connection"', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          remotes: services(FailureReason.offline, CatalogueSourceState.unavailable));
      await ask(tester, clock, 'zzzzq');
      expect(find.text('No connection'), findsOneWidget);
      expect(find.text('No results found'), findsNothing, reason: 'an outage must never read as a miss');
      expect(find.byType(AstrStatus), findsOneWidget);
      expect(find.byType(AstrListRow), findsNothing);
    });

    testWidgets('unavailable: with every service failing and no local match the one status is "Couldn\'t search right now"',
        (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          remotes: services(FailureReason.providerUnavailable, CatalogueSourceState.unavailable));
      await ask(tester, clock, 'zzzzq');
      expect(find.text("Couldn't search right now"), findsOneWidget);
      expect(find.text('No results found'), findsNothing, reason: 'an outage must never read as a miss');
      expect(find.byType(AstrStatus), findsOneWidget);
    });


    testWidgets('both outcomes wrap inside 320 wide at 200 percent text', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          // Tall, so this case is about the wrapping alone; the heights where the free space is short are the next test.
          size: const Size(320, 2400),
          scale: 2,
          remotes: services(FailureReason.offline, CatalogueSourceState.unavailable));
      await ask(tester, clock, 'zzzzq');
      expect(find.text('No connection'), findsOneWidget);
    });

    // Plan 19-39, finding 3.5 (UX-02). The one status under the field and the spinner sit in the middle of the free
    // space between the field and the top edge of the nav bar (Phase 18 amendments). Where that space is shorter than
    // the status itself, it scrolls instead of overflowing.
    final List<Size> heights = <Size>[for (final double h in <double>[568, 700, 844, 1000, 1200]) Size(320, h)];

    /// The three single statuses and the spinner, each with the services that cause it.
    final List<({String name, String words, List<CatalogueRemoteSource> Function() remotes})> cases =
        <({String name, String words, List<CatalogueRemoteSource> Function() remotes})>[
      (name: 'No results found', words: 'No results found', remotes: () => const <CatalogueRemoteSource>[]),
      (
        name: 'No connection',
        words: 'No connection',
        remotes: () => services(FailureReason.offline, CatalogueSourceState.unavailable)
      ),
      (
        name: "Couldn't search right now",
        words: "Couldn't search right now",
        remotes: () => services(FailureReason.providerUnavailable, CatalogueSourceState.unavailable)
      ),
      (
        name: 'the spinner',
        words: '',
        remotes: () => <CatalogueRemoteSource>[for (final String id in <String>['sesame', 'jpl_sbdb', 'celestrak_satcat']) _Hang(id)]
      ),
    ];

    for (final Size size in heights) {
      for (final ({String name, String words, List<CatalogueRemoteSource> Function() remotes}) c in cases) {
        testWidgets('${c.name} at 320 by ${size.height.toInt()} and 200 percent text overflows nothing', (WidgetTester tester) async {
          final _Clock clock = _Clock();
          await mount(tester, repository: _Catalog(const <CelestialObject>[mars]), clock: clock, size: size, scale: 2, remotes: c.remotes());
          // The first frames are the screen's own "Loading objects" body, a different body that this plan does not
          // touch; what is asked here is the body the search answer draws, so the loading frames are set aside.
          tester.takeException();
          await ask(tester, clock, 'zzzzq');
          expect(tester.takeException(), isNull, reason: 'no overflow');
          if (c.words.isEmpty) {
            expect(find.byType(AstrSpinner), findsOneWidget);
            expect(find.byType(AstrStatus), findsNothing);
          } else {
            expect(find.text(c.words), findsOneWidget);
            expect(find.byType(AstrStatus), findsOneWidget);
          }
          // The service that never answers is cut off by the repository after 8 seconds: let that timer run out. What
          // the screen then says is the status cases above, so anything it raises there is not this case's subject.
          await tester.pump(const Duration(seconds: 9));
          tester.takeException();
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }

    testWidgets('where the status does not fit, scrolling brings its last line above the nav bar', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          size: const Size(320, 568),
          scale: 2,
          remotes: services(FailureReason.offline, CatalogueSourceState.unavailable));
      tester.takeException(); // the loading frames, see above
      await ask(tester, clock, 'zzzzq');
      expect(tester.takeException(), isNull);
      // The nav bar's top edge: the screen's height less the bar, its gap and the bottom safe area (none here).
      final double navTop = 568 - (AstrNavBar.height + AstrNavBar.bottomGap);
      final ScrollableState scrollable = tester.state<ScrollableState>(find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first);
      expect(scrollable.position.maxScrollExtent, greaterThan(0), reason: 'at 568 high the status is taller than the free space');
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -2000));
      await tester.pump();
      expect(tester.getBottomLeft(find.text('No connection')).dy, lessThanOrEqualTo(navTop),
          reason: 'the last line ends above the nav bar once scrolled to the end');
      expect(tester.takeException(), isNull);
    });

    testWidgets('where the status fits it does not scroll and sits where it sat: the middle of the free space',
        (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          remotes: services(FailureReason.offline, CatalogueSourceState.unavailable));
      await ask(tester, clock, 'zzzzq');
      // Measured on the code before plan 19-39, at 390 by 844 and normal text: the body runs from the field's bottom at
      // 276 to the top of the nav bar at 747, so the middle is 511.5.
      expect(tester.getCenter(find.byType(AstrStatus)).dy, closeTo(511.5, 0.5));
      expect(tester.getCenter(find.text('No connection')).dx, closeTo(195, 0.5));
      final Finder scroll = find.byType(SingleChildScrollView);
      if (scroll.evaluate().isNotEmpty) {
        final ScrollableState state = tester.state<ScrollableState>(find.descendant(of: scroll, matching: find.byType(Scrollable)).first);
        expect(state.position.maxScrollExtent, 0, reason: 'nothing to scroll when it fits');
      }
    });

    testWidgets('where the spinner fits it sits where it sat: the middle of the free space', (WidgetTester tester) async {
      final _Clock clock = _Clock();
      await mount(tester,
          repository: _Catalog(const <CelestialObject>[mars]),
          clock: clock,
          remotes: <CatalogueRemoteSource>[for (final String id in <String>['sesame', 'jpl_sbdb', 'celestrak_satcat']) _Hang(id)]);
      await ask(tester, clock, 'zzzzq');
      expect(tester.getCenter(find.byType(AstrSpinner)).dy, closeTo(511.5, 0.5));
      expect(tester.getCenter(find.byType(AstrSpinner)).dx, closeTo(195, 0.5));
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  // ---- 4. The night-keyed visibility (D-11) ------------------------------------------------------------------

  group('the visibility of a selected night is the night-keyed sample set Home reads (D-11)', () {
    final ObjectId siriusId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
    const CelestialObject sirius = CelestialObject(
        id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46, ra: 101.287, dec: -16.716);

    /// 2026-10-21 is ten days after the rig's own today (2026-10-11), the last night the stepper allows.
    final DateTime plus10 = DateTime.utc(2026, 10, 21, 20, 30);
    final DateTime today = DateTime.utc(2026, 10, 11, 20, 30);

    /// The scripted target is 50 degrees up for two hours from 22:00 UTC of [night]'s date, as on the rig's own night.
    double Function(DateTime) upOn(DateTime night) {
      final DateTime start = DateTime.utc(night.year, night.month, night.day, 22);
      return (DateTime t) => !t.isBefore(start) && t.isBefore(start.add(const Duration(hours: 2))) ? 50 : -10;
    }

    final (DateTime, DateTime) coversPlus10 = (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 23));

    CatalogueVisibilityRequest request(VisibilityRig rig) => rig.request(sirius, siriusId);

    test('plus 10 with its own forecast is rated like any covered night, from the same samples as Home', () async {
      final VisibilityRig rig = VisibilityRig(
        clock: today,
        selected: plus10,
        isCurrentTime: false,
        targets: VisibilityTargets()..altitude = upOn(plus10),
        weather: _NightWeather(DateTime.utc(2026, 10, 21, 17)),
        extra: <Override>[weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => coversPlus10)],
      );
      addTearDown(rig.dispose);
      await rig.start();
      rig.watch(request(rig));
      await rig.settle();

      final CatalogueVisibilityRead read = rig.read(request(rig));
      expect(read.phase, CatalogueVisibilityPhase.settled);
      expect(read.tag!.label, 'Excellent', reason: 'rated, not withheld because the night is far off');
      expect(read.tag!.note, isNull, reason: 'its own cloud forecast covers the night, so nothing is excluded');

      // The same night-keyed set Home reads: the member for the selected frame is the one the catalogue read.
      final DateTime frame = rig.container.read(selectedNightFrameProvider)!;
      expect(frame.day, 21, reason: 'the selected frame is the night of the 21st');
      final CurrentInput<SkySampleSet> home = rig.container.read(skySamplesResultProvider).requireValue;
      final CurrentInput<SkySampleSet> member = rig.container.read(skySamplesResultFamily(frame)).requireValue;
      expect(home.value, member.value, reason: 'Home and the catalogue read one sample set');
      expect(home.value!.nightStart.day, 21, reason: 'the samples are those of the plus 10 night, not of today');
    });

    test("plus 10 beyond the retained forecast keeps its clear-sky tag with Clouds not included, never today's clouds",
        () async {
      // Today's forecast is 95 percent cloud. If any of it leaked into the plus 10 night the tag would read Too cloudy.
      final VisibilityRig rig = VisibilityRig(
        clock: today,
        selected: plus10,
        isCurrentTime: false,
        targets: VisibilityTargets()..altitude = upOn(plus10),
        weather: VisibilityWeather()..cloud = 95,
      );
      addTearDown(rig.dispose);
      await rig.start();
      rig.watch(request(rig));
      await rig.settle();

      final CatalogueVisibilityRead read = rig.read(request(rig));
      expect(read.tag!.label, isNot('Too cloudy'), reason: "today's cloud is never used for another night");
      expect(read.tag!.label, 'Excellent');
      expect(read.tag!.note, 'Clouds not included');
    });

    test('a change of night shows no earlier tag in the same frame, and the new night is its own answer', () async {
      final VisibilityRig rig = VisibilityRig(
        clock: today,
        selected: today,
        isCurrentTime: false,
        targets: VisibilityTargets()..altitude = upOn(today),
        weather: _NightWeather(DateTime.utc(2026, 10, 11, 17)),
        extra: <Override>[weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => coversPlus10)],
      );
      addTearDown(rig.dispose);
      await rig.start();
      rig.watch(request(rig));
      await rig.settle();
      expect(rig.read(request(rig)).tag!.label, 'Excellent', reason: 'tonight is rated');

      rig.move(plus10, isCurrentTime: false);
      final CatalogueVisibilityRead first = rig.read(request(rig));
      expect(first.tag, const CatalogueVisibilityTag('Checking visibility', quiet: true),
          reason: "the first frame of the new night is pending, never tonight's Excellent");
      await rig.settle();
      // The target is up on the first night only, so the plus 10 night has no window.
      expect(rig.read(request(rig)).tag!.label, 'Not visible', reason: 'the new night is its own calculation');
    });

    test('a change of place shows no earlier tag in the same frame', () async {
      final VisibilityRig rig = VisibilityRig(
        clock: today,
        selected: today,
        isCurrentTime: false,
        targets: VisibilityTargets()..altitude = upOn(today),
        weather: _NightWeather(DateTime.utc(2026, 10, 11, 17)),
        extra: <Override>[weatherSupportedWindowProvider.overrideWithValue((GeoLocation _) => coversPlus10)],
      );
      addTearDown(rig.dispose);
      await rig.start();
      rig.watch(request(rig));
      await rig.settle();
      expect(rig.read(request(rig)).tag!.label, 'Excellent');

      rig.move(today, isCurrentTime: false, place: const GeoLocation(latitude: 40, longitude: -3));
      expect(rig.read(request(rig)).tag, const CatalogueVisibilityTag('Checking visibility', quiet: true),
          reason: "the first frame of the new place is pending, never the old place's Excellent");
      await rig.settle();
    });
  });

  // ---- Evidence captures (opt-in) ------------------------------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real Objects screen and the real object-detail page are drawn in the
  // states that cannot be reached live (error, offline, no results, polar day, saved forecast, a failed rise and set)
  // at the phone width and at the 320 narrow width, once under the Red Mode overlay, and written as PNG files with
  // the real fonts so they can be looked at. They are widget-rendered fixtures, not a device and not the running app.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures (plan 19-25)', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
    final GlobalKey frame = GlobalKey();

    Future<void> fonts(WidgetTester tester) async {
      Future<void> load(String family, List<String> assets) async {
        final FontLoader loader = FontLoader(family);
        for (final String a in assets) {
          loader.addFont(rootBundle.load(a));
        }
        await loader.load();
      }

      await tester.runAsync(() async {
        await load('Inter', <String>['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']);
        await load('Satoshi', <String>[
          'assets/fonts/Satoshi-Bold.ttf',
          'assets/fonts/Satoshi-Medium.ttf',
          'assets/fonts/Satoshi-Regular.ttf',
          'assets/fonts/Satoshi-Light.ttf',
        ]);
        await load('packages/tabler_icons_plus/tabler-icons', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
        await load('packages/tabler_icons_plus/tabler-icons-filled', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf']);
      });
    }

    Future<void> shot(WidgetTester tester, String name) async {
      await tester.pump(const Duration(milliseconds: 600));
      tester.takeException();
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/astr-19-25-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> show(WidgetTester tester, Widget home, List<Override> overrides, {required Size size, required bool red}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AstrTheme.dark,
          home: RepaintBoundary(key: frame, child: RedModeOverlay(enabled: red, child: home)),
        ),
      ));
      for (int i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    const List<CelestialObject> planets = <CelestialObject>[
      CelestialObject(id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: 'assets/icons/planets/mars.webp', magnitude: -0.5, ephemerisId: 4),
      CelestialObject(id: 'jupiter', name: 'Jupiter', type: CelestialType.planet, iconPath: 'assets/icons/planets/jupiter.webp', magnitude: -2.1, ephemerisId: 5),
      CelestialObject(id: 'saturn', name: 'Saturn', type: CelestialType.planet, iconPath: 'assets/icons/planets/saturn.webp', magnitude: 0.8, ephemerisId: 6),
      CelestialObject(id: 'venus', name: 'Venus', type: CelestialType.planet, iconPath: 'assets/icons/planets/venus.webp', magnitude: -4.1, ephemerisId: 2),
      CelestialObject(id: 'mercury', name: 'Mercury', type: CelestialType.planet, iconPath: 'assets/icons/planets/mercury.webp', magnitude: 0.3, ephemerisId: 1),
      CelestialObject(id: 'neptune', name: 'Neptune', type: CelestialType.planet, iconPath: 'assets/icons/planets/neptune.webp', magnitude: 7.8, ephemerisId: 8),
    ];
    const Map<String, String> tags = <String, String>{
      'mars': 'Excellent',
      'jupiter': 'Good',
      'saturn': 'Fair',
      'venus': 'Poor',
      'mercury': 'Too cloudy',
      'neptune': 'Not visible',
    };
    const CelestialObject mars = CelestialObject(
        id: 'mars', name: 'Mars', type: CelestialType.planet, iconPath: 'assets/icons/planets/mars.webp', magnitude: -0.5, ephemerisId: 4);

    for (final ({String name, Size objects, Size detail, bool red}) v in <({String name, Size objects, Size detail, bool red})>[
      (name: 'phone', objects: const Size(390, 844), detail: const Size(390, 1500), red: false),
      (name: 'phone-red', objects: const Size(390, 844), detail: const Size(390, 1500), red: true),
      (name: 'narrow', objects: const Size(320, 700), detail: const Size(320, 1700), red: false),
      (name: 'narrow-red', objects: const Size(320, 700), detail: const Size(320, 1700), red: true),
    ]) {
      testWidgets('the Objects states at ${v.name}', (WidgetTester tester) async {
        addTearDown(tester.view.reset);
        await fonts(tester);
        List<Override> objectsOverrides(ICatalogRepository repo,
                {List<CatalogueRemoteSource> remotes = const <CatalogueRemoteSource>[], _Clock? clock, bool rows = false}) =>
            <Override>[
              catalogRepositoryProvider.overrideWithValue(repo),
              astrContextProvider.overrideWith(() => FixedObserver(const GeoLocation(latitude: 28.6, longitude: 77.2))),
              objectEventsStateProvider.overrideWith((Ref ref, ObjectEventsKey key) => rows
                  ? CurrentInput<ObjectEvents>.ready(
                      ref.watch(objectEventsInputKeyProvider(key)),
                      ObjectEvents(computedDay(DateTime.now().toUtc(),
                          rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 12, 28, 5, 10 + key.object.name.length)),
                          set: crossing(AstronomyCrossingKind.set, DateTime.utc(2026, 12, 28, 16, 40 + key.object.name.length)))),
                      availability: Availability.available)
                  : const CurrentInput<ObjectEvents>.pending(null)),
              catalogueRowTagProvider.overrideWith((Ref ref, CatalogueRowRef row) =>
                  rows && tags[row.routeKey] != null ? CatalogueVisibilityTag(tags[row.routeKey]!) : null),
              if (clock != null) catalogueSearchClockProvider.overrideWithValue(clock),
              catalogueOnlineAvailabilityProvider.overrideWithValue(const <ObjectFamily, bool>{
                ObjectFamily.star: true,
                ObjectFamily.smallBody: true,
                ObjectFamily.artificialSatellite: true,
              }),
              catalogueSearchRepositoryProvider.overrideWith((Ref ref) => CatalogueSearchRepository(
                    locals: <CatalogueLocalSource>[PopularLocalSource(ref.watch(cataloguePopularIndexProvider))],
                    remotes: remotes,
                  )),
            ];

        Future<void> typeAndAsk(_Clock clock, String text) async {
          await tester.enterText(find.byType(TextField), text);
          await tester.pump();
          for (int i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
          clock.advance(const Duration(milliseconds: 600));
          for (int i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 10));
          }
        }

        // The category list with a verdict at the end of every row (data).
        await show(tester, const CatalogScreen(), objectsOverrides(_Catalog(planets), rows: true), size: v.objects, red: v.red);
        await shot(tester, 'objects-data-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Loading.
        await show(tester, const CatalogScreen(), objectsOverrides(_Catalog.pending()), size: v.objects, red: v.red);
        await shot(tester, 'objects-loading-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Error.
        await show(tester, const CatalogScreen(), objectsOverrides(_Catalog.failing('Catalogue could not be read')), size: v.objects, red: v.red);
        await shot(tester, 'objects-error-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Empty category.
        await show(tester, const CatalogScreen(), objectsOverrides(_Catalog(const <CelestialObject>[])), size: v.objects, red: v.red);
        await shot(tester, 'objects-empty-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // No results.
        _Clock clock = _Clock();
        await show(tester, const CatalogScreen(), objectsOverrides(_Catalog(planets), clock: clock), size: v.objects, red: v.red);
        await typeAndAsk(clock, 'zzzzq');
        await shot(tester, 'objects-no-results-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Offline.
        clock = _Clock();
        await show(tester, const CatalogScreen(),
            objectsOverrides(_Catalog(planets),
                clock: clock,
                remotes: <CatalogueRemoteSource>[
                  for (final String id in <String>['sesame', 'jpl_sbdb', 'celestrak_satcat'])
                    _Remote(id)..answer = (CatalogueSearchQuery q) => _failed(id, q, CatalogueSourceState.unavailable, FailureReason.offline),
                ]),
            size: v.objects,
            red: v.red);
        await typeAndAsk(clock, 'zzzzq');
        await shot(tester, 'objects-offline-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Services failing.
        clock = _Clock();
        await show(tester, const CatalogScreen(),
            objectsOverrides(_Catalog(planets),
                clock: clock,
                remotes: <CatalogueRemoteSource>[
                  for (final String id in <String>['sesame', 'jpl_sbdb', 'celestrak_satcat'])
                    _Remote(id)..answer = (CatalogueSearchQuery q) => _failed(id, q, CatalogueSourceState.unavailable, FailureReason.providerUnavailable),
                ]),
            size: v.objects,
            red: v.red);
        await typeAndAsk(clock, 'zzzzq');
        await shot(tester, 'objects-unavailable-${v.name}');
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('the detail states at ${v.name}', (WidgetTester tester) async {
        addTearDown(tester.view.reset);
        await fonts(tester);
        const CatalogueVisibilityRead rated = CatalogueVisibilityRead.settled(
          tag: CatalogueVisibilityTag('Excellent', window: 'from 22:55'),
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
              verdict: 'Best at 22:55',
              reason: "Magnitude -0.5 against tonight's limit of about 6.2 here. Peaks at 50°.",
              mark: CatalogueGuidanceMark.clock),
        );
        const CatalogueVisibilityRead saved = CatalogueVisibilityRead.settled(
          tag: CatalogueVisibilityTag('Excellent', window: 'from 22:55'),
          guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
              verdict: 'Best at 22:55',
              reason: "Magnitude -0.5 against tonight's limit of about 6.2 here. Peaks at 50°.",
              note: 'Cloud forecast saved 3 h ago · Clouds may have changed',
              mark: CatalogueGuidanceMark.clock),
        );
        List<Override> detailOverrides({
          required CatalogueVisibilityRead visibility,
          required GeoLocation place,
          required DateTime date,
          IQualifiedObservingEphemeris? ephemeris,
          FutureOr<CurrentInput<ObjectEvents>> Function(ObserverInputKey? key)? events,
        }) =>
            <Override>[
              astrContextProvider.overrideWith(() => FixedObserver(place, date: date, current: false)),
              objectDetailNotifierProvider(mars.id).overrideWith((Ref ref) => FixedDetail(const ObjectDetailState(object: mars))),
              observerClockProvider.overrideWithValue(() => date),
              catalogueVisibilityProvider.overrideWith((Ref ref, CatalogueVisibilityRequest request) => visibility),
              if (ephemeris != null)
                qualifiedObservingEphemerisProvider.overrideWithValue(ephemeris)
              else
                objectEventsResultProvider(const ObjectEventsKey(mars)).overrideWith((Ref ref) async =>
                    events!(ref.watch(objectEventsInputKeyProvider(const ObjectEventsKey(mars))))),
              catalogueObjectPositionResultProvider(const CatalogueObjectKey(mars)).overrideWith((Ref ref) async =>
                  placedAt(ref.watch(catalogueObjectPositionInputKeyProvider(const CatalogueObjectKey(mars))))),
              visibilityGraphResultProvider(mars.id).overrideWith((Ref ref) async => CurrentInput<VisibilityGraphData>.ready(
                  ref.watch(visibilityGraphInputKeyProvider(mars.id)), graphData(),
                  availability: Availability.available)),
            ];
        final DateTime day = DateTime.utc(2026, 12, 21, 11);
        CurrentInput<ObjectEvents> times(ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
            key,
            ObjectEvents(computedDay(day,
                rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2026, 12, 21, 7, 30)),
                set: crossing(AstronomyCrossingKind.set, DateTime.utc(2026, 12, 21, 15)))),
            availability: Availability.available);
        const GeoLocation delhiHere = GeoLocation(latitude: 28.6, longitude: 77.2);

        // Data.
        await show(tester, const ObjectDetailScreen(objectId: 'mars'),
            detailOverrides(visibility: rated, place: delhiHere, date: day, events: times), size: v.detail, red: v.red);
        await shot(tester, 'detail-data-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Loading: the identity is there, every other region is loading.
        await show(tester, const ObjectDetailScreen(objectId: 'mars'),
            detailOverrides(
                visibility: const CatalogueVisibilityRead.pending(),
                place: delhiHere,
                date: day,
                events: (ObserverInputKey? key) => Completer<CurrentInput<ObjectEvents>>().future),
            size: v.detail,
            red: v.red);
        await shot(tester, 'detail-loading-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Stale: a saved cloud forecast, in the one pill of the card.
        await show(tester, const ObjectDetailScreen(objectId: 'mars'),
            detailOverrides(visibility: saved, place: delhiHere, date: day, events: times), size: v.detail, red: v.red);
        await shot(tester, 'detail-stale-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Error: the rise and set could not be calculated, one pill and one Retry.
        await show(tester, const ObjectDetailScreen(objectId: 'mars'),
            detailOverrides(
                visibility: rated,
                place: delhiHere,
                date: day,
                events: (ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
                    key,
                    const ObjectEvents(AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true)),
                    availability: Availability.unavailable)),
            size: v.detail,
            red: v.red);
        await shot(tester, 'detail-error-${v.name}');
        await tester.pumpWidget(const SizedBox());

        // Polar day: both cells are --:-- and one short pill says so.
        await show(tester, const ObjectDetailScreen(objectId: 'mars'),
            detailOverrides(
                visibility: rated,
                place: _longyearbyen,
                date: day,
                ephemeris: ObjectSky()..outcome = computedDay(day, whole: AstronomyHorizonState.alwaysBelow)),
            size: v.detail,
            red: v.red);
        await shot(tester, 'detail-polar-${v.name}');
        await tester.pumpWidget(const SizedBox());
      });
    }
  });
}

/// A forecast of 5 percent cloud for fourteen hours from [first], for the night that begins there.
class _NightWeather extends VisibilityWeather {
  _NightWeather(this.first);
  final DateTime first;

  @override
  DataEnvelope<WeatherForecast> envelope() => DataEnvelope<WeatherForecast>(
        availability: availability,
        payload: WeatherForecast(
          grid: const WeatherGrid(latitude: 51.5, longitude: 0, elevationM: 30),
          hours: <HourlyForecast>[
            for (int i = 0; i < hours; i++)
              HourlyForecast(
                time: first.add(Duration(hours: i)),
                cloudCover: cloud,
                temperatureC: 10,
                humidity: 50,
                windSpeedKph: 5,
                seeingScore: 5,
                seeingLabel: 'Good',
              ),
          ],
        ),
        provenance: const Provenance(provider: 'open-meteo', schemaVersion: 1),
      );
}

/// The category list: [objects] for every category, or a read that waits or fails.
class _Catalog implements ICatalogRepository {
  _Catalog(this.objects)
      : gate = null,
        failure = null;
  _Catalog.pending()
      : objects = const <CelestialObject>[],
        gate = Completer<void>(),
        failure = null;
  _Catalog.failing(String message)
      : objects = const <CelestialObject>[],
        gate = null,
        failure = message;

  final List<CelestialObject> objects;
  final Completer<void>? gate;
  final String? failure;

  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) async {
    if (gate != null) await gate!.future;
    final String? message = failure;
    if (message != null) return Left<Failure, List<CelestialObject>>(CacheFailure(message));
    return Right<Failure, List<CelestialObject>>(<CelestialObject>[
      for (final CelestialObject o in objects)
        if (o.type == type) o,
    ]);
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() async => Right<Failure, List<CelestialObject>>(objects);

  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) async => const Left<Failure, CelestialObject>(CacheFailure('none'));

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) => throw UnimplementedError();
}

/// A clock moved by hand: the 600 ms pause before the services are asked passes only when the test says so.
final class _Clock implements CatalogueSearchClock {
  DateTime time = DateTime.utc(2026, 12, 28, 20);
  final List<({DateTime due, void Function() run, bool Function() live})> _timers =
      <({DateTime due, void Function() run, bool Function() live})>[];

  @override
  DateTime now() => time;

  @override
  CatalogueSearchTimer schedule(Duration after, void Function() run) {
    bool live = true;
    _timers.add((due: time.add(after), run: run, live: () => live));
    return CatalogueSearchTimer(() => live = false);
  }

  void advance(Duration by) {
    time = time.add(by);
    for (final ({DateTime due, void Function() run, bool Function() live}) t
        in List<({DateTime due, void Function() run, bool Function() live})>.of(_timers)) {
      if (t.live() && !t.due.isAfter(time)) {
        _timers.remove(t);
        t.run();
      }
    }
  }
}

/// A service that answers every name the way [answer] says.
final class _Remote implements CatalogueRemoteSource {
  _Remote(this.id);

  @override
  final String id;
  CatalogueSearchSourceResult Function(CatalogueSearchQuery query)? answer;

  @override
  bool handles(CatalogueSearchQuery query) => true;

  @override
  Future<CatalogueSearchSourceResult> search(CatalogueSearchQuery query,
          {required CatalogueCancelToken cancel, String? cursorToken}) async =>
      answer!(query);
}

/// A service that never answers, so the search stays "searching" and the spinner stays on screen.
final class _Hang implements CatalogueRemoteSource {
  _Hang(this.id);

  @override
  final String id;
  final Completer<CatalogueSearchSourceResult> never = Completer<CatalogueSearchSourceResult>();

  @override
  bool handles(CatalogueSearchQuery query) => true;

  @override
  Future<CatalogueSearchSourceResult> search(CatalogueSearchQuery query,
          {required CatalogueCancelToken cancel, String? cursorToken}) =>
      never.future;
}

CatalogueSearchSourceResult _failed(String id, CatalogueSearchQuery query, CatalogueSourceState state, FailureReason reason) =>
    CatalogueSearchSourceResult(
      sourceId: id,
      state: state,
      mode: query.mode,
      queryKey: query.aliasKey,
      namespace: query.namespace,
      reason: reason,
    );
