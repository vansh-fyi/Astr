import 'package:equatable/equatable.dart';

/// RED skeleton: behaviour not yet implemented.
class SolarFluxDay extends Equatable {
  const SolarFluxDay({required this.time, required this.sfu});
  final DateTime time;
  final double sfu;
  @override
  List<Object?> get props => <Object?>[time, sfu];
}

/// RED skeleton.
class SolarFlux30Day extends Equatable {
  SolarFlux30Day(this.days);
  static const String productId = '';
  final List<SolarFluxDay> days;
  String get id => '';
  double get mean30 => 0;
  @override
  List<Object?> get props => <Object?>[days];
}
