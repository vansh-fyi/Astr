import 'dart:async';

import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_layout.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_spacing.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/core/providers/observer_selection_provider.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_state.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/entities/observer_selection.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/entities/weather_forecast.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/home_screen.dart';
import 'package:astr/features/dashboard/presentation/providers/air_quality_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/conditions_card.dart';
import 'package:astr/features/dashboard/presentation/widgets/sky_state_background.dart';
import 'package:astr/features/events/index.dart' show EventNight, EventsOfToday, eventsOfTodayStateProvider;
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tz_data;

/// The conditions card reads the keyed air-quality state, whose real providers open the Hive
/// box; these tests are about other things, so it stays pending.
final Override _pendingAirQuality =
    airQualityInputStateProvider.overrideWithValue(const CurrentInput<AirQualityReading>.pending(null));

/// Events of today reads the keyed events provider, whose real source scans the bundled kernel; these tests
/// are about other things, so it stays pending (events_of_today_test.dart covers the section).
final Override _pendingEvents =
    eventsOfTodayStateProvider.overrideWithValue(const CurrentInput<EventNight>.pending(null));

/// Shared provider overrides for HomeScreen tests.
///
/// HomeScreen depends on several providers that require Hive or native FFI.
/// These overrides provide test-safe mocks:
/// - visibilityProvider: avoids Hive (CachedZoneRepository -> zoneCacheBoxProvider)
/// - launchResultProvider: avoids native FFI (SmartLaunchController -> H3Service)
List<Override> _homeScreenOverrides(DateTime date,
        {LaunchResult launch = const LaunchSuccess(
            location: GeoLocation(latitude: 0, longitude: 0, name: 'Test'),
            h3Index: 'test',
            zoneData: null)}) =>
    <Override>[
      weatherProvider.overrideWith(FakeWeatherNotifier.new),
      astronomyProvider.overrideWith(FakeAstronomyNotifier.new),
      bortleProvider.overrideWithValue(BortleScale.class4),
      astrContextProvider.overrideWith(() => FakeAstrContextNotifier(date)),
      visibilityProvider.overrideWith(
        (Ref ref) => FakeVisibilityNotifier(),
      ),
      launchResultProvider.overrideWith((Ref ref) async => launch),
      _pendingAirQuality,
      _pendingEvents,
    ];

