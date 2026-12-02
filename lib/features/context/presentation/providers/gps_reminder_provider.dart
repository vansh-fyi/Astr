import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_storage/get_storage.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/services/device_location_service.dart';
import '../../data/gps_reminder_store.dart';
import 'astr_context_provider.dart';
import 'observer_lifecycle_provider.dart';

/// Shortest wait before another GPS-off reminder after Understood or a
/// dismissal (D-05). Equality is eligible: 9:59.999 waits, 10:00 may prompt.
const Duration kGpsReminderInterval = Duration(minutes: 10);

/// How soon a reminder held back by an open prompt, picker or modal is checked
/// again while Astr is in the foreground.
const Duration kGpsReminderDeferRetry = Duration(seconds: 1);

/// Shows the shared GPS-off dialog for [GpsReminderController].
abstract interface class GpsReminderPresenter {
  /// False while another route, prompt or picker is above the host.
  bool get canPresent;

  /// Opens the dialog and returns the user's own outcome.
  Future<AstrDialogResult> present();
}

typedef GpsReminderTimerFactory = Timer Function(
    Duration duration, void Function() callback);

/// The GPS-off reminder policy (D-04 to D-06).
///
/// Only a [LocationServicesDisabledFailure] from the shared acquisition arms a
/// reminder; denial, timeout and unrelated outages never do. There is one
/// pending reminder and one due instant, never a queue. A reminder is shown
/// only in the foreground, with an attached [GpsReminderPresenter] that can
/// present and no open interruption, and only after a fresh check finds
/// location services still off. Understood and dismissal both move the due
/// instant [kGpsReminderInterval] ahead; dismissal changes no durable
/// preference. Ignore is durable ([GpsReminderStore]) and only
/// [explicitCurrentAttempt] clears it. Nothing runs in the background: leaving
/// cancels the timer and a stale check, and a return evaluates once.
class GpsReminderController {
  GpsReminderController({
    required GpsReminderStore store,
    required DateTime Function() clock,
    required Future<bool> Function() servicesEnabled,
    bool Function()? hasActiveInterruption,
    GpsReminderTimerFactory? timer,
  })  : _store = store,
        _clock = clock,
        _servicesEnabled = servicesEnabled,
        _hasActiveInterruption = hasActiveInterruption ?? (() => false),
        _timerFactory = timer ?? Timer.new {
    _ready = _load();
  }

  final GpsReminderStore _store;
  final DateTime Function() _clock;
  final Future<bool> Function() _servicesEnabled;
  final bool Function() _hasActiveInterruption;
  final GpsReminderTimerFactory _timerFactory;

  late final Future<void> _ready;
  GpsReminderSuppression _suppression = GpsReminderSuppression.none;
  bool _loaded = false;
  bool _commanded = false;
  bool _durable = true;
  Future<void> _writes = Future<void>.value();

  GpsReminderPresenter? _presenter;
  bool _foreground = true;
  bool _pending = false;
  DateTime? _dueAt;
  Timer? _timer;
  bool _disposed = false;

  /// Ownership of the one outstanding check or prompt. Leaving during a check,
  /// detaching the host or disposal advances it, so a stale result is dropped.
  int _token = 0;
  bool _checking = false;
  bool _presenting = false;

  /// Completes once the stored choice has been read (or failed to read).
  Future<void> get ready => _ready;

  /// Whether reminders are suppressed by an explicit Ignore.
  bool get isIgnored => _suppression.ignored;

  /// Whether a reminder is armed for the current disabled-services condition.
  bool get isPending => _pending;

  /// The earliest instant the armed reminder may show; null means now.
  DateTime? get dueAt => _dueAt;

  /// True when the last read or write failed: the in-memory choice holds for
  /// this session but is not certified to survive a restart.
  bool get persistenceLimited => !_durable;

  Future<void> _load() async {
    try {
      final GpsReminderSuppression? stored = await _store.read();
      // A choice made before the read finished wins over the stored one.
      if (!_commanded) _suppression = stored ?? GpsReminderSuppression.none;
      _loaded = true;
    } on Object {
      _durable = false;
    }
  }

  /// Registers the dialog host. Only one host presents at a time.
  void attach(GpsReminderPresenter presenter) {
    if (_disposed) return;
    _presenter = presenter;
    unawaited(_evaluate());
  }

  /// Removes [presenter]. Its outstanding check or dialog result is dropped.
  void detach(GpsReminderPresenter presenter) {
    if (!identical(_presenter, presenter)) return;
    _presenter = null;
    _invalidate();
  }

  /// Fed by the shared acquisition. Only disabled location services arm.
  void acquisitionChanged(ObserverAcquisitionState state) {
    if (_disposed) return;
    if (state.phase == ObserverAcquisitionPhase.fallbackChoiceRequired &&
        state.failure is LocationServicesDisabledFailure) {
      _pending = true;
      unawaited(_evaluate());
    }
  }

