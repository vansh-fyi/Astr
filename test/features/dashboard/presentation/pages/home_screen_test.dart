import 'package:astr/core/design/astr_colors.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_state.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_position.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/core/engine/models/sky_state.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/dashboard/domain/logic/sky_verdict.dart';
import 'package:astr/features/dashboard/presentation/home_screen.dart';
import 'package:astr/features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'package:astr/features/dashboard/presentation/widgets/sky_state_background.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:intl/intl.dart';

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
    ];

void main() {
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

    final DateTime futureDate = DateTime.now().add(const Duration(days: 3));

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

    final DateTime pastDate = DateTime.now().subtract(const Duration(days: 3));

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
    expect(scaffold.backgroundColor, equals(AstrColors.deepSpace[950]));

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
    return Right(LightPollution.unknown());
  }
}
