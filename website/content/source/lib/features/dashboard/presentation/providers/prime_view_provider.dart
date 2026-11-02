import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/prime_view_calculator.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../domain/entities/hourly_forecast.dart';
import 'home_facts_provider.dart';
import 'weather_provider.dart';

/// The Prime View window (optimal observing time) for the observing-night
/// key: the night, the place's weather hours, the night's Moon curve and the
/// Moon's phase, each checked to belong to this key before it is used.
///
/// A ready null is a computed answer: no night, or no window good enough
/// (>80% cloud all night). Missing weather is the weather's limit and a
/// missing Moon is a failure; neither becomes a clear or moonless window.
final FutureProvider<CurrentInput<PrimeViewWindow>> primeViewResultProvider =
    FutureProvider<CurrentInput<PrimeViewWindow>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(observingNightInputKeyProvider);
  if (key == null) return const CurrentInput<PrimeViewWindow>.pending(null);
  bool samePlace(ObserverInputKey? other) =>
      other != null && other.latitude == key.latitude && other.longitude == key.longitude;

  final CurrentInput<ObservingNight> night = await ref.watch(observingNightResultProvider.future);
  if (night.key != key) return CurrentInput<PrimeViewWindow>.pending(key);
  final ObservingNight? value = night.value;
  if (value == null) {
    return CurrentInput<PrimeViewWindow>.failed(key, night.error, availability: Availability.unavailable);
  }
  if (value is! NightInterval) {
    return CurrentInput<PrimeViewWindow>.ready(key, null, availability: Availability.available);
  }

  final CurrentInput<List<HourlyForecast>> hours = await ref.watch(weatherHoursResultProvider.future);
  if (!samePlace(hours.key)) return CurrentInput<PrimeViewWindow>.pending(key);
  final List<HourlyForecast>? cloud = hours.value;
  if (cloud == null) {
    return CurrentInput<PrimeViewWindow>.failed(key, hours.error,
        availability: hours.availability, reason: hours.reason, limits: hours.limits);
  }

  final CurrentInput<NightMoon> moon = await ref.watch(nightMoonResultProvider.future);
  if (moon.key != key) return CurrentInput<PrimeViewWindow>.pending(key);
  final CurrentInput<MoonPhaseInfo> phase = await ref.watch(moonPhaseResultProvider.future);
  final NightMoon? curve = moon.value;
  final MoonPhaseInfo? illumination = phase.value;
  if (curve == null || illumination == null) {
    return CurrentInput<PrimeViewWindow>.failed(key, moon.error ?? phase.error, availability: Availability.unavailable);
  }

  final PrimeViewWindow? window = PrimeViewCalculator().calculatePrimeView(
    cloudCoverData: cloud,
    moonCurve: curve.curve,
    moonPhase: illumination,
    startTime: value.start,
    endTime: value.end,
  );
  return CurrentInput<PrimeViewWindow>.ready(key, window,
      availability: hours.availability, reason: hours.reason, provenance: hours.provenance);
});

final Provider<CurrentInput<PrimeViewWindow>> primeViewStateProvider = Provider<CurrentInput<PrimeViewWindow>>(
    (Ref ref) => settledForKey(ref.watch(primeViewResultProvider), ref.watch(observingNightInputKeyProvider)));
