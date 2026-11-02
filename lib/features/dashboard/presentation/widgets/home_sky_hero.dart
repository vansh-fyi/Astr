import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/sky_state.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../domain/logic/sky_verdict.dart';
import '../providers/sky_verdict_provider.dart';
import '../providers/visibility_provider.dart';
import '../providers/weather_provider.dart';

/// Home's hero: puts the keyed sky verdict into words for the documented
/// [AstrSkyHero]: the state and its cause. Computes nothing and invents
/// nothing. A new place or night is pending in the same frame; a withheld
/// verdict names each missing input beside it, with Retry only when it can
/// help (docs/runtime-contracts.md, "Guidance eligibility").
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
        _ => 'Nothing significant limits the sky',
      };

  /// The local words for one withholding input (Phase 10 Copywriting Contract).
  static String limitLabel(InputLimit limit) => switch (limit.input) {
        GuidanceInput.weather => limit.limitation == InputLimitation.unsupported
            ? 'Weather unavailable for this place/time'
            : 'Weather unavailable for this time',
        GuidanceInput.lightPollution => 'Light-pollution information is unavailable for this place.',
      };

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
    final Set<GuidanceInput> inputs = <GuidanceInput>{
      for (final InputLimit limit in result.limits)
        if (limit.retryable) limit.input,
    };
    try {
      await Future.wait(<Future<void>>[
        if (inputs.contains(GuidanceInput.weather)) ref.read(weatherProvider.notifier).refresh(),
        if (inputs.contains(GuidanceInput.lightPollution)) ref.read(visibilityProvider.notifier).retry(),
      ]);
    } finally {
      if (mounted) {
        ref.invalidate(skyVerdictResultProvider);
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final CurrentInput<SkyVerdict> result = ref.watch(skyVerdictStateProvider);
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
    );
  }
}
