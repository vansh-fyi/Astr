// Startup routing (D-12-D-15, S1 populated/empty): the router is built once
// and follows actual readiness. It stays on the startup route only until the
// selection is terminal, then opens the shell; a failed location opens the
// shell's own manual/last-known recovery, never a forced setup screen.
// Terms stay enforced. Progress stages, late startup state and a late launch
// result never recreate the router or move a user who is already navigating.
// ignore_for_file: cascade_invocations
import 'dart:async';

import 'package:astr/app/router/app_router.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/data/last_location_store.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz;

import '../../navigation/navigation_test.dart'
    show
        FakeAstrContextNotifier,
        FakeObservingEphemeris,
        MockAstronomyNotifier,
        MockLocationService,
        MockSettingsNotifier,
        MockVisibilityNotifier,
        MockWeatherNotifier;

/// Startup whose state the test sets.
class _Startup extends InitializationNotifier {
  _Startup(this.initial);
  final StartupState initial;

  @override
  StartupState build() => initial;

  // ignore: use_setters_to_change_properties
  void set(StartupState next) => state = next;
}

class _Terms extends TosNotifier {
  _Terms({required this.accepted});
  final bool accepted;

  @override
  bool build() => accepted;

  @override
  Future<void> accept() async => state = true;
}

class _DeniedGps implements ILocationService {
  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() async =>
      const Left<Failure, GeoLocation>(
          PermissionFailure('Location access is off for Astr.'));
}

class _Geocoder implements IGeocodingRepository {
  @override
  Future<Either<Failure, String>> getPlaceName(double lat, double lon) async =>
      const Left<Failure, String>(ServerFailure('offline'));

  @override
  Future<Either<Failure, List<GeoLocation>>> searchLocations(
          String query) async =>
      const Right<Failure, List<GeoLocation>>(<GeoLocation>[]);
}

class _Store implements LastLocationStore {
  @override
  LastLocation? read() => null;

  @override
  Future<void> write(LastLocation value) async {}
}

const StartupState _finding = StartupState(stage: StartupStage.findingLocation);
const StartupState _usable = StartupState(usable: true);

List<Override> _shell({Future<LaunchResult>? launch, bool observer = true}) =>
    <Override>[
      if (observer) ...<Override>[
        locationServiceProvider.overrideWithValue(MockLocationService()),
        astrContextProvider.overrideWith(FakeAstrContextNotifier.new),
      ],
      weatherProvider.overrideWith(MockWeatherNotifier.new),
      astronomyProvider.overrideWith(MockAstronomyNotifier.new),
      observingEphemerisProvider.overrideWithValue(FakeObservingEphemeris()),
      visibilityProvider.overrideWith((Ref ref) => MockVisibilityNotifier()),
      bortleProvider.overrideWithValue(BortleScale.class4),
      settingsNotifierProvider.overrideWith(MockSettingsNotifier.new),
      forecastStateProvider.overrideWithValue(CurrentInput<List<ForecastDayState>>.ready(null, <ForecastDayState>[
            ForecastDayState(
                night: DateTime(2026, 11, 2, 22),
                weather: const CurrentInput<ForecastWeather>.ready(null, ForecastWeather(cloudCover: 10)),
                moon: const CurrentInput<double>.ready(null, 0),
                rating: const CurrentInput<int>.ready(null, 5)),
          ])),
      launchResultProvider.overrideWith((Ref ref) =>
          launch ??
          Future<LaunchResult>.value(const LaunchTimeout())),
    ];

Future<ProviderContainer> _pump(WidgetTester tester, List<Override> overrides) async {
  final ProviderContainer container = ProviderContainer(overrides: overrides);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (BuildContext context, WidgetRef ref, Widget? child) =>
          MaterialApp.router(routerConfig: ref.watch(goRouterProvider)),
    ),
  ));
  await tester.pump();
  return container;
}

String _path(ProviderContainer container) => container
    .read(goRouterProvider)
    .routerDelegate
    .currentConfiguration
    .uri
    .path;

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _end(WidgetTester tester, ProviderContainer container) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpWidget(const SizedBox());
  container.dispose();
  await tester.pump();
}

