import 'dart:math' as math;

/// A caller-supplied, bounded UTC/TAI offset from a verified leap-second source.
/// This does not extend the last known offset indefinitely into the future.
class UtcTaiOffset {
  UtcTaiOffset(
      {required this.startUtc,
      required this.endUtc,
      required this.seconds,
      required this.source}) {
    if (!startUtc.isUtc ||
        !endUtc.isUtc ||
        !startUtc.isBefore(endUtc) ||
        startUtc.isBefore(DateTime.utc(1972)) ||
        source.trim().isEmpty ||
        seconds < 10) {
      throw ArgumentError('Invalid post-1972 UTC/TAI offset interval');
    }
  }

  final DateTime startUtc;
  final DateTime endUtc;
  final int seconds;
  final String source;
}

/// Prototype NAIF DELTET model, using the constants in naif0012.tls.
/// This is SPICE-model parity, not a higher-precision relativistic time model.
/// UTC leap-second instants (:60) cannot be represented by Dart DateTime.
class EphemerisTime {
  static final DateTime _j2000CalendarNoon = DateTime.utc(2000, 1, 1, 12);

  static double utcToTdbSeconds(DateTime utc, UtcTaiOffset offset) {
    if (!utc.isUtc) throw ArgumentError('An explicit UTC instant is required');
    if (utc.isBefore(offset.startUtc) || !utc.isBefore(offset.endUtc)) {
      throw StateError('UTC/TAI offset is not verified for this instant');
    }
    final double utcSeconds =
        utc.difference(_j2000CalendarNoon).inMicroseconds / 1e6;
    return ttToTdbSeconds(utcSeconds + offset.seconds + 32.184);
  }

  /// TT and TDB are uniform seconds from their respective J2000 calendar noons.
  static double ttToTdbSeconds(double ttSeconds) {
    if (!ttSeconds.isFinite) throw ArgumentError.value(ttSeconds, 'ttSeconds');
    double tdb = ttSeconds;
    // Fixed-point inversion of TDB - TT = K sin(M + EB sin(M)); M uses TDB.
    for (int i = 0; i < 3; i++) {
      final double m = 6.239996 + 1.99096871e-7 * tdb;
      tdb = ttSeconds + 1.657e-3 * math.sin(m + 1.671e-2 * math.sin(m));
    }
    return tdb;
  }
}
