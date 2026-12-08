// Startup routing (D-12-D-15, S1 populated/empty, G-10-1): the router is built
// once and follows actual readiness. It stays on the startup route until the
// selection is terminal AND the brand sequence has finished (the 1752 ms
// introduction and the f55 exit on the Time ladder, 2160 ms at the earliest),
// then opens the shell through a 300 ms fade; a failed
// location opens the shell's own manual/last-known recovery, never a forced
// setup screen. Terms stay enforced and come first. Progress stages, late startup state and a late launch
// result never recreate the router or move a user who is already navigating.
// ignore_for_file: cascade_invocations
import 'dart:async';

import 'package:astr/app/router/app_router.dart';
import 'package:astr/app/router/scaffold_with_nav_bar.dart';
import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_screen.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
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
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:astr/features/splash/presentation/providers/startup_intro_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest.dart' as tz;

import '../../features/profile/presentation/widgets/location_options_sheet_test.dart'
    show LocationsSpy;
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

class _ManualLocations extends LocationsSpy {
  @override
  Future<void> addLocation({
    required String name,
    required double latitude,
    required double longitude,
  }) async {}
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

/// Fake time in 50 ms frames.
Future<void> _elapse(WidgetTester tester, int milliseconds) async {
  for (int i = 0; i < milliseconds ~/ 50; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The startup on the Time ladder: the introduction ends at f55 + f21 + f89 + f55
/// (1752 ms) and the exit fade takes f55 more, so the sequence ends 2160 ms
/// after the first frame at the earliest.
final Duration _introduction = AstrTime.f55 + AstrTime.f21 + AstrTime.f89 + AstrTime.f55;
final Duration _earliestEnd = _introduction + AstrTime.f55;

/// The shell route's page transition, a screen-level number outside the design
/// components.
const Duration _homeFade = Duration(milliseconds: 300);

/// A few 50 ms frames of room after the earliest end.
const Duration _margin = Duration(milliseconds: 200);

/// Long enough for the whole sequence, the redirect and the Home fade.
Future<void> _settle(WidgetTester tester) =>
    _elapse(tester, (_earliestEnd + _homeFade + _margin).inMilliseconds);

/// Whether the app shell (Home) is in the tree.
Finder get _homeShell => find.byType(ScaffoldWithNavBar);

Future<void> _end(WidgetTester tester, ProviderContainer container) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpWidget(const SizedBox());
  container.dispose();
  await tester.pump();
}

void main() {
  setUpAll(tz.initializeTimeZones);

  testWidgets('stays on startup with the real stage until usable, then plays out and opens Home',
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
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
    await _end(tester, container);
  });

  testWidgets('cold start, usable from the first frame: the sequence plays before Home, never skipped',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(_usable)),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    // The first pumped frame is the startup route, with the actual logo.
    expect(_path(container), '/splash');
    expect(find.byType(AstrStartup), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(_homeShell, findsNothing);
    expect(container.read(startupIntroProvider), isFalse);

    // Through the whole introduction and almost to the end of the exit fade.
    final int almost = (_earliestEnd - _margin).inMilliseconds;
    await _elapse(tester, almost);
    expect(_path(container), '/splash');
    expect(find.byType(AstrStartup), findsOneWidget);
    expect(_homeShell, findsNothing);

    // The exit ends: Home fades in through the shell page.
    // The flag is set when the exit ends: never before the introduction plus
    // the exit (frames are 50 ms here and the clock starts with the first
    // frame), and within a few frames after it.
    int ms = almost - almost % 50;
    while (!container.read(startupIntroProvider) && ms < (_earliestEnd + _margin * 2).inMilliseconds) {
      await tester.pump(const Duration(milliseconds: 50));
      ms += 50;
    }
    expect(ms, inInclusiveRange(_earliestEnd.inMilliseconds, (_earliestEnd + _margin).inMilliseconds));
    expect(container.read(startupIntroProvider), isTrue);
    await tester.pump(const Duration(milliseconds: 50));
    expect(_path(container), '/');
    expect(_homeShell, findsOneWidget);
    final ModalRoute<Object?> route = ModalRoute.of(tester.element(_homeShell))!;
    expect(route.transitionDuration, _homeFade);
    await _settle(tester);
    expect(find.byType(AstrStartup), findsNothing);
    await _end(tester, container);
  });

