import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../data/repositories/cached_weather_repository.dart';
import '../../domain/entities/weather_forecast.dart';
import '../../domain/repositories/i_weather_repository.dart';
import 'visibility_provider.dart';
import 'weather_provider.dart';

/// Creates the one-shot timer the controller waits on; tests replace it.
typedef RecoveryTimerFactory = Timer Function(Duration delay, void Function() callback);

/// Retries the selected place's weather and zone quietly after a transport
/// failure, so the app recovers when the connection returns without the user
/// acting (docs/runtime-contracts.md, "Updates and recovery", Reconnect
/// recovery).
///
/// While the app is in the foreground and the selected place has a weather or
/// zone input that failed by transport (reason offline or timeout), it tries
/// again at the slots of [CachedWeatherRepository.transportRetrySeconds]: 3, 5,
/// 8, 13 then 21 seconds, repeating at 21. The cadence is a proposal for owner
/// review. Provider-side failures (rate limiting, server errors, malformed
/// answers) are never retried here and keep their minute backoff.
///
/// Each attempt uses the cache repository's refresh and the zone Retry that
/// already exist, so it shows no loading state, badge or toast; the repository's
/// change stream lets the weather providers recompute. It stops when the input
/// recovers, the place changes or the app leaves the foreground, owns one timer
/// and never runs two attempts at once. An app resume calls [attemptNow].
class InputRecoveryController {
  InputRecoveryController({
    required Future<void> Function() refreshWeather,
    required Future<void> Function() retryZone,
    RecoveryTimerFactory? timer,
  })  : _refreshWeather = refreshWeather,
        _retryZone = retryZone,
        _timerFactory = timer ?? Timer.new;

  final Future<void> Function() _refreshWeather;
  final Future<void> Function() _retryZone;
  final RecoveryTimerFactory _timerFactory;

  Object? _place;
  bool _weatherFailed = false;
  bool _zoneFailed = false;
  bool _foreground = true;
  bool _attempting = false;
  bool _disposed = false;
  int _step = 0;
  Timer? _timer;

  bool get _anyFailed => _weatherFailed || _zoneFailed;

  /// Reports what failed by transport for [place], the selected place's
  /// identity. A different place restarts the schedule; no failure cancels it.
  void update({required Object? place, bool weatherFailed = false, bool zoneFailed = false}) {
    if (_disposed) return;
    if (place != _place) {
      _place = place;
      _step = 0;
      _cancelTimer();
    }
    _weatherFailed = weatherFailed;
    _zoneFailed = zoneFailed;
    if (!_anyFailed) _step = 0;
    _schedule();
  }

  /// Fed by the shared lifecycle owner: false while away, true on return.
  // ignore: avoid_positional_boolean_parameters
  void setForeground(bool foreground) {
    if (_disposed || foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _cancelTimer();
      _step = 0;
      return;
    }
    _schedule();
  }

  /// Tries once at once, as an app resume does, then continues from the first
  /// slot. Does nothing in the background, with nothing failed, or while an
  /// attempt is already running.
  void attemptNow() {
    if (_disposed || !_foreground || !_anyFailed || _attempting) return;
    _cancelTimer();
    _step = 0;
    // The resume attempt is not a slot: the schedule continues from the first.
    unawaited(_attempt(advance: false));
  }

  void dispose() {
    _disposed = true;
    _cancelTimer();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _schedule() {
    if (_disposed || _attempting) return;
    if (!_foreground || !_anyFailed) {
      _cancelTimer();
      return;
    }
    if (_timer != null) return;
    const List<int> slots = CachedWeatherRepository.transportRetrySeconds;
    final int seconds = slots[_step.clamp(0, slots.length - 1)];
    _timer = _timerFactory(Duration(seconds: seconds), () {
      _timer = null;
      if (_disposed || !_foreground || !_anyFailed || _attempting) return;
      unawaited(_attempt());
    });
  }

  Future<void> _attempt({bool advance = true}) async {
    _attempting = true;
    if (advance) _step++;
    try {
      await Future.wait(<Future<void>>[
        if (_weatherFailed) _guarded(_refreshWeather),
        if (_zoneFailed) _guarded(_retryZone),
      ]);
    } finally {
      _attempting = false;
    }
    // The inputs reported their new state while this ran; arm the next slot
    // from it, or stop when they recovered.
    _schedule();
  }

  static Future<void> _guarded(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      // A failed attempt is retried at the next slot; it is never surfaced.
      debugPrint('[InputRecoveryController] attempt failed: $error');
    }
  }
}

/// The timer factory the controller uses; tests override it.
final Provider<RecoveryTimerFactory> inputRecoveryTimerProvider =
    Provider<RecoveryTimerFactory>((Ref ref) => Timer.new);

/// The single quiet-recovery policy for the app. `MyApp` keeps it alive and
/// feeds it foreground changes from the shared lifecycle owner.
final Provider<InputRecoveryController> inputRecoveryProvider =
    Provider<InputRecoveryController>((Ref ref) {
  final InputRecoveryController controller = InputRecoveryController(
    refreshWeather: () async {
      final GeoLocation? place = ref.read(astrContextProvider).valueOrNull?.location;
      final IWeatherRepository repository = ref.read(weatherRepositoryProvider);
      // Never WeatherNotifier.refresh: it sets a loading state.
      if (place != null && repository is CachedWeatherRepository) await repository.refreshLocation(place);
    },
    retryZone: () => ref.read(visibilityProvider.notifier).retry(),
    timer: ref.read(inputRecoveryTimerProvider),
  );
  ref.onDispose(controller.dispose);

  void evaluate() {
    final GeoLocation? place = ref.read(astrContextProvider).valueOrNull?.location;
    if (place == null) {
      controller.update(place: null);
      return;
    }
    // A reload keeps the previous value, which may belong to another place, so
    // only a settled forecast counts as failed.
    final AsyncValue<DataEnvelope<WeatherForecast>> forecast = ref.read(weatherForecastProvider);
    final DataEnvelope<WeatherForecast>? envelope = forecast.isLoading ? null : forecast.valueOrNull;
    final bool weatherFailed = envelope != null &&
        (envelope.payload?.hours.isEmpty ?? true) &&
        CachedWeatherRepository.isTransportFailure(envelope.reason);
    final VisibilityState zone = ref.read(visibilityProvider);
    final bool zoneFailed = !zone.isLoading &&
        VisibilityState.samePlace(zone.location, place) &&
        CachedWeatherRepository.isTransportFailure(zone.reason);
    controller.update(
      place: CachedWeatherRepository.locationKey(place),
      weatherFailed: weatherFailed,
      zoneFailed: zoneFailed,
    );
  }

  ref.listen<AsyncValue<AstrContext>>(astrContextProvider, (Object? previous, Object? next) => evaluate());
  ref.listen<AsyncValue<DataEnvelope<WeatherForecast>>>(weatherForecastProvider, (Object? previous, Object? next) => evaluate());
  ref.listen<VisibilityState>(visibilityProvider, (Object? previous, Object? next) => evaluate());
  evaluate();
  return controller;
});
