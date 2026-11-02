import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../../core/services/darkness_calculator.dart';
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

/// Darkness's identity: the place and the selected UTC hour. The zone belongs
/// to the place, and the Moon's altitude and phase to the place and time.
/// Within the hour it is refreshed quietly.
final Provider<ObserverInputKey?> darknessInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  final DateTime t = observer.selectedDate.toUtc();
  return ObserverInputKey.fromContext(observer,
      model: 'darkness-v1', instant: DateTime.utc(t.year, t.month, t.day, t.hour));
});

/// The sky's darkness at the selected time: the place's measured zone dimmed
/// by the Moon (docs/calculations.md). It runs only with this place's usable
/// zone, the Moon's phase and the Moon's position: a missing zone is one
/// local limit, and a missing Moon position is a failure, never a Moon
/// below the horizon.
final FutureProvider<CurrentInput<DarknessState>> darknessResultProvider =
    FutureProvider<CurrentInput<DarknessState>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(darknessInputKeyProvider);
  final AstrContext? observer = ref.read(astrContextProvider).asData?.value;
  if (key == null || observer == null) return const CurrentInput<DarknessState>.pending(null);
  final VisibilityState zone = ref.watch(visibilityProvider);
  final ZoneGuidance guidance = zone.guidanceFor(GeoLocation(latitude: key.latitude, longitude: key.longitude));
  if (guidance.pending) return CurrentInput<DarknessState>.pending(key);
  if (guidance.limit != null) {
    return CurrentInput<DarknessState>.failed(key, null,
        availability: zone.availability, reason: zone.reason, limits: <InputLimit>[guidance.limit!]);
  }
  final CurrentInput<MoonPhaseInfo> phase = await ref.watch(moonPhaseResultProvider.future);
  final MoonPhaseInfo? illumination = phase.value;
  if (illumination == null) {
    return CurrentInput<DarknessState>.failed(key, phase.error, availability: Availability.unavailable);
  }
  final IAstroEngine engine = ref.watch(astroEngineProvider);
  try {
    final Either<Failure, CelestialPosition> moon = await engine.getPosition(
        body: CelestialBody.moon,
        time: observer.selectedDate,
        latitude: key.latitude,
        longitude: key.longitude);
    return moon.fold(
      (Failure failure) =>
          CurrentInput<DarknessState>.failed(key, failure, availability: Availability.unavailable),
      (CelestialPosition position) {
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
