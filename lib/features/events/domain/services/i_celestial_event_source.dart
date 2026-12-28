import '../entities/event_coverage.dart';
import '../entities/event_source_outcome.dart';

/// A source of celestial events, computed on device from Astr's own
/// calculations (D-01). The domain names no third-party feed and no shipped
/// catalogue; a JPL-backed source implements this interface.
abstract interface class ICelestialEventSource {
  /// The types and span this source declares it can answer, fixed in code.
  EventCoverage get coverage;

  /// Events for the half-open span `[startUtc, endUtc)`.
  ///
  /// Returns every event whose occurrence (an informational event) or allowed
  /// window (any other kind) overlaps the span, not only events that occur
  /// inside it.
  ///
  /// - [EventsDateUnsupported] when the span is outside [coverage].
  /// - [EventsFailure] for a recoverable or non-recoverable failure.
  /// - [EventsComputed] otherwise, possibly empty: an empty period is a
  ///   computed answer, never a failure.
  Future<EventSourceOutcome> eventsBetween({
    required DateTime startUtc,
    required DateTime endUtc,
  });
}
