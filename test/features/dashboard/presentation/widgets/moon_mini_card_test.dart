// MoonMiniCard maps the calculated phase onto the documented card, and never
// draws a moon it has not calculated.
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_state.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/dashboard/presentation/widgets/moon_mini_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<AstrMoonCard> pump(WidgetTester tester, AsyncValue<AstronomyState> value) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: MoonMiniCard(astronomy: value)))));
    return tester.widget<AstrMoonCard>(find.byType(AstrMoonCard));
  }

  testWidgets('a calculated phase shows the moon, percentage and name', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, const AsyncValue<AstronomyState>.data(
        AstronomyState(moonPhaseInfo: MoonPhaseInfo(illumination: 0.85, phaseAngle: 135))));
    expect(card.state, AstrDataState.data);
    expect(find.text('85%'), findsOneWidget);
    expect(find.text('Waxing Gibbous'), findsOneWidget);
    expect(find.descendant(of: find.byType(MoonMiniCard), matching: find.byType(GestureDetector)), findsNothing);
  });

  testWidgets('while loading no moon is drawn', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, const AsyncValue<AstronomyState>.loading());
    expect(card.state, AstrDataState.loading);
    expect(find.byType(Image), findsNothing);
    expect(find.text('New Moon'), findsNothing);
  });

  testWidgets('a failed ephemeris is unavailable, not a new moon', (WidgetTester tester) async {
    final AstrMoonCard card = await pump(tester, AsyncValue<AstronomyState>.error(Exception('x'), StackTrace.empty));
    expect(card.state, AstrDataState.unavailable);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('New Moon'), findsNothing);
  });
}
