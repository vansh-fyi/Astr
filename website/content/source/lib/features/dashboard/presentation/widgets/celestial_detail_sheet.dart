import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ionicons/ionicons.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/domain/entities/visibility_graph_data.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../catalog/presentation/providers/visibility_graph_notifier.dart';
import '../../../catalog/presentation/widgets/visibility_graph_widget.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';

/// An object's sheet from Home's highlights: its visibility graph, the day's
/// sky events and its own transit and set, read in the observed place's time
/// zone, never the phone's. A pending sky is loading cells and a failed one
/// is unavailable; neither reads as "no event".

class CelestialDetailSheet extends ConsumerWidget {
  const CelestialDetailSheet(
      {super.key,
      required this.objectId,
      required this.title,
      required this.subtitle});
  final String objectId;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CelestialObject? object =
        ref.watch(objectDetailNotifierProvider(objectId)).object;
    final CurrentInput<ObjectEvents>? events =
        object == null ? null : ref.watch(objectEventsStateProvider(object));
    String? time(DateTime? instant) => instant == null || observer == null
        ? null
        : observerClock(observer.location, instant);
    // A pending event is loading; a failed or undetermined one is unavailable,
    // never a placeholder time.
    AstrDataState eventState(DateTime? instant) =>
        events == null || events.isLoading || observer == null
            ? AstrDataState.loading
            : events.hasError || instant == null
                ? AstrDataState.unavailable
                : AstrDataState.data;

    final CurrentInput<VisibilityGraphData> sky =
        ref.watch(visibilityGraphStateProvider(objectId));
    final VisibilityGraphData? graph = sky.value;
    AstrDataState skyState(DateTime? instant) =>
        observer == null || sky.isLoading
            ? AstrDataState.loading
            : graph == null || instant == null
                ? AstrDataState.unavailable
                : AstrDataState.data;
    AstrTimeCell cell(String label, DateTime? instant) => AstrTimeCell(
        label: label, state: skyState(instant), time: time(instant));
    final String? offset = ref.watch(locationOffsetLabelProvider);
    return AstrSheet(
      title: title,
      subtitle: subtitle,
      onClose: () => Navigator.pop(context),
      closeIcon: Ionicons.close,
      children: <Widget>[
        VisibilityGraphWidget(objectId: objectId),
        Column(spacing: AstrSpace.f8, children: <Widget>[
          const AstrSectionHeader('RISE AND SET'),
          Row(spacing: AstrSpace.f8, children: <Widget>[
            Expanded(child: cell('SUNRISE', graph?.sunRise)),
            Expanded(child: cell('SUNSET', graph?.sunSet)),
            Expanded(child: cell('MOONRISE', graph?.moonRise)),
            Expanded(child: cell('MOONSET', graph?.moonSet)),
          ]),
        ]),
        AstrReadoutGrid(children: <AstrReadout>[
          AstrReadout(
              label: 'TRANSIT',
              value: time(events?.value?.transit) ?? '--:--',
              state: eventState(events?.value?.transit),
              detail: eventState(events?.value?.transit) ==
                      AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          AstrReadout(
              label: 'SET',
              value: time(events?.value?.set) ?? '--:--',
              state: eventState(events?.value?.set),
              detail: eventState(events?.value?.set) ==
                      AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          // The place's offset; before the place resolves it is loading,
          // never the phone's offset.
          offset == null
              ? const AstrReadout(label: 'TIMEZONE', state: AstrDataState.loading)
              : AstrReadout(label: 'TIMEZONE', value: offset),
        ]),
      ],
    );
  }
}
