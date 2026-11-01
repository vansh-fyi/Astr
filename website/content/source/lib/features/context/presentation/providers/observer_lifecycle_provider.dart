import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_feedback.dart';
import 'astr_context_provider.dart';

/// Shortest time away that counts as a genuine return (D-01). Equality resets:
/// 4:59.999 keeps the manual selection, 5:00 resets it.
const Duration kResumeReacquireThreshold = Duration(minutes: 5);

/// An interruption Astr itself opened. While one is open, or if one overlapped
/// the time away, leaving and returning is never a genuine return (D-01).
enum ObserverInterruptionKind {
  /// The OS location permission prompt.
  permissionPrompt,

  /// An in-app place or date picker.
  picker,

  /// Another brief system surface an Astr flow opens and closes itself.
  system,
}

/// Proof that an interruption is open. Release it exactly once, in `finally`;
/// releasing again is harmless, so cancellation, errors and disposal can all
/// release without coordinating.
class ObserverInterruptionLease {
  ObserverInterruptionLease._(this.kind, this._onRelease);

  final ObserverInterruptionKind kind;
  void Function(ObserverInterruptionLease)? _onRelease;

  bool get isActive => _onRelease != null;

  void release() {
    final void Function(ObserverInterruptionLease)? onRelease = _onRelease;
    _onRelease = null;
    onRelease?.call(this);
  }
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
///
/// Permission prompts and pickers hold [ObserverInterruptionLease]s. An away
/// interval is interrupted if a lease was open when it began, opened during
/// it, or is still open at the return, so a prompt whose answer arrives just
/// before `resumed` still counts. Leases nest; the exemption ends with the last.
class ObserverLifecycleController {
  ObserverLifecycleController(
      {required DateTime Function() clock,
      required AstrContextNotifier? Function() observer})
      : _clock = clock,
        _observer = observer;

  final DateTime Function() _clock;
  final AstrContextNotifier? Function() _observer;
  final Set<ObserverInterruptionLease> _leases = <ObserverInterruptionLease>{};
  final List<ObserverInterruptionLease> _prompts =
      <ObserverInterruptionLease>[];
  DateTime? _awayAt;
  bool _awayInterrupted = false;
  bool _disposed = false;

  /// Whether Astr is currently counted as away.
  bool get isAway => _awayAt != null;

  /// Whether a permission prompt or picker is open now. Later reminder flows
  /// defer to this rather than interrupting the open interaction.
  bool get hasActiveInterruption => _leases.isNotEmpty;

  /// Returns the classification for a `resumed` that ends an away interval,
  /// otherwise null.
  ObserverReturnKind? didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return null;
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_awayAt != null) return null;
        _awayAt = _clock();
        _awayInterrupted = _leases.isNotEmpty;
        _observer()?.setForeground(false);
        return null;
      case AppLifecycleState.resumed:
        final DateTime? awayAt = _awayAt;
        if (awayAt == null) return null;
        _awayAt = null;
        final bool interrupted = _awayInterrupted || _leases.isNotEmpty;
        _awayInterrupted = false;
        final AstrContextNotifier? observer = _observer();
        observer?.setForeground(true);
        final ObserverReturnKind kind = classifyObserverReturn(
            awayFor: _clock().difference(awayAt),
            interrupted: interrupted,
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

  /// Opens an interruption. Prefer [holdInterruption], which releases for you.
  ObserverInterruptionLease beginInterruption(ObserverInterruptionKind kind) {
    final ObserverInterruptionLease lease =
        ObserverInterruptionLease._(kind, _leases.remove);
    if (_disposed) {
      lease.release();
      return lease;
    }
    _leases.add(lease);
    if (_awayAt != null) _awayInterrupted = true;
    return lease;
  }

  /// Runs [body] inside an interruption released in `finally`, whether it
  /// completes, is cancelled with a null result or throws.
  Future<T> holdInterruption<T>(
      ObserverInterruptionKind kind, Future<T> Function() body) async {
    final ObserverInterruptionLease lease = beginInterruption(kind);
    try {
      return await body();
    } finally {
      lease.release();
    }
  }

  /// The `DeviceLocationService.onPermissionPromptChanged` hook. It brackets
  /// the real OS prompt in `finally`; an unbalanced close is ignored.
  void permissionPromptChanged({required bool active}) {
    if (active) {
      _prompts
          .add(beginInterruption(ObserverInterruptionKind.permissionPrompt));
    } else if (_prompts.isNotEmpty) {
      _prompts.removeLast().release();
    }
  }

  void dispose() {
    _disposed = true;
    _prompts.clear();
    for (final ObserverInterruptionLease lease
        in List<ObserverInterruptionLease>.of(_leases)) {
      lease.release();
    }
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

/// Shows an in-app place or date picker as an interruption: a long switch
/// away while it is open never resets the shared selection, and closing it is
/// not a current-location attempt. The lease is released when the sheet's
/// future completes and, should the route be torn down without completing,
/// when its content is disposed.
Future<T?> showObserverPickerSheet<T>(
    {required BuildContext context,
    required WidgetRef ref,
    required WidgetBuilder builder}) async {
  final ObserverInterruptionLease lease = ref
      .read(observerLifecycleProvider)
      .beginInterruption(ObserverInterruptionKind.picker);
  try {
    return await showAstrSheet<T>(
        context: context,
        builder: (BuildContext sheetContext) =>
            _InterruptionScope(lease: lease, child: builder(sheetContext)));
  } finally {
    lease.release();
  }
}

/// Releases its lease on disposal, so a torn-down route cannot leak one.
class _InterruptionScope extends StatefulWidget {
  const _InterruptionScope({required this.lease, required this.child});
  final ObserverInterruptionLease lease;
  final Widget child;
  @override
  State<_InterruptionScope> createState() => _InterruptionScopeState();
}

class _InterruptionScopeState extends State<_InterruptionScope> {
  @override
  void dispose() {
    widget.lease.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
