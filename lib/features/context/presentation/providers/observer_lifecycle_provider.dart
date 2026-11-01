import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'astr_context_provider.dart';

/// Shortest time away that counts as a genuine return (D-01). Equality resets:
/// 4:59.999 keeps the manual selection, 5:00 resets it.
const Duration kResumeReacquireThreshold = Duration(minutes: 5);

/// An interruption Astr itself opened.
enum ObserverInterruptionKind { permissionPrompt, picker, system }

/// Proof that an interruption is open.
class ObserverInterruptionLease {
  ObserverInterruptionLease._(this.kind);
  final ObserverInterruptionKind kind;
  bool _active = true;
  bool get isActive => _active;
  void release() => _active = false;
}

/// How a return to the foreground was classified.
enum ObserverReturnKind {
  /// Away for less than [kResumeReacquireThreshold], or the clock moved back.
  brief,

  /// An interruption overlapped the time away; the selection is kept.
  interrupted,

  /// A location acquisition is still running; it is not restarted.
  acquisitionActive,

  /// A real return: shared place and time reset to current.
  genuine,
}

/// The single decision rule. Only a long, uninterrupted absence with no
/// acquisition in flight resets the shared selection.
ObserverReturnKind classifyObserverReturn({
  required Duration awayFor,
  required bool interrupted,
  required bool acquiringNow,
}) {
  if (awayFor < kResumeReacquireThreshold) return ObserverReturnKind.brief;
  if (interrupted) return ObserverReturnKind.interrupted;
  if (acquiringNow) return ObserverReturnKind.acquisitionActive;
  return ObserverReturnKind.genuine;
}

/// Single owner of foreground/background signals for the shared observer.
///
/// `MyApp` forwards every [AppLifecycleState]; nothing else classifies them.
/// `hidden` and `paused` both start the away interval, so their duplicates
/// count once from the first. `inactive` alone (OS alerts, the notification
/// shade) never starts one, and `resumed` without an away interval is not a
/// return. Durations come from [observerClockProvider], never wall-clock sleeps.
class ObserverLifecycleController {
  ObserverLifecycleController(
      {required DateTime Function() clock,
      required AstrContextNotifier? Function() observer})
      : _clock = clock,
        _observer = observer;

  final DateTime Function() _clock;
  final AstrContextNotifier? Function() _observer;
  DateTime? _awayAt;
  bool _disposed = false;

  /// Whether Astr is currently counted as away.
  bool get isAway => _awayAt != null;

  /// Returns the classification for a `resumed` that ends an away interval,
  /// otherwise null.
  ObserverReturnKind? didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return null;
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_awayAt != null) return null;
        _awayAt = _clock();
        _observer()?.setForeground(false);
        return null;
      case AppLifecycleState.resumed:
        final DateTime? awayAt = _awayAt;
        if (awayAt == null) return null;
        _awayAt = null;
        final AstrContextNotifier? observer = _observer();
        observer?.setForeground(true);
        final ObserverReturnKind kind = classifyObserverReturn(
            awayFor: _clock().difference(awayAt),
            interrupted: false,
            acquiringNow: observer?.isAcquiring ?? false);
        if (kind == ObserverReturnKind.genuine) {
          if (observer != null) unawaited(observer.resetToCurrentSelection());
        } else {
          // Current-time mode shows the clock at once; manual time is unchanged.
          observer?.advanceClock();
        }
        return kind;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        return null;
    }
  }

  bool get hasActiveInterruption => false;

  ObserverInterruptionLease beginInterruption(ObserverInterruptionKind kind) =>
      ObserverInterruptionLease._(kind);

  Future<T> holdInterruption<T>(
          ObserverInterruptionKind kind, Future<T> Function() body) =>
      body();

  void permissionPromptChanged({required bool active}) {}

  void dispose() {
    _disposed = true;
  }
}

final Provider<ObserverLifecycleController> observerLifecycleProvider =
    Provider<ObserverLifecycleController>((Ref ref) {
  final ObserverLifecycleController controller = ObserverLifecycleController(
      clock: () => ref.read(observerClockProvider)(),
      observer: () => ref.exists(astrContextProvider)
          ? ref.read(astrContextProvider.notifier)
          : null);
  ref.onDispose(controller.dispose);
  return controller;
});
