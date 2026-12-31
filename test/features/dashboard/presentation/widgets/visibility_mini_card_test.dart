// VisibilityMiniCard maps the zone lookup for the selected place onto the
// documented card states: data (a compatible stale value quietly), loading,
// and unavailable with the reason. A zone for another place is never shown.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/visibility_mini_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const LightPollution measured = LightPollution(
      visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4');

  const GeoLocation here = GeoLocation(latitude: 51.5, longitude: 0);
  const GeoLocation there = GeoLocation(latitude: 28.6, longitude: 77.2);

  Future<AstrVisibilityCard> pump(WidgetTester tester, VisibilityState state, {GeoLocation? place = here}) async {
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: Center(child: VisibilityMiniCard(state: state, place: place)))));
    return tester.widget<AstrVisibilityCard>(find.byType(AstrVisibilityCard));
  }

  testWidgets('data shows the zone, label, brightness and lit bars', (WidgetTester tester) async {
    final AstrVisibilityCard card =
        await pump(tester, const VisibilityState(lightPollution: measured, availability: Availability.available, location: here));
    expect(card.state, AstrDataState.data);
    expect(card.onPressed, isNotNull, reason: 'a press opens the Atmospherics sheet');
    expect(find.text('Zone 4'), findsOneWidget);
    expect(find.text('Rural Sky'), findsOneWidget);
    expect(find.text('21.30 MPSAS'), findsOneWidget);
  });

  testWidgets('a compatible stale zone is shown quietly, with no routine age notice', (WidgetTester tester) async {
    final LightPollution old = LightPollution(
        visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4',
        isStale: true, lastUpdated: DateTime.now().subtract(const Duration(days: 3)));
    final AstrVisibilityCard card =
        await pump(tester, VisibilityState(lightPollution: old, availability: Availability.stale, location: here));
    expect(card.state, AstrDataState.data);
    expect(find.text('Zone 4'), findsOneWidget);
    expect(find.textContaining('Updated'), findsNothing);
    expect(find.text('Stale'), findsNothing);
  });

  testWidgets('a zone settled for another place is loading, never the previous zone', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester,
        const VisibilityState(lightPollution: measured, availability: Availability.available, location: there));
    expect(card.state, AstrDataState.loading);
    expect(find.text('Zone 4'), findsNothing);
    expect(find.text('Rural Sky'), findsNothing);
  });

  testWidgets('without a selected place nothing is shown as a zone', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester,
        const VisibilityState(lightPollution: measured, availability: Availability.available, location: here),
        place: null);
    expect(card.state, AstrDataState.loading);
    expect(find.text('Zone 4'), findsNothing);
  });

  testWidgets('an invalid measurement is unavailable, never 0.00 MPSAS', (WidgetTester tester) async {
    const LightPollution broken = LightPollution(
        visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: double.nan, source: LightPollutionSource.precise, zone: '4');
    final AstrVisibilityCard card = await pump(tester,
        const VisibilityState(lightPollution: broken, availability: Availability.available, location: here));
    expect(card.state, AstrDataState.unavailable);
    expect(find.textContaining('MPSAS'), findsNothing);
    expect(find.text('Zone 4'), findsNothing);
  });

  testWidgets('loading shows no zone', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester, VisibilityState.initial());
    expect(card.state, AstrDataState.loading);
    expect(find.textContaining('Zone'), findsNothing);
  });

  testWidgets('an absent cell arrives as Zone 1 and shows the Zone 1 data state', (WidgetTester tester) async {
    const LightPollution zoneOne = LightPollution(
        visibilityIndex: 1, artificialRatio: 0, radiance: 0, mpsas: 22, source: LightPollutionSource.precise, zone: '1');
    final AstrVisibilityCard card = await pump(
        tester, const VisibilityState(lightPollution: zoneOne, availability: Availability.available, location: here));
    expect(card.state, AstrDataState.data);
    expect(find.text('Zone 1'), findsOneWidget);
    expect(find.text('22.00 MPSAS'), findsOneWidget);
    expect(find.text('Not covered'), findsNothing);
    expect(find.text('No data'), findsNothing);
  });

  testWidgets('a failed lookup is unavailable with its reason, never a dark sky', (WidgetTester tester) async {
    final AstrVisibilityCard card = await pump(tester, VisibilityState(
        lightPollution: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.timeout,
        location: here));
    expect(card.state, AstrDataState.unavailable);
    expect(find.text('No data'), findsOneWidget);
    expect(find.text('Timed out'), findsOneWidget);
    expect(find.text('Zone 1'), findsNothing);
    expect(find.text('Not covered'), findsNothing);
  });

  testWidgets('an offline failure says so', (WidgetTester tester) async {
    await pump(tester, VisibilityState(
        lightPollution: LightPollution.unknown(), availability: Availability.unavailable, reason: FailureReason.offline,
        location: here));
    expect(find.text('Offline'), findsOneWidget);
  });
}
