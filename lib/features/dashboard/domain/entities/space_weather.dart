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

/// How NOAA obtained a Kp value for a three-hour UTC bin.
enum KpStatus { observed, estimated, predicted }

/// One planetary Kp forecast row.
class KpBin extends Equatable {
  const KpBin({required this.start, required this.kp, required this.status});

  final DateTime start;
  final double kp;
  final KpStatus status;

  @override
  List<Object?> get props => <Object?>[start, kp, status];
}

/// A contiguous run of NOAA planetary Kp bins in ascending UTC order.
class KpForecast extends Equatable {
  KpForecast(List<KpBin> bins) : bins = List<KpBin>.unmodifiable(bins) {
    if (this.bins.isEmpty) {
      throw const FormatException('Kp forecast has no bins');
    }
    DateTime? previous;
    for (final KpBin bin in this.bins) {
      if (!isBinStart(bin.start) ||
          !bin.kp.isFinite ||
          bin.kp < 0 ||
          bin.kp > 9 ||
          (previous != null &&
              bin.start.difference(previous).inSeconds != binSeconds)) {
        throw const FormatException('Invalid or noncontiguous Kp bin');
      }
      previous = bin.start;
    }
  }

  static const String productId = 'noaa-swpc-planetary-k-index-forecast';
  static const int binSeconds = 10800;
  static const Duration _binDuration = Duration(seconds: binSeconds);

  static bool isBinStart(DateTime time) =>
      time.isUtc &&
      time.microsecondsSinceEpoch % _binDuration.inMicroseconds == 0;

  final List<KpBin> bins;

  DateTime get coveredFrom => bins.first.start;

  /// Exclusive end of the last bin.
  DateTime get coveredUntil => bins.last.start.add(_binDuration);

  /// Finds the containing UTC bin. The forecast's first bin starts on the UTC grid.
  KpBin? binFor(DateTime instant) {
    final Duration elapsed = instant.difference(coveredFrom);
    if (elapsed.isNegative) return null;
    final int index = elapsed.inSeconds ~/ binSeconds;
    return index < bins.length ? bins[index] : null;
  }

  @override
  List<Object?> get props => <Object?>[bins];
}
