import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_layout.dart';
import '../../core/design/astr_nav.dart';
import '../../core/design/astr_roles.dart';
import '../../core/design/astr_spacing.dart';
import '../../core/providers/global_loading_provider.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../../features/context/domain/entities/observer_timezone.dart';
import '../../features/context/domain/entities/observing_night_date.dart';
import '../../features/context/presentation/providers/astr_context_provider.dart';
import '../../features/context/presentation/providers/observer_lifecycle_provider.dart';
import '../../features/context/presentation/widgets/gps_recovery_host.dart';
import '../../features/context/presentation/widgets/location_recovery_host.dart';
import '../../features/context/presentation/widgets/location_sheet.dart';
import '../../features/dashboard/presentation/providers/sky_verdict_provider.dart';
import 'night_picker_sheet.dart';

/// The navigation shell: [AstrTopBar] over the page and [AstrNavBar] under it.
class ScaffoldWithNavBar extends ConsumerWidget {
  const ScaffoldWithNavBar({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// The date selection range around the observing place's civil date.
  static const Duration _dateRange = Duration(days: 10);

  static const List<AstrNavTab> _tabs = <AstrNavTab>[
    AstrNavTab(label: 'Home', icon: TablerIcons.home, activeIcon: TablerIcons.homeFilled),
    AstrNavTab(label: 'Objects', icon: TablerIcons.planet, activeIcon: TablerIcons.planet),
    AstrNavTab(label: 'Forecast', icon: TablerIcons.calendar, activeIcon: TablerIcons.calendarFilled),
    AstrNavTab(label: 'Settings', icon: TablerIcons.settings, activeIcon: TablerIcons.settingsFilled),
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

  /// The night one step of [days] from the displayed night, as the evening
  /// instant [observingNightInstant] that selects it, or null when that night
  /// is outside [first] to [last] (both inclusive).
  ///
  /// [displayed] is the civil date of the night the top bar names. The range is
  /// checked on civil dates: the result is an evening instant, which is after a
  /// midnight [last], so comparing instants would make the last allowed day
  /// unreachable.
  static DateTime? steppedNight({
    required DateTime displayed,
    required int days,
    required DateTime first,
    required DateTime last,
  }) {
    final DateTime target = DateTime(displayed.year, displayed.month, displayed.day + days);
    if (target.isBefore(DateUtils.dateOnly(first)) || target.isAfter(DateUtils.dateOnly(last))) return null;
    return observingNightInstant(target);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<AstrContext> observerAsync =
        ref.watch(astrContextProvider);
    final ObserverAcquisitionState acquisition =
        ref.watch(observerAcquisitionProvider);
    final AstrContext? observer =
        observerAsync.hasError || observerAsync.isLoading
            ? null
            : observerAsync.valueOrNull;
    // The top bar names a night by the date its evening falls on, so the label,
    // the stepper and the picker all read the frame the night providers key on.
    DateTime currentLocalTime() {
      final DateTime now = ref.read(observerClockProvider)();
      return observer == null ? now.toLocal() : observerTime(observer.location, now);
    }

    final DateTime displayedNight = observer != null
        ? observingFrameDate(observer)
        : observingFrameOf(currentLocalTime());
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    final bool isLoading = ref.watch(globalLoadingProvider);

    void step(int days) {
      final DateTime now = currentLocalTime();
      final ({DateTime first, DateTime last}) bounds = observingNightBounds(now);
      final DateTime? next = steppedNight(
        displayed: displayedNight,
        days: days,
        first: bounds.first,
        last: bounds.last,
      );
      if (next == null) {
        showAstrToast(context,
            'Choose a night within $kObservingNightRangeDays days of today');
        return;
      }
      ref.read(astrContextProvider.notifier).updateDate(next);
    }

    Future<void> pickDate() async {
      final DateTime now = currentLocalTime();
      await showObserverPickerSheet<void>(
          context: context,
          ref: ref,
          builder: (BuildContext sheetContext) => NightPickerSheet(
                selected: displayedNight,
                first:
                    DateTime(now.year, now.month, now.day - _dateRange.inDays),
                last:
                    DateTime(now.year, now.month, now.day + _dateRange.inDays),
                today: now,
                closeIcon: TablerIcons.x,
                // The sheet emits the evening instant of the chosen night.
                onSelect: (DateTime picked) {
                  ref.read(astrContextProvider.notifier).updateDate(picked);
                  Navigator.pop(sheetContext);
                },
              ));
    }

    return Scaffold(
      resizeToAvoidBottomInset: false,
      extendBody: true,
      // The one GPS-off recovery host and the one place-recovery host live as
      // long as the shell. When a place is needed the second opens the shared
      // dialog, so the pages are never covered by inline status text.
      body: ListenableBuilder(
        listenable: GoRouter.of(context).routerDelegate,
        builder: (BuildContext context, Widget? child) {
          // A nested branch page leaves the shell's own ModalRoute current.
          final RouteMatchList configuration =
              GoRouter.of(context).routerDelegate.currentConfiguration;
          final bool atBranchRoot = configuration.isNotEmpty &&
              configuration.last.route.path.startsWith('/');
          return GpsRecoveryHost(
              branchAtRoot: atBranchRoot,
              child: LocationRecoveryHost(
                  branchAtRoot: atBranchRoot, child: child!));
        },
        child: Stack(
        children: <Widget>[
          // The pages draw from the top of the screen, so a background fills it behind the
          // status bar; their SafeArea keeps content below the top bar.
          // The page still runs under the glass bar, but stops 13 inside its
          // bottom edge: nothing scrolls into the bar's lower band or below it.
          ClipRect(
            clipper: _AboveBottom(bottomInset +
                AstrNavBar.bottomGap +
                AstrNavBar.pageCutRise),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: MediaQuery.paddingOf(context).copyWith(
                    top: MediaQuery.paddingOf(context).top + topBarExtent),
              ),
              child: navigationShell,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AstrSpace.f21, vertical: AstrSpace.f5),
                child: AstrTopBar(
                  location: locationLabel(observer),
                  date: DateFormat('MMM d').format(displayedNight),
                  logo: const AssetImage('assets/icons/astr/logo.png'),
                  locationIcon: TablerIcons.mapPin,
                  previousIcon: TablerIcons.chevronLeft,
                  nextIcon: TablerIcons.chevronRight,
                  onLocation: () => showObserverPickerSheet<void>(
                      context: context,
                      ref: ref,
                      builder: (_) => const LocationSheet()),
                  onDate: pickDate,
                  onPreviousDay: () => step(-1),
                  onNextDay: () => step(1),
                ),
              ),
            ),
          ),
          if (isLoading &&
              acquisition.phase !=
                  ObserverAcquisitionPhase.fallbackChoiceRequired)
            Positioned.fill(
              top: MediaQuery.paddingOf(context).top + topBarExtent,
              child: ColoredBox(
                color: AstrRoles.fill,
                child: const Center(
                    child: AstrStatus(
                        kind: AstrStatusKind.loading, title: 'Loading')),
              ),
            ),
        ],
        ),
      ),
      bottomNavigationBar: Padding(
        // No padding above the bar: the widget keeps its own room for the map tile.
        padding: EdgeInsets.only(
            left: AstrSpace.f13,
            right: AstrSpace.f13,
            bottom: bottomInset + AstrNavBar.bottomGap),
        child: AstrNavBar(
          tabs: _tabs,
          currentIndex: navigationShell.currentIndex,
          onSelect: (int index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          actionIcon: TablerIcons.mapStar,
          actionLabel: 'Sky Map',
          onAction: () => context.push<void>('/sky-map'),
        ),
      ),
    );
  }
}

/// Clips a page to everything above the last [bottom] pixels of the screen.
class _AboveBottom extends CustomClipper<Rect> {
  const _AboveBottom(this.bottom);
  final double bottom;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width, size.height - bottom);

  @override
  bool shouldReclip(_AboveBottom oldClipper) => oldClipper.bottom != bottom;
}
