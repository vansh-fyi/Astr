// RedModeOverlay: Red Mode multiplies the app by oxygen airglow 500 when on,
// and leaves the app untouched when off.
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('enabled: multiplies by oxygen airglow 500', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RedModeOverlay(
          enabled: true,
          child: Text('Content'),
        ),
      ),
    );

    expect(find.byType(ColorFiltered), findsOneWidget);
    final ColorFiltered filtered = tester.widget<ColorFiltered>(find.byType(ColorFiltered));
    expect(filtered.colorFilter, ColorFilter.mode(AstrColors.oxygenAirglow[500]!, BlendMode.multiply));
    expect(find.text('Content'), findsOneWidget);
  });

  testWidgets('disabled: renders the child with no filter', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RedModeOverlay(
          enabled: false,
          child: Text('Content'),
        ),
      ),
    );

    expect(find.byType(ColorFiltered), findsNothing);
    expect(find.text('Content'), findsOneWidget);
  });
}
