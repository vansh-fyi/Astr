import 'event_type.dart';

/// The event types and the UTC span a source declares it can answer.
///
/// The range and types are declared in code by the source and echoed in docs,
/// never inferred from results.
class EventCoverage {
  EventCoverage({
    required Set<EventType> types,
    required this.startUtc,
    required this.endUtc,
  }) : types = Set<EventType>.unmodifiable(types);

  /// The event types the source declares it can produce.
  final Set<EventType> types;

  /// First supported instant, inclusive.
  final DateTime startUtc;

  /// End of the supported span, exclusive.
  final DateTime endUtc;
}
