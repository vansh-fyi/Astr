import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../../dashboard/presentation/providers/home_facts_provider.dart' show observerIsToday;
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/rise_set_provider.dart';

/// One object in the Objects list: its name, its rise and set in words, its
/// magnitude. The rise and set are the object's typed day, the same one the
/// object detail screen shows, in words because a row has no note under it: a
/// certified time, a confirmed answer ("No set today", "Stays above the
/// horizon"), an indeterminate event ("Set unavailable"), or why nothing was
/// calculated. A missing or failed calculation never reads as a time.
class ObjectListItem extends ConsumerWidget {
  const ObjectListItem({super.key, required this.object, required this.onTap});
  final CelestialObject object;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final CurrentInput<ObjectEvents> events = ref.watch(objectEventsStateProvider(ObjectEventsKey(object)));
    final String? offset = ref.watch(locationOffsetLabelProvider);
    final bool today = observer != null && observerIsToday(observer, ref.watch(observerClockProvider)());
    final String subtitle = eventsLine(events,
        today: today,
        offset: offset,
        local: (DateTime t) => observer == null ? null : observerClock(observer.location, t));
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
        trailingIcon: TablerIcons.chevronRight,
        onPressed: onTap);
  }

  /// The row's rise and set in words, from the object's current [events].
  static String eventsLine(CurrentInput<ObjectEvents> events,
      {required bool today, required String? offset, required String? Function(DateTime) local}) {
    if (events.isLoading) return 'Calculating rise and set';
    if (events.error is ObjectInputUnsupported) return 'No sky position';
    final ObjectEvents? value = events.value;
    if (value == null) return 'Rise and set unavailable';
    final String when = today ? 'today' : 'on this date';
    switch (value.day) {
      case AstronomyDateUnsupported<DailyAstronomyEvents>():
        return 'Date not supported';
      case AstronomyVerifiedHeightRequired<DailyAstronomyEvents>():
        return 'Needs verified height';
      case AstronomyFailure<DailyAstronomyEvents>():
        return 'Rise and set unavailable';
      case AstronomyComputed<DailyAstronomyEvents>(value: final DailyAstronomyEvents day):
        final AstronomyHorizonState? whole = day.isComplete ? day.wholeDayState : null;
        if (whole != null) {
          return whole == AstronomyHorizonState.alwaysAbove ? 'Stays above the horizon' : 'Stays below the horizon';
        }
        bool timed = false;
        String part(AstronomyEventSlot slot, String verb, String event) {
          if (slot case AstronomyEventCrossings(:final List<AstronomyCrossing> crossings)) {
            final List<String?> times = <String?>[for (final AstronomyCrossing c in crossings) local(c.utc)];
            if (times.isNotEmpty && !times.contains(null)) {
              timed = true;
              return '$verb ${times.join(', ')}';
            }
          }
          return slot is AstronomyEventAbsent ? 'No ${event.toLowerCase()} $when' : '$event unavailable';
        }
        final String line = '${part(day.rise, 'Rises', 'Rise')} · ${part(day.set, 'Sets', 'Set')}';
        return timed && offset != null ? '$line · $offset' : line;
    }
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
