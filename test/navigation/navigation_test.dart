import 'package:astr/app/router/app_router.dart';
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/core/design/astr_nav.dart';
import 'package:astr/core/design/astr_time.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/core/services/i_location_service.dart';
import 'package:astr/core/services/location_service_provider.dart';
import 'package:astr/features/astronomy/data/jpl_observing_ephemeris.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_observer_site.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_outcome.dart';
import 'package:astr/features/astronomy/domain/entities/astronomy_state.dart';
import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:astr/features/astronomy/domain/entities/moon_phase_info.dart';
import 'package:astr/features/astronomy/domain/entities/observing_night.dart';
import 'package:astr/features/astronomy/domain/services/i_observing_ephemeris.dart';
import 'package:astr/features/astronomy/presentation/providers/astronomy_provider.dart';
import 'package:astr/features/astronomy/presentation/providers/observing_ephemeris_provider.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/dashboard/domain/entities/bortle_scale.dart';
import 'package:astr/features/dashboard/domain/entities/light_pollution.dart';
import 'package:astr/features/dashboard/domain/entities/weather.dart';
import 'package:astr/features/dashboard/domain/repositories/i_light_pollution_service.dart';
import 'package:astr/features/dashboard/presentation/providers/bortle_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/visibility_provider.dart';
import 'package:astr/features/dashboard/presentation/providers/weather_provider.dart';
import 'package:astr/core/providers/observer_input_provider.dart';
import 'package:astr/features/forecast/domain/entities/daily_forecast.dart';
import 'package:astr/features/forecast/presentation/providers/forecast_provider.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:astr/features/profile/presentation/providers/tos_provider.dart';
import 'package:astr/features/sky_map/sky_map_painter.dart';
import 'package:astr/features/splash/domain/entities/launch_result.dart';
import 'package:astr/features/splash/presentation/providers/initialization_provider.dart';
import 'package:astr/features/splash/presentation/providers/smart_launch_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/src/router.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as zones;

class MockLocationService implements ILocationService {
  @override
  Future<Either<Failure, GeoLocation>> getCurrentLocation() async {
    return const Right(GeoLocation(latitude: 0, longitude: 0, name: 'Test Loc'));
  }
}

class MockWeatherNotifier extends WeatherNotifier {
  @override
  Future<Weather> build() async => const Weather(cloudCover: 10);
}

class MockAstronomyNotifier extends AstronomyNotifier {
  @override
  Future<AstronomyState> build() async => const AstronomyState(
    moonPhaseInfo: MoonPhaseInfo(illumination: 0.2, phaseAngle: 0),
  );
}

class MockSettingsNotifier extends SettingsNotifier {
  @override
  bool build() => false;
}

/// A scripted sky on the one typed observing interface. Each answer names the
/// site and target it was asked for. In the site's zone the Sun rises at 06:00
/// and sets at 18:00 every civil day, the night runs 18:00 to 06:00, and the
/// curves hold one altitude (a body 45 degrees, the Moon 60, a stored
/// direction 30) every 15 minutes with the last sample at the end.
class FakeObservingEphemeris implements IObservingEphemeris {
  @override
  Future<void> init() async {}

  static AstronomyProvenance _provenance(AstronomyObserverSite site, CelestialBody? body) => AstronomyProvenance(
        kernelSha256: 'scripted',
        timeSource: 'scripted',
        frame: 'scripted',
        targetIdentity: body == null ? AstronomyTargetIdentity.fixedDirection : AstronomyTargetIdentity.bodyCentre,
        targetNaifId: body == null ? null : JplObservingEphemeris.naifId(body),
        site: site,
      );

  static AstronomyComputed<DailyAstronomyEvents> _day(DateTime instant, AstronomyObserverSite site, CelestialBody? body) {
    final zones.Location zone = zones.getLocation(site.timeZoneId);
    final zones.TZDateTime local = zones.TZDateTime.from(instant, zone);
    final DateTime start = zones.TZDateTime(zone, local.year, local.month, local.day).toUtc();
    final AstronomyCrossing rise = AstronomyCrossing(AstronomyCrossingKind.rise, start.add(const Duration(hours: 6)));
    final AstronomyCrossing set = AstronomyCrossing(AstronomyCrossingKind.set, start.add(const Duration(hours: 18)));
    return AstronomyComputed<DailyAstronomyEvents>(
        DailyAstronomyEvents(
          startUtc: start,
          endUtc: zones.TZDateTime(zone, local.year, local.month, local.day + 1).toUtc(),
          crossings: <AstronomyCrossing>[rise, set],
          rise: AstronomyEventCrossings(<AstronomyCrossing>[rise]),
          set: AstronomyEventCrossings(<AstronomyCrossing>[set]),
        ),
        _provenance(site, body));
  }

