import 'package:equatable/equatable.dart';

import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';

/// The local hour each forecast night samples, as the forecast always has.
/// Phase 19's shared nightly sky-state model replaces this one-hour sample.
const int kForecastNightHour = 22;

/// The number of nights the forecast lists, starting at the selected night.
const int kForecastNights = 7;

/// The weather at a forecast night's sampled hour.
class ForecastWeather extends Equatable {
  const ForecastWeather({required this.cloudCover, this.weatherCode});

  /// Cloud cover, 0 to 100 %.
  final double cloudCover;

  /// The provider's WMO weather code; null when it sent none.
  final int? weatherCode;

  @override
  List<Object?> get props => <Object?>[cloudCover, weatherCode];
}

/// The zone input to the forecast's ratings, as the shared zone guidance
/// decided it for this place. Absence is never Zone 1.
class ForecastZone extends Equatable {
  /// The zone for this place has not settled.
  const ForecastZone.pending()
      : pending = true,
        visibilityIndex = null,
        limit = null,
        availability = null,
        reason = null;

  /// A valid measurement: its zone index, 1 to 9.
  const ForecastZone.usable(int this.visibilityIndex, {this.availability, this.reason})
      : pending = false,
        limit = null;

  /// The zone withholds the ratings, for [limit].
  const ForecastZone.withheld(InputLimit this.limit, {this.availability, this.reason})
      : pending = false,
        visibilityIndex = null;

  final bool pending;
  final int? visibilityIndex;
  final InputLimit? limit;

  /// The zone envelope's availability and reason, kept.
  final Availability? availability;
  final FailureReason? reason;

  @override
  List<Object?> get props => <Object?>[pending, visibilityIndex, limit, availability, reason];
}

/// One forecast night. Each fact stands on its own and keeps its source's
/// availability, reason and provenance: the weather at the sampled hour, the
/// Moon's illuminated fraction and the 1 to 5 rating. The rating depends on
/// the weather, the Moon and the zone, so it exists only when all three are
/// valid; otherwise it is pending, or failed with one limit per withholding
/// input (a failed Moon is the rating's error). A missing input is never a
/// clear sky, a moonless night or Zone 1.
class ForecastDayState {
  const ForecastDayState({
    required this.night,
    required this.weather,
    required this.moon,
    required this.rating,
  });

  /// The sampled instant: [kForecastNightHour] at the place, in its time zone.
  final DateTime night;
  final CurrentInput<ForecastWeather> weather;

  /// The Moon's illuminated fraction, 0 to 1. A failure is never 0.
  final CurrentInput<double> moon;
  final CurrentInput<int> rating;
}

/// A night of the legacy list adapter: only fully rated nights, as the screen
/// used to show them. Kept for the screen until it reads [ForecastDayState].
class DailyForecast extends Equatable {
  const DailyForecast({
    required this.date,
    required this.cloudCoverAvg,
    required this.moonIllumination,
    required this.weatherCode,
    required this.starRating,
  });
  final DateTime date;
  final double cloudCoverAvg;
  final double moonIllumination; // 0.0 to 1.0
  final int? weatherCode; // Open-Meteo WMO code
  final int starRating; // 1-5 scale

  bool get isGoodNight => starRating >= 4;

  @override
  List<Object?> get props => <Object?>[
        date,
        cloudCoverAvg,
        moonIllumination,
        weatherCode,
        starRating,
      ];
}
