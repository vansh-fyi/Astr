import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/object_detail_notifier.dart';
import '../providers/rise_set_provider.dart';
import '../widgets/visibility_graph_widget.dart';

class ObjectDetailScreen extends ConsumerWidget {
  const ObjectDetailScreen({super.key, required this.objectId});
  final String objectId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ObjectDetailState state =
        ref.watch(objectDetailNotifierProvider(objectId));
    final CelestialObject? object = state.object;
    Widget body;
    if (state.isLoading) {
      body = const AstrStatus(
          kind: AstrStatusKind.loading, title: 'Loading object');
    } else if (state.error != null) {
      body = AstrStatus(
          kind: AstrStatusKind.error,
          title: 'Object unavailable',
          detail: state.error);
    } else if (object == null) {
      body = const AstrStatus(
          kind: AstrStatusKind.unavailable, title: 'Object not found');
    } else {
      final Map<String, DateTime?>? times =
          ref.watch(riseSetProvider(object)).valueOrNull;
      String? time(DateTime? t) => t == null ? null : DateFormat.Hm().format(t);
      final String fallback = _getDefaultIconForType(object.type);
      body = SingleChildScrollView(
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
                    child: AstrPill(object.type.displayName
                        .substring(0, object.type.displayName.length - 1))),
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
                Column(spacing: AstrSpace.f8, children: <Widget>[
                  Row(spacing: AstrSpace.f8, children: <Widget>[
                    Expanded(
                        child: AstrTimeCell(
                            label: 'RISES', time: time(times?['rise']))),
                    Expanded(
                        child: AstrTimeCell(
                            label: 'SETS', time: time(times?['set'])))
                  ]),
                  AstrPill(ref.watch(locationOffsetLabelProvider), quiet: true)
                ]),
                VisibilityGraphWidget(objectId: objectId),
              ]));
    }
    return AstrScreen(
        header: AstrScreenHeader(
            title: object?.name ?? '',
            onBack: () => context.pop(),
            backIcon: Ionicons.chevron_back),
        body: body);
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
