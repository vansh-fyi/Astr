import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'astr_context_provider.dart';

/// How a return to the foreground was classified.
enum ObserverReturnKind { brief, interrupted, acquisitionActive, genuine }

/// Single owner of foreground/background signals for the shared observer.
class ObserverLifecycleController {
  ObserverLifecycleController(
      {required DateTime Function() clock,
      required AstrContextNotifier? Function() observer})
      : _clock = clock,
        _observer = observer;

  final DateTime Function() _clock;
  final AstrContextNotifier? Function() _observer;
  DateTime? _awayAt;
  bool _acquiringAtPause = false;

  ObserverReturnKind? didChangeAppLifecycleState(AppLifecycleState state) {
    final AstrContextNotifier? observer = _observer();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_awayAt == null) _acquiringAtPause = observer?.isAcquiring ?? false;
      _awayAt ??= _clock();
      observer?.setForeground(false);
      return null;
    }
    if (state != AppLifecycleState.resumed) return null;
    final DateTime? awayAt = _awayAt;
    _awayAt = null;
    if (observer == null || awayAt == null) return null;
    observer.setForeground(true);
    if (shouldReacquireOnResume(
        pausedFor: _clock().difference(awayAt),
        acquiringAtPause: _acquiringAtPause,
        acquiringNow: observer.isAcquiring)) {
      unawaited(observer.resetToCurrentSelection());
      return ObserverReturnKind.genuine;
    }
    return ObserverReturnKind.brief;
  }
}

final Provider<ObserverLifecycleController> observerLifecycleProvider =
    Provider<ObserverLifecycleController>((Ref ref) =>
        ObserverLifecycleController(
            clock: () => ref.read(observerClockProvider)(),
            observer: () => ref.exists(astrContextProvider)
                ? ref.read(astrContextProvider.notifier)
                : null));
