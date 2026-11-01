import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:get_storage/get_storage.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/services/device_location_service.dart';
import '../../data/gps_reminder_store.dart';
import 'astr_context_provider.dart';
import 'observer_lifecycle_provider.dart';

/// Shortest wait before another GPS-off reminder after Understood or dismissal.
const Duration kGpsReminderInterval = Duration(minutes: 10);

/// How soon a reminder held back by an open interruption is checked again.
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

/// RED seam: the public shape only. It prompts on every failure and keeps
/// nothing.
class GpsReminderController {
  GpsReminderController({
    required GpsReminderStore store,
    required DateTime Function() clock,
    required Future<bool> Function() servicesEnabled,
    bool Function()? hasActiveInterruption,
    GpsReminderTimerFactory? timer,
  });

  GpsReminderPresenter? _presenter;
  bool _ignored = false;

  bool get isIgnored => _ignored;
  bool get isPending => false;
  DateTime? get dueAt => null;
  bool get persistenceLimited => false;
  Future<void> get ready => Future<void>.value();

  void attach(GpsReminderPresenter presenter) => _presenter = presenter;
  void detach(GpsReminderPresenter presenter) {
    if (identical(_presenter, presenter)) _presenter = null;
  }

  void acquisitionChanged(ObserverAcquisitionState state) {
    if (state.failure != null) unawaited(_present());
  }

  Future<void> _present() async {
    final AstrDialogResult? result = await _presenter?.present();
    if (result == AstrDialogResult.secondary) _ignored = true;
  }

  void setForeground(bool value) {}
  void presenterChanged() {}
  void explicitCurrentAttempt() {}
  void dispose() {}
}

final Provider<GpsReminderStore> gpsReminderStoreProvider =
    Provider<GpsReminderStore>((Ref ref) => StoredGpsReminder(GetStorage()));

final Provider<Future<bool> Function()> locationServicesEnabledProvider =
    Provider<Future<bool> Function()>((Ref ref) =>
        const GeolocatorLocationPlatform().isLocationServiceEnabled);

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
