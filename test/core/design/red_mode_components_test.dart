import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Red Mode retains words, marks and selection semantics across components',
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
    expect(find.text('Selected'), findsOneWidget);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrListRow, 'Selected row'))
            .hasFlag(SemanticsFlag.isSelected),
        isTrue);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrListRow, 'Other row'))
            .hasFlag(SemanticsFlag.isSelected),
        isFalse);
    expect(find.text('!'), findsNWidgets(2));
    expect(find.text('Zone 3'), findsOneWidget);
    expect(find.text('No data'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    expect(
        tester
            .getSemantics(find.widgetWithText(AstrGlassButton, 'Choice'))
            .hasFlag(SemanticsFlag.isSelected),
        isTrue);
    expect(find.bySemanticsLabel('3 of 5'), findsOneWidget);
    semantics.dispose();
  });
}
