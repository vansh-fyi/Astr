import 'package:flutter/foundation.dart';

import '../../../../core/providers/observer_input_provider.dart';
import '../../../dashboard/presentation/providers/sky_verdict_provider.dart' show NightSkyState;
import 'daily_forecast.dart';

/// One night of the Forecast list: a member of the same night-keyed family Home reads
/// (`skyNightStateStateFamily`), plus the weather at the night's 22:00 for its cloud value.
///
/// Nothing here rates, rounds or words anything. The screen puts [state] into Home's words, and a
/// night's selectability is read from the state's own `weatherUsable`, so a night the forecast
/// cannot supply is a static row that can never select a night (D-05).
@immutable
class ForecastNight {
  const ForecastNight({
    required this.frameDate,
    required this.instant,
    required this.state,
    required this.weather,
  });

  /// The night's frame date: the UTC midnight of its civil date, the key of every night-keyed family.
  final DateTime frameDate;

  /// The night's 22:00 in the place's time zone (the instant the shared context selects and the
  /// cloud value is read at), or null when the place's time zone cannot be resolved.
  final DateTime? instant;

  /// The night's astronomical state, keyed; another place's or night's state is never in it.
  final CurrentInput<NightSkyState> state;

  /// The forecast cloud at [instant], decided by the shared weather eligibility.
  final CurrentInput<ForecastWeather> weather;

  /// The night's state, when it has settled to a value.
  NightSkyState? get sky => state.value;

  /// Waiting for a value: the state is pending, or it has settled but the weather at [instant] has not.
  bool get loading => state.isLoading || (sky != null && weather.isLoading);

  /// The night has no state to give (a date that is not supported, a zone or night that failed).
  bool get failed => !loading && sky == null;

  /// The night's weather is usable for the whole night, so the row may select it. A night with no
  /// usable weather, a failed night and a pending one are never selectable.
  bool get selectable {
    final NightSkyState? s = sky;
    return !loading && s != null && s.weatherUsable && !s.cloudFree && instant != null;
  }

  /// The cloud value shown, only for a night whose own weather is in its state.
  ForecastWeather? get cloud {
    final NightSkyState? s = sky;
    return s == null || s.cloudFree ? null : weather.value;
  }

  /// The one limit that explains a missing weather value, or null when the cloud value is shown. A
  /// night with no usable weather names the night's own weather limit; a covered night whose 22:00
  /// reading is missing names that reading's limit.
  InputLimit? get note {
    final NightSkyState? s = sky;
    if (s == null || loading) return null;
    if (s.cloudFree || !s.weatherUsable) {
      return s.weatherLimit ?? const InputLimit(GuidanceInput.weather, InputLimitation.unsupported, retryable: false);
    }
    if (weather.value != null) return null;
    return weather.limits.firstOrNull ??
        const InputLimit(GuidanceInput.weather, InputLimitation.notCovered, retryable: false);
  }

  /// Every limit that withholds the night's state, for a failed night.
  List<InputLimit> get limits => state.limits;
}
