import 'package:equatable/equatable.dart';

/// Hourly weather forecast data.
///
/// The [isStale] flag marks hours whose fetch time is at least the repository
/// refresh interval (30 minutes) old, or unprovable (FR-09).
class HourlyForecast extends Equatable {

  const HourlyForecast({
    required this.time,
    required this.cloudCover,
    required this.temperatureC,
    required this.humidity,
    required this.windSpeedKph,
    required this.seeingScore,
    required this.seeingLabel,
    this.isStale = false,
    this.lastUpdated,
    this.weatherCode,
    this.jetStreamKph,
  });
  final DateTime time;
  final double cloudCover;
  final double temperatureC;
  final int humidity;
  final double windSpeedKph;
  final int seeingScore;
  final String seeingLabel;

  /// Whether this hour is due for refresh under the 30-minute policy (FR-09).
  final bool isStale;
  final DateTime? lastUpdated;
  final int? weatherCode;

  /// Wind at 250 hPa, near the jet stream, in km/h; null when not known.
  final double? jetStreamKph;

  /// Creates a copy with optionally modified fields.
  HourlyForecast copyWith({
    DateTime? time,
    double? cloudCover,
    double? temperatureC,
    int? humidity,
    double? windSpeedKph,
    int? seeingScore,
    String? seeingLabel,
    bool? isStale,
    DateTime? lastUpdated,
    int? weatherCode,
    double? jetStreamKph,
  }) {
    return HourlyForecast(
      time: time ?? this.time,
      cloudCover: cloudCover ?? this.cloudCover,
      temperatureC: temperatureC ?? this.temperatureC,
      humidity: humidity ?? this.humidity,
      windSpeedKph: windSpeedKph ?? this.windSpeedKph,
      seeingScore: seeingScore ?? this.seeingScore,
      seeingLabel: seeingLabel ?? this.seeingLabel,
      isStale: isStale ?? this.isStale,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      weatherCode: weatherCode ?? this.weatherCode,
      jetStreamKph: jetStreamKph ?? this.jetStreamKph,
    );
  }

  @override
  List<Object?> get props => <Object?>[time, cloudCover, temperatureC, humidity, windSpeedKph, seeingScore, seeingLabel, isStale, lastUpdated, weatherCode, jetStreamKph];
}
