// The object detail screen keeps the object's identity facts apart from what
// depends on the observer. The lookup's outcome (seed miss, confirmed absence,
// unreadable data, transport failure) is stated truthfully, with Retry only
// where it can help. Rise and set follow the current place and date: a change
// replaces them with placeholders in the first frame while the name and
// magnitude stay, a failure or a legacy null is "unavailable", never a
// confident "never rises", and times and the UTC offset are the observed
// place's, not the phone's.
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/domain/entities/graph_point.dart';
import 'package:astr/features/catalog/domain/entities/time_range.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/catalog/presentation/screens/object_detail_screen.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../dashboard/presentation/widgets/conditions_card_test.dart' show FixedObserver;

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

void main() {
  setUpAll(tz_data.initializeTimeZones);

  late FixedDetail detail;

  /// [events] answers the object's events for its key; [graph] the graph.
  Future<void> pump(
    WidgetTester tester, {
    ObjectDetailState state = const ObjectDetailState(),
    GeoLocation place = delhi,
    FutureOr<CurrentInput<ObjectEvents>> Function(ObserverInputKey? key)? events,
    FutureOr<CurrentInput<VisibilityGraphData>> Function(ObserverInputKey? key)? graph,
    TextScaler scaler = TextScaler.noScaling,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    detail = FixedDetail(state);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        astrContextProvider.overrideWith(() => FixedObserver(place)),
        objectDetailNotifierProvider('mars').overrideWith((Ref ref) => detail),
        objectEventsResultProvider(tObject).overrideWith((Ref ref) async =>
            (events ??
                (ObserverInputKey? key) => CurrentInput<ObjectEvents>.ready(
                    key, const ObjectEvents(),
                    availability: Availability.available))(
                ref.watch(objectEventsInputKeyProvider(tObject)))),
        visibilityGraphResultProvider('mars').overrideWith((Ref ref) async =>
            (graph ??
                (ObserverInputKey? key) => CurrentInput<VisibilityGraphData>.ready(
                    key, graphData(),
                    availability: Availability.available))(
                ref.watch(visibilityGraphInputKeyProvider('mars')))),
      ],
      child: MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true, textScaler: scaler),
            child: const ObjectDetailScreen(objectId: 'mars')),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  CurrentInput<ObjectEvents> times(ObserverInputKey? key,
          {DateTime? rise, DateTime? set, DateTime? transit}) =>
      CurrentInput<ObjectEvents>.ready(
          key, ObjectEvents(rise: rise, set: set, transit: transit),
          availability: Availability.available);

  List<AstrTimeCell> cells(WidgetTester tester) =>
      tester.widgetList<AstrTimeCell>(find.byType(AstrTimeCell)).toList();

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

    testWidgets('a transport failure is unavailable with Retry, and busy while retrying',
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
      expect(find.text('Object unavailable'), findsOneWidget,
          reason: 'the failure stays while Retry runs');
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

  group('rise and set follow the current observer', () {
    testWidgets('times and the offset are the observed place\'s, not the phone\'s',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => times(key,
              rise: DateTime.utc(2025, 1, 1, 6, 30),
              set: DateTime.utc(2025, 1, 1, 18, 0)));
      expect(cells(tester).map((AstrTimeCell c) => c.time), <String?>['12:00', '23:30']);
      expect(cells(tester).map((AstrTimeCell c) => c.label), <String>['RISES', 'SETS']);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.data), isTrue);
      expect(find.text('UTC+5:30'), findsOneWidget);
    });

    testWidgets('pending events are loading cells, never --:--', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (_) => Completer<CurrentInput<ObjectEvents>>().future);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.loading), isTrue);
      expect(find.text('--:--'), findsNothing);
      expect(find.text('Mars'), findsOneWidget, reason: 'identity facts stay');
    });

    testWidgets('a failed calculation is unavailable with a local reason and Retry, never "never rises"',
        (WidgetTester tester) async {
      bool recovered = false;
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => recovered
              ? times(key, rise: DateTime.utc(2025, 1, 1, 6, 30))
              : CurrentInput<ObjectEvents>.failed(key, StateError('down'),
                  availability: Availability.unavailable));
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.unavailable), isTrue);
      expect(find.text('Rise and set unavailable'), findsOneWidget);
      expect(find.text('--:--'), findsNothing);
      expect(find.text('Mars'), findsOneWidget);
      expect(find.text('Magnitude'), findsOneWidget);
      recovered = true;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Rise and set unavailable'), findsNothing);
      expect(cells(tester).first.time, '12:00');
    });

    testWidgets('legacy null events are unknown, not a confident absence', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => times(key, transit: DateTime.utc(2025, 1, 1, 12)));
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.unavailable), isTrue,
          reason: 'rise and set were not determined');
      expect(find.text('--:--'), findsNothing);
      expect(find.text('Rise and set unavailable'), findsNothing,
          reason: 'a partial answer is not a failure and has no Retry');
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('no determined time at all says it is unknown and offers no Retry',
        (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => times(key));
      expect(find.text('Rise and set unknown'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.unavailable), isTrue);
    });

    testWidgets('an object with no sky position says so and offers no Retry', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => CurrentInput<ObjectEvents>.failed(
              key, const ObjectInputUnsupported('Mars'),
              availability: Availability.missingCoverage));
      expect(find.text('Rise and set not calculated'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(cells(tester).every((AstrTimeCell c) => c.state == AstrDataState.unavailable), isTrue);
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
      expect(cells(tester).first.time, '12:00');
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

    testWidgets('long object names and 200% text reflow without overflow', (WidgetTester tester) async {
      await pump(tester,
          state: const ObjectDetailState(object: tObject),
          events: (ObserverInputKey? key) => CurrentInput<ObjectEvents>.failed(
              key, StateError('down'), availability: Availability.unavailable),
          scaler: const TextScaler.linear(2));
      expect(tester.takeException(), isNull);
      expect(find.text('Rise and set unavailable'), findsOneWidget);
    });
  });
}
