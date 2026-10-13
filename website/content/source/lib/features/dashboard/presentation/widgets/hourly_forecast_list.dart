import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/design/astr_list.dart';
import '../../domain/entities/hourly_forecast.dart';

class HourlyForecastList extends StatelessWidget {
  const HourlyForecastList(
      {super.key, required this.forecasts, this.maxItems = 24});
  final List<HourlyForecast> forecasts;
  final int maxItems;
  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    return AstrHourlyList(
        hours: forecasts
            .where((HourlyForecast f) =>
                f.time.isAfter(now.subtract(const Duration(minutes: 30))))
            .take(maxItems)
            .map((HourlyForecast f) => AstrHour(
                time: DateFormat.Hm().format(f.time),
                cloud: '${f.cloudCover.round()}%',
                temperature: '${f.temperatureC.round()}°',
                wind: '${f.windSpeedKph.round()} km/h',
                seeing: f.seeingLabel,
                now: _isCurrentHour(f.time, now)))
            .toList());
  }

  bool _isCurrentHour(DateTime time, DateTime now) =>
      time.hour == now.hour &&
      time.day == now.day &&
      time.month == now.month &&
      time.year == now.year;
}
