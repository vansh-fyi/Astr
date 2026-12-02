import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/error/failure.dart';
import '../providers/astr_context_provider.dart';
import '../providers/observer_lifecycle_provider.dart';
import 'location_sheet.dart';

/// The place-recovery host (UAT G-10-7), mounted once in the navigation shell
/// beside `GpsRecoveryHost`.
///
/// When the shared acquisition reaches fallback choice required it opens the
/// shared `AstrDialog` through [showAstrDialogResult], in place of the inline
/// text that used to sit over Home. The title and body follow the failure
/// ([locationRecoveryTitle], [locationRecoveryDetail]), or ask for a place when
/// there is none. The actions are glass **Try again** above filled **Choose
/// location** (`stackActions`), and it is a required decision (`dismissible`
/// false): the barrier, Escape and back do nothing.
///
/// **Try again** makes an explicit current-location attempt; if it ends in
/// fallback choice again the dialog opens again. **Choose location** opens the
/// [LocationSheet] through [showObserverPickerSheet]; when the sheet closes
/// with the phase unchanged the dialog returns, and when a place was chosen it
/// does not. The host presents only while its own route is current, so a screen
/// or sheet above the shell defers it and closing that route brings it back,
/// and it shares the dialog queue with `GpsRecoveryHost`, so two never stack.
/// It holds no acquisition state of its own beyond "I am presenting".
class LocationRecoveryHost extends ConsumerStatefulWidget {
  const LocationRecoveryHost(
      {required this.child, this.branchAtRoot = true, super.key});
  final Widget child;
  final bool branchAtRoot;
  @override
  ConsumerState<LocationRecoveryHost> createState() =>
      _LocationRecoveryHostState();
}

class _LocationRecoveryHostState extends ConsumerState<LocationRecoveryHost> {
  final FocusNode _region =
      FocusNode(debugLabel: 'Place recovery', skipTraversal: true);
  ProviderSubscription<ObserverAcquisitionState>? _acquisition;
  bool _routeCurrent = true;
  bool _presenting = false;

  @override
  void initState() {
    super.initState();
    _acquisition = ref.listenManual<ObserverAcquisitionState>(
        observerAcquisitionProvider,
        (ObserverAcquisitionState? previous, ObserverAcquisitionState next) =>
            _consider(),
        fireImmediately: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool current = ModalRoute.isCurrentOf(context) ?? true;
    if (current == _routeCurrent) return;
    _routeCurrent = current;
    if (current) _consider();
  }

  bool get _needsPlace =>
      ref.read(observerAcquisitionProvider).phase ==
      ObserverAcquisitionPhase.fallbackChoiceRequired;

  @override
  void didUpdateWidget(LocationRecoveryHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.branchAtRoot && widget.branchAtRoot) _consider();
  }

  /// Starts presenting when a place is needed, the shell is in front and no
  /// presentation of this host is already running.
  void _consider() {
    if (!mounted ||
        _presenting ||
        !_routeCurrent ||
        !widget.branchAtRoot ||
        !_needsPlace) {
      return;
    }
    unawaited(_present());
  }

  Future<void> _nextFrame() async {
    // Never push a route in the middle of a frame; after a route closes, the
    // next frame is also when the current-route flag catches up.
    await SchedulerBinding.instance.endOfFrame;
  }

  Future<void> _present() async {
    _presenting = true;
    try {
      while (mounted) {
        if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
          await _nextFrame();
        }
        if (!mounted ||
            !_routeCurrent ||
            !widget.branchAtRoot ||
            !_needsPlace) {
          return;
        }
        final Failure? failure = ref.read(observerAcquisitionProvider).failure;
        final AstrDialogResult result = await showAstrDialogResult(
            context: context,
            title: failure == null
                ? 'Choose a location to see your sky.'
                : locationRecoveryTitle(failure),
            message: failure == null ? null : locationRecoveryDetail(failure),
            cancelLabel: 'Try again',
            confirmLabel: 'Choose location',
            stackActions: true,
            dismissible: false,
            fallbackFocus: _region);
        if (!mounted) return;
        switch (result) {
          case AstrDialogResult.secondary:
            await ref
                .read(astrContextProvider.notifier)
                .refreshLocation(origin: LocationAttemptOrigin.explicitCurrent);
          case AstrDialogResult.primary:
            await showObserverPickerSheet<void>(
                context: context,
                ref: ref,
                builder: (_) => const LocationSheet());
          case AstrDialogResult.dismissed:
            // A required decision has no dismissal; never loop on one.
            return;
        }
        if (!mounted) return;
        await _nextFrame();
      }
    } on Exception catch (error) {
      debugPrint('[LocationRecoveryHost] $error');
    } finally {
      _presenting = false;
    }
  }

  @override
  void dispose() {
    _acquisition?.close();
    _region.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _region, child: widget.child);
}
