import '../entities/event_coverage.dart';
import '../entities/event_source_outcome.dart';

/// A source of celestial events, computed on device from Astr's own
/// calculations (D-01). The domain names no third-party feed and no shipped
/// catalogue; a JPL-backed source implements this interface.
abstract interface class ICelestialEventSource {
  /// The types and span this source declares it can answer.
  EventCoverage get coverage;

  /// Events for the half-open span `[startUtc, endUtc)`.
  Future<EventSourceOutcome> eventsBetween({
    required DateTime startUtc,
    required DateTime endUtc,
  });
}
