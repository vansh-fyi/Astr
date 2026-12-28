import 'package:equatable/equatable.dart';

import '../../../astronomy/domain/entities/celestial_body.dart';

/// What an event is looking at, so the visibility evaluation knows where to
/// measure altitude.
sealed class EventTarget extends Equatable {
  const EventTarget();
}

/// A solar-system body, for example the Moon or a planet.
final class BodyEventTarget extends EventTarget {
  const BodyEventTarget(this.body);

  final CelestialBody body;

  @override
  List<Object?> get props => <Object?>[body];
}

/// A fixed direction, for example a meteor shower radiant, in degrees.
final class FixedEventTarget extends EventTarget {
  const FixedEventTarget(this.name, this.raDegrees, this.decDegrees);

  final String name;
  final double raDegrees;
  final double decDegrees;

  @override
  List<Object?> get props => <Object?>[name, raDegrees, decDegrees];
}
