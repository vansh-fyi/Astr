import 'package:equatable/equatable.dart';

/// The provider grid cell an air-quality forecast was computed for. Its coordinates can differ from
/// the requested location by up to half a cell.
class AirQualityGrid extends Equatable {
  /// Creates the grid cell identity from the provider's latitude and longitude.
  const AirQualityGrid({required this.latitude, required this.longitude, this.elevationM});

  /// Grid cell latitude in degrees, as returned by the provider.
  final double latitude;

  /// Grid cell longitude in degrees, as returned by the provider.
  final double longitude;

  /// Terrain elevation the provider used for this cell, in metres; null when unknown.
  final double? elevationM;

  /// The cell identity used as the provenance upstream id.
  String get id => '$latitude:$longitude';

  @override
  List<Object?> get props => <Object?>[latitude, longitude, elevationM];
}

/// One forecast hour of air quality. The two values are independent: either may be null.
class AirQualityHour extends Equatable {
  /// Creates an hour; at least one of [usAqi] and [aod550] is expected to be non-null.
  const AirQualityHour({required this.time, this.usAqi, this.aod550});

  /// Start of the hour, in UTC.
  final DateTime time;

  /// The US AQI (the standard chosen in D-01), 0 to 500. Null means absent or invalid at the
  /// source; zero is never a stand-in for a missing value.
  final int? usAqi;

  /// Aerosol optical depth at 550 nm, dimensionless and at least 0. Null means absent or invalid;
  /// zero is never a stand-in, because a missing AOD is not clean air.
  final double? aod550;

  @override
  List<Object?> get props => <Object?>[time, usAqi, aod550];
}

/// Hourly air quality for one location together with its provider grid cell.
class AirQualityForecast extends Equatable {
  /// Creates a forecast from validated [hours] and the [grid] they belong to.
  const AirQualityForecast({required this.hours, required this.grid});

  /// Retained hours in ascending time order.
  final List<AirQualityHour> hours;

  /// The provider grid cell the hours were computed for.
  final AirQualityGrid grid;

  @override
  List<Object?> get props => <Object?>[hours, grid];
}
