import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/astronomy_observer_site_provider.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/services/darkness_calculator.dart';
import '../../../astronomy/data/jpl_operation_coverage.dart';
import '../../../astronomy/domain/entities/astronomy_observer_site.dart';
import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/celestial_position.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../../astronomy/presentation/providers/astro_engine_provider.dart';
import '../../../context/domain/entities/astr_context.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/presentation/providers/astr_context_provider.dart';
import 'home_facts_provider.dart';
import 'visibility_provider.dart';

class DarknessState {
  const DarknessState({
    required this.mpsas,
    required this.label,
  });
  final double mpsas;
  final String label;
}

final Provider<DarknessCalculator> darknessCalculatorProvider =
    Provider<DarknessCalculator>((Ref ref) => DarknessCalculator());

/// Darkness's identity: the shared site (the place, its IANA zone, the
/// effective WGS84 height and its source) and the selected UTC hour. The zone
/// belongs to the place, and the Moon's altitude to the site and time, so a
/// new height or height source is a new key (D-08). A minute tick inside the
/// hour keeps the key, and the value with it: the darkness is computed for
/// the hour itself, not the minute it first ran (WR-04).
final Provider<ObserverInputKey?> darknessInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  final AstronomyObserverSite? site = ref.watch(astronomyObserverSiteProvider);
  if (observer == null || site == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey.fromAstronomySite(site,
      model: 'darkness-v2',
      effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
      instant: DateTime.utc(t.year, t.month, t.day, t.hour),
      identity: site.timeZoneId);
});

/// The sky's darkness for the selected UTC hour: the place's measured zone
/// dimmed by the Moon (docs/calculations.md), with the Moon's position at the
/// middle of the keyed hour, so the value is a pure function of its key and
/// never depends on the minute it was first computed. It runs only with this
/// place's usable zone, the Moon's geocentric phase for the same hour and the
/// Moon's position on the shared site
/// ([IQualifiedAstroEngine.getPositionForSite]):
/// a missing zone is one local limit, and a missing Moon phase or position
/// (an unsupported date, a verified-height requirement or a failure) is a
/// failure with its typed reason, never a new Moon or a Moon below the
/// horizon. The phase stays visible on its own when the position is withheld.
final FutureProvider<CurrentInput<DarknessState>> darknessResultProvider =
    FutureProvider<CurrentInput<DarknessState>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(darknessInputKeyProvider);
  final AstronomyObserverSite? site = ref.read(astronomyObserverSiteProvider);
  final DateTime? hour = key?.instant;
  if (key == null || hour == null || site == null) return CurrentInput<DarknessState>.pending(key);
  final VisibilityState zone = ref.watch(visibilityProvider);
  final ZoneGuidance guidance = zone.guidanceFor(GeoLocation(latitude: key.latitude, longitude: key.longitude));
  if (guidance.pending) return CurrentInput<DarknessState>.pending(key);
  if (guidance.limit != null) {
    return CurrentInput<DarknessState>.failed(key, null,
        availability: zone.availability, reason: zone.reason, limits: <InputLimit>[guidance.limit!]);
  }
  final CurrentInput<MoonPhaseInfo> phase = await ref.watch(moonPhaseResultProvider.future);
  if (phase.key?.instant != key.instant) return CurrentInput<DarknessState>.pending(key);
  final MoonPhaseInfo? illumination = phase.value;
  if (illumination == null) {
    return CurrentInput<DarknessState>.failed(key, phase.error,
        availability: phase.availability ?? Availability.unavailable);
  }
  final IQualifiedAstroEngine engine = ref.watch(qualifiedAstroEngineProvider);
  try {
    final Either<Failure, CelestialPosition> moon =
        await engine.getPositionForSite(body: CelestialBody.moon, time: hour.add(const Duration(minutes: 30)), site: site);
    return moon.fold(
      (Failure failure) => CurrentInput<DarknessState>.failed(key, failure,
          availability: failure is AstroDateUnsupportedFailure ? Availability.missingCoverage : Availability.unavailable),
      (CelestialPosition position) {
        if (!position.altitude.isFinite) {
          return CurrentInput<DarknessState>.failed(key, const CalculationFailure('Moon position unavailable'),
              availability: Availability.unavailable);
        }
        final DarknessCalculator calculator = ref.read(darknessCalculatorProvider);
        final double mpsas = calculator.calculateDarkness(
          baseMPSAS: zone.lightPollution.mpsas,
          // Illumination as the phase proxy (0.0-1.0).
          moonPhase: illumination.illumination,
          moonAltitude: position.altitude,
        );
        return CurrentInput<DarknessState>.ready(
            key, DarknessState(mpsas: mpsas, label: calculator.getDarknessLabel(mpsas)),
            availability: zone.availability, reason: zone.reason);
      },
    );
  } on Object catch (error) {
    return CurrentInput<DarknessState>.failed(key, error, availability: Availability.unavailable);
  }
});

final Provider<CurrentInput<DarknessState>> darknessStateProvider = Provider<CurrentInput<DarknessState>>(
    (Ref ref) => settledForKey(ref.watch(darknessResultProvider), ref.watch(darknessInputKeyProvider)));
