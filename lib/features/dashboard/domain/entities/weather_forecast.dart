import 'package:equatable/equatable.dart';

import 'hourly_forecast.dart';

/// The provider grid cell a forecast was computed for. Its coordinates can
/// differ from the requested location by up to half a cell.
class WeatherGrid extends Equatable {
  const WeatherGrid({required this.latitude, required this.longitude, this.elevationM});

  final double latitude;
  final double longitude;

  /// Terrain elevation the provider used for this cell, in metres; null when unknown.
  final double? elevationM;

  String get id => '$latitude:$longitude';

  @override
  List<Object?> get props => <Object?>[latitude, longitude, elevationM];
}

/// Hourly weather for one location together with its provider grid cell.
class WeatherForecast extends Equatable {
  const WeatherForecast({required this.hours, required this.grid});

  final List<HourlyForecast> hours;
  final WeatherGrid grid;

  @override
  List<Object?> get props => <Object?>[hours, grid];
}
