import 'dart:async';

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:astr/features/catalog/domain/entities/celestial_type.dart';
import 'package:astr/features/catalog/presentation/providers/object_detail_notifier.dart';
import 'package:astr/features/catalog/presentation/providers/rise_set_provider.dart';
import 'package:astr/features/catalog/presentation/providers/visibility_graph_notifier.dart';
import 'package:astr/features/dashboard/presentation/widgets/celestial_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../catalog/presentation/screens/object_detail_screen_test.dart'
    show FakeObjectDetailNotifier;
import '../../../catalog/presentation/widgets/visibility_graph_widget_test.dart'
    show TestGraphNotifier;

void main() {
  const CelestialObject object = CelestialObject(
      id: 'jupiter',
      name: 'Jupiter',
      type: CelestialType.planet,
      iconPath: 'assets/icons/planets/jupiter.png');
  Future<void> host(WidgetTester tester,
      Future<Map<String, DateTime?>> Function() times) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          objectDetailNotifierProvider('jupiter').overrideWith(
              (StateNotifierProviderRef<ObjectDetailNotifier, ObjectDetailState>
                      ref) =>
                  FakeObjectDetailNotifier(object)),
          visibilityGraphProvider('jupiter').overrideWith(
              (StateNotifierProviderRef<VisibilityGraphNotifier,
                          VisibilityGraphState>
                      ref) =>
                  TestGraphNotifier(const VisibilityGraphState())),
          locationOffsetLabelProvider.overrideWithValue('UTC+0'),
          riseSetProvider(object).overrideWith(
              (FutureProviderRef<Map<String, DateTime?>> ref) => times()),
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
              'transit': DateTime(2026, 10, 12, 21, 40),
              'set': DateTime(2026, 10, 13, 2)
            });
    expect(find.byType(AstrSheet), findsOneWidget);
    expect(find.text('Jupiter'), findsOneWidget);
    expect(find.text('Highest at 21:40'), findsOneWidget);
    expect(find.byType(AstrTimeCell), findsNWidgets(4));
    expect(find.byType(AstrReadout), findsNWidgets(3));
    expect(find.text('TRANSIT'), findsOneWidget);
    expect(find.text('21:40'), findsOneWidget);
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
}
