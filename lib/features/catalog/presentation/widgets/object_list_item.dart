import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/rise_set_provider.dart';

class ObjectListItem extends ConsumerWidget {
  const ObjectListItem({super.key, required this.object, required this.onTap});
  final CelestialObject object;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObjectEvents> events = ref.watch(objectEventsStateProvider(object));
    final String? offset = ref.watch(locationOffsetLabelProvider);
    // An undetermined time is unknown, never a placeholder that reads as a time.
    String time(DateTime? t) => t == null || observer == null ? 'unknown' : observerClock(observer.location, t);
    final String subtitle = events.isLoading
        ? 'Calculating rise and set'
        : events.hasError || !events.hasValue
            ? 'Rise and set unavailable'
            : 'Rises ${time(events.value!.rise)} · Sets ${time(events.value!.set)}${offset == null ? '' : ' · $offset'}';
    final String fallback = _getDefaultAssetForType();
    return AstrListRow(
        title: object.name,
        subtitle: subtitle,
        leading: Image.asset(
            object.iconPath.isEmpty ? fallback : object.iconPath,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                Image.asset(fallback, fit: BoxFit.contain)),
        trailing: object.magnitude == null
            ? null
            : AstrPill('Mag ${object.magnitude!.toStringAsFixed(1)}'),
        trailingIcon: Ionicons.chevron_forward,
        onPressed: onTap);
  }

  String _getDefaultAssetForType() => switch (object.type) {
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
