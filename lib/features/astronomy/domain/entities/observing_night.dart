import 'package:timezone/timezone.dart' as tz;

/// The observing night for a civil date at one observer, per the science
/// specification: sunset to the next sunrise. See docs/astr_sky_synthesis.md §9.
///
/// Each night is framed by local noon on [civilDate] and local noon on the
/// following day, so sunsets after local midnight still belong to the right night.
sealed class ObservingNight {
  const ObservingNight({required this.civilDate, required this.frameStart, required this.frameEnd});

  /// Local calendar date on which the night begins.
  final DateTime civilDate;

  /// Local noon on [civilDate]. All instants are in the observer's timezone.
  final DateTime frameStart;

  /// Local noon on the following day.
  final DateTime frameEnd;

  static (DateTime, DateTime) frame(tz.Location location, DateTime civilDate) => (
        tz.TZDateTime(location, civilDate.year, civilDate.month, civilDate.day, 12),
        tz.TZDateTime(location, civilDate.year, civilDate.month, civilDate.day + 1, 12),
      );
}

/// The Sun is below the horizon for part or all of the frame.
///
/// A missing sunset or sunrise (polar night, or its first and last days) is
/// bounded by the frame and flagged, never replaced by an assumed time.
final class NightInterval extends ObservingNight {
  const NightInterval({
    required super.civilDate,
    required super.frameStart,
    required super.frameEnd,
    required this.start,
    required this.end,
    required this.hasSunset,
    required this.hasSunrise,
  });

  /// Sunset, or [frameStart] when the Sun is already down at local noon.
  final DateTime start;

  /// Next sunrise, or [frameEnd] when the Sun is still down at the next local noon.
  final DateTime end;
  final bool hasSunset;
  final bool hasSunrise;

  bool contains(DateTime instant) => !instant.isBefore(start) && instant.isBefore(end);
}

/// The Sun stays above the horizon for the whole frame (polar day): there is no
/// night and therefore no verdict.
final class NoNight extends ObservingNight {
  const NoNight({required super.civilDate, required super.frameStart, required super.frameEnd});
}

/// Thrown by consumers that cannot proceed without a night interval.
class NoObservingNight implements Exception {
  const NoObservingNight();
  @override
  String toString() => 'The Sun does not set on this date.';
}
