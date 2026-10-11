import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/sky_state.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/logic/sky_verdict.dart';
import '../providers/sky_verdict_provider.dart';
import '../providers/visibility_provider.dart';

/// Home's hero: puts the sky verdict into words for the documented
/// [AstrSkyHero]. Computes nothing and invents nothing.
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
    final AstrContext? observer = ref.watch(astrContextProvider).valueOrNull;
    final VisibilityState zone = ref.watch(visibilityProvider);
    final int? zoneNumber = zone.lightPollution.isAvailable ? zone.lightPollution.visibilityIndex : null;

    String local(DateTime instant) {
      final DateTime t = observer == null ? instant : observerTime(observer.location, instant);
      return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }

    return switch (verdict) {
      AsyncData<DataEnvelope<SkyVerdict>>(:final DataEnvelope<SkyVerdict> value) => _present(value, zoneNumber, observer, local),
      AsyncError<DataEnvelope<SkyVerdict>>() =>
        AstrSkyHero(state: AstrHeroState.unavailable, zone: zoneNumber, note: 'Sky data is missing'),
      _ => const AstrSkyHero(state: AstrHeroState.loading),
    };
  }

  Widget _present(DataEnvelope<SkyVerdict> result, int? zone, AstrContext? observer, String Function(DateTime) local) {
    final SkyVerdict? v = result.payload;
    if (v == null) return AstrSkyHero(state: AstrHeroState.unavailable, zone: zone, note: unavailableLabel(result));
    if (!v.hasAstronomicalNight || v.state == null) return AstrSkyHero(state: AstrHeroState.noNight, zone: zone);
    final DateTime? start = v.windowStart;
    final DateTime? end = v.windowEnd;
    // The right-now chip only means something when the date is the current time.
    final String? now = observer != null && observer.isCurrentTime
        ? (v.now != null ? stateLabel(v.now!) : 'No dark sky yet')
        : null;
    return AstrSkyHero(
      state: result.availability == Availability.stale ? AstrHeroState.stale : AstrHeroState.data,
      title: stateLabel(v.state!),
      cause: v.cause == null ? null : causeLabel(v.cause!.primary),
      zone: zone,
      window: start == null || end == null ? null : '${local(start)} – ${local(end)}',
      now: now,
      note: result.availability == Availability.stale ? 'Some inputs are out of date' : null,
    );
  }
}
