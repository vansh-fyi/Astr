import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app/router/app_router.dart';
import 'core/design/astr_theme.dart';
import 'core/widgets/red_mode_overlay.dart';
import 'features/context/presentation/providers/astr_context_provider.dart';
import 'features/dashboard/data/repositories/cached_weather_repository.dart';
import 'features/dashboard/domain/repositories/i_weather_repository.dart';
import 'features/dashboard/presentation/providers/weather_provider.dart';
import 'features/profile/presentation/providers/settings_provider.dart';

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  Timer? _weatherTimer;
  DateTime? _pausedAt;
  bool _acquiringAtPause = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startWeatherTimer();
  }

  void _startWeatherTimer() {
    _weatherTimer?.cancel();
    _weatherTimer = Timer.periodic(CachedWeatherRepository.refreshInterval, (_) => _refreshWeather());
  }

  void _refreshWeather() {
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
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_pausedAt == null && ref.exists(astrContextProvider)) {
        _acquiringAtPause = ref.read(astrContextProvider.notifier).isAcquiring;
      }
      _pausedAt ??= DateTime.now();
      _weatherTimer?.cancel();
      if (ref.exists(astrContextProvider)) ref.read(astrContextProvider.notifier).setForeground(false);
    } else if (state == AppLifecycleState.resumed) {
      final DateTime? pausedAt = _pausedAt;
      _pausedAt = null;
      _startWeatherTimer();
      if (ref.exists(astrContextProvider)) {
        final AstrContextNotifier observer = ref.read(astrContextProvider.notifier)..setForeground(true);
        // Permission/picker interruptions do not reset an active selection.
        if (shouldReacquireOnResume(
          pausedFor: pausedAt == null ? null : DateTime.now().difference(pausedAt),
          acquiringAtPause: _acquiringAtPause,
          acquiringNow: observer.isAcquiring,
        )) {
          // Explicit intent is consumed by the GPS reminder policy.
          // ignore: avoid_redundant_argument_values
          unawaited(observer.refreshLocation(origin: LocationAttemptOrigin.automatic));
        }
      }
      _refreshWeather();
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
