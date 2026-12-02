import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/object_detail_notifier.dart';
import '../providers/rise_set_provider.dart';
import '../widgets/visibility_graph_widget.dart';

/// An object's identity facts, then the rise and set that depend on the
/// current observer. Identity facts stay while the place or date changes; the
/// events are placeholders for the new selection in the same frame, and a
/// failure or an undetermined time reads as unavailable, never as "never rises".
class ObjectDetailScreen extends ConsumerWidget {
  const ObjectDetailScreen({super.key, required this.objectId});
  final String objectId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ObjectDetailState state =
        ref.watch(objectDetailNotifierProvider(objectId));
    final CelestialObject? object = state.object;
    Widget body;
    if (object != null) {
      body = _detail(context, ref, object);
    } else if (state.isLoading && state.envelope == null) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading object');
    } else {
      body = _lookupStatus(ref, state);
    }
    return AstrScreen(
        header: AstrScreenHeader(
            title: object?.name ?? '',
            onBack: () => context.pop(),
            backIcon: Ionicons.chevron_back),
        body: body);
  }

  /// What the lookup established when it produced no object. A seed miss is
  /// not a confirmed absence, and unreadable data or a transport failure is
  /// never "not found"; Retry is offered only where it can help.
  Widget _lookupStatus(WidgetRef ref, ObjectDetailState state) {
    void retry() => ref.read(objectDetailNotifierProvider(objectId).notifier).loadObject();
    switch (state.availability) {
      case Availability.missingCoverage:
        return const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Not in the bundled catalogue',
            detail:
                'The bundled catalogue is a small starter set. This object may exist; it is not listed here.');
      case Availability.confirmedAbsence:
        return const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Object not found',
            detail: 'The catalogue has no object with this id.');
      case Availability.corrupt:
        return AstrStatus(
            kind: AstrStatusKind.error,
            title: 'Object data unreadable',
            detail: 'The saved data for this object could not be read.',
            actionLabel: 'Retry',
            actionBusy: state.isLoading,
            onAction: retry);
      case Availability.available ||
            Availability.partial ||
            Availability.stale ||
            Availability.unavailable ||
            null:
        return AstrStatus(
            kind: AstrStatusKind.error,
            title: 'Object unavailable',
            detail: state.error,
            actionLabel: state.retryable ? 'Retry' : null,
            actionBusy: state.isLoading,
            onAction: state.retryable ? retry : null);
    }
  }

  Widget _detail(BuildContext context, WidgetRef ref, CelestialObject object) {
    final String fallback = _getDefaultIconForType(object.type);
    return SingleChildScrollView(
        padding: AstrScreen.scrollPadding(context),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f21,
            children: <Widget>[
              Center(
                  child: Image.asset(
                      object.iconPath.isEmpty ? fallback : object.iconPath,
                      width: AstrSpace.f144,
                      height: AstrSpace.f144,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Image.asset(fallback,
                          width: AstrSpace.f144, height: AstrSpace.f144))),
              Align(
                  alignment: Alignment.centerLeft,
                  child: AstrPill(object.type.singularName)),
              const AstrSectionHeader('Details'),
              AstrReadoutGrid(children: <Widget>[
                if (object.magnitude != null)
                  AstrReadout(
                      label: 'Magnitude',
                      value: object.magnitude!.toStringAsFixed(2)),
                AstrReadout(
                    label: 'Distance',
                    value: object.type == CelestialType.planet
                        ? 'Variable'
                        : 'N/A'),
              ]),
              _events(ref, object),
              VisibilityGraphWidget(objectId: objectId),
            ]));
  }

  /// Rise and set for the current observer, in the observed place's time zone.
  Widget _events(WidgetRef ref, CelestialObject object) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObjectEvents> events =
        ref.watch(objectEventsStateProvider(object));
    final String? offset = ref.watch(locationOffsetLabelProvider);
    // Retry is running: the same key reloads while its limitation stays.
    final bool retrying = events.hasError &&
        ref.watch(objectEventsResultProvider(object)).isLoading;
    AstrDataState stateOf(DateTime? t) => events.isLoading
        ? AstrDataState.loading
        : events.hasError || !events.hasValue || t == null
            ? AstrDataState.unavailable
            : AstrDataState.data;
    String? clock(DateTime? t) =>
        t == null || observer == null ? null : observerClock(observer.location, t);
    final DateTime? rise = events.value?.rise;
    final DateTime? set = events.value?.set;
    return Column(spacing: AstrSpace.f8, children: <Widget>[
      Row(spacing: AstrSpace.f8, children: <Widget>[
        Expanded(
            child: AstrTimeCell(
                label: 'RISES', time: clock(rise), state: stateOf(rise))),
        Expanded(
            child: AstrTimeCell(
                label: 'SETS', time: clock(set), state: stateOf(set))),
      ]),
      // Before the place resolves there is no honest offset to show.
      if (offset != null) AstrPill(offset, quiet: true),
      if (events.error is ObjectInputUnsupported)
        const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Rise and set not calculated',
            detail:
                'This catalogue entry has no sky position, so it cannot be placed in the sky.')
      else if (events.hasError)
        AstrStatus(
            kind: AstrStatusKind.error,
            title: 'Rise and set unavailable',
            detail: 'The times could not be calculated for this place and date.',
            actionLabel: 'Retry',
            actionBusy: retrying,
            onAction: () => ref.invalidate(objectEventsResultProvider(object)))
      else if (events.hasValue && !events.value!.hasAnyTime)
        const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Rise and set unknown',
            detail:
                'No times were determined, so Astr cannot tell whether this object rises or sets here on this date.'),
    ]);
  }

  String _getDefaultIconForType(CelestialType type) => switch (type) {
        CelestialType.planet ||
        CelestialType.satellite ||
        CelestialType.star ||
        CelestialType.constellation =>
          'assets/icons/stars/star.webp',
        CelestialType.galaxy => 'assets/icons/galaxy/andromeda.webp',
        CelestialType.nebula => 'assets/icons/nebula/orion_nebula.webp',
        CelestialType.cluster => 'assets/icons/cluster/pleidas.webp',
      };
}