  static AstronomyComputed<ObservingNight> _night(DateTime civilDate, AstronomyObserverSite site) {
    final (DateTime frameStart, DateTime frameEnd) =
        ObservingNight.frame(zones.getLocation(site.timeZoneId), civilDate);
    final DateTime sunset = frameStart.add(const Duration(hours: 6));
    return AstronomyComputed<ObservingNight>(
        NightInterval(
          civilDate: civilDate,
          frameStart: frameStart,
          frameEnd: frameEnd,
          start: sunset,
          end: sunset.add(const Duration(hours: 12)),
          hasSunset: true,
          hasSunrise: true,
        ),
        _provenance(site, CelestialBody.sun));
  }

  static AstronomyComputed<AstronomyTrajectory> _curve(
      DateTime start, DateTime end, AstronomyObserverSite site, CelestialBody? body, double altitude) {
    final List<AstronomyAltitudeSample> samples = <AstronomyAltitudeSample>[];
    for (DateTime t = start;; t = t.add(const Duration(minutes: 15))) {
      final DateTime at = t.isBefore(end) ? t : end;
      samples.add((utc: at, altitudeDegrees: altitude));
      if (at == end) break;
    }
    return AstronomyComputed<AstronomyTrajectory>(
        AstronomyTrajectory(startUtc: start, endUtc: end, step: const Duration(minutes: 15), samples: samples),
        _provenance(site, body));
  }

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> dailyEvents({
    required CelestialBody body,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async =>
      _day(instant, site, body);

  @override
  Future<AstronomyOutcome<DailyAstronomyEvents>> fixedDailyEvents({
    required double ra,
    required double dec,
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async =>
      _day(instant, site, null);

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightAtSite({
    required DateTime instant,
    required AstronomyObserverSite site,
  }) async {
    final zones.TZDateTime local = zones.TZDateTime.from(instant, zones.getLocation(site.timeZoneId));
    return _night(DateTime(local.year, local.month, local.day), site);
  }

  @override
  Future<AstronomyOutcome<ObservingNight>> observingNightForSite({
    required DateTime civilDate,
    required AstronomyObserverSite site,
  }) async =>
      _night(civilDate, site);

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> altitudeTrajectory({
    required CelestialBody body,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async =>
      _curve(start, end, site, body, body == CelestialBody.moon ? 60 : 45);

  @override
  Future<AstronomyOutcome<AstronomyTrajectory>> fixedTrajectory({
    required double ra,
    required double dec,
    required DateTime start,
    required DateTime end,
    required AstronomyObserverSite site,
  }) async =>
      _curve(start, end, site, null, 30);
}

class MockVisibilityNotifier extends VisibilityNotifier {
  MockVisibilityNotifier() : super(_MockLPService());
}

class _MockLPService implements ILightPollutionService {
  @override
  Future<DataEnvelope<LightPollution>> getLightPollutionData(GeoLocation location) async =>
      const DataEnvelope<LightPollution>.failed(FailureReason.providerUnavailable);

  @override
  Future<Either<Failure, LightPollution>> getLightPollution(GeoLocation location) async {
    return Right(LightPollution.unknown());
  }
}

class MockTosNotifier extends TosNotifier {
  @override
  bool build() => true; // ToS accepted
}

class MockInitializationNotifier extends InitializationNotifier {
  @override
  StartupState build() => const StartupState(usable: true); // Already usable
}

void main() {
  setUpAll(() {
    tz.initializeTimeZones();
  });

  setUp(() {
  });

  tearDown(() {
  });

  testWidgets('Navigation Shell Test', (WidgetTester tester) async {
    // Build the app with the router
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          locationServiceProvider.overrideWithValue(MockLocationService()),
          astrContextProvider.overrideWith(FakeAstrContextNotifier.new),
          weatherProvider.overrideWith(MockWeatherNotifier.new),
          astronomyProvider.overrideWith(MockAstronomyNotifier.new),
          observingEphemerisProvider.overrideWithValue(FakeObservingEphemeris()),
          visibilityProvider.overrideWith((Ref ref) => MockVisibilityNotifier()),
          bortleProvider.overrideWithValue(BortleScale.class4),
          settingsNotifierProvider.overrideWith(MockSettingsNotifier.new),
          tosNotifierProvider.overrideWith(MockTosNotifier.new),
          initializationNotifierProvider.overrideWith(MockInitializationNotifier.new),
          forecastStateProvider.overrideWithValue(CurrentInput<List<ForecastDayState>>.ready(null, <ForecastDayState>[
            ForecastDayState(
                night: DateTime(2026, 11, 2, 22),
                weather: const CurrentInput<ForecastWeather>.ready(null, ForecastWeather(cloudCover: 10)),
                moon: const CurrentInput<double>.ready(null, 0),
                rating: const CurrentInput<int>.ready(null, 5)),
          ])),
          launchResultProvider.overrideWith((Ref ref) async => const LaunchTimeout()),
        ],
        child: Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? child) {
            final GoRouter router = ref.watch(goRouterProvider);
            return MaterialApp.router(
              routerConfig: router,
            );
          },
        ),
      ),
    );

    // Wait for async providers to resolve through multiple pump cycles
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    // The startup sequence (the 1752 ms introduction and the f55 exit, 2160 ms
    // at the earliest) plays before Home, then Home fades in over 300 ms. 1200
    // ms have been pumped; the rest is the sum plus a margin.
    const Duration pumped = Duration(milliseconds: 1200);
    const Duration homeFade = Duration(milliseconds: 300);
    const Duration margin = Duration(milliseconds: 500);
    final Duration startupAndHome =
        AstrTime.f55 + AstrTime.f21 + AstrTime.f89 + AstrTime.f55 + AstrTime.f55 + homeFade + margin;
    for (Duration at = pumped; at < startupAndHome; at += margin) {
      await tester.pump(margin);
    }

    // Verify Home Screen is displayed by default
    expect(find.bySemanticsLabel('Home'), findsOneWidget);

    // The shell is built from the documented nav components.
    expect(find.byType(AstrNavBar), findsOneWidget);
    expect(find.byType(AstrTopBar), findsOneWidget);
    expect(find.bySemanticsLabel('Sky Map'), findsOneWidget);
    // Nav bar labels from ScaffoldWithNavBar
    expect(find.bySemanticsLabel('Objects'), findsOneWidget);
    expect(find.bySemanticsLabel('Forecast'), findsOneWidget);
    expect(find.bySemanticsLabel('Settings'), findsOneWidget);

    const MethodChannel orientation = MethodChannel('astr/sky_orientation');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      orientation,
      (MethodCall _) async => null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(orientation, null));
    final Finder sky = find.byWidgetPredicate((Widget widget) =>
        widget is CustomPaint && widget.painter is SkyMapPainter);
    await tester.runAsync(() async {
      await tester.tap(find.bySemanticsLabel('Sky Map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      for (int i = 0; i < 50 && sky.evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    expect(find.text('Sky Map'), findsOneWidget);
    expect(find.byType(AstrNavBar), findsNothing);
    expect(sky, findsOneWidget);
    final SkyMapPainter painter =
        tester.widget<CustomPaint>(sky).painter! as SkyMapPainter;
    final Size skySize = tester.getSize(sky);
    final Offset skyOrigin = tester.getTopLeft(sky);
    final Offset dark = List<Offset>.generate(
      12,
      (int i) => Offset(skySize.width * (i + 1) / 13, skySize.height / 2),
    ).firstWhere((Offset point) => painter.objectAt(point) == null);
    await tester.tapAt(skyOrigin + dark);
    await tester.pump();
    expect(find.text('Sky Map'), findsNothing);
    expect(find.bySemanticsLabel('Back to previous screen'), findsNothing);
    expect(find.bySemanticsLabel('Search sky map'), findsNothing);
    expect(sky, findsOneWidget);
    await tester.tapAt(skyOrigin + dark);
    await tester.pump();
    expect(find.text('Sky Map'), findsOneWidget);
    expect(find.bySemanticsLabel('Search sky map'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back to previous screen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Navigate to Catalog (label is "Objects" in nav bar)
    await tester.tap(find.bySemanticsLabel('Objects'));
    await tester.pump(const Duration(seconds: 1));

    // Verify Catalog Screen is displayed
    // The screen's title is Celestial Objects (owner-directed, Phase 18 UAT) and its field is labelled.
    expect(find.text('Search the catalogue'), findsWidgets);
    expect(find.text('Celestial Objects'), findsOneWidget);

    // Navigate to Forecast
    await tester.tap(find.bySemanticsLabel('Forecast').first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    // Verify Forecast Screen is displayed
    // The header shows 'Forecast' and '7-Day Outlook'
    expect(find.text('7-Day Outlook'), findsOneWidget);

    // Navigate to Settings (label is "Settings" in nav bar)
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pump(const Duration(seconds: 1));

    // Verify Profile Screen is displayed
    expect(find.text('Red Mode'), findsOneWidget);

    // Drain any remaining timers
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

class FakeAstrContextNotifier extends AstrContextNotifier {
  @override
  Future<AstrContext> build() async {
    return AstrContext(
      selectedDate: DateTime.now(),
      location: const GeoLocation(latitude: 0, longitude: 0, name: 'Tests'),
      origin: SelectionOrigin.currentFix,
    );
  }
}
