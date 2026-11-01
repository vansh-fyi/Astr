import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/astr_feedback.dart';
import '../../../core/design/astr_screen.dart';
import '../../../core/design/astr_spacing.dart';
import '../../../core/design/astr_widgets.dart';
import '../../../core/engine/models/sky_state.dart';
import '../../astronomy/domain/entities/astronomy_state.dart';
import '../../astronomy/presentation/providers/astronomy_provider.dart';
import '../../context/domain/entities/astr_context.dart';
import '../../context/presentation/providers/astr_context_provider.dart';
import '../../splash/domain/entities/launch_result.dart';
import '../../splash/presentation/providers/smart_launch_provider.dart';
import 'providers/sky_verdict_provider.dart';
import 'providers/visibility_provider.dart';
import 'providers/weather_provider.dart';
import 'widgets/conditions_card.dart';
import 'widgets/highlights_feed.dart';
import 'widgets/home_sky_hero.dart';
import 'widgets/moon_mini_card.dart';
import 'widgets/sky_state_background.dart';
import 'widgets/visibility_mini_card.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DateTime? _lastSelectedDate;
  bool _hasHandledLaunchToast = false;

  void _handleDateChange(DateTime date) {
    final DateTime today = DateUtils.dateOnly(DateTime.now());
    final DateTime selected = DateUtils.dateOnly(date);
    if (selected != today && !DateUtils.isSameDay(date, _lastSelectedDate)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showAstrToast(context,
              'Viewing a ${selected.isAfter(today) ? 'future' : 'past'} night: ${DateFormat('MMM d').format(date)}');
        }
      });
    }
    _lastSelectedDate = date;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AstronomyState> astronomyAsync =
        ref.watch(astronomyProvider);
    final VisibilityState visibilityState = ref.watch(visibilityProvider);
    final DateTime? selectedDate =
        ref.watch(astrContextProvider).valueOrNull?.selectedDate;
    if (selectedDate != null) _handleDateChange(selectedDate);

    // Story 4.1: Handle smart launch result (Zero-Click UX)
    // Use watch instead of listen to safely handle initial state (fixes race condition)
    final AsyncValue<LaunchResult> launchAsync =
        ref.watch(launchResultProvider);

    // Perform state updates based on launch result (only once if needed)
    // We use a post-frame callback to avoid build-phase state modification error
    if (launchAsync.hasValue) {
      final LaunchResult result = launchAsync.value!;

      switch (result) {
        case LaunchSuccess():
          // The shared observer already owns the launch selection.
          break;

        case LaunchTimeout():
          // NFR-10: GPS timeout → Show toast and continue with default/cached location
          if (!_hasHandledLaunchToast) {
            _hasHandledLaunchToast = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                showAstrToast(
                    context, 'GPS Unavailable. Restart or hit Refresh.',
                    kind: AstrToastKind.error);
              }
            });
          }

        case LaunchPermissionDenied():
          // Permission denied → Show toast explaining manual entry is needed
          if (!_hasHandledLaunchToast) {
            _hasHandledLaunchToast = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                showAstrToast(
                  context,
                  'Location permission denied. Tap location icon to set manually.',
                  kind: AstrToastKind.error,
                );
              }
            });
          }

        case LaunchServiceDisabled():
          // Location service disabled → Show toast
          if (!_hasHandledLaunchToast) {
            _hasHandledLaunchToast = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                showAstrToast(
                  context,
                  'Location services disabled. Tap location icon to set manually.',
                );
              }
            });
          }
        case LaunchLocationUnavailable():
          // Persistent location recovery is available from the shared shell.
          break;
      }
    }

    // Announce a change of observing night.
    ref.listen(astrContextProvider,
        (AsyncValue<AstrContext>? previous, AsyncValue<AstrContext> next) {
      final DateTime? newDate = next.value?.selectedDate;
      final DateTime? oldDate = previous?.value?.selectedDate;
      if (newDate != null && !DateUtils.isSameDay(newDate, oldDate)) {
        _handleDateChange(newDate);
      }
    });

    // The background follows the verdict; without one there is no sky picture.
    final SkyState? skyState =
        ref.watch(skyVerdictProvider).valueOrNull?.payload?.state;

    return AstrScreen(
      background:
          skyState == null ? null : SkyStateBackground(skyState: skyState),
      onRefresh: () async {
        await ref.read(astrContextProvider.notifier).refreshLocation(
            origin: LocationAttemptOrigin.explicitCurrent);
        await ref.read(weatherProvider.notifier).refresh();
      },
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        padding: AstrScreen.scrollPadding(context),
        child: Column(children: <Widget>[
          const HomeSkyHero(),
          const SizedBox(height: AstrSpace.f21),
          const ConditionsCard(),
          const SizedBox(height: AstrSpace.f13),
          AstrCardPair(
              first: VisibilityMiniCard(state: visibilityState),
              second: MoonMiniCard(astronomy: astronomyAsync)),
          const SizedBox(height: AstrSpace.f13),
          const HighlightsFeed(),
        ]),
      ),
    );
  }
}
