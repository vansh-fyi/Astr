import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ionicons/ionicons.dart';

import '../../core/design/astr_layout.dart';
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

  /// Room the top bar takes under the status bar: its 34 controls and 5 above and below.
  static const double topBarExtent = AstrSize.controlCompact + AstrSpace.f5 * 2;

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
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
          // The pages draw from the top of the screen, so a background fills it behind the
          // status bar; their SafeArea keeps content below the top bar.
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              padding: MediaQuery.paddingOf(context).copyWith(top: MediaQuery.paddingOf(context).top + topBarExtent),
            ),
            child: navigationShell,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21, vertical: AstrSpace.f5),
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