  /// Fed by the shared lifecycle owner: false while away, true on return.
  // ignore: avoid_positional_boolean_parameters
  void setForeground(bool foreground) {
    if (_disposed || foreground == _foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _cancelTimer();
      // A check that started before leaving cannot prompt after return; an
      // open dialog stays open and its answer still counts.
      if (_checking) _invalidate();
      return;
    }
    unawaited(_evaluate());
  }

  /// The host's ability to present changed, for example a modal closed.
  void presenterChanged() => unawaited(_evaluate());

  /// The only command that clears Ignore: the user explicitly asked for their
  /// current location (D-06). Automatic acquisition and resets never call it.
  void explicitCurrentAttempt() {
    if (_disposed) return;
    _commanded = true;
    // Before the stored value is known, write the clear regardless.
    if (_loaded && !_suppression.ignored) return;
    _suppression =
        GpsReminderSuppression(ignored: false, changedAt: _clock().toUtc());
    _persist(_suppression);
  }

  void _ignore() {
    _commanded = true;
    _suppression =
        GpsReminderSuppression(ignored: true, changedAt: _clock().toUtc());
    _pending = false;
    _dueAt = null;
    _cancelTimer();
    _persist(_suppression);
  }

  /// Keeps the choice in memory even when the write fails, and reports the
  /// limitation instead of claiming restart durability.
  void _persist(GpsReminderSuppression value) {
    _writes = _writes.then((_) async {
      try {
        await _store.write(value);
        _durable = true;
      } on Object {
        _durable = false;
      }
    });
  }

  bool get _canPresentNow =>
      (_presenter?.canPresent ?? false) && !_hasActiveInterruption();

  bool get _idle => !_checking && !_presenting;

  Future<void> _evaluate() async {
    if (_disposed || !_foreground || !_pending || !_idle) return;
    await _ready;
    if (_disposed || !_foreground || !_pending || !_idle) return;
    if (_suppression.ignored) return;
    final DateTime now = _clock();
    final DateTime? due = _dueAt;
    if (due != null && now.isBefore(due)) {
      _schedule(due.difference(now));
      return;
    }
    if (!_canPresentNow) {
      if (_presenter != null) _schedule(kGpsReminderDeferRetry);
      return;
    }
    _cancelTimer();
    final int token = ++_token;
    _checking = true;
    bool enabled;
    try {
      enabled = await _servicesEnabled();
    } on Object {
      // Unconfirmed: never show GPS-off advice on a guess; look again later.
      if (token != _token || _disposed) return;
      _checking = false;
      _dueAt = _clock().add(kGpsReminderInterval);
      _schedule(kGpsReminderInterval);
      return;
    }
    if (token != _token || _disposed) return;
    _checking = false;
    if (enabled) {
      _pending = false;
      _dueAt = null;
      return;
    }
    if (!_foreground || _suppression.ignored) return;
    final GpsReminderPresenter? presenter = _presenter;
    if (presenter == null || !_canPresentNow) {
      if (presenter != null) _schedule(kGpsReminderDeferRetry);
      return;
    }
    _presenting = true;
    AstrDialogResult result;
    try {
      result = await presenter.present();
    } on Object {
      // A failed presentation leaves the choice unchanged and backs off.
      result = AstrDialogResult.dismissed;
    }
    if (token != _token || _disposed) return;
    _presenting = false;
    switch (result) {
      case AstrDialogResult.secondary:
        _ignore();
      case AstrDialogResult.primary:
      case AstrDialogResult.dismissed:
        _dueAt = _clock().add(kGpsReminderInterval);
        if (_foreground) _schedule(kGpsReminderInterval);
    }
  }

  void _invalidate() {
    _token++;
    _checking = false;
    _presenting = false;
    _cancelTimer();
  }

  void _schedule(Duration delay) {
    _cancelTimer();
    if (_disposed || !_foreground) return;
    _timer = _timerFactory(delay, () {
      _timer = null;
      unawaited(_evaluate());
    });
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    _presenter = null;
    _invalidate();
  }
}

/// Durable Ignore storage; tests and previews override it.
final Provider<GpsReminderStore> gpsReminderStoreProvider =
    Provider<GpsReminderStore>((Ref ref) => StoredGpsReminder(GetStorage()));

/// The fresh service-state check made immediately before each reminder.
final Provider<Future<bool> Function()> locationServicesEnabledProvider =
    Provider<Future<bool> Function()>((Ref ref) =>
        const GeolocatorLocationPlatform().isLocationServiceEnabled);

/// The single GPS-off reminder policy for the app. `MyApp` keeps it alive and
/// feeds it foreground changes from the shared lifecycle owner; the shell's
/// `GpsRecoveryHost` feeds it acquisition changes and presents the dialog.
final Provider<GpsReminderController> gpsReminderProvider =
    Provider<GpsReminderController>((Ref ref) {
  final GpsReminderController controller = GpsReminderController(
      store: ref.read(gpsReminderStoreProvider),
      clock: () => ref.read(observerClockProvider)(),
      servicesEnabled: () => ref.read(locationServicesEnabledProvider)(),
      hasActiveInterruption: () =>
          ref.read(observerLifecycleProvider).hasActiveInterruption);
  ref.onDispose(controller.dispose);
  return controller;
});
