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
import 'dart:io';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/ephemeris/bundled_kernel.dart';
import 'package:astr/core/engine/ephemeris/ephemeris_time.dart';
import 'package:astr/core/engine/ephemeris/leap_seconds.dart';
import 'package:astr/core/engine/ephemeris/spk_type2.dart';
import 'package:astr/core/engine/ephemeris/topocentric.dart';
import 'package:astr/core/providers/astronomy_observer_site_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/catalog/data/legacy/legacy_id_table.dart';
import 'package:astr/features/catalog/data/legacy/legacy_route_id.dart';
import 'package:astr/features/catalog/data/repositories/catalog_repository_impl.dart' show kIssNoradNumber, kIssObjectId;
import 'package:astr/features/catalog/data/owned_cache/catalogue_recents_store.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/identity/identity_redirects.dart';
import 'package:astr/features/catalog/domain/identity/namespaced_alias.dart';
import 'package:astr/features/catalog/domain/identity/object_id.dart';
import 'package:astr/features/catalog/domain/repositories/i_catalog_repository.dart';
import 'package:astr/features/catalog/presentation/providers/catalog_repository_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_artifacts_provider.dart';
import 'package:astr/features/catalog/presentation/providers/catalogue_recents_provider.dart';
import 'package:astr/features/catalog/presentation/providers/iss_tracking_provider.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Either;
import 'package:go_router/go_router.dart';
import 'package:hive_ce/hive.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/hive/hive.dart' show openCatalogueOwnedBoxes;
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;
import '../providers/object_input_state_test.dart' show ObjectSky, computedDay, crossing, unknownSlot;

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
    IQualifiedObservingEphemeris? ephemeris,
    FutureOr<CurrentInput<VisibilityGraphData>> Function(ObserverInputKey? key)? graph,
    TextScaler scaler = TextScaler.noScaling,
    Size size = const Size(1200, 2400),
    List<Override> extra = const <Override>[],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    detail = FixedDetail(state);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => selection ?? FixedObserver(place)),
        objectDetailNotifierProvider(object.id).overrideWith((Ref ref) => detail),
        if (now != null) observerClockProvider.overrideWithValue(() => now),
        if (ephemeris != null)
          qualifiedObservingEphemerisProvider.overrideWithValue(ephemeris)
        else
          objectEventsResultProvider(object).overrideWith((Ref ref) async =>
              (events ??
                  (ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
                      key, typedDay(),
                      availability: Availability.available))(
                  ref.watch(objectEventsInputKeyProvider(object)))),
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
            child: ObjectDetailScreen(objectId: object.id)),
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

  /// The one pill under the cells, or null.
  String? note(WidgetTester tester) {
    final Finder pill = find.byWidgetPredicate((Widget w) => w is AstrPill && w.info);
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
      expect(find.text('Magnitude'), findsOneWidget);
      expect(find.text('Object unavailable'), findsNothing);
    });
  });

  group('identity facts', () {
    testWidgets('name, type and magnitude show', (WidgetTester tester) async {
      await pump(tester, state: const ObjectDetailState(object: tObject));
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Planet'), findsOneWidget);
      expect(find.text('Magnitude'), findsOneWidget);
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
      expect(find.text('UTC+5:30'), findsOneWidget);
    });

    testWidgets('pending events are loading cells, never --:--', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (_) => Completer<CurrentInput<ObjectEvents>>().future);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      expect(find.text('--:--'), findsNothing);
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
      expect(find.text('--:--'), findsNWidgets(2));
      expect(note(tester), 'Rise and set times not supported for this date');
      expect(retry(), findsNothing);
      expect(find.text('Magnitude'), findsOneWidget);
      expect(find.text('Visibility'), findsOneWidget, reason: 'the graph is its own region');

      day = const AstronomyVerifiedHeightRequired<DailyAstronomyEvents>();
      final ProviderContainer c = ProviderScope.containerOf(tester.element(find.byType(ObjectDetailScreen)));
      c.invalidate(objectEventsResultProvider(tObject));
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
      expect(find.text('UTC+5:30'), findsOneWidget, reason: 'the offset pill stays, as in Loading');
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
      expect(find.text('Magnitude'), findsOneWidget);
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
      final Rect pill = tester.getRect(find.byWidgetPredicate((Widget w) => w is AstrPill && w.info));
      expect(tester.getRect(retry()).overlaps(pill), isFalse, reason: 'beside or under the pill, never over it');
    });
  });

  group('the typed provider across selection changes (11-05 Task 2)', () {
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
      expect(find.text('UTC+0'), findsOneWidget);
      expect(find.text('Mars'), findsOneWidget);
    });
  });

  group('the production route: the real typed provider on the JPL adapter', () {
    const GeoLocation tokyo = GeoLocation(latitude: 35.6762, longitude: 139.6503);
    const GeoLocation greenwich = GeoLocation(latitude: 51.4779, longitude: -0.0015);
    const CelestialObject moon = CelestialObject(
        id: 'moon', name: 'Moon', type: CelestialType.satellite, iconPath: '', magnitude: -12.74);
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
          .read(objectEventsStateProvider(moon));
      expect(events.value!.computed!.isComplete, isTrue);
      expect(events.value!.computed!.set, isA<AstronomyEventAbsent>());
      expect(cell(tester, 'RISES'), '14:51', reason: '05:51 UTC is 14:51 in Tokyo');
      expect(cell(tester, 'SETS'), '--:--');
      expect(spoken(tester, 'SETS'), 'No set on this date');
      onlyTimesOrDashes(tester);
      expect(note(tester), "The Moon doesn't set on this date");
      expect(find.text('UTC+9'), findsOneWidget);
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
          selection: FixedObserver(greenwich, date: DateTime.utc(2027, 3, 15, 20), current: false),
          ephemeris: jpl());
      await settle(tester);
      expect(find.text('--:--'), findsNWidgets(2));
      expect(note(tester), 'Rise and set times not supported for this date');
      expect(retry(), findsNothing);
      expect(find.text('Sirius'), findsOneWidget);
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
      expect(find.text('Next likely visible pass'), findsOneWidget);
      expect(find.byType(AstrEventTimes), findsNothing);
      expect(find.byType(AstrStatus), findsNothing);
      // The tracking comes before the identity facts.
      expect(tester.getTopLeft(find.text('Next likely visible pass')).dy, lessThan(tester.getTopLeft(find.text('Details')).dy));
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
    Future<void> app(WidgetTester tester, {ICatalogRepository? repository}) async {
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
          objectEventsResultProvider.overrideWith((Ref ref, CelestialObject object) async =>
              CurrentInput<ObjectEvents>.ready(ref.watch(objectEventsInputKeyProvider(object)), typedDay(),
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
  });
}
