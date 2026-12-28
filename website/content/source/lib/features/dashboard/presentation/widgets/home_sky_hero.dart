import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/sky_state.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/logic/sky_verdict.dart';
import '../providers/home_facts_provider.dart';
import '../providers/night_window_provider.dart' show nightPlotResultFamily, selectedNightFrameProvider;
import '../providers/sky_verdict_provider.dart';
import '../providers/visibility_provider.dart';
import '../providers/weather_provider.dart';

/// Home's hero: puts the keyed sky verdict into words for the documented
/// [AstrSkyHero]: the state, its cause and, when a window speaks for the night,
/// its Best time in the observed place's local time. Computes nothing and
/// invents nothing. A new place or night is pending in the same frame; a withheld
/// verdict names each missing input beside it, with Retry only when it can
/// help (docs/runtime-contracts.md, "Guidance eligibility").
///
/// When the verdict had to assume clear air for some or all dark hours because
/// the haze value was missing, the hero says so in plain words under its cause
/// ([partialNotes], read from the verdict alone). It never holds on air
/// quality, never waits for it and never offers its Retry: the Atmospherics
/// sheet owns that, and the verdict quietly recomputes when the haze arrives.
class HomeSkyHero extends ConsumerStatefulWidget {
  const HomeSkyHero({super.key});

  static String stateLabel(SkyState state) => switch (state) {
        SkyState.milkyWayVisible => 'Milky Way visible',
        SkyState.starrySkies => 'Starry skies',
        SkyState.planetsVisible => 'Planets visible',
        SkyState.fewStars => 'Few stars',
        SkyState.cloudy => 'Cloudy',
        SkyState.tooMuchLight => 'Too much light',
      };

  static String causeLabel(String primary) => switch (primary) {
        'cloud' => 'Limited by cloud',
        'moon' => 'Limited by the moon',
        'light' => 'Limited by light pollution',
        'haze' => 'Limited by haze',
        _ => 'Nothing significant limits the sky',
      };

  /// The local words for one withholding input (Phase 10 Copywriting Contract).
  static String limitLabel(InputLimit limit) => switch (limit.input) {
        GuidanceInput.weather => limit.limitation == InputLimitation.unsupported
            ? 'Weather unavailable'
            : 'Weather unavailable for this time',
        GuidanceInput.lightPollution => 'Light-pollution information is unavailable for this place.',
        // Phase 11 (D-03, D-10): the night's astronomy in the copy contract's
        // short words. An unsupported date and a height requirement have no Retry.
        GuidanceInput.astronomy => switch (limit.limitation) {
            InputLimitation.unsupported => 'Date not supported',
            InputLimitation.heightRequired => 'Needs verified height',
            _ => 'Night unavailable',
          },
        GuidanceInput.moonPhase =>
          limit.limitation == InputLimitation.unsupported ? 'Date not supported' : 'Moon phase unavailable',
      };

  /// The Best time line: the verdict's window in the observed place's local
  /// time, 24-hour, joined by a plain hyphen with a space on each side (the
  /// owner's decision of 2026-11-22; the highlights feed keeps its own en
  /// dash). Null, so the line is hidden, when no window speaks for the night
  /// (including the whole-night fallback), when there is no place, or when the
  /// place's time zone cannot be resolved: a UTC or device time is never shown
  /// as the place's local time.
  static String? bestTimeLabel(SkyVerdict verdict, GeoLocation? location) {
    final DateTime? start = verdict.windowStart;
    final DateTime? end = verdict.windowEnd;
    if (start == null || end == null || location == null) return null;
    try {
      String local(DateTime instant) {
        final DateTime t = observerTime(location, instant);
        return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      }

      return 'Best time: ${local(start)} - ${local(end)}';
    } on Object {
      return null;
    }
  }

