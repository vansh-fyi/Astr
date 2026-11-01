import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../astronomy/presentation/providers/observing_ephemeris_provider.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/launch_result.dart';
import 'smart_launch_provider.dart';

part 'initialization_provider.g.dart';

/// The real startup work that can be named, with its S1 copy
/// (Copywriting Contract). A stage is shown only while that work runs.
enum StartupStage {
  /// Another real initialization step, such as a bootstrap retry.
  preparing('Preparing Astr'),

  /// The bundled JPL ephemeris kernel is loading.
  loadingSkyData('Loading sky data'),

  /// The shared observer is acquiring the current location.
  findingLocation('Finding your location');

  const StartupStage(this.label);
  final String label;
}

/// Optional startup work that failed. The app opens without it and the
/// affected sections explain their own limitation.
enum StartupLimitation { skyData }

/// S1 critical failure copy (Copywriting Contract).
const String kStartupFailureMessage = 'Astr couldn’t start. Try again.';

/// Startup progress from actual work, shared by the bootstrap host and the
/// startup route. Nothing timed and no animation changes it.
@immutable
class StartupState {
  const StartupState(
      {this.stage,
      this.usable = false,
      this.failed = false,
      this.limitations = const <StartupLimitation>{}});

  /// The one work item named while startup is busy; null names none.
  final StartupStage? stage;

  /// The app can be used: required work finished and the observer selection
  /// is terminal (resolved, or a manual/last-known choice is required).
  final bool usable;

  /// Initialization cannot continue. Only required bootstrap work can fail
  /// this way; the startup route offers Retry when the owner can recover.
  final bool failed;

  final Set<StartupLimitation> limitations;

  /// The message to show now: none once usable or failed.
  String? get status => failed || usable ? null : stage?.label;

  @override
  bool operator ==(Object other) =>
      other is StartupState &&
      other.stage == stage &&
      other.usable == usable &&
      other.failed == failed &&
      setEquals(other.limitations, limitations);

  @override
  int get hashCode =>
      Object.hash(stage, usable, failed, Object.hashAllUnordered(limitations));
}

/// Startup readiness after the bootstrap (D-12–D-15).
///
/// Starts once, when the router first listens, and never from an animation.
/// It begins loading the shared ephemeris kernel (deduplicated by the
/// ephemeris itself, so later astronomy work reuses it) and follows the
/// shared observer's acquisition. Startup is usable as soon as that
/// acquisition is terminal: a resolved place, or a failure that leaves the
/// shell's manual/last-known choice. Sky data, the zone warm-up and weather
/// may still be running; a sky data failure is a limitation, not a block. The
/// OS permission prompt adds no timeout here: only the acquisition's own
/// outcome ends it. Usable latches, so a later refresh cannot send the app
/// back to startup.
@Riverpod(keepAlive: true)
class InitializationNotifier extends _$InitializationNotifier {
  bool _skyDataRunning = false;
  bool _usable = false;
  bool _disposed = false;
  final Set<StartupLimitation> _limitations = <StartupLimitation>{};

  @override
  StartupState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    _skyDataRunning = true;
    unawaited(_loadSkyData(ref.read(observingEphemerisProvider)));
    ref
      ..listen<ObserverAcquisitionState>(observerAcquisitionProvider,
          (ObserverAcquisitionState? _, ObserverAcquisitionState next) {
        state = _from(next);
      })
      // Optional zone warm-up for the launch fix. Kept alive here, never
      // awaited, and never a reason to route anywhere.
      ..listen<AsyncValue<LaunchResult>>(launchResultProvider, (_, __) {});
    return _from(ref.read(observerAcquisitionProvider));
  }

  Future<void> _loadSkyData(IObservingEphemeris ephemeris) async {
    try {
      await Future<void>.sync(ephemeris.init);
    } catch (error) {
      // Astronomy sections report their own unavailability.
      debugPrint('[Startup] Sky data unavailable: $error');
      _limitations.add(StartupLimitation.skyData);
    }
    _skyDataRunning = false;
    if (_disposed) return;
    state = _from(ref.read(observerAcquisitionProvider));
  }

  StartupState _from(ObserverAcquisitionState acquisition) {
    _usable = _usable ||
        acquisition.phase == ObserverAcquisitionPhase.resolved ||
        acquisition.phase == ObserverAcquisitionPhase.fallbackChoiceRequired;
    final Set<StartupLimitation> limitations =
        Set<StartupLimitation>.unmodifiable(_limitations);
    if (_usable) return StartupState(usable: true, limitations: limitations);
    return StartupState(
      // Concurrent work names one truthful stage: the kernel first, because
      // it starts first and is usually shorter, then the location.
      stage: _skyDataRunning
          ? StartupStage.loadingSkyData
          : acquisition.phase == ObserverAcquisitionPhase.acquiring
              ? StartupStage.findingLocation
              : StartupStage.preparing,
      limitations: limitations,
    );
  }
}