  testWidgets('a start that is not usable holds the finished brand with the real status',
      (WidgetTester tester) async {
    final _Startup startup = _Startup(_finding);
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => startup),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    await _elapse(tester, 3000);
    expect(_path(container), '/splash');
    expect(find.byType(AstrStartup), findsOneWidget);
    expect(find.byType(AstrSpinner), findsNothing, reason: 'the startup shows no loader');
    expect(find.text('Finding your location'), findsOneWidget);
    expect(_homeShell, findsNothing);
    expect(container.read(startupIntroProvider), isFalse);

    // Usable: the exit runs (f55) and Home follows.
    startup.set(_usable);
    await _elapse(tester, AstrTime.f21.inMilliseconds * 2);
    expect(_homeShell, findsNothing);
    await _settle(tester);
    expect(_path(container), '/');
    expect(_homeShell, findsOneWidget);
    await _end(tester, container);
  });

  testWidgets('a critical failure shows the shared error status and never opens Home',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(
          const StartupState(stage: StartupStage.preparing, failed: true))),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    await _elapse(tester, 4000);
    expect(_path(container), '/splash');
    expect(find.text(kStartupFailureMessage), findsOneWidget);
    expect(find.byType(AstrSpinner), findsNothing);
    expect(_homeShell, findsNothing);
    expect(container.read(startupIntroProvider), isFalse);
    await _end(tester, container);
  });

  testWidgets('reduced motion: Home appears on the next frame with no page transition',
      (WidgetTester tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(_usable)),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    // The startup route is the first frame; a ready app finishes on the next.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_path(container), '/');
    expect(_homeShell, findsOneWidget);
    final ModalRoute<Object?> route = ModalRoute.of(tester.element(_homeShell))!;
    expect(route.transitionDuration, Duration.zero);
    await _end(tester, container);
  });

  testWidgets('the sequence is never replayed once Home has opened',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(_usable)),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
    ]);
    await _settle(tester);
    expect(_path(container), '/');

    container.read(goRouterProvider).go('/splash');
    await _elapse(tester, 100);
    expect(_path(container), '/');
    expect(find.byType(AstrStartup), findsNothing);
    expect(container.read(startupIntroProvider), isTrue);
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

  testWidgets('unaccepted Terms come first; after accepting, the startup sequence plays before Home',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(),
      initializationNotifierProvider.overrideWith(() => _Startup(_usable)),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: false)),
    ]);
    expect(_path(container), '/tos');
    expect(find.text('Terms of Service'), findsOneWidget);
    expect(find.byType(AstrStartup), findsNothing);
    await tester.tap(find.text('I Agree'));
    await _elapse(tester, 200);
    expect(_path(container), '/splash');
    expect(find.byType(AstrStartup), findsOneWidget);
    await _elapse(tester, 1000);
    expect(_path(container), '/splash');
    expect(_homeShell, findsNothing);
    await _settle(tester);
    expect(_path(container), '/');
    expect(find.bySemanticsLabel('Home'), findsOneWidget);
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

    await tester.tap(find.bySemanticsLabel('Objects'));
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

  testWidgets('the recovery dialog stays off manual entry and returns only if a place is still needed',
      (WidgetTester tester) async {
    final ProviderContainer container = await _pump(tester, <Override>[
      ..._shell(observer: false),
      // The real startup and the real shared observer, with GPS denied.
      locationServiceProvider.overrideWithValue(_DeniedGps()),
      astrContextProvider.overrideWith(AstrContextNotifier.new),
      geocodingRepositoryProvider.overrideWithValue(_Geocoder()),
      lastLocationStoreProvider.overrideWithValue(_Store()),
      tosNotifierProvider.overrideWith(() => _Terms(accepted: true)),
      userLocationsNotifierProvider.overrideWith(_ManualLocations.new),
    ]);
    await _settle(tester);
    expect(container.read(initializationNotifierProvider).usable, isTrue);
    expect(_path(container), '/');
    expect(find.text('Choose location'), findsOneWidget);

    Future<void> openManualEntry() async {
      await tester.tap(find.text('Choose location'));
      await _elapse(tester, 550);
      await tester.tap(find.text('Enter location manually'));
      await _elapse(tester, 550);
      expect(find.text('Add Location'), findsOneWidget);
      expect(find.byType(AstrDialog), findsNothing);
      expect(
          find.text('Enter coordinates manually').hitTestable(), findsOneWidget);
    }

    await openManualEntry();
    container.read(goRouterProvider).pop();
    await _elapse(tester, 550);
    expect(find.text('Choose location'), findsOneWidget);

    await openManualEntry();
    await tester.tap(find.text('Enter coordinates manually'));
    await tester.pump();
    Finder field(String label) => find.descendant(
        of: find.widgetWithText(AstrGlassTextField, label),
        matching: find.byType(TextField));
    await tester.enterText(field('Name'), 'Hill');
    await tester.enterText(field('Latitude'), '1');
    await tester.enterText(field('Longitude'), '2');
    await tester.ensureVisible(find.text('Save Location'));
    await tester.tap(find.text('Save Location'));
    await _elapse(tester, 550);
    expect(find.text('Add Location'), findsNothing);
    expect(find.byType(AstrDialog), findsNothing);
    expect(
        container.read(astrContextProvider).requireValue.location.name, 'Hill');
    await _end(tester, container);
  });
}
