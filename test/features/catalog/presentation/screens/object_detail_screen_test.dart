// The object detail screen keeps the object's identity facts apart from what
// depends on the observer. The lookup's outcome (seed miss, confirmed absence,
// unreadable data, transport failure) is stated truthfully, with Retry only
// where it can help. Rise and set are the object's qualified typed day (11-05:
// D-01 to D-03, D-05, D-06, D-10) in the shared event cells: each cell shows a
// time or --:-- and nothing else, one pill under them says why, and Retry sits
// beside it only for a recoverable failure. A change of place replaces them
// with loading cells in the first frame while the name and magnitude stay,
// and times and the UTC offset are the observed place's, not the phone's.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_guidance.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/data/jpl_operation_coverage.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/legacy_route_id.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'package:astr/features/catalog/data/repositories/celestrak_orbit_client.dart';
import 'package:astr/features/catalog/data/services/satellite_observing.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_detail_snapshot.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_owned_cache.dart';
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/data/repositories/orbit_provider_transport.dart';
import 'package:astr/features/catalog/presentation/providers/satellite_detail_position_provider.dart';
import 'package:astr/features/catalog/presentation/widgets/iss_tracking_section.dart' show IssWords;
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/catalog_object.dart' show ObjectFamily;
import 'package:astr/features/catalog/domain/identity/identity_record.dart' show IdentityAlias;
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_lookup_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_observing_provider.dart' show orbitProviderTransportProvider;
import 'package:astr/features/catalog/presentation/providers/catalogue_detail_sections_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_visibility_provider.dart';
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/catalog/presentation/widgets/visibility_graph_widget.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/hive/hive.dart' show catalogueIdentityNotesBox, openCatalogueOwnedBoxes;
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;
import '../providers/object_input_state_test.dart' show ObjectSky, computedDay, crossing, unknownSlot;

/// The whole drawn screen, for the opt-in evidence captures at the end of this file.
final GlobalKey _frame = GlobalKey();

const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);
const GeoLocation london = GeoLocation(latitude: 51.5, longitude: -0.1);

const CelestialObject tObject = CelestialObject(
  id: 'mars',
  name: 'Mars',
  type: CelestialType.planet,
  iconPath: 'assets/icons/planets/mars.png',
  magnitude: -2.9,
  ephemerisId: 4,
);

/// The result the page reads once the shared visibility has settled: best at 22:55, with its reason.
const CatalogueVisibilityRead _ratedRead = CatalogueVisibilityRead.settled(
  tag: CatalogueVisibilityTag('Excellent', window: 'from 22:55'),
  guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
      verdict: 'Best at 22:55',
      reason: "Magnitude -2.9 against tonight's limit of about 6.2 here. Peaks at 50°.",
      mark: CatalogueGuidanceMark.clock),
);

