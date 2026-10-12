// Months stay explicit so each row reads like the naif0012.tls entry it mirrors.
// ignore_for_file: avoid_redundant_argument_values
import 'ephemeris_time.dart';

/// TAI - UTC for instants from 1972, generated from NAIF naif0012.tls
/// (SHA-256 678e32bdb5a744117a467cd9601cd6b373f0e9bc9bbde1371d5eee39600a039b).
/// IERS Bulletin C 72 (Paris, 6 July 2026) confirms no leap second at the end of
/// December 2026, so the last value is verified until the next undecided date,
/// 2027-07-01. Later instants keep the last value but are marked unverified:
/// one unannounced leap second shifts positions by at most 15 arcsec.
abstract final class LeapSeconds {
  static final DateTime verifiedUntil = DateTime.utc(2027, 7);
  static const String source = 'naif0012.tls; IERS Bulletin C 72 (2026-07-06)';

  static final List<(DateTime, int)> _table = <(DateTime, int)>[
    (DateTime.utc(1972, 1), 10),
    (DateTime.utc(1972, 7), 11),
    (DateTime.utc(1973, 1), 12),
    (DateTime.utc(1974, 1), 13),
    (DateTime.utc(1975, 1), 14),
    (DateTime.utc(1976, 1), 15),
    (DateTime.utc(1977, 1), 16),
    (DateTime.utc(1978, 1), 17),
    (DateTime.utc(1979, 1), 18),
    (DateTime.utc(1980, 1), 19),
    (DateTime.utc(1981, 7), 20),
    (DateTime.utc(1982, 7), 21),
    (DateTime.utc(1983, 7), 22),
    (DateTime.utc(1985, 7), 23),
    (DateTime.utc(1988, 1), 24),
    (DateTime.utc(1990, 1), 25),
    (DateTime.utc(1991, 1), 26),
    (DateTime.utc(1992, 7), 27),
    (DateTime.utc(1993, 7), 28),
    (DateTime.utc(1994, 7), 29),
    (DateTime.utc(1996, 1), 30),
    (DateTime.utc(1997, 7), 31),
    (DateTime.utc(1999, 1), 32),
    (DateTime.utc(2006, 1), 33),
    (DateTime.utc(2009, 1), 34),
    (DateTime.utc(2012, 7), 35),
    (DateTime.utc(2015, 7), 36),
    (DateTime.utc(2017, 1), 37),
  ];

  /// The offset covering [utc], and whether it is verified. Instants before
  /// 1972 are not supported.
  static ({UtcTaiOffset offset, bool verified}) at(DateTime utc) {
    if (!utc.isUtc) throw ArgumentError('An explicit UTC instant is required');
    if (utc.isBefore(_table.first.$1)) throw RangeError('UTC before 1972 is not supported');
    for (int i = _table.length - 1; i >= 0; i--) {
      final (DateTime start, int seconds) = _table[i];
      if (utc.isBefore(start)) continue;
      if (i < _table.length - 1) {
        return (offset: UtcTaiOffset(startUtc: start, endUtc: _table[i + 1].$1, seconds: seconds, source: source), verified: true);
      }
      if (utc.isBefore(verifiedUntil)) {
        return (offset: UtcTaiOffset(startUtc: start, endUtc: verifiedUntil, seconds: seconds, source: source), verified: true);
      }
      return (
        offset: UtcTaiOffset(
            startUtc: verifiedUntil, endUtc: DateTime.utc(2200), seconds: seconds, source: '$source; unverified extension'),
        verified: false,
      );
    }
    throw StateError('unreachable');
  }
}
