// HomeSkyHero puts the keyed sky verdict into words for AstrSkyHero (the
// state, its cause and, when a window speaks for the night, its Best time in
// the observed place's local time) and never invents a verdict. Missing or unusable
// weather or zone withholds only the verdict, with the local reason and Retry
// only when it can help; a new place or night is pending in the same frame;
// a routine refresh and a recovery are quiet (D-10, D-16 to D-20).
import 'dart:async';

import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_roles.dart';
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
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/home_facts_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/home_sky_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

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
            visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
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
        // The hero never holds on air quality (D-05): reading it at all is a failure here.
        airQualityInputStateProvider.overrideWith((Ref ref) => throw StateError('the hero must not read air quality')),
        airQualityInputResultProvider.overrideWith((Ref ref) => throw StateError('the hero must not read air quality')),
      ],
      child: const MaterialApp(home: Scaffold(body: Center(child: HomeSkyHero()))),
    ));
    await tester.pump();
    await tester.pump();
    return tester.widget<AstrSkyHero>(find.byType(AstrSkyHero));
  }

  CurrentInput<SkyVerdict> withheld(ObserverInputKey key, List<InputLimit> limits) =>
      CurrentInput<SkyVerdict>.failed(key, null, availability: Availability.unavailable, limits: limits);

  testWidgets('a verdict shows the state, its cause and the Best time below it, and no chips',
      (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, tVerdict));
    expect(hero.state, AstrHeroState.data);
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Limited by light pollution'), findsOneWidget);
    // Delhi is UTC+5:30: the 15:30 to 20:30 UTC window reads 21:00 to 02:00.
    expect(hero.bestTime, 'Best time: 21:00 - 02:00');
    expect(find.text('Best time: 21:00 - 02:00'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Best time: 21:00 - 02:00')).dy,
        greaterThan(tester.getTopLeft(find.text('Limited by light pollution')).dy));
    // The Best time is one type step below the cause: step -1 muted against the cause's step 0 muted.
    expect(tester.widget<Text>(find.text('Best time: 21:00 - 02:00')).style,
        AstrText.labelMd.copyWith(color: AstrRoles.muted));
    expect(tester.widget<Text>(find.text('Limited by light pollution')).style,
        AstrText.heading.copyWith(color: AstrRoles.muted));
    // The range is joined by a plain hyphen with a space each side (owner,
    // 2026-11-22): never an en dash or an em dash.
    expect(hero.bestTime, isNot(contains('\u2013')));
    expect(hero.bestTime, isNot(contains('\u2014')));
    expect(hero.bestTime, matches(RegExp(r'^Best time: \d\d:\d\d - \d\d:\d\d$')));
    // The zone and right-now chips were removed (owner, 2026-10-12) and stay removed.
    expect(find.text('Zone 4'), findsNothing);
    expect(find.textContaining('Now ·'), findsNothing);
  });

  testWidgets("the Best time is the observed place's local time, not the phone's", (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, tVerdict));
    expect(find.text('Best time: 21:00 - 02:00'), findsOneWidget);
    observer.select(tKeswick);
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    // Keswick is on BST (UTC+1) on 2026-10-11.
    expect(find.text('Best time: 16:30 - 21:30'), findsOneWidget);
    expect(find.text('Best time: 21:00 - 02:00'), findsNothing);
  });

  testWidgets('the whole-night fallback (no window) shows the cause and no Best time', (WidgetTester tester) async {
    const SkyVerdict whole = SkyVerdict(
        state: SkyState.cloudy,
        cause: SkyCause('cloud', 0, 0),
        windowStart: null,
        windowEnd: null,
        now: null,
        darkHours: 10,
        moonUpHours: 0);
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, whole));
    expect(hero.bestTime, isNull);
    expect(find.text('Cloudy'), findsOneWidget);
    expect(find.text('Limited by cloud'), findsOneWidget);
    expect(find.textContaining('Best time'), findsNothing);
  });

  group('bestTimeLabel', () {
    test('is null for a null place or a missing window edge', () {
      expect(HomeSkyHero.bestTimeLabel(tVerdict, null), isNull);
      final SkyVerdict noStart = SkyVerdict(
          state: tVerdict.state,
          cause: tVerdict.cause,
          windowStart: null,
          windowEnd: tVerdict.windowEnd,
          now: tVerdict.now,
          darkHours: tVerdict.darkHours,
          moonUpHours: 0);
      final SkyVerdict noEnd = SkyVerdict(
          state: tVerdict.state,
          cause: tVerdict.cause,
          windowStart: tVerdict.windowStart,
          windowEnd: null,
          now: tVerdict.now,
          darkHours: tVerdict.darkHours,
          moonUpHours: 0);
      expect(HomeSkyHero.bestTimeLabel(noStart, tDelhi), isNull);
      expect(HomeSkyHero.bestTimeLabel(noEnd, tDelhi), isNull);
    });

    test('a window that crosses midnight reads in order, and a half-hour zone reads whole local hours', () {
      // Delhi UTC+5:30: 15:30 UTC is 21:00, 20:30 UTC is 02:00 the next day.
      expect(HomeSkyHero.bestTimeLabel(tVerdict, tDelhi), 'Best time: 21:00 - 02:00');
      expect(HomeSkyHero.bestTimeLabel(tVerdict, tKeswick), 'Best time: 16:30 - 21:30');
    });

    test('an unresolvable zone hides the line instead of showing UTC', () {
      // With no zone database the lookup throws: the line is hidden, never UTC.
      tz.timeZoneDatabase.clear();
      addTearDown(tz_data.initializeTimeZones);
      expect(HomeSkyHero.bestTimeLabel(tVerdict, tDelhi), isNull);
    });
  });

  testWidgets('polar day says there is no astronomical night', (WidgetTester tester) async {
    final AstrSkyHero hero = await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key,
        const SkyVerdict(state: null, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 0, moonUpHours: 0)));
    expect(hero.state, AstrHeroState.noNight);
    expect(find.text('No astronomical night'), findsOneWidget);
    expect(find.textContaining('Best time'), findsNothing);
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
    expect(find.textContaining('Best time'), findsNothing);
  });

  testWidgets('unsupported weather keeps the selection and offers no futile Retry', (WidgetTester tester) async {
    await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[weatherPlace]));
    expect(find.text('Weather unavailable'), findsOneWidget);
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

  testWidgets('Retry reaches each recoverable owner once, the hero loads while it runs, and recovery is quiet',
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
    // While it runs the hero is exactly its Loading variant (owner, 4 December
    // 2026): nothing to press twice.
    expect(find.text('Reading the sky'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Weather unavailable for this time'), findsNothing);
    expect(weather.refreshes, 1);

    recovered = true;
    gate.complete();
    for (int i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('Starry skies'), findsOneWidget);
    expect(find.text('Weather unavailable for this time'), findsNothing);
    expect(find.byType(AstrToast), findsNothing);
  });

  // Phase 11 (11-11; D-03, D-10, D-13): the night's astronomy withholds the
  // verdict in the copy contract's short words; an unsupported date and a
  // height requirement offer no Retry, and a recoverable failure asks the
  // shared night again for the same key.
  for (final (InputLimit limit, String words) in const <(InputLimit, String)>[
    (InputLimit(GuidanceInput.astronomy, InputLimitation.unsupported, retryable: false), 'Date not supported'),
    (InputLimit(GuidanceInput.astronomy, InputLimitation.heightRequired, retryable: false), 'Needs verified height'),
    (InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: false), 'Night unavailable'),
    (InputLimit(GuidanceInput.moonPhase, InputLimitation.unsupported, retryable: false), 'Date not supported'),
    (InputLimit(GuidanceInput.moonPhase, InputLimitation.calculationFailed, retryable: false), 'Moon phase unavailable'),
  ]) {
    testWidgets('${limit.input.name} ${limit.limitation.name} withholds the verdict as "$words" without Retry',
        (WidgetTester tester) async {
      await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[limit]));
      expect(find.text('No verdict'), findsOneWidget);
      expect(find.text(words), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
    });
  }

  testWidgets('a recoverable night failure offers Retry, which asks the shared night again', (WidgetTester tester) async {
    await pump(
        tester,
        (ObserverInputKey key) => withheld(key, const <InputLimit>[
              InputLimit(GuidanceInput.astronomy, InputLimitation.calculationFailed, retryable: true),
            ]));
    expect(find.text('Night unavailable'), findsOneWidget);
    final ProviderContainer container = ProviderScope.containerOf(tester.element(find.byType(HomeSkyHero)));
    int nights = 0;
    container.listen(nightPlotResultProvider, (_, __) => nights++);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump();
    expect(nights, greaterThan(0), reason: 'the night is invalidated for the same key');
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
    expect(find.textContaining('Best time'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  group('causeLabel', () {
    test('names haze when it limits the sky and keeps every other label', () {
      expect(HomeSkyHero.causeLabel('haze'), 'Limited by haze');
      expect(HomeSkyHero.causeLabel('cloud'), 'Limited by cloud');
      expect(HomeSkyHero.causeLabel('moon'), 'Limited by the moon');
      expect(HomeSkyHero.causeLabel('light'), 'Limited by light pollution');
      expect(HomeSkyHero.causeLabel('none'), 'Nothing significant limits the sky');
    });
  });

  group('partialNotes (D-04): the hero says when it assumed clear air, derived from the verdict alone', () {
    SkyVerdict verdict({required int dark, required int defaulted}) => SkyVerdict(
        state: SkyState.starrySkies,
        cause: null,
        windowStart: null,
        windowEnd: null,
        now: null,
        darkHours: dark,
        moonUpHours: 0,
        aerosolDefaultedHours: defaulted);

    test('every dark hour defaulted says haze is unavailable and clear air was assumed', () {
      expect(HomeSkyHero.partialNotes(verdict(dark: 8, defaulted: 8)), <String>['Haze unavailable, assuming clear air']);
    });

    test('some dark hours defaulted says so', () {
      for (final int defaulted in <int>[1, 3, 7]) {
        expect(HomeSkyHero.partialNotes(verdict(dark: 8, defaulted: defaulted)),
            <String>['Haze unavailable for some hours, assuming clear air'],
            reason: '$defaulted of 8');
      }
    });

    test('no defaulted hour says nothing', () {
      expect(HomeSkyHero.partialNotes(verdict(dark: 8, defaulted: 0)), isEmpty);
    });

    test('a night with no dark hours says nothing', () {
      expect(HomeSkyHero.partialNotes(verdict(dark: 0, defaulted: 0)), isEmpty);
    });

    test('a count above the dark hours is still all of them, never a crash', () {
      expect(HomeSkyHero.partialNotes(verdict(dark: 4, defaulted: 5)), <String>['Haze unavailable, assuming clear air']);
    });
  });

  group('the hero discloses an assumed clear sky in words and never holds on air quality (AIR-05, D-04, D-05)', () {
    SkyVerdict withDefaulted(int defaulted, {SkyCause? cause}) => SkyVerdict(
        state: SkyState.starrySkies,
        cause: cause ?? const SkyCause('haze', 0.4, 0),
        windowStart: null,
        windowEnd: null,
        now: null,
        darkHours: 8,
        moonUpHours: 0,
        aerosolDefaultedHours: defaulted);

    testWidgets('the haze cause reads Limited by haze, with no note when every hour had its haze value',
        (WidgetTester tester) async {
      final AstrSkyHero hero =
          await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, withDefaulted(0)));
      expect(find.text('Limited by haze'), findsOneWidget);
      expect(hero.notes, isEmpty);
      expect(find.textContaining('Haze unavailable'), findsNothing);
    });

    testWidgets('all dark hours defaulted draws the note after the cause', (WidgetTester tester) async {
      final AstrSkyHero hero =
          await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, withDefaulted(8)));
      expect(hero.state, AstrHeroState.data);
      expect(hero.notes, <String>['Haze unavailable, assuming clear air']);
      expect(find.text('Haze unavailable, assuming clear air'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Haze unavailable, assuming clear air')).dy,
          greaterThan(tester.getTopLeft(find.text('Limited by haze')).dy));
    });

    testWidgets('some dark hours defaulted draws the other sentence', (WidgetTester tester) async {
      final AstrSkyHero hero =
          await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, withDefaulted(3)));
      expect(hero.notes, <String>['Haze unavailable for some hours, assuming clear air']);
      expect(find.text('Haze unavailable for some hours, assuming clear air'), findsOneWidget);
    });

    testWidgets('the note carries no Retry: the hero never holds on or retries air quality', (WidgetTester tester) async {
      final AstrSkyHero hero =
          await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, withDefaulted(8)));
      expect(hero.onRetry, isNull);
      expect(find.byType(AstrBusyAction), findsNothing);
      expect(find.text('Retry'), findsNothing);
    });

    testWidgets('the hero builds from the verdict alone: air quality is never read', (WidgetTester tester) async {
      // The harness makes any read of the air-quality providers throw; the hero still shows its verdict.
      await pump(tester, (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, withDefaulted(8)));
      expect(find.text('Starry skies'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a verdict with a missing input stays withheld exactly as before, with no air-quality note',
        (WidgetTester tester) async {
      final AstrSkyHero hero =
          await pump(tester, (ObserverInputKey key) => withheld(key, <InputLimit>[weatherTime]));
      expect(hero.state, AstrHeroState.unavailable);
      expect(find.textContaining('Haze unavailable'), findsNothing);
    });
  });
}
