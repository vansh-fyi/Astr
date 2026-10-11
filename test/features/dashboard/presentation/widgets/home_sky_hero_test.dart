import 'dart:async';

// HomeSkyHero puts the sky verdict into words for AstrSkyHero, with window
// times in the observed place's zone, and never invents a verdict.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/home_sky_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

class FixedObserver extends AstrContextNotifier {
  FixedObserver({this.current = true});
  final bool current;
  @override
  Future<AstrContext> build() async => AstrContext(
      selectedDate: DateTime.utc(2026, 10, 11, 21), location: const GeoLocation(latitude: 28.6, longitude: 77.2),
      isCurrentTime: current);
}

class FixedVisibility extends VisibilityNotifier {
  FixedVisibility() : super(_NoService()) {
    state = const VisibilityState(
        lightPollution: LightPollution(
            visibilityIndex: 4, brightnessRatio: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
        availability: Availability.available);
  }
}

class _NoService extends Mock implements ILightPollutionService {}

void main() {
  setUpAll(tz_data.initializeTimeZones);

  final SkyVerdict tVerdict = SkyVerdict(
    state: SkyState.starrySkies,
    cause: const SkyCause('light', 1.2, 0),
    windowStart: DateTime.utc(2026, 10, 11, 15, 30),
    windowEnd: DateTime.utc(2026, 10, 11, 20, 30),
    now: SkyState.starrySkies,
    darkHours: 8,
    moonUpHours: 0,
  );

  Future<AstrSkyHero> pump(WidgetTester tester, Future<DataEnvelope<SkyVerdict>> Function() result,
      {bool current = true}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        skyVerdictProvider.overrideWith((Ref ref) => result()),
        astrContextProvider.overrideWith(() => FixedObserver(current: current)),
        visibilityProvider.overrideWith((Ref ref) => FixedVisibility()),
      ],
      child: const MaterialApp(home: Scaffold(body: Center(child: HomeSkyHero()))),
    ));
    await tester.pump();
    await tester.pump();
    return tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
  }

  testWidgets('a verdict shows the state, cause, zone, window in local time and right now', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, () async =>
        DataEnvelope<SkyVerdict>(availability: Availability.available, payload: tVerdict));
    expect(hero.state, AstrHeroState.data);
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Limited by light pollution'), findsOneWidget);
    expect(find.text('Zone 4'), findsOneWidget);
    expect(find.text('Best 21:00 – 02:00'), findsOneWidget, reason: 'Delhi is UTC+5:30');
    expect(find.text('Now · Starry skies'), findsOneWidget);
  });

  testWidgets('a chosen date has no right-now chip', (WidgetTester tester) async {
    await pump(tester, () async => DataEnvelope<SkyVerdict>(availability: Availability.available, payload: tVerdict),
        current: false);
    expect(find.textContaining('Now ·'), findsNothing);
  });

  testWidgets('polar day says there is no astronomical night', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, () async => const DataEnvelope<SkyVerdict>(
        availability: Availability.available,
        payload: SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)));
    expect(hero.state, AstrHeroState.noNight);
    expect(find.text('No astronomical night'), findsOneWidget);
  });

  testWidgets('missing coverage gives no verdict and says why', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester,
        () async => const DataEnvelope<SkyVerdict>(availability: Availability.missingCoverage));
    expect(hero.state, AstrHeroState.unavailable);
    expect(find.text('No verdict'), findsOneWidget);
    expect(find.text('Light pollution data does not cover this place'), findsOneWidget);
  });

  testWidgets('stale inputs keep the verdict and say so', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, () async => DataEnvelope<SkyVerdict>(
        availability: Availability.stale, payload: tVerdict, reason: FailureReason.offline));
    expect(hero.state, AstrHeroState.stale);
    expect(find.text('Some inputs are out of date'), findsOneWidget);
  });

  testWidgets('while the verdict loads the hero says so', (WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        skyVerdictProvider.overrideWith((Ref ref) => Completer<DataEnvelope<SkyVerdict>>().future),
        astrContextProvider.overrideWith(() => FixedObserver()),
        visibilityProvider.overrideWith((Ref ref) => FixedVisibility()),
      ],
      child: const MaterialApp(home: Scaffold(body: Center(child: HomeSkyHero()))),
    ));
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.loading);
    expect(find.text('Reading the sky'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
