import 'package:astr/app/router/night_picker_sheet.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final DateTime today = DateTime(2026, 10, 12, 20);
  Widget host(ValueChanged<DateTime> select) => MaterialApp(theme: AstrTheme.dark,
    home: Scaffold(body: NightPickerSheet(selected: today, first: today.subtract(const Duration(days: 10)),
      last: today.add(const Duration(days: 10)), today: today, onSelect: select, closeIcon: Icons.close)));

  testWidgets('21 ordered nights with exactly one selected and named adjacent dates', (WidgetTester tester) async {
    await tester.pumpWidget(host((DateTime _) {}));
    final AstrSheet sheet = tester.widget<AstrSheet>(find.byType(AstrSheet));
    expect(sheet.title, 'Choose a night');
    expect(sheet.subtitle, 'Cloud cover forecasts reach 10 days either side of today');
    final List<AstrListRow> rows = sheet.children.cast<AstrListRow>();
    expect(rows, hasLength(21));
    expect(rows.first.subtitle, '2 Oct');
    expect(rows.last.subtitle, '22 Oct');
    expect(rows.where((AstrListRow row) => row.selected), hasLength(1));
    expect(rows.singleWhere((AstrListRow row) => row.selected).title, 'Today');
    expect(rows[9].title, 'Yesterday');
    expect(rows[11].title, 'Tomorrow');
    expect(rows[13].title, 'Thursday');
  });

  testWidgets('visible night selection reports a date-only value', (WidgetTester tester) async {
    final List<DateTime> selected = <DateTime>[];
    await tester.pumpWidget(host(selected.add));
    expect(find.text('2 Oct'), findsOneWidget);
    await tester.tap(find.text('2 Oct'));
    expect(selected, <DateTime>[DateTime(2026, 10, 2)]);
  });
}
