import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ionicons/ionicons.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../core/design/astr_nav.dart';
import '../../core/design/astr_opacity.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/providers/global_loading_provider.dart';
import '../../core/widgets/cosmic_loader.dart';
import '../../core/widgets/glass_toast.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../../features/context/presentation/providers/astr_context_provider.dart';
import '../../features/context/presentation/widgets/location_sheet.dart';
import '../../features/dashboard/domain/entities/weather.dart';
import '../../features/dashboard/presentation/providers/weather_provider.dart';

/// The navigation shell: [AstrTopBar] over the page and [AstrNavBar] under it.
class ScaffoldWithNavBar extends ConsumerWidget {
  const ScaffoldWithNavBar({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// Weather forecasts reach ten days either side of today.
  static const Duration _dateRange = Duration(days: 10);

  static const List<AstrNavTab> _tabs = <AstrNavTab>[
    AstrNavTab(label: 'Home', icon: Ionicons.home),
    AstrNavTab(label: 'Objects', icon: Ionicons.planet),
    AstrNavTab(label: 'Forecast', icon: Ionicons.calendar),
    AstrNavTab(label: 'Settings', icon: Ionicons.settings),
  ];

  /// The place label says what the place is, so no colour has to.
  static String locationLabel(AstrContext? observer) {
    if (observer == null) return 'Choose a location';
    final String? name = observer.location.placeName ?? observer.location.name;
    return switch (observer.origin) {
      SelectionOrigin.currentFix => 'Current Location',
      SelectionOrigin.lastKnown => name ?? 'Last known location',
      SelectionOrigin.manual => name ?? 'Selected location',
    };
  }

  /// The resolved place name for the caption, when geocoding has found one.
  static String? placeCaption(AstrContext? observer) =>
      observer?.location.placeName ?? observer?.location.name;

  /// How fresh the weather is, in words: "Updated 23 minutes ago", "Updated 2:34 PM",
  /// or with ", out of date" once it is due for refresh.
  static String? updatedCaption(Weather? weather, {DateTime? now}) {
    final DateTime? at = weather?.lastUpdated;
    if (at == null) return null;
    final DateTime clock = now ?? DateTime.now();
    final Duration age = clock.difference(at);
    final String when = age.inMinutes < 1
        ? 'Updated now'
        : age.inHours < 1 || age.inHours >= 24
            ? 'Updated ${timeago.format(at, clock: clock)}'
            : 'Updated ${DateFormat.jm().format(at)}';
    return weather!.isStale ? '$when, out of date' : when;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final Weather? weather = ref.watch(weatherProvider).valueOrNull;
    final DateTime selectedDate = observer?.selectedDate ?? DateTime.now();
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    final bool isLoading = ref.watch(globalLoadingProvider);

    void step(int days) {
      final DateTime now = DateTime.now();
      final DateTime next = selectedDate.add(Duration(days: days));
      if (next.isBefore(now.subtract(_dateRange)) || next.isAfter(now.add(_dateRange))) {
        showGlassToast(context, 'Cloud cover forecasts reach 10 days either side of today');
        return;
      }
      ref.read(astrContextProvider.notifier).updateDate(next);
    }

    Future<void> pickDate() async {
      final DateTime now = DateTime.now();
      final DateTime? picked = await showDatePicker(
        context: context,
        initialDate: selectedDate,
        firstDate: now.subtract(_dateRange),
        lastDate: now.add(_dateRange),
        helpText: 'Cloud cover forecast available for ±10 days',
      );
      if (picked != null) ref.read(astrContextProvider.notifier).updateDate(picked);
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      extendBody: true,
      body: Stack(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: AstrSpace.f89),
            child: navigationShell,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f13, vertical: AstrSpace.f5),
                child: AstrTopBar(
                  location: locationLabel(observer),
                  date: DateFormat('MMM d').format(selectedDate),
                  logo: const AssetImage('assets/icons/astr/logo.png'),
                  locationIcon: Ionicons.location,
                  previousIcon: Ionicons.chevron_back,
                  nextIcon: Ionicons.chevron_forward,
                  onLocation: () => showModalBottomSheet<void>(
                    context: context,
                    useRootNavigator: true,
                    builder: (BuildContext context) => const LocationSheet(),
                  ),
                  onDate: pickDate,
                  onPreviousDay: () => step(-1),
                  onNextDay: () => step(1),
                  place: placeCaption(observer),
                  updated: updatedCaption(weather),
                ),
              ),
            ),
          ),
          if (isLoading)
            Positioned.fill(
              child: ColoredBox(
                color: AstrRoles.ink.withValues(alpha: Mag.m1),
                child: const Center(child: CosmicLoader()),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(AstrSpace.f13, AstrSpace.f34, AstrSpace.f13, bottomInset + AstrSpace.f8),
        child: AstrNavBar(
          tabs: _tabs,
          currentIndex: navigationShell.currentIndex,
          onSelect: (int index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          actionIcon: Ionicons.map,
          actionLabel: 'Sky map',
          onAction: () => showGlassToast(context, 'Sky Map coming soon!'),
        ),
      ),
    );
  }
}
