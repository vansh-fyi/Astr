import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/utils/astr_sky_model.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/hourly_forecast.dart';

/// The hourly weather rows on the shared [AstrHourlyList]: the hours of the
/// [night] when it is given, else from [from] (the selected time; the current
/// time when null) onwards. Hours read in the observed place's time zone when
/// [location] is given, never the phone's. The hour holding the current instant
/// keeps an accent wash and no word. Cloud and seeing are tinted by the sky
/// model's cut-offs and the seeing bands; the value text stays beside the tint.
class HourlyForecastList extends StatelessWidget {
  const HourlyForecastList(
      {super.key, required this.forecasts, this.maxItems = 24, this.location, this.from, this.night});
  final List<HourlyForecast> forecasts;
  final int maxItems;

  /// The night to show, sunset to sunrise: only hours from the sunset to before
  /// the sunrise are listed, none before or after. Without it the list starts
  /// at [from] and holds [maxItems] hours.
  final NightInterval? night;
  final GeoLocation? location;
  final DateTime? from;
  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final DateTime start = from ?? now;
    String label(DateTime t) => DateFormat.Hm().format(location == null ? t : observerTime(location!, t));
    final NightInterval? n = night;
    final Iterable<HourlyForecast> shown = n != null
        ? forecasts.where((HourlyForecast f) => !f.time.isBefore(n.start) && f.time.isBefore(n.end))
        : forecasts
            .where((HourlyForecast f) => f.time.isAfter(start.subtract(const Duration(minutes: 30))))
            .take(maxItems);
    return AstrHourlyList(
        hours: shown
            .map((HourlyForecast f) => AstrHour(
                time: label(f.time),
                cloud: '${f.cloudCover.round()}%',
                temperature: '${f.temperatureC.round()}°',
                wind: '${f.windSpeedKph.round()} km/h',
                seeing: f.seeingLabel,
                cloudColor: _cloudColor(f.cloudCover),
                seeingColor: _seeingColor(f.seeingScore),
                now: _isCurrentHour(f.time, now)))
            .toList());
  }

  /// Cloud tint from the sky model's own cut-offs, as design-system tones: at
  /// most the Milky Way limit is low (Aurora Green), up to the usable limit is
  /// high (Sodium airglow) and above that is very high (Oxygen airglow).
  static Color _cloudColor(double percent) => percent <= AstrSkyModel.cloudMilkyWayMax * 100
      ? AstrTone.auroraGreen.color
      : percent <= AstrSkyModel.cloudUsableMax * 100
          ? AstrTone.sodiumAirglow.color
          : AstrTone.oxygenAirglow.color;

  /// Seeing tint by its label bands: Good and Excellent (7 to 10) Aurora Green,
  /// Fair (5 to 6) Sodium airglow, Poor and below Oxygen airglow.
  static Color _seeingColor(int score) => score >= 7
      ? AstrTone.auroraGreen.color
      : score >= 5
          ? AstrTone.sodiumAirglow.color
          : AstrTone.oxygenAirglow.color;

  /// The forecast hour holding [now], compared as instants.
  bool _isCurrentHour(DateTime time, DateTime now) =>
      !now.isBefore(time) && now.isBefore(time.add(const Duration(hours: 1)));
}
