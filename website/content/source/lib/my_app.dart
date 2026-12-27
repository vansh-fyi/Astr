import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app/router/app_router.dart';
import 'core/design/astr_theme.dart';
import 'core/widgets/red_mode_overlay.dart';
import 'features/catalog/data/repositories/orbit_solution_repository.dart' show OrbitProviderClients;
import 'features/catalog/presentation/providers/catalogue_observing_provider.dart';
import 'features/context/presentation/providers/gps_reminder_provider.dart';
import 'features/context/presentation/providers/observer_lifecycle_provider.dart';
import 'features/dashboard/data/repositories/cached_weather_repository.dart';
import 'features/dashboard/domain/repositories/i_weather_repository.dart';
import 'features/dashboard/presentation/providers/air_quality_provider.dart';
import 'features/dashboard/presentation/providers/input_recovery_provider.dart';
import 'features/dashboard/presentation/providers/space_weather_provider.dart';
import 'features/dashboard/presentation/providers/weather_provider.dart';
import 'features/profile/presentation/providers/settings_provider.dart';
import 'features/splash/presentation/providers/startup_intro_provider.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  Timer? _weatherTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The GPS-off reminder policy lives as long as the app, so an explicit
    // current-location attempt can always clear a durable Ignore.
    ref.read(gpsReminderProvider);
    // Quiet foreground recovery of weather and zone inputs that failed by
    // transport (docs/runtime-contracts.md, "Reconnect recovery").
    ref.read(inputRecoveryProvider);
    if (!kIsWeb) {
      ref.listenManual<bool>(startupIntroProvider, (bool? previous, bool ready) {
        if (ready) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_warmSatelliteCache());
          });
        }
      }, fireImmediately: true);
    }
    _startWeatherTimer();
  }

  Future<void> _warmSatelliteCache() async {
    try {
      final OrbitProviderClients clients = await ref.read(orbitProviderClientsProvider.future);
      if (mounted) await clients.celestrak.latestActiveGroup();
    } on Object catch (error) {
      debugPrint('Satellite cache warm-up failed: $error');
    }
  }

  void _startWeatherTimer() {
    _weatherTimer?.cancel();
    _weatherTimer = Timer.periodic(CachedWeatherRepository.refreshInterval, (_) => _refreshWeather());
  }

  void _refreshWeather() {
    // Air quality keeps its own 3 hour due gate, so this call is free inside the interval.
    if (ref.exists(airQualityRepositoryProvider)) unawaited(ref.read(airQualityRepositoryProvider).refreshEligible());
    // The solar flux keeps its own 24 hour due gate, so this call is free inside the interval.
    if (ref.exists(spaceWeatherRepositoryProvider)) unawaited(ref.read(spaceWeatherRepositoryProvider).refreshDue());
    // The planetary Kp forecast keeps its own 60 minute due gate. It is requested only where the aurora row exists
    // (D-40): the eligibility is read first, and for any other place no Kp request is made by this path.
    if (ref.exists(spaceWeatherRepositoryProvider) && ref.read(auroraEligibleProvider)) {
      unawaited(ref.read(spaceWeatherRepositoryProvider).refreshKpDue());
    }
    if (!ref.exists(weatherRepositoryProvider)) return;
    final IWeatherRepository repository = ref.read(weatherRepositoryProvider);
    if (repository is CachedWeatherRepository) unawaited(repository.refreshEligible());
  }

  @override
  void dispose() {
    _weatherTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // One owner classifies returns: only a genuine one resets place and time.
    final ObserverLifecycleController lifecycle =
        ref.read(observerLifecycleProvider)..didChangeAppLifecycleState(state);
    // The same owner's away interval gates the GPS-off reminder: no second
    // observer, no reset, and nothing runs while Astr is away.
    ref.read(gpsReminderProvider).setForeground(!lifecycle.isAway);
    ref.read(inputRecoveryProvider).setForeground(!lifecycle.isAway);
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _weatherTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      _startWeatherTimer();
      // Recheck wall-clock deadlines even when the selected observer hour is fixed.
      if (ref.exists(solarFluxInputProvider)) ref.invalidate(solarFluxInputProvider);
      if (ref.exists(auroraInputResultProvider)) ref.invalidate(auroraInputResultProvider);
      if (ref.exists(auroraInputStateProvider)) ref.invalidate(auroraInputStateProvider);
      _refreshWeather();
      // A resume tries a transport-failed input once at once.
      ref.read(inputRecoveryProvider).attemptNow();
    }
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(goRouterProvider);
    final bool redMode = ref.watch(settingsNotifierProvider);

    return MaterialApp.router(
      routerConfig: router,
      title: 'Astr',
      theme: AstrTheme.dark,
      darkTheme: AstrTheme.dark,
      themeMode: ThemeMode.dark,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      builder: (BuildContext context, Widget? child) {
        return RedModeOverlay(
          enabled: redMode,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

Future<void> setPreferredOrientations() {
  return SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
  ]);
}
