import 'package:equatable/equatable.dart';

/// One daily value of NOAA SWPC's 10.7 cm solar radio flux.
class SolarFluxDay extends Equatable {
  /// Creates a day from its UTC [time] and its flux [sfu] in solar flux units.
  const SolarFluxDay({required this.time, required this.sfu});

  /// The observation stamp, in UTC.
  final DateTime time;

  /// The 10.7 cm flux in solar flux units (1 sfu = 10^-22 W m^-2 Hz^-1).
  final double sfu;

  @override
  List<Object?> get props => <Object?>[time, sfu];
}

/// The trailing daily 10.7 cm flux series of NOAA's `10cm-flux-30-day` product (D-22).
///
/// The input of the airglow term is [mean30]. A series shorter than [minDays] is not constructible,
/// so a mean over a handful of days can never pass as a 30 day mean.
class SolarFlux30Day extends Equatable {
  /// Creates the series from [days] in ascending time order.
  ///
  /// Throws [ArgumentError] when there are fewer than [minDays] days or any value is not a finite
  /// positive number. Range and ordering checks on untrusted input belong to the datasource.
  SolarFlux30Day(List<SolarFluxDay> days) : days = List<SolarFluxDay>.unmodifiable(days) {
    if (days.length < minDays) {
      throw ArgumentError.value(days.length, 'days', 'A 30 day flux series needs at least $minDays days');
    }
    for (final SolarFluxDay day in days) {
      if (!day.sfu.isFinite || day.sfu <= 0) {
        throw ArgumentError.value(day.sfu, 'days', 'A flux value must be finite and positive');
      }
    }
  }

  /// Fewest days a series may hold. A proposal (reversible: this one constant), matching the lower
  /// bound the datasource enforces on a response.
  static const int minDays = 20;

  /// The NOAA product this series comes from, used as the provenance upstream identity.
  static const String productId = 'noaa-swpc-10cm-flux-30-day';

  /// The days in ascending time order.
  final List<SolarFluxDay> days;

  /// The provenance upstream id: the product, since the request has no other parameter.
  String get id => productId;

  /// The arithmetic mean of the daily values, in sfu: the airglow input F30.
  double get mean30 {
    double sum = 0;
    for (final SolarFluxDay day in days) {
      sum += day.sfu;
    }
    return sum / days.length;
  }

  @override
  List<Object?> get props => <Object?>[days];
}
