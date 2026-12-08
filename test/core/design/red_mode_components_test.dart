import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Selection and the current hour carry no word (the owner removed Selected and
  // Now): a selected row is told by Semantics, the edge and the wash. The zone
  // pill words, the quiet pill words, the error and empty marks, the glass
  // choice semantics and the rating bars label keep their meaning under the
  // red overlay.
  testWidgets(
      'Red Mode retains the pill words, marks and selection semantics across components, with no Selected or Now word',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: RedModeOverlay(
                enabled: true,
                child: SingleChildScrollView(
                    child: Column(children: <Widget>[
                  AstrListRow(
                      title: 'Selected row', selected: true, onPressed: () {}),
                  AstrListRow(title: 'Other row', onPressed: () {}),
                  const AstrStatus(kind: AstrStatusKind.error, title: 'Failed'),
                  const AstrStatus(kind: AstrStatusKind.empty, title: 'Empty'),
                  const AstrToast(
                      message: 'Error toast', kind: AstrToastKind.error),
                  const AstrToast(message: 'Info toast'),
                  const AstrPill('Zone 3'),
                  const AstrPill('No data', quiet: true),
                  const AstrHourlyList(hours: <AstrHour>[
                    AstrHour(
                        time: '21:00',
                        cloud: '10%',
                        temperature: '15°',
                        wind: '5 km/h',
                        seeing: 'Good',
                        now: true)
                  ]),
                  AstrGlassButton(
                      label: 'Choice',
                      selected: true,
                      variant: AstrButtonVariant.glass,
                      onPressed: () {}),
                  const SizedBox(width: 144, child: AstrRatingBars(lit: 3)),
                ]))))));
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.text('Selected'), findsNothing);
    expect(find.text('Now'), findsNothing);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrListRow, 'Selected row'))
            .flagsCollection.isSelected,
        isTrue);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrListRow, 'Other row'))
            .flagsCollection.isSelected,
        isFalse);
    expect(find.text('!'), findsNWidgets(2));
    expect(find.text('Zone 3'), findsOneWidget);
    expect(find.text('No data'), findsOneWidget);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrGlassButton, 'Choice'))
            .flagsCollection.isSelected,
        isTrue);
    expect(find.bySemanticsLabel('3 of 5'), findsOneWidget);
    semantics.dispose();
  });

  // The toned AQI badge is tinted by category, and the red overlay removes
  // hue: the number, the standard's name and the spoken category carry the
  // meaning (UI-SPEC accessibility, D-01).
  testWidgets(
      'Red Mode keeps the toned AQI badge readable: the words are drawn and the category is spoken',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: RedModeOverlay(
                enabled: true,
                child: SingleChildScrollView(
                    child: Column(children: <Widget>[
                  AstrPill('US AQI 42',
                      tone: AstrTone.auroraGreen, spoken: 'US AQI 42, Good'),
                  AstrPill('US AQI 162',
                      tone: AstrTone.oxygenAirglow,
                      spoken: 'US AQI 162, Unhealthy'),
                  SizedBox(
                      width: AstrLayout.w377,
                      child: AstrCloudBar(
                          value: 35,
                          aqi: AstrCloudAqi(
                              state: AstrDataState.stale,
                              value: 120,
                              note: 'Air quality is 13 h old'))),
                ]))))));
    expect(find.byType(ColorFiltered), findsOneWidget);
    expect(find.text('US AQI 42'), findsOneWidget);
    expect(find.text('US AQI 162'), findsOneWidget);
    expect(find.bySemanticsLabel('US AQI 42, Good'), findsOneWidget);
    expect(find.bySemanticsLabel('US AQI 162, Unhealthy'), findsOneWidget);
    // The cloud bar foot speaks its category and states its age in words.
    expect(find.text('US AQI 120'), findsOneWidget);
    expect(find.bySemanticsLabel('US AQI 120, Unhealthy for Sensitive Groups'),
        findsOneWidget);
    expect(find.text('Air quality is 13 h old'), findsOneWidget);
    semantics.dispose();
  });
}