void main() {
  setUpAll(tz_data.initializeTimeZones);
  setUp(() {
    // Ignore overflow errors for these tests as we are verifying logic/presence, not layout
    FlutterError.onError = (FlutterErrorDetails details) {
      if (details.exception is FlutterError &&
          (details.exception as FlutterError).message.contains('overflowed')) {
        return;
      }
      FlutterError.presentError(details);
    };
  });

  testWidgets('HomeScreen shows toast for future date',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime now = DateTime.now().toUtc();
    final DateTime futureDate = DateTime.utc(now.year, now.month, now.day + 3, 22);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _homeScreenOverrides(futureDate),
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    // Use fixed duration pump to handle animations safely without timeout
    await tester.pump(const Duration(seconds: 2));

    await tester.pump(const Duration(milliseconds: 100));

    // Verify toast
    expect(find.textContaining('Viewing a future night'), findsOneWidget);

    // Verify Date Text (instead of "Tonight")
    expect(find.textContaining(DateFormat('MMM d').format(futureDate)),
        findsOneWidget);
    expect(find.text('Tonight'), findsNothing);

    // Drain the timer (3s total, we waited 2s, wait 2s more)
    await tester.pump(const Duration(seconds: 2));

    // Force disposal
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('HomeScreen shows toast for past date',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime now = DateTime.now().toUtc();
    final DateTime pastDate = DateTime.utc(now.year, now.month, now.day - 3, 22);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _homeScreenOverrides(pastDate),
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    // Use fixed duration pump to handle animations safely without timeout
    await tester.pump(const Duration(seconds: 2));

    await tester.pump(const Duration(milliseconds: 100));

    // Verify toast
    expect(find.textContaining('Viewing a past night'), findsOneWidget);

    // Verify Date Text (instead of "Tonight")
    expect(find.textContaining(DateFormat('MMM d').format(pastDate)),
        findsOneWidget);
    expect(find.text('Tonight'), findsNothing);

    // Drain the timer (3s total, we waited 2s, wait 2s more)
    await tester.pump(const Duration(seconds: 2));

    // Force disposal
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('HomeScreen does NOT show toast for today',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime today = DateTime.now();

    await tester.pumpWidget(
      ProviderScope(
        overrides: _homeScreenOverrides(today),
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 2));

    // Verify Banner is absent
    expect(find.text('Viewing a future night'), findsNothing);

    // Drain any timers (flutter_animate uses zero-duration timers)
    await tester.pump(const Duration(seconds: 5));

    // Force disposal to clean up timers
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('HomeScreen uses AstrScreen ground', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime today = DateTime.now();

    await tester.pumpWidget(
      ProviderScope(
        overrides: _homeScreenOverrides(today),
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 2));

    // The ground is the ink role (space grey nine hundred fifty), per Appendix A.
    final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(find.byType(AstrScreen), findsOneWidget);
    expect(scaffold.backgroundColor, equals(AstrColors.spaceGrey[950]));

    // Drain any remaining timers (banner timer is 3s total)
    await tester.pump(const Duration(seconds: 2));

    // Force disposal to clean up timers
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  // S5/S1: location recovery is persistent and local (the shell's recovery
  // area and the GPS-off dialog), so Home shows no one-shot launch toast.
  for (final LaunchResult launch in <LaunchResult>[
    const LaunchTimeout(),
    const LaunchPermissionDenied(),
    const LaunchPermissionDenied(permanentlyDenied: true),
    const LaunchServiceDisabled(),
    const LaunchLocationUnavailable(LocationFailure('unavailable')),
  ]) {
    testWidgets('a ${launch.runtimeType} launch shows no recovery toast',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(2400, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(ProviderScope(
        overrides: _homeScreenOverrides(DateTime.now(), launch: launch),
        child: const MaterialApp(home: HomeScreen()),
      ));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(AstrToast), findsNothing);
      expect(find.textContaining('GPS Unavailable'), findsNothing);
      expect(find.textContaining('Tap location icon'), findsNothing);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }

  testWidgets('a new place removes the previous sky background and verdict in the same frame',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final MovableContextNotifier context = MovableContextNotifier(DateTime.now());
    const SkyVerdict verdict = SkyVerdict(
        state: SkyState.starrySkies, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 8, moonUpHours: 0);
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        weatherProvider.overrideWith(FakeWeatherNotifier.new),
        astronomyProvider.overrideWith(FakeAstronomyNotifier.new),
        bortleProvider.overrideWithValue(BortleScale.class4),
        visibilityProvider.overrideWith((Ref ref) => FakeVisibilityNotifier()),
        launchResultProvider.overrideWith((Ref ref) async => const LaunchSuccess(
            location: GeoLocation(latitude: 0, longitude: 0, name: 'Test'), h3Index: 'test', zoneData: null)),
        astrContextProvider.overrideWith(() => context),
        _pendingAirQuality,
        _pendingEvents,
        skyVerdictResultProvider.overrideWith((Ref ref) {
          final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
          return key != null && key.latitude == 0
              ? Future<CurrentInput<SkyVerdict>>.value(CurrentInput<SkyVerdict>.ready(key, verdict))
              : Completer<CurrentInput<SkyVerdict>>().future;
        }),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SkyStateBackground), findsOneWidget);
    expect(find.text('Starry skies'), findsOneWidget);

    context.moveTo(const GeoLocation(latitude: 51.5, longitude: -0.1, name: 'Elsewhere'));
    await tester.pump();
    expect(find.byType(SkyStateBackground), findsNothing);
    expect(find.text('Starry skies'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });


  // G-10-6 / G-10-5: Home gives the sky state and statement a hero region of
  // at least the golden minor share of the scrolling viewport (layout.mdx,
  // the golden section; owner decision of 2026-11-22), then f8 to the first
  // card (spacing.mdx rule 6), f21 between cards and f34 before the
  // events of today (spacing.mdx rules 2 and 3); and with the internet off the
  // verdict area is visible with a wide Retry.
  group('Home arrangement and the offline verdict', () {
    final DateTime tNow = DateTime.utc(2026, 10, 11, 21);
    const GeoLocation tPlace = GeoLocation(latitude: 51.5, longitude: 0, name: 'London');
    final AstrContext tObserver = AstrContext(selectedDate: tNow, location: tPlace);
    final NightInterval tNight = NightInterval(
        civilDate: DateTime(2026, 10, 11),
        frameStart: DateTime.utc(2026, 10, 11, 11),
        frameEnd: DateTime.utc(2026, 10, 12, 11),
        start: DateTime.utc(2026, 10, 11, 18),
        end: DateTime.utc(2026, 10, 12, 6),
        hasSunset: true,
        hasSunrise: true);
    const VisibilityState tZone = VisibilityState(
        lightPollution: LightPollution(
            visibilityIndex: 4, artificialRatio: 1, radiance: 1, mpsas: 21.3, source: LightPollutionSource.precise, zone: '4'),
        availability: Availability.available,
        location: tPlace);
    // The shell gives a page the status bar plus the top bar in its top padding.
    const double topInset = AstrSpace.f34 + ScaffoldWithNavBar.topBarExtent;

    Future<RecordingWeather> pumpHome(WidgetTester tester,
        {DataEnvelope<WeatherForecast>? forecast,
        CurrentInput<SkyVerdict>? Function(ObserverInputKey key)? verdict,
        Completer<void>? gate,
        FixedHomeContext? contextNotifier}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final RecordingWeather weather = RecordingWeather(gate);
      await tester.pumpWidget(ProviderScope(
        overrides: <Override>[
          weatherProvider.overrideWith(() => weather),
          astronomyProvider.overrideWith(FakeAstronomyNotifier.new),
          bortleProvider.overrideWithValue(BortleScale.class4),
          astrContextProvider.overrideWith(
              () => contextNotifier ?? FixedHomeContext(tObserver)),
          visibilityProvider.overrideWith((Ref ref) => FixedZone(tZone)),
          launchResultProvider.overrideWith((Ref ref) async => const LaunchSuccess(
              location: GeoLocation(latitude: 0, longitude: 0, name: 'Test'), h3Index: 'test', zoneData: null)),
          observerSelectionProvider.overrideWith((Ref ref) async =>
              ObserverSelection(context: tObserver, night: tNight)),
          qualifiedObservingEphemerisProvider.overrideWithValue(HomeSky(tNight)),
          weatherForecastProvider.overrideWith((Ref ref) async =>
              forecast ?? const DataEnvelope<WeatherForecast>.failed(FailureReason.offline)),
          weatherSupportedWindowProvider.overrideWithValue(
              (GeoLocation _) => (DateTime.utc(2026, 10, 9), DateTime.utc(2026, 10, 14))),
          observerClockProvider.overrideWithValue(() => tNow),
          _pendingAirQuality,
          _pendingEvents,
          if (verdict != null)
            skyVerdictResultProvider.overrideWith((Ref ref) {
              final ObserverInputKey? key = ref.watch(skyVerdictInputKeyProvider);
              final CurrentInput<SkyVerdict>? answer = key == null ? null : verdict(key);
              return answer == null
                  ? Completer<CurrentInput<SkyVerdict>>().future
                  : Future<CurrentInput<SkyVerdict>>.value(answer);
            }),
        ],
        child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(padding: const EdgeInsets.only(top: topInset), disableAnimations: true),
              child: child!),
          home: const HomeScreen(),
        ),
      ));
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return weather;
    }

    Future<void> dispose(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    const SkyVerdict tVerdict = SkyVerdict(
        state: SkyState.starrySkies, cause: null, windowStart: null, windowEnd: null, now: null, darkHours: 8, moonUpHours: 0);

    testWidgets('the hero region is the golden minor share of the scroll viewport, with the hero centred in it',
        (WidgetTester tester) async {
      await pumpHome(tester, verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, tVerdict));
      final double viewport = tester.getSize(find.byType(SingleChildScrollView)).height;
      final Finder region = find.byType(AstrHeroRegion);
      expect(region, findsOneWidget);
      expect(tester.getSize(region).height, greaterThanOrEqualTo(viewport * AstrLayout.minor - 0.01));
      final Finder hero = find.descendant(of: region, matching: find.byType(AstrSkyHero));
      expect(hero, findsOneWidget);
      expect(tester.getCenter(hero).dy, closeTo(tester.getCenter(region).dy, 0.01));
      expect(tester.getCenter(hero).dx, closeTo(tester.getCenter(region).dx, 0.01));
      expect(find.descendant(of: region, matching: find.text('Starry skies')), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('the first card starts f8 under the region, cards are f21 apart and the events of today f34 after the pair',
        (WidgetTester tester) async {
      await pumpHome(tester, verdict: (ObserverInputKey key) => CurrentInput<SkyVerdict>.ready(key, tVerdict));
      final double regionBottom = tester.getBottomLeft(find.byType(AstrHeroRegion)).dy;
      expect(tester.getTopLeft(find.byType(ConditionsCard)).dy - regionBottom, AstrSpace.f8);
      expect(tester.getTopLeft(find.byType(AstrCardPair)).dy - tester.getBottomLeft(find.byType(ConditionsCard)).dy,
          AstrSpace.f21);
      expect(tester.getTopLeft(find.byType(EventsOfToday)).dy - tester.getBottomLeft(find.byType(AstrCardPair)).dy,
          AstrSpace.f34);
      await dispose(tester);
    });

    testWidgets('while the verdict loads, Reading the sky shows inside the region', (WidgetTester tester) async {
      await pumpHome(tester, verdict: (ObserverInputKey key) => null);
      expect(
          find.descendant(of: find.byType(AstrHeroRegion), matching: find.text('Reading the sky')), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('pull-to-refresh preserves the manually selected place and night',
        (WidgetTester tester) async {
      final AstrContext selected =
          tObserver.copyWith(origin: SelectionOrigin.manual, isCurrentTime: false);
      final FixedHomeContext observer = FixedHomeContext(selected);
      final RecordingWeather weather =
          await pumpHome(tester, contextNotifier: observer);
      await tester.dragFrom(const Offset(195, 180), const Offset(0, 400));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(weather.refreshes, 1);
      expect(observer.locationRefreshes, 0);
      final ProviderContainer container =
          ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
      expect(container.read(astrContextProvider).requireValue, selected);
      await dispose(tester);
    });

    testWidgets('with the internet off the verdict area is visible: No verdict, the line and a wide Retry',
        (WidgetTester tester) async {
      final Completer<void> gate = Completer<void>();
      final RecordingWeather weather = await pumpHome(tester, gate: gate);
      final Finder region = find.byType(AstrHeroRegion);
      final Finder heading = find.descendant(of: region, matching: find.text('No verdict'));
      final Finder line = find.descendant(of: region, matching: find.text('Weather unavailable for this time'));
      final Finder retry = find.descendant(of: region, matching: find.byType(AstrGlassButton));
      expect(heading, findsOneWidget);
      expect(line, findsOneWidget);
      expect(retry, findsOneWidget);
      expect(find.text('Starry skies'), findsNothing);
      expect(find.text('Milky Way visible'), findsNothing);

      // All three are inside the viewport and below the top bar's extent.
      const Rect screen = Rect.fromLTWH(0, topInset, 390, 844 - topInset);
      for (final Finder part in <Finder>[heading, line, retry]) {
        final Rect box = tester.getRect(part);
        expect(screen.contains(box.topLeft) && screen.contains(box.bottomRight), isTrue,
            reason: '$part at $box is outside $screen');
      }
      expect(tester.getSize(retry).width, greaterThanOrEqualTo(AstrSpace.f89));

      // Retry asks the weather owner once; while it runs the hero is its
      // Loading variant, so there is nothing to press twice.
      await tester.tap(find.descendant(of: retry, matching: find.text('Retry')));
      await tester.pump();
      expect(weather.refreshes, 1);
      expect(retry, findsNothing);
      expect(find.descendant(of: region, matching: find.text('Reading the sky')), findsOneWidget);
      gate.complete();
      await tester.pump();
      await dispose(tester);
    });
  });
}

/// A context that can move to another place, as a selection change does.
class MovableContextNotifier extends AstrContextNotifier {
  MovableContextNotifier(this._date);
  final DateTime _date;
  @override
  Future<AstrContext> build() async => AstrContext(
      selectedDate: _date, location: const GeoLocation(latitude: 0, longitude: 0, name: 'Test'));
  void moveTo(GeoLocation place) => state = AsyncData<AstrContext>(AstrContext(selectedDate: _date, location: place));
}

class FakeAstrContextNotifier extends AstrContextNotifier {
  FakeAstrContextNotifier(this._date);
  final DateTime _date;

  @override
  Future<AstrContext> build() async {
    // Choosing another day switches to manual time, as updateDate does.
    return AstrContext(
      selectedDate: _date,
      location: const GeoLocation(latitude: 0, longitude: 0, name: 'Test'),
      isCurrentTime: DateUtils.isSameDay(_date, DateTime.now()),
    );
  }
}

class FixedHomeContext extends AstrContextNotifier {
  FixedHomeContext(this._value);
  final AstrContext _value;
  int locationRefreshes = 0;
  @override
  Future<AstrContext> build() async => _value;
  @override
  Future<void> refreshLocation(
      {LocationAttemptOrigin origin = LocationAttemptOrigin.automatic}) async {
    locationRefreshes++;
  }
}

class FixedZone extends VisibilityNotifier {
  FixedZone(VisibilityState value) : super(MockLightPollutionService()) {
    state = value;
  }
}

/// Counts the user's Retry; [gate] keeps it busy until completed.
class RecordingWeather extends WeatherNotifier {
  RecordingWeather(this.gate);
  final Completer<void>? gate;
  int refreshes = 0;
  @override
  Future<Weather> build() async => const Weather(cloudCover: 10);
  @override
  Future<void> refresh() async {
    refreshes++;
    await gate?.future;
  }
}

class FakeWeatherNotifier extends WeatherNotifier {
  @override
  Future<Weather> build() async {
    return const Weather(cloudCover: 10);
  }
}

class FakeAstronomyNotifier extends AstronomyNotifier {
  @override
  Future<AstronomyState> build() async {
    return AstronomyState(
      moonPhaseInfo: const MoonPhaseInfo(illumination: 0.5, phaseAngle: 0),
      positions: <CelestialPosition>[
        CelestialPosition(
          body: CelestialBody.moon,
          name: 'Moon',
          time: DateTime.now(),
          altitude: 10,
          azimuth: 10,
          distance: 1,
          magnitude: -12,
        ),
      ],
    );
  }
}

/// Home's qualified night on the shared site: [night] for every request. The
/// day's events never answer, so the cells stay loading as before.
class HomeSky extends Fake implements IQualifiedObservingEphemeris {
  HomeSky(this.night);
  final ObservingNight night;

  static const AstronomyProvenance _provenance = AstronomyProvenance(
      kernelSha256: 'scripted', timeSource: 'scripted', frame: 'scripted', targetIdentity: AstronomyTargetIdentity.bodyCentre);

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite(
          {required DateTime civilDate, required AstronomyObserverSite site}) async =>
      AstronomyComputed<ObservingNight>(night, _provenance);

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents(
          {required CelestialBody body, required DateTime instant, required AstronomyObserverSite site}) =>
      Completer<AstronomyOutcome<DailyAstronomyEvents>>().future;
}

class FakeVisibilityNotifier extends VisibilityNotifier {
  FakeVisibilityNotifier() : super(MockLightPollutionService());
}

class MockLightPollutionService implements ILightPollutionService {
  @override
  Future<DataEnvelope<LightPollution>> getLightPollutionData(
          GeoLocation location) async =>
      const DataEnvelope<LightPollution>.failed(
          FailureReason.providerUnavailable);

  @override
  Future<Either<Failure, LightPollution>> getLightPollution(
      GeoLocation location) async {
    return Right<Failure, LightPollution>(LightPollution.unknown());
  }
}
