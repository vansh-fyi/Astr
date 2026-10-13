import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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
    final CelestialObject? object =
        ref.watch(objectDetailNotifierProvider(objectId)).object;
    final AsyncValue<Map<String, DateTime?>>? times =
        object == null ? null : ref.watch(riseSetProvider(object));
    final AstrDataState state = times == null || times.isLoading
        ? AstrDataState.loading
        : times.hasError
            ? AstrDataState.unavailable
            : AstrDataState.data;
    String? time(DateTime? instant) =>
        instant == null ? null : DateFormat.Hm().format(instant);
    final VisibilityGraphData? graph =
        ref.watch(visibilityGraphProvider(objectId)).graphData;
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
            Expanded(
                child:
                    AstrTimeCell(label: 'SUNRISE', time: time(graph?.sunRise))),
            Expanded(
                child:
                    AstrTimeCell(label: 'SUNSET', time: time(graph?.sunSet))),
            Expanded(
                child: AstrTimeCell(
                    label: 'MOONRISE', time: time(graph?.moonRise))),
            Expanded(
                child:
                    AstrTimeCell(label: 'MOONSET', time: time(graph?.moonSet))),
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
          AstrReadout(
              label: 'TIMEZONE', value: ref.watch(locationOffsetLabelProvider)),
        ]),
      ],
    );
  }
}
