// HomeSkyHero puts the keyed sky verdict into words for AstrSkyHero (the
// state and its cause) and never invents a verdict. Missing or unusable
// weather or zone withholds only the verdict, with the local reason and Retry
// only when it can help; a new place or night is pending in the same frame;
// a routine refresh and a recovery are quiet (D-10, D-16 to D-20).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/utils/astr_sky_model.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/home_sky_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;

const GeoLocation tDelhi = GeoLocation(latitude: 28.6, longitude: 77.2);
const GeoLocation tKeswick = GeoLocation(latitude: 54.6, longitude: -3.1);

class FixedObserver extends AstrContextNotifier {
  FixedObserver({this.current = true});
  final bool current;
  @override
  Future<AstrContext> build() async =>
      AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: tDelhi, isCurrentTime: current);
  void select(GeoLocation place) =>
      state = AsyncData<AstrContext>(AstrContext(selectedDate: DateTime.utc(2026, 10, 11, 21), location: place));
}

class FixedVisibility extends VisibilityNotifier {
  FixedVisibility() : super(_NoService()) {
    state = const VisibilityState(
        lightPollution: LightPollution(
            visibilityIndex: 4, brightnessRatio: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
        availability: Availability.available,
        location: tDelhi);
  }
  int retries = 0;
  @override
  Future<void> retry() async => retries++;
}

class CountingWeather extends WeatherNotifier {
  CountingWeather(this.gate);
  final Completer<void> gate;
  int refreshes = 0;
  @override
  Future<Weather> build() async => const Weather(cloudCover: 10);
  @override
  Future<void> refresh() async {
    refreshes++;
    await gate.future;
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
  const InputLimit weatherTime = InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: true);
  const InputLimit weatherPlace = InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false);
  const InputLimit zoneMissing = InputLimit(GuidanceInput.lightPollution, InputLimitation.unsupported, retryable: false);
  const InputLimit zoneFailed = InputLimit(GuidanceInput.lightPollution, InputLimitation.retrievalFailed, retryable: true);

  late FixedObserver observer;
  late FixedVisibility zone;

  /// [result] answers for a key; returning null keeps that key pending.
  Future<AstrSkyHero> pump(WidgetTester tester, CurrentInput<SkyVerdict>? Function(ObserverInputKey key) result,
      {bool current = true, WeatherNotifier Function()? weather}) async {
    observer = FixedObserver(current: current);
    zone = FixedVisibility();
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        skyVerdictResultProvider.overrideWith((Ref ref) {
          final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
          final CurrentInput<SkyVerdict>? answer = key == null ? null : result(key);
          return answer == null ? Completer<CurrentInput<SkyVerdict>>().future : Future<CurrentInput<SkyVerdict>>.value(answer);
        }),
        astrContextProvider.overrideWith(() => observer),
        visibilityProvider.overrideWith((Ref ref) => zone),
        if (weather != null) weatherProvider.overrideWith(weather),
      ],
      child: const MaterialApp(home: Scaffold(body: Center(child: HomeSkyHero()))),
    ));
    await tester.pump();
    await tester.pump();
    return tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
  }

  CurrentInput<SkyVerdict> withheld(ObserverInputKey key, List<InputLimit> limits) =>
      CurrentInput<SkyVerdict>.failed(key, null, availability: Availability.unavailable, limits: limits);

  testWidgets('a verdict shows the state and its cause, and no chips', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, tVerdict));
    expect(hero.state, AstrHeroState.data);
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Limited by light pollution'), findsOneWidget);
    // The zone, best-window and right-now chips were removed (owner, 2026-10-12).
    expect(find.text('Zone 4'), findsNothing);
    expect(find.textContaining('Best'), findsNothing);
    expect(find.textContaining('Now ·'), findsNothing);
  });

  testWidgets('polar day says there is no astronomical night', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key,
        const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)));
    expect(hero.state, AstrHeroState.noNight);
    expect(find.text('No astronomical night'), findsOneWidget);
  });

  testWidgets('a usable verdict from stale inputs stays quiet: no badge (D-10)', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) =>
        CurrentInput<SkyVerdict>.ready(key, tVerdict, availability: Availability.stale, reason: FailureReason.offline));
    expect(hero.state, AstrHeroState.data);
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Some inputs are out of date'), findsNothing);
    expect(find.text('Stale'), findsNothing);
  });

  testWidgets('missing zone coverage withholds the verdict, never as a pristine sky, with no Retry',
      (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[zoneMissing]));
    expect(hero.state, AstrHeroState.unavailable);
    expect(find.text('No verdict'), findsOneWidget);
    expect(find.text('Light-pollution information is unavailable for this place.'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Milky Way visible'), findsNothing);
  });

  testWidgets('unsupported weather keeps the selection and offers no futile Retry', (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[weatherPlace]));
    expect(find.text('Weather unavailable for this place/time'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    final ProviderContainer container = ProviderScope.containerOf(tester.element(find.byType(HomeSkyHero)));
    expect(container.read(astrContextProvider).value!.location, tDelhi);
  });

  testWidgets('two limitations stay as two local lines', (WidgetTester tester) async {
    final AstrSkyHero hero =
        await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[weatherTime, zoneMissing]));
    expect(find.text('Weather unavailable for this time'), findsOneWidget);
    expect(find.text('Light-pollution information is unavailable for this place.'), findsOneWidget);
    expect(hero.onRetry, isNotNull, reason: 'the weather limit is recoverable');
  });

  testWidgets('Retry reaches each recoverable owner once, is disabled while busy, and recovery is quiet',
      (WidgetTester tester) async {
    bool recovered = false;
    final Completer<void> gate = Completer<void>();
    late CountingWeather weather;
    await pump(
        tester,
        (ObserverInputKey key) =>
            recovered ? CurrentInput<SkyVerdict>.ready(key, tVerdict) : withheld(key, <InputLimit>[weatherTime, zoneFailed]),
        weather: () => weather = CountingWeather(gate));
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(weather.refreshes, 1);
    expect(zone.retries, 1);
    final AstrSkyHero busy = tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
    expect(busy.retryBusy, isTrue);
    expect(tester.widget<AstrGlassButton>(find.byType(AstrGlassButton)).onPressed, isNull);
    await tester.tap(find.text('Retry'), warnIfMissed: false);
    await tester.pump();
    expect(weather.refreshes, 1, reason: 'a busy Retry cannot submit again');
    // The explanation stays while Retry runs; the hero does not flash loading.
    expect(find.text('Weather unavailable for this time'), findsOneWidget);

    recovered = true;
    gate.complete();
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Weather unavailable for this time'), findsNothing);
    expect(find.byType(AstrToast), findsNothing);
  });

  testWidgets('a thrown failure is a local recoverable error, not a verdict', (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.failed(key, StateError('boom')));
    expect(find.text('No verdict'), findsOneWidget);
    expect(find.text('Couldn’t load this information. Try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('a new place is pending in the first frame: never the previous verdict', (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) =>
        key.latitude == tDelhi.latitude ? CurrentInput<SkyVerdict>.ready(key, tVerdict) : null);
    expect(find.text('Starry skies'), findsOneWidget);
    observer.select(tKeswick);
    await tester.pump();
    expect(find.text('Starry skies'), findsNothing);
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.loading);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('while the verdict loads the hero says so', (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) => null);
    expect(tester.widget<AstrSkyHero>(find.byType(AstrSkyHero)).state, AstrHeroState.loading);
    expect(find.text('Reading the sky'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
