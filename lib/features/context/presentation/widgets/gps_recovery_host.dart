import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/error/failure.dart';
import '../providers/astr_context_provider.dart';
import '../providers/gps_reminder_provider.dart';
import 'location_sheet.dart';

/// The single GPS-off recovery host (S2), mounted once in the navigation shell.
///
/// It feeds the shared acquisition to [GpsReminderController] and presents the
/// shared [AstrDialog] through [showAstrDialogResult] when the controller asks:
/// title and body are the location sheet's disabled-services copy, actions are
/// glass **Ignore** (secondary) then filled **Understood** (primary), and a
/// dismissal stays a distinct outcome. It can present only while its own route
/// is current, so a sheet, dialog or screen above the shell defers the
/// reminder, and closing it triggers the recheck. Focus returns to the control
/// that had it; an automatic reminder returns it to this recovery region.
class GpsRecoveryHost extends ConsumerStatefulWidget {
  const GpsRecoveryHost(
      {required this.child, this.branchAtRoot = true, super.key});
  final Widget child;
  final bool branchAtRoot;
  @override
  ConsumerState<GpsRecoveryHost> createState() => _GpsRecoveryHostState();
}

class _GpsRecoveryHostState extends ConsumerState<GpsRecoveryHost>
    implements GpsReminderPresenter {
  final FocusNode _region =
      FocusNode(debugLabel: 'Location recovery', skipTraversal: true);
  late final GpsReminderController _controller;
  ProviderSubscription<ObserverAcquisitionState>? _acquisition;
  bool _routeCurrent = true;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(gpsReminderProvider);
    _controller.attach(this);
    _acquisition = ref.listenManual<ObserverAcquisitionState>(
        observerAcquisitionProvider,
        (ObserverAcquisitionState? previous, ObserverAcquisitionState next) =>
            _controller.acquisitionChanged(next),
        fireImmediately: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool current = ModalRoute.isCurrentOf(context) ?? true;
    if (current == _routeCurrent) return;
    _routeCurrent = current;
    if (current) _controller.presenterChanged();
  }

  @override
  void didUpdateWidget(GpsRecoveryHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.branchAtRoot && widget.branchAtRoot) {
      _controller.presenterChanged();
    }
  }

  @override
  bool get canPresent => mounted && _routeCurrent && widget.branchAtRoot;

  @override
  Future<AstrDialogResult> present() async {
    // Never push a route in the middle of a frame.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      await SchedulerBinding.instance.endOfFrame;
    }
    if (!mounted) return AstrDialogResult.dismissed;
    // An automatic reminder has no triggering control: only a route's focus
    // scope (or nothing) holds focus, so focus returns to this region instead.
    final FocusNode? before = FocusManager.instance.primaryFocus;
    final bool automatic = before == null || before is FocusScopeNode;
    const Failure off = LocationServicesDisabledFailure();
    final AstrDialogResult result = await showAstrDialogResult(
        context: context,
        title: locationRecoveryTitle(off),
        message: locationRecoveryDetail(off),
        cancelLabel: 'Ignore',
        confirmLabel: 'Understood',
        fallbackFocus: _region);
    if (automatic && mounted) {
      // Runs after the shared helper's own restore in the same frame.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _region.canRequestFocus) _region.requestFocus();
      });
    }
    return result;
  }

  @override
  void dispose() {
    _acquisition?.close();
    _controller.detach(this);
    _region.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _region, child: widget.child);
}
