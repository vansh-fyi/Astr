import 'package:equatable/equatable.dart';
import 'geo_location.dart';
import 'observer_timezone.dart';

class AstrContext extends Equatable {

  const AstrContext({
    required this.selectedDate,
    required this.location,
    this.isCurrentLocation = true,
    this.isCurrentTime = true,
    this.generation = 0,
  });
  final DateTime selectedDate;
  final GeoLocation location;
  final bool isCurrentLocation;
  final bool isCurrentTime;
  final int generation;

  String get timezone => observerTimezone(location).name;
  DateTime get localTime => observerTime(location, selectedDate);

  AstrContext copyWith({
    DateTime? selectedDate,
    GeoLocation? location,
    bool? isCurrentLocation,
    bool? isCurrentTime,
    int? generation,
  }) {
    return AstrContext(
      selectedDate: selectedDate ?? this.selectedDate,
      location: location ?? this.location,
      isCurrentLocation: isCurrentLocation ?? this.isCurrentLocation,
      isCurrentTime: isCurrentTime ?? this.isCurrentTime,
      generation: generation ?? this.generation,
    );
  }

  @override
  List<Object?> get props => <Object?>[selectedDate, location, isCurrentLocation, isCurrentTime, generation];
}
