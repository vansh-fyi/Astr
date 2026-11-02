import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/catalog/domain/entities/visibility_graph_data.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/dashboard/presentation/widgets/celestial_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import '../../../catalog/presentation/screens/object_detail_screen_test.dart'
    show FakeObjectDetailNotifier;
import 'conditions_card_test.dart' show FixedObserver;

// The sheet reads its times in the observed place's time zone (Delhi,
// UTC+5:30, against UTC instants), and a pending sky is loading cells.
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

void main() {
  setUpAll(tz_data.initializeTimeZones);
  const CelestialObject object = CelestialObject(
      id: 'jupiter',
      name: 'Jupiter',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/jupiter.png');
  /// [times] answers the object's events and [graph] its graph, each for the
  /// key it is asked for; the default graph failed, so the sky cells read
  /// unavailable.
  Future<void> host(
      WidgetTester tester, Future<Map<String, DateTime?>> Function() times,
      {VisibilityGraphData? graph, bool skyPending = false}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          objectDetailNotifierProvider('jupiter').overrideWith(
              (StateNotifierProviderRef<ObjectDetailNotifier, ObjectDetailState>
                      ref) =>
                  FakeObjectDetailNotifier(object)),
          astrContextProvider.overrideWith(() => FixedObserver(delhi)),
          locationOffsetLabelProvider.overrideWithValue('UTC+0'),
          objectEventsResultProvider(object).overrideWith((Ref ref) async {
            final ObserverInputKey? key =
                ref.watch(objectEventsInputKeyProvider(object));
            try {
              final Map<String, DateTime?> t = await times();
              return CurrentInput<ObjectEvents>.ready(
                  key,
                  ObjectEvents(
                      rise: t['rise'], set: t['set'], transit: t['transit']),
                  availability: Availability.available);
            } on Object catch (error) {
              return CurrentInput<ObjectEvents>.failed(key, error,
                  availability: Availability.unavailable);
            }
          }),
          visibilityGraphResultProvider('jupiter').overrideWith((Ref ref) async {
            final ObserverInputKey? key =
                ref.watch(visibilityGraphInputKeyProvider('jupiter'));
            if (skyPending) return Completer<CurrentInput<VisibilityGraphData>>().future;
            return graph == null
                ? CurrentInput<VisibilityGraphData>.failed(key, StateError('down'),
                    availability: Availability.unavailable)
                : CurrentInput<VisibilityGraphData>.ready(key, graph,
                    availability: Availability.available);
          }),
        ],
        child: MaterialApp(
            theme: AstrTheme.dark,
            home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: Scaffold(
                    body: CelestialDetailSheet(
                        objectId: 'jupiter',
                        title: 'Jupiter',
                        subtitle: 'Highest at 21:40'))))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
      'uses the sheet, four time cells and three readouts without a fabricated verdict',
      (WidgetTester tester) async {
    await host(
        tester,
        () async => <String, DateTime?>{
              'transit': DateTime.utc(2026, 10, 12, 16, 10),
              'set': DateTime.utc(2026, 10, 12, 20, 30)
            });
    expect(find.byType(AstrSheet), findsOneWidget);
    expect(find.text('Jupiter'), findsOneWidget);
    expect(find.text('Highest at 21:40'), findsOneWidget);
    expect(find.byType(AstrTimeCell), findsNWidgets(4));
    expect(find.byType(AstrReadout), findsNWidgets(3));
    expect(find.text('TRANSIT'), findsOneWidget);
    expect(find.text('21:40'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);
    expect(find.text('SET'), findsOneWidget);
    expect(find.text('TIMEZONE'), findsOneWidget);
    expect(find.text('UTC+0'), findsOneWidget);
    expect(find.text('Excellent'), findsNothing);
    expect(find.text('OBSERVING CONDITIONS'), findsNothing);
  });
  testWidgets('pending transit and set are loading readouts',
      (WidgetTester tester) async {
    await host(tester, () => Completer<Map<String, DateTime?>>().future);
    final List<AstrReadout> cells =
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).toList();
    expect(
        cells
            .where((AstrReadout cell) => cell.label != 'TIMEZONE')
            .every((AstrReadout cell) => cell.state == AstrDataState.loading),
        isTrue);
  });
  testWidgets('failed times become unavailable words',
      (WidgetTester tester) async {
    await host(tester, () async => throw StateError('offline'));
    expect(find.text('Times unavailable'), findsNWidgets(2));
  });
  testWidgets('the sky events read in the observed place time zone',
      (WidgetTester tester) async {
    await host(tester, () async => <String, DateTime?>{},
        graph: VisibilityGraphData(
            objectCurve: const [],
            moonCurve: const [],
            optimalWindows: const [],
            sunRise: DateTime.utc(2026, 10, 12, 1),
            sunSet: DateTime.utc(2026, 10, 12, 12, 15),
            moonRise: DateTime.utc(2026, 10, 12, 20),
            moonSet: DateTime.utc(2026, 10, 12, 9, 45)));
    expect(
        tester
            .widgetList<AstrTimeCell>(find.byType(AstrTimeCell))
            .map((AstrTimeCell c) => c.time),
        <String>['06:30', '17:45', '01:30', '15:15']);
  });
  testWidgets('a pending sky is four loading cells, never --:--',
      (WidgetTester tester) async {
    await host(tester, () => Completer<Map<String, DateTime?>>().future,
        skyPending: true);
    expect(
        tester
            .widgetList<AstrTimeCell>(find.byType(AstrTimeCell))
            .every((AstrTimeCell c) => c.state == AstrDataState.loading),
        isTrue);
    expect(find.text('--:--'), findsNothing);
  });
  testWidgets('events that were not determined are unavailable, not --:--',
      (WidgetTester tester) async {
    await host(tester, () async => <String, DateTime?>{
          'transit': DateTime.utc(2026, 10, 12, 16, 10),
        });
    final List<AstrReadout> readouts =
        tester.widgetList<AstrReadout>(find.byType(AstrReadout)).toList();
    final AstrReadout transit =
        readouts.firstWhere((AstrReadout r) => r.label == 'TRANSIT');
    final AstrReadout set =
        readouts.firstWhere((AstrReadout r) => r.label == 'SET');
    expect(transit.state, AstrDataState.data);
    expect(set.state, AstrDataState.unavailable);
    expect(find.text('--:--'), findsNothing);
  });
  testWidgets('the sky cells read unavailable when the graph failed',
      (WidgetTester tester) async {
    await host(tester, () async => <String, DateTime?>{});
    expect(
        tester
            .widgetList<AstrTimeCell>(find.byType(AstrTimeCell))
            .every((AstrTimeCell c) => c.state == AstrDataState.unavailable),
        isTrue);
  });
}
