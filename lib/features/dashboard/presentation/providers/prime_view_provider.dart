import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/engine/prime_view_calculator.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/entities/graph_point.dart';
import '../../domain/entities/hourly_forecast.dart';
import 'home_facts_provider.dart';
import 'night_window_provider.dart';
import 'weather_provider.dart';

/// The Prime View window (optimal observing time), a layer of the Conditions
/// graph, keyed like the graph's night ([nightPlotInputKeyProvider]: the
/// place, its IANA zone, the effective WGS84 height and its source, and the
/// observing frame). It reads Home's one qualified night, the place's weather
/// hours, the Moon's geometric curve over that whole night on the same site
/// ([nightPlotMoonResultProvider]) and the Moon's geocentric phase, each
/// checked to belong to this key before it is used (D-03, D-08, D-13).
///
/// A ready null is a computed answer: no night, or no window good enough
/// (>80% cloud all night). Missing weather is the weather's limit; an
/// unsupported date, a verified-height requirement, a failed night, a Moon
/// curve that does not span the whole night or a failed phase is a failure
/// with its typed reason. None becomes a clear or moonless window.
final FutureProvider<CurrentInput<PrimeViewWindow>> primeViewResultProvider =
    FutureProvider<CurrentInput<PrimeViewWindow>>((Ref ref) async {
  final ObserverInputKey? key = ref.watch(nightPlotInputKeyProvider);
  if (key == null) return const CurrentInput<PrimeViewWindow>.pending(null);
  bool samePlace(ObserverInputKey? other) =>
      other != null && other.latitude == key.latitude && other.longitude == key.longitude;
  CurrentInput<PrimeViewWindow> notComputed<T>(AstronomyOutcome<T> outcome) => CurrentInput<PrimeViewWindow>.failed(
      key, astronomyFailureOf(outcome, message: 'Prime view unavailable'),
      availability: availabilityOf(outcome));

  final CurrentInput<AstronomyOutcome<ObservingNight>> night = await ref.watch(nightPlotResultProvider.future);
  if (night.key != key) return CurrentInput<PrimeViewWindow>.pending(key);
  final NightInterval interval;
  switch (night.value) {
    case AstronomyComputed<ObservingNight>(value: final NightInterval value):
      interval = value;
    case AstronomyComputed<ObservingNight>():
      return CurrentInput<PrimeViewWindow>.ready(key, null, availability: Availability.available);
    case null:
      return CurrentInput<PrimeViewWindow>.pending(key);
    case final AstronomyOutcome<ObservingNight> other:
      return notComputed(other);
  }

  final CurrentInput<List<HourlyForecast>> hours = await ref.watch(weatherHoursResultProvider.future);
  if (!samePlace(hours.key)) return CurrentInput<PrimeViewWindow>.pending(key);
  final List<HourlyForecast>? cloud = hours.value;
  if (cloud == null) {
    return CurrentInput<PrimeViewWindow>.failed(key, hours.error,
        availability: hours.availability, reason: hours.reason, limits: hours.limits);
  }

  final CurrentInput<AstronomyOutcome<AstronomyTrajectory>> moon = await ref.watch(nightPlotMoonResultProvider.future);
  if (moon.key != key) return CurrentInput<PrimeViewWindow>.pending(key);
  final AstronomyTrajectory curve;
  switch (moon.value) {
    case AstronomyComputed<AstronomyTrajectory>(:final AstronomyTrajectory value):
      curve = value;
    case null:
      return CurrentInput<PrimeViewWindow>.pending(key);
    case final AstronomyOutcome<AstronomyTrajectory> other:
      return notComputed(other);
  }
  // Whole-night eligibility, checked again here: a curve that does not span
  // exactly this night cannot supply a whole-night window (D-13).
  if (curve.startUtc != interval.start.toUtc() || curve.endUtc != interval.end.toUtc() || curve.samples.isEmpty) {
    return CurrentInput<PrimeViewWindow>.failed(key, const CalculationFailure('Prime view unavailable'),
        availability: Availability.unavailable);
  }

  final CurrentInput<MoonPhaseInfo> phase = await ref.watch(moonPhaseResultProvider.future);
  if (phase.key != ref.read(moonPhaseInputKeyProvider)) return CurrentInput<PrimeViewWindow>.pending(key);
  final MoonPhaseInfo? illumination = phase.value;
  if (illumination == null) {
    return CurrentInput<PrimeViewWindow>.failed(key, phase.error,
        availability: phase.availability ?? Availability.unavailable);
  }

  final PrimeViewWindow? window = PrimeViewCalculator().calculatePrimeView(
    cloudCoverData: cloud,
    moonCurve: <GraphPoint>[
      for (final AstronomyAltitudeSample s in curve.samples) GraphPoint(time: s.utc, value: s.altitudeDegrees),
    ],
    moonPhase: illumination,
    startTime: interval.start,
    endTime: interval.end,
  );
  return CurrentInput<PrimeViewWindow>.ready(key, window,
      availability: hours.availability, reason: hours.reason, provenance: hours.provenance);
});

final Provider<CurrentInput<PrimeViewWindow>> primeViewStateProvider = Provider<CurrentInput<PrimeViewWindow>>(
    (Ref ref) => settledForKey(ref.watch(primeViewResultProvider), ref.watch(nightPlotInputKeyProvider)));