  /// The partial-result disclosure (D-04, AIR-05): when every dark hour took the model's default
  /// haze, `Haze unavailable, assuming clear air`; when only some did,
  /// `Haze unavailable for some hours, assuming clear air`; else nothing. Derived from
  /// [SkyVerdict.aerosolDefaultedHours] against [SkyVerdict.darkHours]; nothing is recomputed.
  static List<String> partialNotes(SkyVerdict verdict) {
    final int defaulted = verdict.aerosolDefaultedHours;
    if (verdict.darkHours <= 0 || defaulted <= 0) return const <String>[];
    if (defaulted >= verdict.darkHours) return const <String>['Haze unavailable, assuming clear air'];
    return const <String>['Haze unavailable for some hours, assuming clear air'];
  }

  /// A failure with no named input: recoverable local retrieval error.
  static const String loadFailure = 'Couldn’t load this information. Try again.';

  @override
  ConsumerState<HomeSkyHero> createState() => _HomeSkyHeroState();
}

class _HomeSkyHeroState extends ConsumerState<HomeSkyHero> {
  bool _retrying = false;

  /// One explicit Retry at a time. Each recoverable input goes to its own
  /// owner, which keeps its deduplication and backoff; the verdict is then
  /// read again for the same key, quietly.
  Future<void> _retry(CurrentInput<SkyVerdict> result) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    final DateTime? frame = ref.read(selectedNightFrameProvider);
    final Set<GuidanceInput> inputs = <GuidanceInput>{
      for (final InputLimit limit in result.limits)
        if (limit.retryable) limit.input,
    };
    try {
      await Future.wait(<Future<void>>[
        if (inputs.contains(GuidanceInput.weather)) ref.read(weatherProvider.notifier).refresh(),
        if (inputs.contains(GuidanceInput.lightPollution)) ref.read(visibilityProvider.notifier).retry(),
      ]);
      // A recoverable astronomy failure (the kernel could not be read) is
      // asked again for the same key; the verdict's own curves rerun below.
      // The selected night is the family member that Home's providers read (D-21), so asking again
      // refreshes that member as well as Home's own reader of it.
      if (inputs.contains(GuidanceInput.astronomy)) {
        ref.invalidate(nightPlotResultProvider);
        if (frame != null) ref.invalidate(nightPlotResultFamily(frame));
      }
      if (inputs.contains(GuidanceInput.moonPhase)) ref.invalidate(moonPhaseResultProvider);
    } finally {
      if (mounted) {
        ref.invalidate(skyVerdictResultProvider);
        if (frame != null) ref.invalidate(skyVerdictResultFamily(frame));
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final CurrentInput<SkyVerdict> result = ref.watch(skyVerdictStateProvider);
    // The observed place, as the highlights feed reads it. Selecting the
    // location keeps the minute tick from rebuilding the hero.
    final GeoLocation? location = ref.watch(astrContextProvider.select((AsyncValue<AstrContext> v) => v.valueOrNull?.location));
    if (result.isLoading) return const AstrSkyHero(state: AstrHeroState.loading);
    final SkyVerdict? v = result.value;
    if (v == null) {
      final List<String> notes = result.limits.isEmpty
          ? const <String>[HomeSkyHero.loadFailure]
          : <String>{for (final InputLimit limit in result.limits) HomeSkyHero.limitLabel(limit)}.toList();
      return AstrSkyHero(
        state: AstrHeroState.unavailable,
        notes: notes,
        onRetry: result.retryable ? () => unawaited(_retry(result)) : null,
        retryBusy: _retrying,
      );
    }
    if (!v.hasAstronomicalNight || v.state == null) return const AstrSkyHero(state: AstrHeroState.noNight);
    // A routine refresh or a recovery is quiet (D-10): no badge, no toast.
    return AstrSkyHero(
      title: HomeSkyHero.stateLabel(v.state!),
      cause: v.cause == null ? null : HomeSkyHero.causeLabel(v.cause!.primary),
      bestTime: HomeSkyHero.bestTimeLabel(v, location),
      notes: HomeSkyHero.partialNotes(v),
    );
  }
}
