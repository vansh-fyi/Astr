import 'package:equatable/equatable.dart';

import '../../../context/domain/entities/observing_night_date.dart';

/// The local hour a forecast row reads its cloud value at and selects: the
/// shared [kObservingNightHour], so a Forecast row selects the same night the
/// top bar names. The row's state is the whole night's (the night-keyed
/// family Home reads), not this one-hour sample.
const int kForecastNightHour = kObservingNightHour;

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
