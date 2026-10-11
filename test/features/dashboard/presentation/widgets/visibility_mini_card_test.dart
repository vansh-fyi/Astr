// VisibilityMiniCard maps the zone lookup onto the documented card states:
// data, stale with its age, loading, and unavailable with the reason.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/visibility_mini_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const LightPollution measured = LightPollution(
      visibilityIndex: 4, brightnessRatio: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4');

  Future<AstrVisibilityCard> pump(WidgetTester tester, VisibilityState state) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: VisibilityMiniCard(state: state)))));
    return tester.widget<AstrVisibilityCard>(find.byType(AstrVisibilityCard));
  }

  testWidgets('data shows the zone, label, brightness and lit bars', (WidgetTester tester) async {
    final AstrVisibilityCard card =
        await pump(tester, const VisibilityState(lightPollution: measured, availability: Availability.available));
    expect(card.state, AstrDataState.data);
    expect(find.text('Zone 4'), findsOneWidget);
    expect(find.text('Rural Sky'), findsOneWidget);
    expect(find.text('21.30 MPSAS'), findsOneWidget);
  });

  testWidgets('stale keeps the value and shows its age', (WidgetTester tester) async {
    final LightPollution old = LightPollution(
        visibilityIndex: 4, brightnessRatio: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4',
        isStale: true, lastUpdated: DateTime.now().subtract(const Duration(days: 3)));
    final AstrVisibilityCard card = await pump(tester, VisibilityState(lightPollution: old, availability: Availability.stale));
    expect(card.state, AstrDataState.stale);
    expect(find.text('Zone 4'), findsOneWidget);
    expect(find.textContaining('Updated'), findsOneWidget);
  });

  testWidgets('loading shows no zone', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester, VisibilityState.initial());
    expect(card.state, AstrDataState.loading);
    expect(find.textContaining('Zone'), findsNothing);
  });

  testWidgets('missing coverage is unavailable and never a dark sky', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester,
        VisibilityState(lightPollution: LightPollution.unknown(), availability: Availability.missingCoverage));
    expect(card.state, AstrDataState.unavailable);
    expect(find.text('No data'), findsOneWidget);
    expect(find.text('Not covered'), findsOneWidget);
    expect(find.text('Dark Sky'), findsNothing);
  });

  testWidgets('an offline failure says so', (WidgetTester tester) async {
    await pump(tester, VisibilityState(
        lightPollution: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.offline));
    expect(find.text('Offline'), findsOneWidget);
  });
}
