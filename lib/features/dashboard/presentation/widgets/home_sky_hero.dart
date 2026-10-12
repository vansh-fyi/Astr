import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/sky_state.dart';
import '../../domain/logic/sky_verdict.dart';
import '../providers/sky_verdict_provider.dart';

/// Home's hero: puts the sky verdict into words for the documented
/// [AstrSkyHero]: the state and its cause. Computes nothing and invents nothing.
class HomeSkyHero extends ConsumerWidget {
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

  static String unavailableLabel(DataEnvelope<SkyVerdict> result) {
    if (result.availability == Availability.missingCoverage) return 'Light pollution data does not cover this place';
    if (result.reason == FailureReason.offline) return 'Offline, and tonight is not cached';
    return result.message ?? 'Sky data is missing';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<DataEnvelope<SkyVerdict>> verdict = ref.watch(skyVerdictProvider);
    return switch (verdict) {
      AsyncData<DataEnvelope<SkyVerdict>>(:final DataEnvelope<SkyVerdict> value) => _present(value),
      AsyncError<DataEnvelope<SkyVerdict>>() =>
        const AstrSkyHero(state: AstrHeroState.unavailable, note: 'Sky data is missing'),
      _ => const AstrSkyHero(state: AstrHeroState.loading),
    };
  }

  Widget _present(DataEnvelope<SkyVerdict> result) {
    final SkyVerdict? v = result.payload;
    if (v == null) return AstrSkyHero(state: AstrHeroState.unavailable, note: unavailableLabel(result));
    if (!v.hasAstronomicalNight || v.state == null) return const AstrSkyHero(state: AstrHeroState.noNight);
    return AstrSkyHero(
      state: result.availability == Availability.stale ? AstrHeroState.stale : AstrHeroState.data,
      title: stateLabel(v.state!),
      cause: v.cause == null ? null : causeLabel(v.cause!.primary),
      note: result.availability == Availability.stale ? 'Some inputs are out of date' : null,
    );
  }
}