/// A detail notifier that holds a fixed state and counts Retry taps.
class FixedDetail extends StateNotifier<ObjectDetailState>
    implements ObjectDetailNotifier {
  FixedDetail(super.state);
  int loads = 0;
  @override
  Future<void> loadObject() async => loads++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A projection that stays pending, for a route that only needs to show it was asked for.
class PendingIssTracking extends StateNotifier<IssTracking> implements IssTrackingController {
  // ignore: use_super_parameters
  PendingIssTracking() : super(const IssTracking.pending());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Kept for the dashboard tests that show an already loaded object.
class FakeObjectDetailNotifier extends FixedDetail {
  FakeObjectDetailNotifier(CelestialObject object)
      : super(ObjectDetailState(object: object));
}

DataEnvelope<CelestialObject> envelope(Availability a,
        {FailureReason? reason, String? message}) =>
    DataEnvelope<CelestialObject>(
        availability: a, reason: reason, message: message);

/// A settled position, 62 degrees up and 184 degrees round, for [key].
CurrentInput<CatalogueObjectPosition> placedAt(ObserverInputKey? key) => CurrentInput<CatalogueObjectPosition>.ready(
    key, CatalogueObjectPosition(instantUtc: DateTime.utc(2025, 1, 1, 20), altitudeDegrees: 62.2, azimuthDegrees: 184.4),
    availability: Availability.available);

VisibilityGraphData graphData() => VisibilityGraphData(
    objectCurve: List<GraphPoint>.generate(
        10, (int i) => GraphPoint(time: DateTime(2025, 1, 1, i), value: 45)),
    moonCurve: const <GraphPoint>[],
    optimalWindows: const <TimeRange>[]);

/// A complete typed day for [ObjectEvents]: certified [rise] and [set] when
/// given, a confirmed absence otherwise.
ObjectEvents typedDay({DateTime? rise, DateTime? set}) => ObjectEvents(computedDay(DateTime.utc(2025, 1, 1),
    rise: rise == null ? const AstronomyEventAbsent() : crossing(AstronomyCrossingKind.rise, rise),
    set: set == null ? const AstronomyEventAbsent() : crossing(AstronomyCrossingKind.set, set)));

/// A transport that fails the test's premise if it is ever asked: the detail
/// route and its restart never call a provider.
class CountingTransport implements IOrbitProviderTransport {
  int asked = 0;

  @override
  bool get isSupported => true;

  @override
  Future<OrbitHttpResponse> get(Uri uri,
      {required String userAgent, required Duration timeout, required int maxBytes}) async {
    asked++;
    throw StateError('no network in this fixture');
  }
}

Finder retryButtons(WidgetTester tester) => find.byWidgetPredicate((Widget w) => w is AstrBusyAction || (w is AstrStatus && w.actionLabel != null));

/// Counts how many times a visit followed the permanent redirects: one read
/// per recorded visit, since no redirect exists for the IDs these tests open.
class CountingRedirects implements IRedirectTable {
  int reads = 0;
  @override
  IdentityRedirect? redirectFor(ObjectId id) {
    reads++;
    return null;
  }
}

/// A repository whose answers wait on a gate per id, so a test decides in what
/// order the lookups settle.
class GatedRepository implements ICatalogRepository {
  final Map<String, Completer<void>> gates = <String, Completer<void>>{};
  Completer<void> gate(String id) => gates.putIfAbsent(id, Completer<void>.new);

  @override
  Future<DataEnvelope<CelestialObject>> getObjectData(String id) async {
    await gate(id).future;
    return DataEnvelope<CelestialObject>(
        availability: Availability.available,
        payload: CelestialObject(id: id, name: id, type: CelestialType.star, iconPath: ''));
  }

  @override
  Future<Either<Failure, List<CelestialObject>>> getAllObjects() => throw UnimplementedError();
  @override
  Future<Either<Failure, CelestialObject>> getObjectById(String id) => throw UnimplementedError();
  @override
  Future<Either<Failure, List<CelestialObject>>> getObjectsByType(CelestialType type) => throw UnimplementedError();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SpkType2 kernel;
  setUpAll(() async {
    tz_data.initializeTimeZones();
    kernel = await BundledKernel.load(rootBundle);
  });

  late FixedDetail detail;

  /// [events] answers the object's events for its key; [graph] the graph.
  /// With [ephemeris] the events run the real typed provider on that
  /// qualified boundary instead (the production route).
  Future<void> pump(
    WidgetTester tester, {
    ObjectDetailState state = const ObjectDetailState(),
    CelestialObject object = tObject,
    GeoLocation place = delhi,
    FixedObserver? selection,
    DateTime? now,
    FutureOr<CurrentInput<ObjectEvents>> Function(ObserverInputKey? key)? events,
    FutureOr<CurrentInput<CatalogueObjectPosition>> Function(ObserverInputKey? key)? position,
    IQualifiedObservingEphemeris? ephemeris,
    FutureOr<CurrentInput<VisibilityGraphData>> Function(ObserverInputKey? key)? graph,
    TextScaler scaler = TextScaler.noScaling,
    Size size = const Size(1200, 2400),
    List<Override> extra = const <Override>[],
    String? routeId,
    bool red = false,
    CatalogueVisibilityRead visibility = const CatalogueVisibilityRead.pending(),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    detail = FixedDetail(state);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => selection ?? FixedObserver(place)),
        objectDetailNotifierProvider(routeId ?? object.id).overrideWith((Ref ref) => detail),
        if (now != null) observerClockProvider.overrideWithValue(() => now),
        // The shared visibility has its own cases (catalogue_visibility_provider_test.dart): here the page
        // is given the result it would read.
        catalogueVisibilityProvider.overrideWith((Ref ref, CatalogueVisibilityRequest request) => visibility),
        if (ephemeris != null)
          qualifiedObservingEphemerisProvider.overrideWithValue(ephemeris)
        else
          objectEventsResultProvider(ObjectEventsKey(object)).overrideWith((Ref ref) async =>
              (events ??
                  (ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
                      key, typedDay(),
                      availability: Availability.available))(
                  ref.watch(objectEventsInputKeyProvider(ObjectEventsKey(object))))),
        catalogueObjectPositionResultProvider(CatalogueObjectKey(object)).overrideWith((Ref ref) async =>
            (position ?? placedAt)(ref.watch(catalogueObjectPositionInputKeyProvider(CatalogueObjectKey(object))))),
        visibilityGraphResultProvider(object.id).overrideWith((Ref ref) async =>
            (graph ??
                (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.ready(
                    key, graphData(),
                    availability: Availability.available))(
                ref.watch(visibilityGraphInputKeyProvider(object.id)))),
        ...extra,
      ],
      child: MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true, textScaler: scaler),
            child: RepaintBoundary(
                key: _frame,
                child: RedModeOverlay(enabled: red, child: ObjectDetailScreen(objectId: routeId ?? object.id)))),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  CurrentInput<ObjectEvents> times(ObserverInputKey? key,
          {DateTime? rise, DateTime? set}) =>
      CurrentInput<ObjectEvents>.ready(key, typedDay(rise: rise, set: set),
          availability: Availability.available);

  CurrentInput<ObjectEvents> outcome(ObserverInputKey? key, AstronomyOutcome<DailyAstronomyEvents> day) =>
      CurrentInput<ObjectEvents>.ready(key, ObjectEvents(day), availability: Availability.unavailable);

  List<AstrTimeCell> cells(WidgetTester tester) =>
      tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).toList();

  /// What the cell under [label] shows: its time, `--:--`, or Loading.
  String cell(WidgetTester tester, String label) {
    final AstrTimeCell c = tester.widget<AstrTimeCell>(
        find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)));
    return c.state == AstrDataState.loading ? 'Loading' : c.time ?? '--:--';
  }

  /// What a screen reader hears for the cell under [label] when it has no time.
  String? spoken(WidgetTester tester, String label) => tester
      .widget<AstrTimeCell>(find.ancestor(of: find.text(label), matching: find.byType(AstrTimeCell)))
      .spoken;

  /// The one pill under the rise and set cells, or null. The page's other
  /// regions (identity, guidance, position) have their own pills.
  String? note(WidgetTester tester) {
    final Finder pill = find.descendant(
        of: find.byType(AstrEventTimes), matching: find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
    return pill.evaluate().isEmpty ? null : tester.widget<AstrPill>(pill).text;
  }

  /// The Retry beside the note, if any.
  Finder retry() => find.byWidgetPredicate((Widget w) => w is AstrBusyAction && w.label == 'Retry');

  /// The two cells show nothing but a time or `--:--`, never words or a status.
  void onlyTimesOrDashes(WidgetTester tester) {
    expect(find.byType(AstrEventTimes), findsOneWidget);
    expect(cells(tester).map((AstrTimeCell c) => c.label), <String>['RISES', 'SETS']);
    for (final String label in <String>['RISES', 'SETS']) {
      expect(cell(tester, label), matches(RegExp(r'^(\d\d:\d\d(, \d\d:\d\d)*|--:--)$')), reason: label);
    }
    expect(find.byType(AstrStatus), findsNothing, reason: 'no status block in place of the cells');
  }

  /// Lets the production adapter finish its search and the screen rebuild.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 8; i++) {
      await tester.pump();
    }
  }

  group('the lookup outcome', () {
    testWidgets('the first load is loading', (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(isLoading: true));
      expect(find.text('Loading object'), findsOneWidget);
    });

    testWidgets('a seed miss says the bundled catalogue does not list it, without Retry or an absence claim',
        (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              envelope: envelope(Availability.missingCoverage),
              error: 'Object not found: x'));
      expect(find.text('Not in the bundled catalogue'), findsOneWidget);
      expect(find.textContaining('starter set'), findsOneWidget);
      expect(find.text('Object not found'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind,
          AstrStatusKind.unavailable);
    });

    testWidgets('a listed object whose pack is not installed names the missing pack, not a starter-set miss',
        (WidgetTester tester) async {
      const String message = 'The optional pack fixture-pack-1 is not installed, so the details of x are not available yet.';
      await pump(tester,
          state: ObjectDetailState(
              envelope: const DataEnvelope<CelestialObject>(
                  availability: Availability.missingCoverage,
                  provenance: Provenance(provider: 'catalogue-release', schemaVersion: 1, release: 'r1'),
                  message: message),
              error: message));
      expect(find.text('Detail not installed'), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Not in the bundled catalogue'), findsNothing);
      expect(find.textContaining('may exist'), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('evidence-backed absence is "Object not found"',
        (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(envelope: envelope(Availability.confirmedAbsence)));
      expect(find.text('Object not found'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('unreadable data is an error with Retry and is not "not found"',
        (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              envelope: envelope(Availability.corrupt,
                  reason: FailureReason.malformedResponse),
              error: 'bad row'));
      expect(find.text('Object data unreadable'), findsOneWidget);
      expect(find.text('Object not found'), findsNothing);
      await tester.tap(find.text('Retry'));
      expect(detail.loads, 1);
    });

    testWidgets('a transport failure is unavailable with Retry, and the spinner alone while retrying',
        (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              envelope: envelope(Availability.unavailable,
                  reason: FailureReason.offline, message: 'No connection'),
              error: 'No connection'));
      expect(find.text('Object unavailable'), findsOneWidget);
      expect(find.text('No connection'), findsOneWidget);
      expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).actionBusy, isFalse);
      await tester.tap(find.text('Retry'));
      expect(detail.loads, 1);
      detail.state = ObjectDetailState(
          envelope: envelope(Availability.unavailable,
              reason: FailureReason.offline, message: 'No connection'),
          error: 'No connection',
          isLoading: true);
      await tester.pump();
      expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).actionBusy, isTrue);
      // While Retry runs the status is the spinner alone: nothing to press twice.
      expect(find.text('Object unavailable'), findsNothing);
      expect(find.text('Retry'), findsNothing);
      expect(find.descendant(of: find.byType(AstrStatus), matching: find.byType(AstrSpinner)), findsOneWidget);
    });

    testWidgets('an unsupported request or a denial has no Retry',
        (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              envelope: envelope(Availability.unavailable,
                  reason: FailureReason.unsupportedRequest),
              error: 'An object id is required.'));
      expect(find.text('Object unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('a recovered retry replaces the error with the object', (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              envelope: envelope(Availability.unavailable,
                  reason: FailureReason.offline),
              error: 'offline'));
      detail.state = ObjectDetailState(
          object: tObject,
          envelope: DataEnvelope<CelestialObject>(
              availability: Availability.available, payload: tObject));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Object unavailable'), findsNothing);
      expect(find.text('Mars'), findsOneWidget);
    });

    testWidgets('a failed reload keeps the identity facts on screen', (WidgetTester tester) async {
      await pump(tester,
          state: ObjectDetailState(
              object: tObject,
              envelope: envelope(Availability.unavailable, reason: FailureReason.offline),
              error: 'offline'));
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('Object unavailable'), findsNothing);
    });
  });

  group('identity facts', () {
    testWidgets('name, type and magnitude show', (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(object: tObject));
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Planet'), findsNWidgets(2), reason: 'the family pill and the Family readout');
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('-2.9'), findsOneWidget, reason: 'to one decimal');
      expect(find.text('Details'), findsNothing);
      expect(find.text('Distance'), findsNothing, reason: 'the invented Variable and N/A are gone');
      expect(find.text('Visibility'), findsOneWidget);
    });
  });

  group('rise and set: the object\'s typed day', () {
    testWidgets('times and the offset are the observed place\'s, not the phone\'s',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => times(key,
              rise: DateTime.utc(2025, 1, 1, 6, 30),
              set: DateTime.utc(2025, 1, 1, 18, 0)));
      expect(cell(tester, 'RISES'), '12:00');
      expect(cell(tester, 'SETS'), '23:30');
      onlyTimesOrDashes(tester);
      expect(note(tester), isNull, reason: 'both cells have a time');
      expect(find.text('UTC+5:30'), findsNothing, reason: 'no offset pill under Rises and Sets');
    });

    testWidgets('pending events are loading cells, never --:--', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (_) => Completer<CurrentInput<ObjectEvents>>().future);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      expect(find.descendant(of: find.byType(AstrEventTimes), matching: find.text('--:--')), findsNothing);
      expect(note(tester), isNull);
      expect(find.text('Mars'), findsOneWidget, reason: 'identity facts stay');
    });

    testWidgets('a certified rise stays beside an indeterminate set, which is not an absence',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => outcome(
              key,
              computedDay(DateTime.utc(2025, 1, 1),
                  rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 6, 30)), set: unknownSlot)));
      expect(cell(tester, 'RISES'), '12:00');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), isNull, reason: 'heard as Unavailable, not as an absence');
      onlyTimesOrDashes(tester);
      expect(note(tester), 'Set unavailable on this date');
      expect(find.textContaining("doesn't"), findsNothing);
      expect(retry(), findsNothing, reason: 'deterministic uncertainty has no Retry');
    });

    testWidgets('a confirmed absence is --:-- heard as the answer, and the pill says it for the place\'s date',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          now: DateTime.utc(2025, 1, 1, 21),
          events: (ObserverInputKey? key) => times(key, rise: DateTime.utc(2025, 1, 1, 6, 30)));
      expect(cell(tester, 'RISES'), '12:00');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), 'No set today', reason: 'the selected date is the place\'s own today');
      onlyTimesOrDashes(tester);
      expect(note(tester), "Mars doesn't set today");
      expect(retry(), findsNothing);
    });

    testWidgets('a confirmed whole day above the horizon reads as such in both cells and the pill',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) =>
              outcome(key, computedDay(DateTime.utc(2025, 1, 1), whole: AstronomyHorizonState.alwaysAbove)));
      expect(cell(tester, 'RISES'), '--:--');
      expect(spoken(tester, 'RISES'), 'Stays above the horizon');
      expect(spoken(tester, 'SETS'), 'Stays above the horizon');
      expect(note(tester), 'Mars stays up all day on this date');
    });

    testWidgets('an unsupported date and a height requirement have their own words and no Retry; the facts stay',
        (WidgetTester tester) async {
      AstronomyOutcome<DailyAstronomyEvents> day =
          const AstronomyDateUnsupported<DailyAstronomyEvents>(AstronomyCoverageLimit.earthRotation);
      await pump(tester,
          state: const ObjectDetailState(object: tObject), events: (ObserverInputKey? key) => outcome(key, day));
      onlyTimesOrDashes(tester);
      expect(find.descendant(of: find.byType(AstrEventTimes), matching: find.text('--:--')), findsNWidgets(2));
      expect(note(tester), 'Rise and set times not supported for this date');
      expect(retry(), findsNothing);
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('Visibility'), findsOneWidget, reason: 'the graph is its own region');

      day = const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>();
      final ProviderContainer c = ProviderScope.containerOf(tester.element(find.byType(ObjectDetailScreen)));
      c.invalidate(objectEventsResultProvider(ObjectEventsKey(tObject)));
      await settle(tester);
      expect(note(tester), 'Rise and set times need a verified observer height');
      expect(retry(), findsNothing);
    });

    testWidgets('a recoverable failure offers one Retry beside the pill; while it runs the cells are Loading, then recover quietly',
        (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      int calls = 0;
      bool retried = false;
      final Completer<CurrentInput<ObjectEvents>> second = Completer<CurrentInput<ObjectEvents>>();
      ObserverInputKey? current;
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) {
            current = key;
            if (key != null) calls++;
            if (retried) return second.future;
            return outcome(key,
                const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true));
          });
      onlyTimesOrDashes(tester);
      expect(note(tester), 'Rise and set times unavailable on this date');
      expect(retry(), findsOneWidget);
      expect(find.descendant(of: find.byType(AstrTimeCell), matching: find.text('Retry')), findsNothing,
          reason: 'never inside a cell');
      retried = true;
      await tester.tap(retry());
      await tester.pump();
      expect(calls, 2, reason: 'Retry reruns the same key once');
      // While it runs the cells are exactly their Loading variant.
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      expect(note(tester), isNull, reason: 'no note while loading');
      expect(retry(), findsNothing, reason: 'nothing to press twice');
      expect(find.text('UTC+5:30'), findsNothing, reason: 'the offset pill is gone (owner-directed, Phase 18 UAT)');
      expect(find.text('Mars'), findsOneWidget);
      second.complete(times(current, rise: DateTime.utc(2025, 1, 1, 6, 30), set: DateTime.utc(2025, 1, 1, 18)));
      await tester.pump();
      await tester.pump();
      expect(cell(tester, 'RISES'), '12:00');
      expect(note(tester), isNull, reason: 'the times replace the spinners quietly');
      expect(retry(), findsNothing);
      semantics.dispose();
    });

    testWidgets('a failure that would fail again has no Retry', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => outcome(
              key, const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.calculation, recoverable: false)));
      expect(note(tester), 'Rise and set times unavailable on this date');
      expect(retry(), findsNothing);
    });

    testWidgets('an object with no sky position says so, distinct from a calculation, and offers no Retry',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => CurrentInput<ObjectEvents>.failed(
              key, const ObjectInputUnsupported('Mars'),
              availability: Availability.missingCoverage));
      onlyTimesOrDashes(tester);
      expect(note(tester), 'Rise and set times need a sky position');
      expect(retry(), findsNothing);
      expect(find.text('Mars'), findsOneWidget);
    });

    testWidgets('a new place replaces the events in the first frame and keeps the identity facts',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) {
            if (key != null && key.latitude == delhi.latitude) {
              return times(key,
                  rise: DateTime.utc(2025, 1, 1, 6, 30),
                  set: DateTime.utc(2025, 1, 1, 18));
            }
            return Completer<CurrentInput<ObjectEvents>>().future;
          });
      expect(cell(tester, 'RISES'), '12:00');
      final FixedObserver observer = ProviderScope.containerOf(
              tester.element(find.byType(ObjectDetailScreen)))
          .read(astrContextProvider.notifier) as FixedObserver;
      observer.select(london);
      await tester.pump();
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue,
          reason: 'Delhi\'s times never appear under London');
      expect(find.text('UTC+5:30'), findsNothing);
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Brightness'), findsOneWidget);
    });

    testWidgets('at 200% text on a phone-width screen the cells, the pill and Retry reflow without overflow',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          size: const Size(390, 2400),
          events: (ObserverInputKey? key) => outcome(
              key, const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true)),
          scaler: const TextScaler.linear(2));
      expect(tester.takeException(), isNull);
      expect(note(tester), 'Rise and set times unavailable on this date');
      final Rect pill = tester.getRect(find.descendant(
          of: find.byType(AstrEventTimes), matching: find.byWidgetPredicate((Widget w) => w is AstrPill && w.info)));
      expect(tester.getRect(retry()).overlaps(pill), isFalse, reason: 'beside or under the pill, never over it');
    });
  });

  group('the typed provider across selection changes (11-05 Task 2)', () {
    testWidgets('reloading the same object ID replaces rise and set and Retry uses the corrected direction',
        (WidgetTester tester) async {
      const CelestialObject first = CelestialObject(
          id: 'fixed-reload', name: 'Fixed direction', type: CelestialType.star, iconPath: '', ra: 10, dec: 20);
      const CelestialObject corrected = CelestialObject(
          id: 'fixed-reload', name: 'Fixed direction', type: CelestialType.star, iconPath: '', ra: 30, dec: 40);
      final DateTime day = DateTime.utc(2025, 1, 1);
      final ObjectSky sky = ObjectSky();
      await pump(tester,
          object: first, state: const ObjectDetailState(object: first), ephemeris: sky);
      expect(cell(tester, 'RISES'), '13:36');
      expect(cell(tester, 'SETS'), '01:36');

      sky
        ..outcome = const AstronomyFailure<DailyAstronomyEvents>(AstronomyFailureKind.kernelLoad, recoverable: true)
        ..hold[delhi.latitude] = Completer<void>();
      detail.state = const ObjectDetailState(object: corrected);
      await tester.pump();
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      sky.release(delhi.latitude);
      await settle(tester);
      expect(retry(), findsOneWidget);

      sky.outcome = computedDay(day,
          rise: crossing(AstronomyCrossingKind.rise, day.add(const Duration(hours: 9))),
          set: crossing(AstronomyCrossingKind.set, day.add(const Duration(hours: 21))));
      await tester.tap(retry());
      await settle(tester);
      expect(sky.fixedCalls.map((call) => (call.ra, call.dec)), [(10, 20), (30, 40), (30, 40)]);
      expect(cell(tester, 'RISES'), '14:30');
      expect(cell(tester, 'SETS'), '02:30');
    });

    testWidgets('a certified rise beside an indeterminate set survives a changed-key race, and the late place is dropped',
        (WidgetTester tester) async {
      final ObjectSky sky = ObjectSky()
        ..outcome = computedDay(DateTime.utc(2025, 1, 1),
            rise: crossing(AstronomyCrossingKind.rise, DateTime.utc(2025, 1, 1, 6, 30)), set: unknownSlot)
        ..hold[delhi.latitude] = Completer<void>();
      final FixedObserver observer = FixedObserver(delhi);
      await pump(tester, state: const ObjectDetailState(object: tObject), selection: observer, ephemeris: sky);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      observer.select(london);
      await tester.pump();
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue,
          reason: 'the new place is pending in its first frame');
      await settle(tester);
      expect(cell(tester, 'RISES'), '06:30', reason: 'London is on UTC in January');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), isNull, reason: 'indeterminate, not an absence');
      expect(note(tester), 'Set unavailable on this date');
      sky.release(delhi.latitude);
      await settle(tester);
      expect(cell(tester, 'RISES'), '06:30', reason: 'the late reply for Delhi is never shown under London');
      expect(find.text('UTC+0'), findsNothing, reason: 'no offset pill under Rises and Sets');
      expect(find.text('Mars'), findsOneWidget);
    });
  });

  group('the production route: the real typed provider on the JPL adapter', () {
    const GeoLocation tokyo = GeoLocation(latitude: 35.6762, longitude: 139.6503);
    const GeoLocation greenwich = GeoLocation(latitude: 51.4779, longitude: -0.0015);
    const CelestialObject moon = CelestialObject(
        // The catalogue's Moon carries its ephemeris id; without one a satellite is a man-made one.
        id: 'moon', name: 'Moon', type: CelestialType.satellite, iconPath: '', magnitude: -12.74, ephemerisId: 1);
    const CelestialObject sun = CelestialObject(id: 'sun', name: 'Sun', type: CelestialType.star, iconPath: '', magnitude: -26.74);
    const CelestialObject sirius = CelestialObject(
        id: 'sirius', name: 'Sirius', type: CelestialType.star, iconPath: '', magnitude: -1.46, ra: 101.287155, dec: -16.716116);

    JplObservingEphemeris jpl({HorizontalPosition Function(TopocentricFrame, int)? evaluate}) =>
        JplObservingEphemeris(loadKernel: () async => kernel, evaluateBody: evaluate);

    testWidgets('a certified moonrise with a confirmed absent moonset on the place\'s civil date',
        (WidgetTester tester) async {
      // Tokyo, 24 July 2026: the Moon rises and does not set in the civil day
      // (phase11_event_reference.json, "Tokyo Moon rise only", 05:51:32 UTC).
      await pump(tester,
          object: moon,
          state: const ObjectDetailState(object: moon),
          selection: FixedObserver(tokyo, date: DateTime.utc(2026, 7, 24, 3), current: false),
          now: DateTime.utc(2026, 8, 2),
          ephemeris: jpl());
      await settle(tester);
      final CurrentInput<ObjectEvents> events = ProviderScope.containerOf(tester.element(find.byType(ObjectDetailScreen)))
          .read(objectEventsStateProvider(ObjectEventsKey(moon)));
      expect(events.value!.computed!.isComplete, isTrue);
      expect(events.value!.computed!.set, isA<AstronomyEventAbsent>());
      expect(cell(tester, 'RISES'), '14:51', reason: '05:51 UTC is 14:51 in Tokyo');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), 'No set on this date');
      onlyTimesOrDashes(tester);
      expect(note(tester), "The Moon doesn't set on this date");
      expect(find.text('UTC+9'), findsNothing, reason: 'no offset pill');
      expect(find.text('Moon'), findsOneWidget, reason: 'the identity stays');
    });

    testWidgets('a stored sky direction is resolved at the standard altitude across the civil date',
        (WidgetTester tester) async {
      // London, 26 October 2025 (the clocks go back): Sirius rises twice and
      // sets once in the civil day (phase11_event_reference.json, "London DST
      // end", fixed direction): 23:52:32 UTC on the 25th (00:52 BST), 09:01:38
      // UTC and 23:48:36 UTC (GMT). The site carries the reference's 46 m.
      await pump(tester,
          object: sirius,
          state: const ObjectDetailState(object: sirius),
          selection: FixedObserver(greenwich, date: DateTime.utc(2025, 10, 26, 12), current: false),
          ephemeris: jpl(),
          extra: <Override>[
            verifiedAstronomyHeightProvider.overrideWith((Ref ref, AstronomySiteCoordinates c) =>
                const VerifiedEllipsoidalHeight(metres: 46, source: 'CSPICE site fixture')),
          ]);
      await settle(tester);
      expect(cell(tester, 'RISES'), '00:52, 23:48');
      expect(cell(tester, 'SETS'), '09:01');
      expect(note(tester), isNull);
      onlyTimesOrDashes(tester);
    });

    testWidgets('a certified sunrise stays when a disjoint later span cannot be resolved',
        (WidgetTester tester) async {
      // Unusable Sun geometry from 13:00 UTC: the morning certifies sunrise,
      // the afternoon can neither certify nor exclude sunset.
      final DateTime unusable = DateTime.utc(2023, 12, 1, 13);
      final double unusableTdb = EphemerisTime.utcToTdbSeconds(unusable, LeapSeconds.at(unusable).offset);
      await pump(tester,
          object: sun,
          state: const ObjectDetailState(object: sun),
          selection: FixedObserver(greenwich, date: DateTime.utc(2023, 12, 1, 12), current: false),
          ephemeris: jpl(evaluate: (TopocentricFrame frame, int target) {
            if (target == 10 && frame.tdb >= unusableTdb) throw StateError('Geometry unavailable');
            return frame.body(target);
          }));
      await settle(tester);
      expect(cell(tester, 'RISES'), matches(RegExp(r'^0[78]:\d\d$')), reason: 'London is on UTC in December');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), isNull, reason: 'Unavailable, not an absence');
      expect(note(tester), 'Set unavailable on this date');
      expect(find.textContaining("doesn't"), findsNothing);
      expect(retry(), findsNothing);
    });

    testWidgets('a date past the qualified range is not supported, with no Retry', (WidgetTester tester) async {
      await pump(tester,
          object: sirius,
          state: const ObjectDetailState(object: sirius),
          // Two days past the end of the Earth-rotation dates.
          selection: FixedObserver(greenwich, date: JplOperationCoverage.rotationEndUtc.add(const Duration(days: 2, hours: 20)), current: false),
          ephemeris: jpl());
      await settle(tester);
      expect(find.descendant(of: find.byType(AstrEventTimes), matching: find.text('--:--')), findsNWidgets(2));
      expect(note(tester), 'Rise and set times not supported for this date');
      expect(retry(), findsNothing);
      expect(find.text('Sirius'), findsOneWidget);
    });
  });

  // 18-10: identity at once, then position, events and guidance each settle on
  // their own for the selected observer (CONTEXT D-12). The page reserves each
  // region from the first frame, one pill explains a region, Retry is the small
  // replay icon and only where asking again can help, and a reply for a
  // superseded place, date or time never shows under the current one.
  group('progressive detail (18-10)', () {
    const CatalogueDetailIdentity marsIdentity = CatalogueDetailIdentity(
        name: 'Mars',
        family: ObjectFamily.solarSystem,
        aliases: <String>['Red Planet'],
        sourceLabel: 'Astr bundled catalogue',
        magnitude: -2.9);

    /// The pills of the whole page, in order.
    List<String> pills(WidgetTester tester) => tester
        .widgetList<AstrPill>(find.byType(AstrPill))
        .where((AstrPill p) => p.info)
        .map((AstrPill p) => p.text)
        .toList();

    List<AstrReadout> readouts(WidgetTester tester) => tester.widgetList<AstrReadout>(find.byType(AstrReadout)).toList();

    AstrReadout readout(WidgetTester tester, String label) =>
        readouts(tester).firstWhere((AstrReadout r) => r.label == label);

    AstrGuidanceCard guidanceCard(WidgetTester tester) => tester.widget<AstrGuidanceCard>(find.byType(AstrGuidanceCard));

    // No other region of these pages has a Retry, so the one found is the position's.
    Finder retryInPosition() => retry();

    testWidgets('the identity shows in the first frame while every other region is loading, each with its own pill',
        (WidgetTester tester) async {
      final Completer<CurrentInput<CatalogueObjectPosition>> position = Completer<CurrentInput<CatalogueObjectPosition>>();
      final Completer<CurrentInput<ObjectEvents>> events = Completer<CurrentInput<ObjectEvents>>();
      await pump(tester,
          state: const ObjectDetailState(object: tObject, identity: marsIdentity),
          position: (ObserverInputKey? key) => position.future,
          events: (ObserverInputKey? key) => events.future);
      // Identity, never gated.
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Also known as Red Planet'), findsOneWidget);
      expect(readout(tester, 'Family').value, 'Planet');
      expect(readout(tester, 'Brightness').value, '-2.9');
      expect(find.text('Source'), findsNothing, reason: 'the Source cell is gone: too much information');
      expect(find.text('Distance'), findsNothing, reason: 'the invented Variable and N/A are gone');
      // Position, guidance and rise and set: space reserved, Loading variant, one pill each. The "Observing
      // guidance" heading is gone (owner-directed): the card stands on its own.
      expect(find.text('Observing guidance'), findsNothing);
      expect(readout(tester, 'Altitude').state, AstrDataState.loading);
      expect(readout(tester, 'Azimuth').state, AstrDataState.loading);
      expect(guidanceCard(tester).state, AstrGuidanceState.loading, reason: 'the verdict card is reserved and loading');
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      expect(pills(tester), containsAll(<String>['Loading guidance', 'Loading position']));
      expect(find.text('Loading position'), findsOneWidget);
      // Settling one region leaves the others loading.
      position.complete(placedAt(null));
      await tester.pump();
      await tester.pump();
      expect(readout(tester, 'Altitude').state, AstrDataState.loading, reason: 'the reply carried another key');
      events.complete(times(null));
      await tester.pump();
      expect(find.text('Mars'), findsOneWidget);
    });

    testWidgets('a settled position reads in degrees with its compass word, under Position now or Position at selected time',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject, identity: marsIdentity),
          now: DateTime.utc(2025, 1, 1, 20),
          visibility: _ratedRead);
      expect(find.text('Position now'), findsOneWidget);
      expect(readout(tester, 'Altitude').value, '62°');
      expect(readout(tester, 'Azimuth').value, '184°');
      expect(readout(tester, 'Azimuth').detail, 'South (S)', reason: 'the full compass name with its letters');
      expect(readout(tester, 'Azimuth').spokenDetail, 'south');
      expect(readout(tester, 'Altitude').spokenValue, '62 degrees');
      expect(pills(tester).where((String t) => t.startsWith('Loading')), isEmpty);
      await pump(tester,
          state: const ObjectDetailState(object: tObject, identity: marsIdentity),
          now: DateTime.utc(2025, 3, 1, 20),
          visibility: _ratedRead);
      expect(find.text('Position at selected time'), findsOneWidget, reason: 'the live clock is another day');
    });

    testWidgets('an unknown brightness is --:-- with one pill, and no naked-eye verdict is given',
        (WidgetTester tester) async {
      const CelestialObject unknown = CelestialObject(
          id: 'tycho', name: 'Tycho star', type: CelestialType.star, iconPath: '', ra: 10, dec: 20);
      await pump(tester, object: unknown, state: const ObjectDetailState(object: unknown));
      expect(readout(tester, 'Brightness').state, AstrDataState.unavailable);
      expect(readout(tester, 'Brightness').placeholder, '--:--');
      // The two "Brightness unknown" pills are one info button on the Brightness card; tapping it shows a toast.
      expect(find.text('Brightness unknown'), findsNothing);
      expect(pills(tester), isNot(contains('Brightness unknown · No naked-eye verdict')));
      expect(readout(tester, 'Brightness').onInfo, isNotNull, reason: 'the info button sits in the Brightness card head');
      expect(guidanceCard(tester).state, AstrGuidanceState.unknownBrightness);
      expect(guidanceCard(tester).verdict, isNull, reason: 'no verdict is invented');
      expect(guidanceCard(tester).reason, 'At 62° in the south.', reason: 'position only');
      expect(find.text('Position now'), findsNothing);
    });

    testWidgets('a known brightness with a position shows the shared verdict with its reason, never a promise',
        (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(object: tObject), visibility: _ratedRead);
      final AstrGuidanceCard card = guidanceCard(tester);
      expect(card.state, AstrGuidanceState.rated);
      expect(card.verdict, 'Best at 22:55');
      expect(card.mark, AstrGuidanceMark.clock);
      expect(card.reason, startsWith('Magnitude -2.9 against tonight'), reason: 'the reason leads with its evidence');
      expect(pills(tester), isNot(contains('No naked-eye verdict yet')), reason: 'the old stub is gone');
      expect(find.textContaining('You will see'), findsNothing);
      expect(find.textContaining('No naked-eye verdict yet'), findsNothing);
    });

    // Each state is its own page, so the shared result a page reads is exactly the one the case names.
    for (final ({String name, CatalogueVisibilityRead read, AstrGuidanceState state, String? verdict, String? pill}) c in <({
      String name,
      CatalogueVisibilityRead read,
      AstrGuidanceState state,
      String? verdict,
      String? pill
    })>[
      (
        name: 'Not observable',
        read: const CatalogueVisibilityRead.settled(
            guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.noWindow,
                verdict: 'Not observable tonight', reason: 'Stays below the horizon from here.')),
        state: AstrGuidanceState.noWindow,
        verdict: 'Not observable tonight',
        pill: null,
      ),
      (
        name: 'Too cloudy',
        read: const CatalogueVisibilityRead.settled(
            guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.cloudOnly,
                verdict: 'Too cloudy', reason: 'Forecast cloud covers every hour this object would otherwise be usable tonight.')),
        state: AstrGuidanceState.cloudOnly,
        verdict: 'Too cloudy',
        pill: null,
      ),
      (
        name: 'an old orbit',
        read: const CatalogueVisibilityRead.settled(
            guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.unavailable, note: 'Orbit data too old')),
        state: AstrGuidanceState.unavailable,
        verdict: null,
        pill: 'Orbit data too old',
      ),
      (
        name: 'a saved cloud forecast',
        read: const CatalogueVisibilityRead.settled(
            guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
                verdict: 'Visible now',
                reason: "Magnitude 0.5 against tonight's limit of about 6.2 here. Peaks at 50°.",
                note: 'Cloud forecast saved 3 h ago · Clouds may have changed')),
        state: AstrGuidanceState.rated,
        verdict: 'Visible now',
        pill: 'Cloud forecast saved 3 h ago · Clouds may have changed',
      ),
      (
        name: 'clouds not included',
        read: const CatalogueVisibilityRead.settled(
            guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.rated,
                verdict: 'Best at 22:55',
                reason: "Magnitude 0.5 against tonight's limit of about 6.2 here. Peaks at 50°.",
                note: 'Cloud forecast unavailable · Clouds not included',
                mark: CatalogueGuidanceMark.clock,
                retry: CatalogueGuidanceRetry.sky)),
        state: AstrGuidanceState.rated,
        verdict: 'Best at 22:55',
        pill: 'Cloud forecast unavailable · Clouds not included',
      ),
    ]) {
      testWidgets('the card for ${c.name} is its own state, with its own words and at most one pill', (WidgetTester tester) async {
        await pump(tester, state: const ObjectDetailState(object: tObject), visibility: c.read);
        final AstrGuidanceCard card = guidanceCard(tester);
        expect(card.state, c.state);
        expect(card.verdict, c.verdict);
        if (c.pill != null) expect(pills(tester), contains(c.pill));
        expect(pills(tester).where((String t) => t.startsWith('Loading')), isEmpty);
        expect(find.textContaining('No naked-eye verdict yet'), findsNothing);
      });
    }

    testWidgets('Retry sits beside the pill only where asking again can help', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          visibility: const CatalogueVisibilityRead.settled(
              guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.unavailable,
                  note: 'Guidance calculation unavailable', retry: CatalogueGuidanceRetry.calculation)));
      expect(guidanceCard(tester).onRetry, isNotNull);
    });

    testWidgets('a limit Retry cannot lift draws no Retry', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          visibility: const CatalogueVisibilityRead.settled(
              guidance: CatalogueGuidanceWords(CatalogueGuidanceKind.unavailable, note: 'Orbit data too old')));
      expect(guidanceCard(tester).onRetry, isNull);
    });

    testWidgets('on a narrow screen the card keeps its verdict, reason and one pill inside the column', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          visibility: _ratedRead,
          size: const Size(320, 3600));
      expect(tester.takeException(), isNull);
      expect(find.text('Best at 22:55'), findsOneWidget);
      final Rect card = tester.getRect(find.byType(AstrGuidanceCard));
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(320));
    });

    testWidgets('a position that cannot be had is --:-- with its one pill, no second pill, and the other regions keep their values',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) =>
              times(key, rise: DateTime.utc(2025, 1, 1, 6, 30), set: DateTime.utc(2025, 1, 1, 18)),
          position: (ObserverInputKey? key) => CurrentInput<CatalogueObjectPosition>.failed(
              key, const CataloguePositionRefused(CataloguePositionLimit.dateNotSupported),
              availability: Availability.missingCoverage,
              limits: const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false)]));
      expect(readout(tester, 'Altitude').state, AstrDataState.unavailable);
      expect(readout(tester, 'Altitude').placeholder, '--:--');
      expect(pills(tester).where((String t) => t == 'Date not supported'), hasLength(1));
      expect(pills(tester).where((String t) => t.contains('verdict')), isEmpty, reason: 'the page\'s one pill is under Position');
      expect(retryInPosition(), findsNothing, reason: 'asking again cannot move the date');
      expect(cell(tester, 'RISES'), '12:00', reason: 'the events keep their own value');
      expect(find.text('Mars'), findsOneWidget);
    });

    testWidgets('a recoverable failure offers the small Retry beside its pill; while it runs the cells are Loading, then the value replaces them',
        (WidgetTester tester) async {
      bool retried = false;
      int asked = 0;
      final Completer<CurrentInput<CatalogueObjectPosition>> second = Completer<CurrentInput<CatalogueObjectPosition>>();
      ObserverInputKey? current;
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          position: (ObserverInputKey? key) {
            current = key;
            if (key != null) asked++;
            if (retried) return second.future;
            return CurrentInput<CatalogueObjectPosition>.failed(
                key, const CataloguePositionRefused(CataloguePositionLimit.unavailable),
                availability: Availability.unavailable,
                limits: const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: true)]);
          });
      expect(pills(tester), contains('Calculation unavailable'));
      expect(retryInPosition(), findsOneWidget);
      retried = true;
      await tester.tap(retryInPosition());
      await tester.pump();
      expect(asked, 2, reason: 'Retry asks the same key once');
      expect(readout(tester, 'Altitude').state, AstrDataState.loading);
      expect(retryInPosition(), findsNothing, reason: 'nothing to press twice');
      second.complete(placedAt(current));
      await tester.pump();
      await tester.pump();
      expect(readout(tester, 'Altitude').value, '62°');
      expect(pills(tester), isNot(contains('Calculation unavailable')));
    });

    testWidgets('a new place returns the observer-dependent regions to Loading in the first frame while the identity stays, and the old place\'s late reply is dropped',
        (WidgetTester tester) async {
      final Completer<CurrentInput<CatalogueObjectPosition>> delhiReply = Completer<CurrentInput<CatalogueObjectPosition>>();
      bool held = false;
      await pump(tester,
          state: const ObjectDetailState(object: tObject, identity: marsIdentity),
          position: (ObserverInputKey? key) {
            if (held && key != null && key.latitude == delhi.latitude) return delhiReply.future;
            if (key != null && key.latitude == london.latitude) {
              return CurrentInput<CatalogueObjectPosition>.ready(
                  key,
                  CatalogueObjectPosition(instantUtc: DateTime.utc(2025, 1, 1, 20), altitudeDegrees: 11.4, azimuthDegrees: 90),
                  availability: Availability.available);
            }
            return placedAt(key);
          });
      expect(readout(tester, 'Altitude').value, '62°');
      held = true;
      final FixedObserver observer = ProviderScope.containerOf(tester.element(find.byType(ObjectDetailScreen)))
          .read(astrContextProvider.notifier) as FixedObserver;
      observer.select(london);
      await tester.pump();
      await tester.pump();
      expect(readout(tester, 'Altitude').value, '11°', reason: 'London\'s position');
      // Back to Delhi: Loading at once, never London's value.
      observer.select(delhi);
      await tester.pump();
      expect(readout(tester, 'Altitude').state, AstrDataState.loading, reason: 'London\'s 11° never shows under Delhi');
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Also known as Red Planet'), findsOneWidget);
      // Another change before Delhi answers: its late reply is dropped.
      observer.select(london);
      await tester.pump();
      await tester.pump();
      delhiReply.complete(placedAt(null));
      await tester.pump();
      await tester.pump();
      expect(readout(tester, 'Altitude').value, '11°', reason: 'the old reply never shows under the new place');
    });

    testWidgets('a live position is calculated again every half minute under the same key, quietly, and a chosen time is not',
        (WidgetTester tester) async {
      int asked = 0;
      final Completer<CurrentInput<CatalogueObjectPosition>> second = Completer<CurrentInput<CatalogueObjectPosition>>();
      await pump(tester, state: const ObjectDetailState(object: tObject), position: (ObserverInputKey? key) {
        if (key != null) asked++;
        if (asked >= 2) return second.future;
        return placedAt(key);
      });
      expect(asked, 1);
      await tester.pump(kLivePositionRefresh);
      await tester.pump();
      expect(asked, 2, reason: 'one quiet refresh');
      expect(readout(tester, 'Altitude').value, '62°', reason: 'the shown value stays until the new one arrives');
      expect(readout(tester, 'Altitude').state, AstrDataState.data);
      // While the second answer is still running a tick asks nothing more.
      await tester.pump(kLivePositionRefresh);
      await tester.pump();
      expect(asked, 2, reason: 'a refresh still running is not asked again');
      second.complete(placedAt(null));
      await tester.pump();
      await tester.pump(kLivePositionRefresh);
      await tester.pump();
      expect(asked, 3, reason: 'the next tick after it answered');
    });

    testWidgets('a position at a chosen time is not refreshed on the clock', (WidgetTester tester) async {
      int asked = 0;
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          selection: FixedObserver(delhi, date: DateTime.utc(2025, 2, 1, 20), current: false),
          position: (ObserverInputKey? key) {
        if (key != null) asked++;
        return placedAt(key);
      });
      expect(asked, 1);
      await tester.pump(kLivePositionRefresh * 3);
      expect(asked, 1);
      expect(find.text('Position at selected time'), findsOneWidget);
    });

    testWidgets('a station is one satellite page: its own Position now, no second Position, no Guidance, no placeholder facts',
        (WidgetTester tester) async {
      const CelestialObject station = CelestialObject(
          id: kIssObjectId, name: 'International Space Station', type: CelestialType.satellite, iconPath: '');
      await pump(tester, state: const ObjectDetailState(object: station), object: station, extra: <Override>[
        issTrackingProvider(ObjectId.parse(kIssObjectId)).overrideWith((Ref ref) => PendingIssTracking()),
      ]);
      await settle(tester);
      expect(find.text('Observing guidance'), findsNothing);
      expect(find.text('Position now'), findsOneWidget, reason: 'its own Position section, the one every satellite page has');
      expect(find.text('Position'), findsNothing, reason: 'no second, standard Position section');
      expect(find.text('Distance'), findsNothing);
    });
  });

  // An identity the catalogue holds no object for (a satellite or star chosen
  // from an online search, a moon, a small body): the page says what it knows,
  // computes nothing, and says once why (CONTEXT D-09).
  group('identities without an object (18-10)', () {
    CatalogueDetailIdentity satellite({String? norad = '48274'}) => CatalogueDetailIdentity(
        name: 'TIANHE',
        family: ObjectFamily.artificialSatellite,
        aliases: norad == null ? const <String>[] : <String>['NORAD $norad'],
        sourceLabel: 'CelesTrak',
        providerAlias: norad == null ? null : IdentityAlias(namespaceWire: 'norad', text: norad));

    List<String> pills(WidgetTester tester) => tester
        .widgetList<AstrPill>(find.byType(AstrPill))
        .where((AstrPill p) => p.info)
        .map((AstrPill p) => p.text)
        .toList();

    Finder mapButton() => find.byWidgetPredicate((Widget w) => w is AstrGlassButton && w.label == 'Show on Sky Map');

    testWidgets('another satellite uses the shared identity and position cards, with a Map action',
        (WidgetTester tester) async {
      await pump(tester, routeId: 'norad:48274', state: ObjectDetailState(identity: satellite()), extra: <Override>[
        satelliteDetailOrbitProvider((norad: '48274', savedOnly: false)).overrideWith(
            (Ref ref) async => (orbit: null, failure: OrbitFetchFailure.noCurrentElements)),
      ]);
      await settle(tester);
      expect(find.text('TIANHE'), findsOneWidget);
      expect(find.text('Also known as NORAD 48274'), findsOneWidget);
      expect(find.text('Satellite'), findsNWidgets(2));
      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('CelesTrak'), findsNothing, reason: 'the Source cell is gone');
      expect(pills(tester).where((String t) => t == 'No current orbit data'), isEmpty,
          reason: 'technical satellite states stay out of the page');
      expect(find.text('Next likely visible pass'), findsNothing);
      expect(find.textContaining('pass'), findsNothing);
      // One page for every satellite: no Rises and Sets, no verdict, no graph; only Position now with its three cells.
      expect(find.byType(AstrEventTimes), findsOneWidget);
      expect(find.text('Naked-eye verdict'), findsNothing);
      expect(find.text('Altitude'), findsOneWidget);
      expect(find.text('Distance from you'), findsOneWidget);
      expect(find.text('Position now'), findsOneWidget);
      for (final String label in <String>['Altitude', 'Azimuth', 'Distance from you']) {
        expect(tester.widgetList<AstrReadout>(find.byType(AstrReadout)).firstWhere((AstrReadout r) => r.label == label).state,
            AstrDataState.unavailable);
      }
      expect(find.byType(VisibilityGraphWidget), findsOneWidget);
      expect(mapButton(), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('an artificial satellite shows the shared map estimate and advances locally', (WidgetTester tester) async {
      DateTime clock = DateTime.utc(2026, 12, 8, 16, 30);
      const AstronomyObserverSite site = AstronomyObserverSite(
          latitudeDegrees: 20, longitudeDegrees: 75, timeZoneId: 'Asia/Kolkata');
      final CelestrakSolution orbit = CelestrakParser.active(utf8.encode(
        'OBJECT_NAME,OBJECT_ID,NORAD_CAT_ID,EPOCH,MEAN_MOTION,ECCENTRICITY,INCLINATION,RA_OF_ASC_NODE,'
        'ARG_OF_PERICENTER,MEAN_ANOMALY,BSTAR,EPHEMERIS_TYPE\n'
        'TIANHE,2099-001A,48274,2026-12-08T16:30:00,2.1,.001,2,10,20,0,0,0',
      ), fetchedAt: clock).single;
      int reads = 0;
      await pump(tester, routeId: 'norad:48274', state: ObjectDetailState(identity: satellite()), extra: <Override>[
        observerClockProvider.overrideWithValue(() => clock),
        satelliteDetailSiteProvider.overrideWithValue(site),
        satelliteDetailOrbitProvider((norad: '48274', savedOnly: false)).overrideWith((Ref ref) async {
          reads++;
          return (orbit: orbit, failure: null);
        }),
      ]);
      await settle(tester);
      expect(find.text('Approximate position'), findsNothing);
      expect(find.textContaining('km above Earth'), findsOneWidget);
      final SatelliteLook? Function(DateTime) sample = SatelliteObserving().provisionalPosition(site, orbit.epochUtc, orbit.elements)!;
      String range() => tester.widgetList<AstrReadout>(find.byType(AstrReadout))
          .singleWhere((AstrReadout cell) => cell.label == 'Distance from you').value!;
      expect(range(), IssWords.kilometres(sample(clock)!.rangeKm));
      clock = clock.add(kLivePositionRefresh);
      await tester.pump(kLivePositionRefresh);
      expect(range(), IssWords.kilometres(sample(clock)!.rangeKm));
      expect(reads, 1);
    });

    testWidgets('the Map action hands the exact NORAD number over, URI-safely', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final GoRouter router = GoRouter(initialLocation: '/catalog/norad%3A48274', routes: <RouteBase>[
        GoRoute(path: '/catalog/:id', builder: (BuildContext c, GoRouterState s) => ObjectDetailScreen(objectId: 'norad:48274')),
        GoRoute(path: '/sky-map', builder: (BuildContext c, GoRouterState s) => Text('map ${s.uri}')),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          objectDetailNotifierProvider('norad:48274')
              .overrideWith((Ref ref) => FixedDetail(ObjectDetailState(identity: satellite()))),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pump();
      await tester.tap(mapButton());
      await tester.pumpAndSettle();
      expect(find.text('map /sky-map?satellite=48274'), findsOneWidget);
      expect(skyMapSatelliteLocation('48274'), '/sky-map?satellite=48274');
      expect(skyMapSatelliteLocation('1&iss=1'), '/sky-map?satellite=1%26iss%3D1', reason: 'never raw text in a query');
    });

    testWidgets('a satellite with no exact NORAD identity has no Map action', (WidgetTester tester) async {
      await pump(tester, routeId: 'x', state: ObjectDetailState(identity: satellite(norad: null)));
      expect(find.text('Orbit data unavailable'), findsNothing);
      expect(mapButton(), findsNothing);
    });

    testWidgets('a moon is never given its parent\'s position', (WidgetTester tester) async {
      await pump(tester,
          routeId: 'moon',
          state: const ObjectDetailState(
              identity: CatalogueDetailIdentity(name: 'Titan', family: ObjectFamily.solarSystem, subtype: 'naturalSatellite')));
      expect(pills(tester), contains('Position not supported for moons'));
      expect(find.text('Moon'), findsNWidgets(2));
      expect(mapButton(), findsNothing);
    });

    testWidgets('a small body with no orbit held says so', (WidgetTester tester) async {
      await pump(tester,
          routeId: 'comet',
          state: const ObjectDetailState(identity: CatalogueDetailIdentity(name: 'C/2025 R3', family: ObjectFamily.smallBody)));
      expect(pills(tester), contains('Orbit data not loaded'));
      expect(pills(tester).where((String t) => t.startsWith('Loading')), isEmpty, reason: 'nothing is pending or asked');
    });

    testWidgets('a star this device holds no direction for says so, and a stored magnitude shows to one decimal',
        (WidgetTester tester) async {
      await pump(tester,
          routeId: 'star',
          state: const ObjectDetailState(
              identity: CatalogueDetailIdentity(name: 'Gaia DR3 1', family: ObjectFamily.star, magnitude: 12.345)));
      expect(pills(tester), contains('Direction not held'));
      expect(find.text('12.3'), findsOneWidget);
    });

    testWidgets('at 320 wide and 200% text the identity page reflows without overflow', (WidgetTester tester) async {
      await pump(tester,
          routeId: 'norad:48274',
          state: ObjectDetailState(identity: satellite()),
          size: const Size(320, 2400),
          scaler: const TextScaler.linear(2));
      expect(tester.takeException(), isNull);
      expect(mapButton(), findsOneWidget);
    });
  });

  // Entering the detail route is the one explicit visit (CAT-06, D-09, D-10).
  // These run the real GoRouter, the production screen, notifier, repository and
  // Recents providers over real Hive boxes in a temporary directory; only the
  // observer, the sky maths and (where a test needs to order lookups) the
  // repository's answers are replaced.
  group('the International Space Station', () {
    const CelestialObject station = CelestialObject(
      id: kIssObjectId,
      name: 'International Space Station',
      type: CelestialType.satellite,
      iconPath: '',
    );

    testWidgets('leads with its tracking and NORAD metadata, and has no sky position to rise or set from',
        (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(object: station), object: station, extra: <Override>[
        issTrackingProvider(ObjectId.parse(kIssObjectId)).overrideWith((Ref ref) => PendingIssTracking()),
      ]);
      await settle(tester);
      expect(find.text('International Space Station'), findsOneWidget);
      expect(find.text('NORAD $kIssNoradNumber'), findsOneWidget);
      expect(find.text('Next likely visible pass'), findsNothing);
      expect(find.text('Upcoming passes'), findsNothing);
      expect(find.text('Tracking temporarily unavailable'), findsNothing);
      expect(find.text('Station manoeuvres can shift pass times.'), findsNothing);
      expect(find.byType(AstrEventTimes), findsOneWidget);
      expect(find.byType(AstrStatus), findsNothing);
      // One page for every satellite: the identity first, then Position, rise and set, and Visibility.
      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Brightness'), findsOneWidget);
      expect(find.text('Position now'), findsOneWidget, reason: 'the station draws one Position section, its own');
      expect(tester.getTopLeft(find.text('Position now')).dy, lessThan(tester.getTopLeft(find.text('Visibility')).dy));
      expect(find.text('Observing guidance'), findsNothing, reason: 'the station draws no Guidance section');
    });

    testWidgets('another object has neither the tracking nor the NORAD line', (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(object: tObject));
      await settle(tester);
      expect(find.text('Next likely visible pass'), findsNothing);
      expect(find.text('NORAD $kIssNoradNumber'), findsNothing);
      expect(find.byType(AstrEventTimes), findsOneWidget);
    });
  });

  group('route visits', () {
    late Directory hiveDirectory;
    late Directory catalogueRoot;
    late GoRouter router;
    late CountingRedirects redirects;
    final ObjectId siriusId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'sirius')!;
    final ObjectId vegaId = LegacyIdTable.genesis.canonicalFor(AliasNamespace.legacySeed, 'vega')!;

    Future<void> openBoxes(WidgetTester tester) async {
      await tester.runAsync(() async {
        Hive.init(hiveDirectory.path);
        await openCatalogueOwnedBoxes();
      });
    }

    setUp(() {
      hiveDirectory = Directory.systemTemp.createTempSync('astr-route-hive-');
      catalogueRoot = Directory.systemTemp.createTempSync('astr-route-catalogue-');
      redirects = CountingRedirects();
    });
    tearDown(() {
      hiveDirectory.deleteSync(recursive: true);
      catalogueRoot.deleteSync(recursive: true);
    });

    /// Pumps the app at `/catalog` with the production composition.
    Future<void> app(WidgetTester tester, {ICatalogRepository? repository, List<Override> extra = const <Override>[]}) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await openBoxes(tester);
      router = GoRouter(initialLocation: '/catalog', routes: <RouteBase>[
        GoRoute(
            path: '/catalog',
            builder: (BuildContext context, GoRouterState state) => const Scaffold(body: Text('catalogue')),
            routes: <RouteBase>[
              GoRoute(
                  path: ':objectId',
                  pageBuilder: (BuildContext context, GoRouterState state) => MaterialPage<void>(
                      child: ObjectDetailScreen(objectId: routeObjectKey(state.pathParameters['objectId']!)))),
            ]),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          catalogueRootResolverProvider.overrideWithValue(() async => catalogueRoot),
          catalogueRedirectTableProvider.overrideWithValue(redirects),
          if (repository != null) catalogRepositoryProvider.overrideWithValue(repository),
          ...extra,
          objectEventsResultProvider.overrideWith((Ref ref, ObjectEventsKey key) async =>
              CurrentInput<ObjectEvents>.ready(ref.watch(objectEventsInputKeyProvider(key)), typedDay(),
                  availability: Availability.available)),
          visibilityGraphResultProvider.overrideWith((Ref ref, String id) async =>
              CurrentInput<VisibilityGraphData>.ready(ref.watch(visibilityGraphInputKeyProvider(id)), graphData(),
                  availability: Availability.available)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pump();
    }

    ProviderContainer container(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

    /// Lets real file and Hive work finish, then the frames that depend on it.
    /// The store's writer continues in the fake-async zone, so real time passes
    /// in [WidgetTester.runAsync] and the continuation runs on each pump.
    Future<void> settleIo(WidgetTester tester) async {
      for (int i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump();
      }
    }

    /// Runs [action] to completion while real time passes and frames pump.
    /// Hive's write queue continues in the zone that last wrote to it, which
    /// here is the fake-async one, so awaiting it inside runAsync would never end.
    Future<void> drive(WidgetTester tester, Future<void> action) async {
      bool done = false;
      Object? failure;
      unawaited(action.then((_) => done = true, onError: (Object error) {
        failure = error;
        done = true;
      }));
      for (int i = 0; i < 400 && !done; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      expect(done, isTrue, reason: 'the storage work finished');
      expect(failure, isNull);
    }

    /// Closes the boxes before the test ends.
    Future<void> finish(WidgetTester tester) => drive(tester, Hive.close());

    testWidgets('opening one resolved object records exactly one entry that a restart restores, and Popular stays offline',
        (WidgetTester tester) async {
      await app(tester);
      router.go('/catalog/sirius');
      await tester.pump();
      await settleIo(tester);
      expect(find.text('Sirius'), findsOneWidget);
      final CatalogueRecentsStore store = container(tester).read(catalogueRecentsStoreProvider)!;
      expect(store.recents, <ObjectId>[siriusId]);
      expect(redirects.reads, 1);
      expect(container(tester).read(catalogueIdentityNotesProvider)!.read(siriusId)!.name, 'Sirius',
          reason: 'the note that outlives eviction is written with the visit');

      // A restart: the boxes close, reopen from disk, and a new store reads the one ledger.
      await drive(tester, Hive.close());
      Hive.init(hiveDirectory.path);
      await drive(tester, openCatalogueOwnedBoxes());
      final CatalogueRecentsStore reopened = CatalogueRecentsStore.open(
          ledgerBox: Hive.box<String>('catalogueRecentsLedger'), payloadBox: Hive.box<String>('catalogueRecentPayloads'));
      expect(reopened.recents, <ObjectId>[siriusId]);
      expect(reopened.tokenFor(siriusId), store.tokenFor(siriusId));

      // Popular comes from the bundled catalogue, with no storage and no visits.
      final ProviderContainer offline = ProviderContainer(overrides: <Override>[
        catalogueRootResolverProvider.overrideWithValue(() async => catalogueRoot),
        catalogueRecentsStoreProvider.overrideWithValue(null),
      ]);
      addTearDown(offline.dispose);
      final List<CelestialObject> popular = (await tester.runAsync(() => offline.read(cataloguePopularProvider.future)))!;
      expect(popular.map((CelestialObject o) => o.id), containsAll(<String>['sirius', 'vega', 'mars']));
      await finish(tester);
    });

    testWidgets('a rebuild, Retry and a reload do not record another visit', (WidgetTester tester) async {
      await app(tester);
      router.go('/catalog/sirius');
      await tester.pump();
      await settleIo(tester);
      expect(redirects.reads, 1);

      container(tester).read(objectDetailNotifierProvider('sirius').notifier).loadObject();
      await settleIo(tester);
      tester.view.physicalSize = const Size(1000, 2000);
      await tester.pump();
      await settleIo(tester);
      expect(redirects.reads, 1, reason: 'one route entry is one visit');
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[siriusId]);
      await finish(tester);
    });

    testWidgets('reopening the same object in a new route is a new visit without a duplicate entry',
        (WidgetTester tester) async {
      await app(tester);
      router.go('/catalog/sirius');
      await tester.pump();
      await settleIo(tester);
      router.pop();
      await tester.pump();
      router.go('/catalog/sirius');
      await tester.pump();
      await settleIo(tester);
      expect(redirects.reads, 2);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[siriusId]);
      await finish(tester);
    });

    testWidgets('the canonical ID route is the same object as its slug', (WidgetTester tester) async {
      await app(tester);
      router.go('/catalog/sirius');
      await tester.pump();
      await settleIo(tester);
      router.pop();
      await tester.pump();
      router.go('/catalog/${siriusId.value}');
      await tester.pump();
      await settleIo(tester);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[siriusId]);
      await finish(tester);
    });

    testWidgets('a route dismissed before its object resolves records nothing', (WidgetTester tester) async {
      final GatedRepository repository = GatedRepository();
      await app(tester, repository: repository);
      router.go('/catalog/sirius');
      await tester.pump();
      router.pop();
      await tester.pump();
      repository.gate('sirius').complete();
      await settleIo(tester);
      expect(redirects.reads, 0);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, isEmpty);
      await finish(tester);
    });

    testWidgets('visits resolving out of order keep the order the routes were opened in', (WidgetTester tester) async {
      final GatedRepository repository = GatedRepository();
      await app(tester, repository: repository);
      router.go('/catalog/sirius');
      await tester.pump();
      router.push('/catalog/vega');
      await tester.pump();
      repository.gate('vega').complete();
      await settleIo(tester);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[vegaId]);
      repository.gate('sirius').complete();
      await settleIo(tester);
      expect(container(tester).read(catalogueRecentsStoreProvider)!.recents, <ObjectId>[vegaId, siriusId],
          reason: 'Vega was opened last, so it stays on top although Sirius resolved after it');
      await finish(tester);
    });


    // 18-10: an identity the person chose from an online search or a portion
    // is bound once, kept as a note and a compact detail, recorded as one
    // visit, and reopens from Recents after a cold restart with no connection.
    group('a chosen identity survives a cold, offline restart', () {
      late CountingTransport transport;
      late List<Override> offline;

      const CatalogueCandidateSnapshot gaia = CatalogueCandidateSnapshot(
          routeKey: 'gaia_dr3:4472832130942575872',
          name: 'Gaia DR3 4472832130942575872',
          family: ObjectFamily.star,
          sourceIds: <String>['vizier_gaia_dr3']);
      const CatalogueCandidateSnapshot juno = CatalogueCandidateSnapshot(
          routeKey: 'sbdb:3 juno',
          name: '3 Juno (A804 RA)',
          family: ObjectFamily.smallBody,
          matchedAlias: '3 Juno',
          sourceIds: <String>['jpl_sbdb']);
      final ObjectId hosted = ObjectId.parse('0A1B2C3D4E5F6');
      final CatalogueCandidateSnapshot portion = CatalogueCandidateSnapshot(
          routeKey: hosted.value,
          name: 'NGC 6946 (Fireworks Galaxy)',
          family: ObjectFamily.deepSky,
          sourceIds: const <String>['catalogue_portions']);

      setUp(() {
        transport = CountingTransport();
        offline = <Override>[orbitProviderTransportProvider.overrideWithValue(transport)];
      });

      Future<void> open(WidgetTester tester, String routeKey) async {
        router.go('/catalog/${Uri.encodeComponent(routeKey)}');
        await tester.pump();
        await settleIo(tester);
      }

      /// A restart: the tree is unmounted, the boxes close and open again from
      /// disk, and a new provider container reads them.
      Future<void> restart(WidgetTester tester) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await drive(tester, Hive.close());
        await app(tester, extra: offline);
      }

      CatalogueRecentsStore store(WidgetTester tester) => container(tester).read(catalogueRecentsStoreProvider)!;
      CatalogueIdentityNotes notes(WidgetTester tester) => container(tester).read(catalogueIdentityNotesProvider)!;
      ObjectDetailState detailOf(WidgetTester tester, String key) => container(tester).read(objectDetailNotifierProvider(key));

      testWidgets('a Gaia star: search, canonical detail, one Recent, restart, offline tap, the same ID, name, family and alias',
          (WidgetTester tester) async {
        await app(tester, extra: offline);
        container(tester).read(catalogueRouteCandidatesProvider).offer(gaia);
        await open(tester, gaia.routeKey);
        expect(find.text('Gaia DR3 4472832130942575872'), findsOneWidget);
        expect(find.text('Star'), findsNWidgets(2));
        final ObjectId id = store(tester).recents.single;
        expect(id.scope, ObjectIdScope.device, reason: 'a source identity is bound to a device identity');
        expect(notes(tester).read(id)!.name, 'Gaia DR3 4472832130942575872');
        expect(notes(tester).read(id)!.family, ObjectFamily.star);
        expect(notes(tester).read(id)!.aliases,
            const <IdentityAlias>[IdentityAlias(namespaceWire: 'gaia_dr3', text: '4472832130942575872')]);
        // The compact detail is kept under the visit's own owner, from the app's own words.
        final CatalogueOwnedCache cache = container(tester).read(catalogueOwnedCacheProvider)!;
        final OwnershipToken ticket = cache.ticketFor(store(tester).tokenFor(id))!;
        final held = cache.readFetchedSlot(ticket, kind: 'detail', source: 'astr-detail')!;
        expect(held.data, isNot(contains('<')), reason: 'never a raw provider payload');
        final CatalogueDetailSnapshot snapshot = CatalogueDetailSnapshot.read(held.data, held.key, expected: id)!;
        expect(snapshot.source, 'Gaia DR3');
        expect(snapshot.name, 'Gaia DR3 4472832130942575872');

        await restart(tester);
        expect(store(tester).recents, <ObjectId>[id], reason: 'the ledger restored it');
        // The offline tap on the Recents row: the canonical route, no candidate.
        await open(tester, id.value);
        expect(find.text('Gaia DR3 4472832130942575872'), findsOneWidget);
        expect(find.text('Star'), findsNWidgets(2));
        expect(find.text('Gaia DR3'), findsNothing, reason: 'the Source cell is gone; the kept detail still holds its source');
        final ObjectDetailState again = detailOf(tester, id.value);
        expect(again.identity!.id, id, reason: 'the same stable identity');
        expect(again.identity!.family, ObjectFamily.star);
        expect(again.identity!.providerAlias, const IdentityAlias(namespaceWire: 'gaia_dr3', text: '4472832130942575872'));
        expect(again.identity!.noteOnly, isFalse);
        expect(store(tester).recents, <ObjectId>[id], reason: 'no residual duplicate visit');
        expect(transport.asked, 0, reason: 'no network call at any point');
        expect(find.text('Direction not held'), findsOneWidget);

        // A duplicate tap is a new visit of the same slot, not a second entry.
        router.pop();
        await tester.pump();
        await open(tester, id.value);
        expect(store(tester).recents, <ObjectId>[id]);
        expect(notes(tester).writeOrder.where((ObjectId n) => n == id), hasLength(1));
        await finish(tester);
      });

      testWidgets('a JPL small body replays its alias to the same identity and keeps one note', (WidgetTester tester) async {
        await app(tester, extra: offline);
        container(tester).read(catalogueRouteCandidatesProvider).offer(juno);
        await open(tester, juno.routeKey);
        expect(find.text('3 Juno (A804 RA)'), findsOneWidget);
        expect(find.text('Asteroid'), findsNWidgets(2), reason: 'the family pill and the Family card name what it is');
        final ObjectId id = store(tester).recents.single;
        expect(find.text('Orbit data not loaded'), findsOneWidget);
        // The same row chosen again, in a later route: the alias replays to the held identity.
        router.pop();
        await tester.pump();
        container(tester).read(catalogueRouteCandidatesProvider).offer(juno);
        await open(tester, juno.routeKey);
        expect(store(tester).recents, <ObjectId>[id]);
        expect(notes(tester).writeOrder, <ObjectId>[id], reason: 'one note, one identity');

        await restart(tester);
        await open(tester, id.value);
        expect(find.text('3 Juno (A804 RA)'), findsOneWidget);
        expect(find.text('JPL'), findsNothing, reason: 'no Source cell');
        expect(detailOf(tester, id.value).identity!.providerAlias, const IdentityAlias(namespaceWire: 'sbdb', text: '3 juno'));
        expect(store(tester).recents, <ObjectId>[id]);
        expect(transport.asked, 0);
        await finish(tester);
      });

      testWidgets('a portion-only fixed identity keeps its published ID, and reopens by its note alone when the detail was evicted',
          (WidgetTester tester) async {
        await app(tester, extra: offline);
        container(tester).read(catalogueRouteCandidatesProvider).offer(portion);
        await open(tester, hosted.value);
        expect(find.text('NGC 6946 (Fireworks Galaxy)'), findsOneWidget);
        expect(find.text('Deep sky'), findsNWidgets(2));
        expect(store(tester).recents, <ObjectId>[hosted], reason: 'the published ID is unchanged');
        expect(notes(tester).read(hosted)!.name, 'NGC 6946 (Fireworks Galaxy)');

        // The reader's detail artifact is evicted: only the note is left.
        final CatalogueOwnedCache cache = container(tester).read(catalogueOwnedCacheProvider)!;
        final OwnershipToken ticket = cache.ticketFor(store(tester).tokenFor(hosted))!;
        await drive(tester, cache.removeFetched(ticket, kind: 'detail', source: 'astr-detail'));

        await restart(tester);
        await open(tester, hosted.value);
        expect(find.text('NGC 6946 (Fireworks Galaxy)'), findsOneWidget);
        expect(find.text('Saved on this device'), findsNothing, reason: 'the Source cell is gone, so a note is not labelled on the page');
        final ObjectDetailState again = detailOf(tester, hosted.value);
        expect(again.identity!.id, hosted);
        expect(again.identity!.noteOnly, isTrue);
        expect(again.identity!.magnitude, isNull, reason: 'nothing is invented');
        expect(store(tester).recents, <ObjectId>[hosted]);
        expect(transport.asked, 0);
        await finish(tester);
      });

      testWidgets('an expired detail leaves the identity, held as a note only', (WidgetTester tester) async {
        await app(tester, extra: offline);
        container(tester).read(catalogueRouteCandidatesProvider).offer(gaia);
        await open(tester, gaia.routeKey);
        final ObjectId id = store(tester).recents.single;
        final CatalogueOwnedCache cache = container(tester).read(catalogueOwnedCacheProvider)!;
        final OwnershipToken ticket = cache.ticketFor(store(tester).tokenFor(id))!;
        final CatalogueDetailSnapshot old = CatalogueDetailSnapshot.tryCreate(
            id: id,
            family: ObjectFamily.star,
            name: gaia.name,
            aliases: const <IdentityAlias>[],
            source: 'Gaia DR3',
            release: 'search-vizier_gaia_dr3',
            retrievedAt: DateTime.now().subtract(const Duration(days: 60)),
            magnitude: 9.1)!;
        await drive(tester, cache.putFetched(ticket, old.key!, old.encode()));
        await restart(tester);
        await open(tester, id.value);
        expect(detailOf(tester, id.value).identity!.noteOnly, isTrue, reason: 'only the note survives');
        expect(find.text('Saved on this device'), findsNothing, reason: 'no Source cell');
        expect(find.text('9.1'), findsNothing, reason: 'an expired brightness is not shown');
        expect(find.text(gaia.name), findsOneWidget);
        await finish(tester);
      });

      testWidgets('a link with no saved note, or a result that cannot be opened, says so and records no visit',
          (WidgetTester tester) async {
        await app(tester, extra: offline);
        await open(tester, 'gaia_dr3:99');
        expect(find.text('Not saved on this device'), findsOneWidget);
        expect(find.byType(AstrStatus), findsOneWidget);
        expect(retryButtons(tester), findsNothing, reason: 'asking again would meet the same answer');
        expect(store(tester).recents, isEmpty);
        router.pop();
        await tester.pump();
        container(tester).read(catalogueRouteCandidatesProvider).offer(const CatalogueCandidateSnapshot(
            routeKey: 'sbdb:90377 sedna', name: 'Sedna', family: ObjectFamily.smallBody, sourceIds: <String>[]));
        await open(tester, 'sbdb:90377 sedna');
        expect(find.text("This result can't be opened"), findsOneWidget);
        expect(store(tester).recents, isEmpty);
        expect(notes(tester).writeOrder, isEmpty, reason: 'nothing was bound');
        await finish(tester);
      });

      testWidgets('a note that cannot be kept is the typed refusal, with no object and no false visit',
          (WidgetTester tester) async {
        ObjectId? held;
        await app(tester, extra: <Override>[
          ...offline,
          catalogueIdentityNotesProvider.overrideWith((Ref ref) => CatalogueIdentityNotes.open(
              box: catalogueIdentityNotesBox!, cap: 1, protectedIds: () {
                final ObjectId? now = held;
                return <ObjectId>{if (now != null) now};
              })),
        ]);
        container(tester).read(catalogueRouteCandidatesProvider).offer(gaia);
        await open(tester, gaia.routeKey);
        held = store(tester).recents.single;
        router.pop();
        await tester.pump();
        container(tester).read(catalogueRouteCandidatesProvider).offer(juno);
        await open(tester, juno.routeKey);
        expect(find.text("Couldn't keep this object"), findsOneWidget);
        expect(store(tester).recents, <ObjectId>[held], reason: 'no false visit for the refused identity');
        expect(notes(tester).readByAlias(const IdentityAlias(namespaceWire: 'sbdb', text: '3 juno')), isNull);
        await finish(tester);
      });
    });
  });

  // ---- Evidence captures (opt-in) ------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real detail screen is drawn in each named state at the usual
  // and the narrowest width, once under the Red Mode overlay, and written as PNG files with the real fonts so
  // the states can be looked at. They are fixtures through fake sources, not a device.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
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
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    const CatalogueDetailIdentity mars = CatalogueDetailIdentity(
        name: 'Mars',
        family: ObjectFamily.solarSystem,
        aliases: <String>['Red Planet'],
        sourceLabel: 'Astr bundled catalogue',
        magnitude: -2.9);
    const CelestialObject unknown = CelestialObject(
        id: 'tycho', name: 'Tycho star', type: CelestialType.star, iconPath: '', ra: 10, dec: 20);
    const CatalogueDetailIdentity satellite = CatalogueDetailIdentity(
        name: 'TIANHE',
        family: ObjectFamily.artificialSatellite,
        aliases: <String>['NORAD 48274'],
        sourceLabel: 'CelesTrak',
        providerAlias: IdentityAlias(namespaceWire: 'norad', text: '48274'));

    for (final ({String size, Size view, bool red}) variant in <({String size, Size view, bool red})>[
      (size: 'normal', view: const Size(390, 1500), red: false),
      (size: 'narrow', view: const Size(320, 1700), red: false),
      (size: 'narrow-red', view: const Size(320, 1700), red: true),
    ]) {
      testWidgets('the detail states at ${variant.size}', (WidgetTester tester) async {
        await fonts(tester);
        final DateTime day = DateTime.utc(2025, 1, 1, 20);
        Future<void> show(String name, Future<void> Function() pumpIt) async {
          await pumpIt();
          tester.takeException();
          await shot(tester, '${variant.size}-$name');
          await tester.pumpWidget(const SizedBox());
        }

        // Identity first: every observer-dependent region is Loading with its own pill.
        await show('1-loading', () => pump(tester,
            state: const ObjectDetailState(object: tObject, identity: mars),
            size: variant.view,
            red: variant.red,
            now: day,
            position: (ObserverInputKey? key) => Completer<CurrentInput<CatalogueObjectPosition>>().future,
            events: (ObserverInputKey? key) => Completer<CurrentInput<ObjectEvents>>().future));
        // Everything settled.
        await show('2-settled', () => pump(tester,
            state: const ObjectDetailState(object: tObject, identity: mars),
            size: variant.view,
            red: variant.red,
            now: day,
            events: (ObserverInputKey? key) =>
                times(key, rise: DateTime.utc(2025, 1, 1, 6, 30), set: DateTime.utc(2025, 1, 1, 18)),
            ));
        // The position cannot be had: one pill, the other regions keep their values.
        await show('3-position-unavailable', () => pump(tester,
            state: const ObjectDetailState(object: tObject, identity: mars),
            size: variant.view,
            red: variant.red,
            now: day,
            events: (ObserverInputKey? key) =>
                times(key, rise: DateTime.utc(2025, 1, 1, 6, 30), set: DateTime.utc(2025, 1, 1, 18)),
            position: (ObserverInputKey? key) => CurrentInput<CatalogueObjectPosition>.failed(
                key, const CataloguePositionRefused(CataloguePositionLimit.dateNotSupported),
                availability: Availability.missingCoverage,
                limits: const <InputLimit>[InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false)])));
        // An unknown brightness: --:-- and no naked-eye verdict.
        await show('4-brightness-unknown', () => pump(tester,
            object: unknown,
            state: const ObjectDetailState(object: unknown),
            size: variant.view,
            red: variant.red,
            now: day));
        // Another satellite: identity only, one pill, the Map action.
        await show('5-satellite', () => pump(tester,
            routeId: 'norad:48274',
            state: const ObjectDetailState(identity: satellite),
            size: variant.view,
            red: variant.red,
            now: day));
      });
    }
  });
}
