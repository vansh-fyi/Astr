import 'package:equatable/equatable.dart';

class GeoLocation extends Equatable {

  const GeoLocation({
    required this.latitude,
    required this.longitude,
    this.name,
    this.placeName,
  });
  final double latitude;
  final double longitude;
  final String? name;
  final String? placeName;

  /// Matches the coordinate tolerance used to select a saved place.
  bool matchesCoordinates(double latitude, double longitude) =>
      (this.latitude - latitude).abs() < _coordinateTolerance &&
      (this.longitude - longitude).abs() < _coordinateTolerance;

  static const double _coordinateTolerance = 0.0001;

  @override
  List<Object?> get props => <Object?>[latitude, longitude, name, placeName];

  GeoLocation copyWith({
    double? latitude,
    double? longitude,
    String? name,
    String? placeName,
  }) {
    return GeoLocation(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      name: name ?? this.name,
      placeName: placeName ?? this.placeName,
    );
  }
}
