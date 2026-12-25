// Phase 18 plan 01: the Objects screen with no stored Recents. The empty field
// lists the bundled Popular objects under their families, there is no category
// browse, and the Recents heading is omitted while Popular still shows.
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/features/catalog/presentation/screens/catalog_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A group heading, not a row subtitle that happens to use the same word.
Finder _heading(String label) =>
    find.descendant(of: find.byType(AstrSectionHeader), matching: find.text(label));

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 5000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: CatalogScreen())));
  await tester.pumpAndSettle();
}

/// Lets the local sources read what they read from the device, then draws it.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('the empty field omits Recents and still shows Popular under its families', (WidgetTester tester) async {
    await _open(tester);

    expect(_heading('Recents'), findsNothing, reason: 'no heading and no placeholder card for an empty ledger');
    expect(_heading('Popular'), findsOneWidget);
    expect(_heading('Stars'), findsOneWidget);
    expect(find.text('Sirius'), findsOneWidget);
    expect(_heading('Solar system'), findsOneWidget);
    expect(find.text('Mars'), findsOneWidget);
  });

  testWidgets('the category browse is gone', (WidgetTester tester) async {
    await _open(tester);

    // The old chips named the categories; the families are headings now.
    expect(find.text('Planets'), findsNothing);
    expect(find.text('Galaxies'), findsNothing);
    expect(find.text('Objects'), findsOneWidget);
    expect(find.text('Search the catalogue'), findsWidgets);
  });

  testWidgets('the Popular groups follow the fixed family order', (WidgetTester tester) async {
    await _open(tester);

    double top(String heading) => tester.getTopLeft(_heading(heading)).dy;
    expect(top('Stars'), lessThan(top('Solar system')));
    // Deep sky sits between them and Constellations follows the five families.
    expect(top('Stars'), lessThan(top('Deep sky')));
    expect(top('Deep sky'), lessThan(top('Solar system')));
    expect(top('Solar system'), lessThan(top('Constellations')));
  });

  testWidgets('typing replaces the Popular list with the matching rows and clearing brings it back',
      (WidgetTester tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'mars');
    await tester.pump();
    expect(find.widgetWithText(AstrListRow, 'Mars'), findsOneWidget);
    expect(find.text('Sirius'), findsNothing);
    expect(_heading('Popular'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(_heading('Popular'), findsOneWidget);
    expect(find.text('Sirius'), findsOneWidget);
  });

  testWidgets('a query that matches nothing says so inside its scope', (WidgetTester tester) async {
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    await _settle(tester);
    expect(find.text('No match'), findsOneWidget);
    expect(find.textContaining('Nothing matched in Popular objects'), findsOneWidget);
  });
}