void main() {
  setUpAll(tz.initializeTimeZones);

  testWidgets('stays on startup with the real stage until usable, then opens Home',
      (WidgetTester tester) async {
    final _Startup startup = _Startup(_finding);
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => startup),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    expect(_path(container), '/splash');
    expect(find.byType(AstrStartup), findsOneWidget);
    expect(find.text('Finding your location'), findsOneWidget);

    startup.set(_usable);
    await _settle(tester);
    expect(_path(container), '/');
    expect(find.byType(AstrStartup), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    await _end(tester, container);
  });

  testWidgets('progress stages neither recreate the router nor move the route',
      (WidgetTester tester) async {
    final _Startup startup =
        _Startup(const StartupState(stage: StartupStage.preparing));
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => startup),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    final GoRouter first = container.read(goRouterProvider);
    for (final StartupStage stage in <StartupStage>[
      StartupStage.loadingSkyData,
      StartupStage.findingLocation,
    ]) {
      startup.set(StartupState(stage: stage));
      await tester.pump();
      expect(identical(container.read(goRouterProvider), first), isTrue);
      expect(_path(container), '/splash');
      expect(find.text(stage.label), findsOneWidget);
    }
    startup.set(_usable);
    await _settle(tester);
    expect(identical(container.read(goRouterProvider), first), isTrue);
    expect(_path(container), '/');
    await _end(tester, container);
  });

  testWidgets('unaccepted Terms are shown before the app, and accepting opens it',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(_usable)),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: false)),
    ]);
    expect(_path(container), '/tos');
    expect(find.text('Terms of Service'), findsOneWidget);
    await tester.tap(find.text('I Agree'));
    await _settle(tester);
    expect(_path(container), '/');
    expect(find.text('Home'), findsOneWidget);
    await _end(tester, container);
  });

  testWidgets('accepting Terms during startup continues startup, not the shell',
      (WidgetTester tester) async {
    final _Startup startup = _Startup(_finding);
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => startup),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: false)),
    ]);
    expect(_path(container), '/tos');
    await tester.tap(find.text('I Agree'));
    await tester.pump();
    await tester.pump();
    expect(_path(container), '/splash');
    expect(find.text('Finding your location'), findsOneWidget);
    startup.set(_usable);
    await _settle(tester);
    expect(_path(container), '/');
    await _end(tester, container);
  });

  testWidgets('late startup state and a late launch result never move a navigating user',
      (WidgetTester tester) async {
    final Completer<LaunchResult> launch = Completer<LaunchResult>();
    final _Startup startup = _Startup(_usable);
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(launch: launch.future),
      initializationNotifierProvider.overrideWith(() => startup),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    await _settle(tester);
    expect(_path(container), '/');
    final GoRouter first = container.read(goRouterProvider);

    await tester.tap(find.text('Objects'));
    await _settle(tester);
    expect(_path(container), '/catalog');

    startup.set(const StartupState(
        usable: true,
        limitations: <StartupLimitation>{StartupLimitation.skyData}));
    launch.complete(const LaunchPermissionDenied());
    await _settle(tester);
    expect(_path(container), '/catalog');
    expect(identical(container.read(goRouterProvider), first), isTrue);
    await _end(tester, container);
  });

  testWidgets('a denied location opens the shell recovery, not a forced setup screen',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(observer: false),
      // The real startup and the real shared observer, with GPS denied.
      locationServiceProvider.overrideWithValue(_DeniedGps()),
      astrContextProvider.overrideWith(AstrContextNotifier.new),
      geocodingRepositoryProvider.overrideWithValue(_Geocoder()),
      lastLocationStoreProvider.overrideWithValue(_Store()),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    await _settle(tester);
    expect(container.read(initializationNotifierProvider).usable, isTrue);
    expect(_path(container), '/');
    expect(find.text('Choose location'), findsOneWidget);
    await _end(tester, container);
  });
}
