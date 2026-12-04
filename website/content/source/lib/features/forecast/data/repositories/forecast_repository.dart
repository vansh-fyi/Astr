import 'package:fpdart/fpdart.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../../astronomy/domain/repositories/i_astro_engine.dart';
import '../../domain/entities/daily_forecast.dart';
import '../../domain/logic/forecast_logic.dart';
import '../../domain/repositories/i_forecast_repository.dart';

/// Forecast nights from the inputs as they stand. The weather arrives already
/// decided per night (the shared weather eligibility); the Moon is calculated
/// here; the rating keeps the existing formula and runs only when all three
/// inputs are valid. Phase 19 replaces the one-hour sample with the shared
/// nightly model; this adapter only keeps availability and identity truthful.
class ForecastRepository implements IForecastRepository {
  ForecastRepository(this._astroEngine, this._forecastLogic);
  final IAstroEngine _astroEngine;
  final ForecastLogic _forecastLogic;

  @override
  Future<DataEnvelope<List<ForecastDayState>>> getForecastData({
    required ObserverInputKey? key,
    required List<DateTime> nights,
    required List<CurrentInput<ForecastWeather>> weather,
    required ForecastZone zone,
  }) async {
    assert(weather.length == nights.length, 'one weather fact per night');
    // Each night's Moon on its own: one failure never erases another night.
    final List<CurrentInput<double>> moons =
        await Future.wait(<Future<CurrentInput<double>>>[for (final DateTime night in nights) _moonAt(key, night)]);
    final List<ForecastDayState> days = <ForecastDayState>[
      for (int i = 0; i < nights.length; i++)
        ForecastDayState(
          night: nights[i],
          weather: weather[i],
          moon: moons[i],
          rating: _rating(key, weather[i], moons[i], zone),
        ),
    ];
    // Every night reads the same weather envelope; keep its provenance and reason.
    CurrentInput<ForecastWeather>? source;
    for (final CurrentInput<ForecastWeather> w in weather) {
      if (w.provenance != null || w.reason != null) {
        source = w;
        break;
      }
    }
    final bool complete = days.isNotEmpty && days.every((ForecastDayState d) => d.rating.hasValue);
    final bool anyFact = days.any((ForecastDayState d) => d.weather.hasValue || d.moon.hasValue);
    return DataEnvelope<List<ForecastDayState>>(
      availability: complete
          ? Availability.available
          : anyFact
              ? Availability.partial
              : Availability.unavailable,
      payload: days,
      provenance: source?.provenance,
      reason: source?.reason,
    );
  }

  /// The geocentric phase at the sampled instant has its own coverage.
  Future<CurrentInput<double>> _moonAt(ObserverInputKey? key, DateTime night) async {
    try {
      final Either<Failure, MoonPhaseInfo> result = await _astroEngine.getMoonPhaseInfo(time: night.toUtc());
      return result.fold(
        (Failure failure) => _withheldMoon(key, failure),
        (MoonPhaseInfo info) {
          final double f = info.illumination;
          if (!f.isFinite || f < 0 || f > 1) {
            return _withheldMoon(key, const CalculationFailure('Moon illumination out of range.'));
          }
          return CurrentInput<double>.ready(key, f, availability: Availability.available);
        },
      );
    } on Object catch (error) {
      return _withheldMoon(key, error);
    }
  }

  CurrentInput<double> _withheldMoon(ObserverInputKey? key, Object failure) {
    final InputLimitation limitation = switch (failure) {
      AstroDateUnsupportedFailure() => InputLimitation.unsupported,
      AstroVerifiedHeightRequiredFailure() => InputLimitation.heightRequired,
      _ => InputLimitation.calculationFailed,
    };
    final bool unsupported = limitation == InputLimitation.unsupported;
    return CurrentInput<double>.failed(key, failure,
        availability: unsupported ? Availability.missingCoverage : Availability.unavailable,
        reason: unsupported ? FailureReason.unsupportedRequest : null,
        limits: <InputLimit>[
          InputLimit(GuidanceInput.moonPhase, limitation,
              retryable: failure is AstroCalculationFailure && failure.recoverable),
        ]);
  }

  /// The rating needs valid weather, Moon and zone. Any withheld input makes
  /// it failed, with one limit per withholding input; otherwise any pending
  /// input keeps it pending.
  /// It carries the weather's availability, reason and provenance.
  CurrentInput<int> _rating(
      ObserverInputKey? key, CurrentInput<ForecastWeather> weather, CurrentInput<double> moon, ForecastZone zone) {
    final List<InputLimit> limits = <InputLimit>[
      ...weather.limits,
      if (zone.limit != null) zone.limit!,
      ...moon.limits,
    ];
    final Object? error = moon.error ?? (weather.limits.isEmpty ? weather.error : null);
    if (limits.isNotEmpty || error != null) {
      return CurrentInput<int>.failed(key, error,
          availability: weather.availability, reason: weather.reason, provenance: weather.provenance, limits: limits);
    }
    final ForecastWeather? w = weather.value;
    final double? illumination = moon.value;
    final int? zoneIndex = zone.visibilityIndex;
    if (w == null || illumination == null || zoneIndex == null) return CurrentInput<int>.pending(key);
    return CurrentInput<int>.ready(
      key,
      _forecastLogic.calculateStarRating(
          cloudCoverAvg: w.cloudCover, moonIllumination: illumination, bortleScale: zoneIndex),
      availability: weather.availability,
      reason: weather.reason,
      provenance: weather.provenance,
    );
  }
}
