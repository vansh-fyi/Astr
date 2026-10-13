import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ionicons/ionicons.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/user_location.dart';
import '../providers/user_locations_provider.dart';
import '../widgets/location_options_sheet.dart';

class LocationsScreen extends ConsumerWidget {
  const LocationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add() => context.push('/settings/locations/add');
    return AstrScreen(
        header: AstrScreenHeader(
            title: 'Locations',
            onBack: () => context.pop(),
            backIcon: Ionicons.chevron_back,
            actions: <Widget>[
              AstrHitTarget(
                  onPressed: add,
                  child: AstrGlassTile(
                      icon: Ionicons.add,
                      label: 'Add location',
                      size: AstrTileSize.sm,
                      onPressed: add))
            ]),
        body: ref.watch(userLocationsNotifierProvider).when(
            loading: () => const AstrStatus(
                kind: AstrStatusKind.loading, title: 'Loading locations'),
            error: (_, __) => const AstrStatus(
                kind: AstrStatusKind.error, title: 'Locations unavailable'),
            data: (List<UserLocation> locations) => locations.isEmpty
                ? AstrStatus(
                    kind: AstrStatusKind.empty,
                    title: 'No saved locations',
                    actionLabel: 'Add location',
                    onAction: add)
                : ListView.separated(
                    padding: AstrScreen.scrollPadding(context),
                    itemCount: locations.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AstrSpace.f8),
                    itemBuilder: (BuildContext context, int i) {
                      final UserLocation location = locations[i];
                      void options() =>
                          showLocationOptions(context, ref, location);
                      return AstrListRow(
                          title: location.name,
                          icon: Ionicons.location,
                          subtitle:
                              '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                          trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: AstrSpace.f8,
                              children: <Widget>[
                                Column(
                                    mainAxisSize: MainAxisSize.min,
                                    spacing: AstrSpace.f5,
                                    children: <Widget>[
                                      if (location.isPinned)
                                        const AstrPill('Pinned'),
                                      if (UserLocationsNotifier.isStale(
                                          location))
                                        const AstrPill('Stale', quiet: true)
                                    ]),
                                AstrHitTarget(
                                    onPressed: options,
                                    child: AstrGlassTile(
                                        icon: Ionicons.ellipsis_horizontal,
                                        label: 'Options for ${location.name}',
                                        size: AstrTileSize.sm,
                                        onPressed: options))
                              ]),
                          onLongPress: options,
                          onPressed: () {
                            ref
                                .read(astrContextProvider.notifier)
                                .updateLocation(GeoLocation(
                                    latitude: location.latitude,
                                    longitude: location.longitude,
                                    name: location.name));
                            context.go('/');
                          });
                    })));
  }
}
