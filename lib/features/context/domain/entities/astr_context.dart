import 'package:equatable/equatable.dart';
import 'geo_location.dart';
import 'observer_timezone.dart';

/// How the observer location was chosen. A stored fix is never a current fix.
enum SelectionOrigin {
  /// A fresh device fix acquired for this open or resume.
  currentFix,

  /// A place the user picked or searched for.
  manual,

  /// The stored last-known fix, chosen explicitly by the user.
  lastKnown,
}

class AstrContext extends Equatable {

  const AstrContext({
    required this.selectedDate,
    required this.location,
    this.origin = SelectionOrigin.currentFix,
    this.isCurrentTime = true,
    this.generation = 0,
  });
  final DateTime selectedDate;
  final GeoLocation location;
  final SelectionOrigin origin;
  final bool isCurrentTime;
  final int generation;

  bool get isCurrentLocation => origin == SelectionOrigin.currentFix;
  String get timezone => observerTimezone(location).name;
  DateTime get localTime => observerTime(location, selectedDate);

  AstrContext copyWith({
    DateTime? selectedDate,
    GeoLocation? location,
    SelectionOrigin? origin,
    bool? isCurrentTime,
    int? generation,
  }) {
    return AstrContext(
      selectedDate: selectedDate ?? this.selectedDate,
      location: location ?? this.location,
      origin: origin ?? this.origin,
      isCurrentTime: isCurrentTime ?? this.isCurrentTime,
      generation: generation ?? this.generation,
    );
  }

  @override
  List<Object?> get props => <Object?>[selectedDate, location, origin, isCurrentTime, generation];
}
