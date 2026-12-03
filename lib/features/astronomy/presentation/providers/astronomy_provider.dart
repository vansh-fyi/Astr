import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import '../../domain/entities/astronomy_observer_site.dart';
import '../../domain/entities/astronomy_state.dart';
import '../../domain/entities/celestial_body.dart';
import '../../domain/entities/celestial_position.dart';
import '../../domain/entities/moon_phase_info.dart';
import '../../domain/repositories/i_astro_engine.dart';
import 'astro_engine_provider.dart';

/// The Moon's phase and the bodies' positions for the shared observer.
///
/// It waits for a resolved observer: there is no zero-illumination placeholder
/// while the observer loads or after it fails (11-11; D-03, D-13). The phase
/// is geocentric, so a failed phase is this provider's error, never a new
/// Moon. Positions are on the shared site
/// ([IQualifiedAstroEngine.getPositionForSite]); a body whose position is
/// unsupported, needs a verified height or failed is left out, and the others
/// stay. Home's guidance reads the keyed facts (`moonPhaseResultProvider`, the
/// verdict, the darkness), not this provider.
class AstronomyNotifier extends AsyncNotifier<AstronomyState> {
  @override
  Future<AstronomyState> build() async {
    final AstrContext context = await ref.watch(astrContextProvider.future);
    final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
    final IAstroEngine engine = ref.read(astroEngineProvider);
    final IQualifiedAstroEngine qualified = ref.read(qualifiedAstroEngineProvider);

    final Either<Failure, MoonPhaseInfo> moonResult = await engine.getMoonPhaseInfo(time: context.selectedDate);
    final MoonPhaseInfo moonPhaseInfo = moonResult.fold(
      (Failure failure) => throw StateError('Moon phase unavailable: ${failure.message}'),
      (MoonPhaseInfo info) => info,
    );

    final List<CelestialPosition> positions = <CelestialPosition>[];
    if (site != null) {
      for (final CelestialBody body in CelestialBody.values) {
        final Either<Failure, CelestialPosition> result =
            await qualified.getPositionForSite(body: body, time: context.selectedDate, site: site);
        result.fold((Failure _) {}, positions.add);
      }
    }

    return AstronomyState(moonPhaseInfo: moonPhaseInfo, positions: positions);
  }
}

final AsyncNotifierProvider<AstronomyNotifier, AstronomyState> astronomyProvider =
    AsyncNotifierProvider<AstronomyNotifier, AstronomyState>(AstronomyNotifier.new);
