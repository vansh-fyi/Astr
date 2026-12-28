import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/design/astr_feedback.dart';
import '../../../core/design/astr_screen.dart';
import '../../../core/design/astr_spacing.dart';
import '../../../core/design/astr_widgets.dart';
import '../../../core/engine/models/sky_state.dart';
import '../../context/domain/entities/astr_context.dart';
import '../../context/presentation/providers/astr_context_provider.dart';
import '../../events/presentation/widgets/events_of_today.dart';
import 'providers/home_facts_provider.dart';
import 'providers/sky_verdict_provider.dart';
import 'providers/visibility_provider.dart';
import 'providers/weather_provider.dart';
import 'widgets/conditions_card.dart';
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

  void _handleDateChange(AstrContext observer) {
    final DateTime selected = observingFrameDate(observer);
    if (selected == _lastSelectedDate) return;
    _lastSelectedDate = selected;
    if (observer.isCurrentTime) return;
    final DateTime today = observingFrameDate(
        observer.copyWith(selectedDate: ref.read(observerClockProvider)()));
    if (selected == today) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showAstrToast(context,
            'Viewing a ${selected.isAfter(today) ? 'future' : 'past'} night: ${DateFormat('MMM d').format(selected)}');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final VisibilityState visibilityState = ref.watch(visibilityProvider);
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    if (observer != null) _handleDateChange(observer);

    // Location recovery is persistent and local: the shell's recovery area
    // and the GPS-off dialog own it, so Home shows no one-shot launch toast.

    // The background follows the keyed verdict; without a usable one for the
    // current place and night there is no sky picture, so a new selection
    // drops the old picture in the same frame as its labels change.
    final SkyState? skyState = ref.watch(skyVerdictStateProvider).value?.state;

    return AstrScreen(
      background:
          skyState == null ? null : SkyStateBackground(skyState: skyState),
      onRefresh: () async {
        // A manually chosen place is the identity being refreshed; only a
        // current or last-known place is re-acquired (RUN-01, G-10-13).
        final SelectionOrigin? origin =
            ref.read(astrContextProvider).valueOrNull?.origin;
        if (origin != SelectionOrigin.manual) {
          await ref.read(astrContextProvider.notifier).refreshLocation(
              origin: LocationAttemptOrigin.explicitCurrent);
        }
        await ref.read(weatherProvider.notifier).refresh();
      },
      // The hero region takes its share of the scroll viewport, so the
      // viewport's height is measured here (sky-hero.mdx, Hero region).
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewport) => SingleChildScrollView(
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          padding: AstrScreen.scrollPadding(context),
          child: Column(children: <Widget>[
            // At least the golden minor share, 38.2 percent (layout.mdx, the
            // golden section; sky-hero.mdx, Hero region), the hero centred
            // in it; then f8 (spacing.mdx rule 6, the owner's decision of
            // 2026-11-22), the card gap f21 and f34 before the events of
            // today (rules 2 and 3).
            AstrHeroRegion(
                viewportHeight: viewport.maxHeight, child: const HomeSkyHero()),
            const SizedBox(height: AstrSpace.f8),
            const ConditionsCard(),
            const SizedBox(height: AstrSpace.f21),
            AstrCardPair(
                first: VisibilityMiniCard(
                    state: visibilityState, place: observer?.location),
                second: MoonMiniCard(moon: ref.watch(moonPhaseStateProvider))),
            const SizedBox(height: AstrSpace.f34),
            const EventsOfToday(),
          ]),
        ),
      ),
    );
  }
}
