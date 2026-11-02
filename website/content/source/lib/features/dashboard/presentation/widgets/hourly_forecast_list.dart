import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/design/astr_list.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../../context/domain/entities/observer_timezone.dart';
import '../../domain/entities/hourly_forecast.dart';

/// The hourly weather rows on the shared [AstrHourlyList], from [from] (the
/// selected time; the current time when null) onwards. Hours read in the
/// observed place's time zone when [location] is given, never the phone's;
/// the Now row is the hour holding the current instant.
class HourlyForecastList extends StatelessWidget {
  const HourlyForecastList(
      {super.key, required this.forecasts, this.maxItems = 24, this.location, this.from});
  final List<HourlyForecast> forecasts;
  final int maxItems;
  final GeoLocation? location;
  final DateTime? from;
  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final DateTime start = from ?? now;
    String label(DateTime t) => DateFormat.Hm().format(location == null ? t : observerTime(location!, t));
    return AstrHourlyList(
        hours: forecasts
            .where((HourlyForecast f) =>
                f.time.isAfter(start.subtract(const Duration(minutes: 30))))
            .take(maxItems)
            .map((HourlyForecast f) => AstrHour(
                time: label(f.time),
                cloud: '${f.cloudCover.round()}%',
                temperature: '${f.temperatureC.round()}°',
                wind: '${f.windSpeedKph.round()} km/h',
                seeing: f.seeingLabel,
                now: _isCurrentHour(f.time, now)))
            .toList());
  }

  /// The forecast hour holding [now], compared as instants.
  bool _isCurrentHour(DateTime time, DateTime now) =>
      !now.isBefore(time) && now.isBefore(time.add(const Duration(hours: 1)));
}
