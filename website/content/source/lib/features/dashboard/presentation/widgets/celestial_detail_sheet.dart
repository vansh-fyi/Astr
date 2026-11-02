import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ionicons/ionicons.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../catalog/domain/entities/celestial_object.dart';
import '../../../catalog/domain/entities/visibility_graph_data.dart';
import '../../../catalog/presentation/providers/object_detail_notifier.dart';
import '../../../catalog/presentation/providers/rise_set_provider.dart';
import '../../../catalog/presentation/providers/visibility_graph_notifier.dart';
import '../../../catalog/presentation/widgets/visibility_graph_widget.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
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
    final AsyncValue<Map<String, DateTime?>>? times =
        object == null ? null : ref.watch(riseSetProvider(object));
    final AstrDataState state = times == null || times.isLoading || observer == null
        ? AstrDataState.loading
        : times.hasError
            ? AstrDataState.unavailable
            : AstrDataState.data;
    String? time(DateTime? instant) {
      if (instant == null || observer == null) return null;
      final DateTime t = observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    final VisibilityGraphState sky = ref.watch(visibilityGraphProvider(objectId));
    final VisibilityGraphData? graph = sky.graphData;
    final AstrDataState skyState = observer == null || sky.isLoading
        ? AstrDataState.loading
        : graph == null
            ? AstrDataState.unavailable
            : AstrDataState.data;
    AstrTimeCell cell(String label, DateTime? instant) =>
        AstrTimeCell(label: label, state: skyState, time: time(instant));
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
              value: time(times?.valueOrNull?['transit']) ?? '--:--',
              state: state,
              detail: state == AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          AstrReadout(
              label: 'SET',
              value: time(times?.valueOrNull?['set']) ?? '--:--',
              state: state,
              detail: state == AstrDataState.unavailable
                  ? 'Times unavailable'
                  : null),
          // The place's offset; before the place resolves it is loading,
          // never the phone's offset.
          observer == null
              ? const AstrReadout(label: 'TIMEZONE', state: AstrDataState.loading)
              : AstrReadout(label: 'TIMEZONE', value: ref.watch(locationOffsetLabelProvider)),
        ]),
      ],
    );
  }
}
