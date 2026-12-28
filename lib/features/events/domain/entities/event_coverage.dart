import 'event_type.dart';

/// The answer to "can this source answer that query".
enum EventCoverageCheck {
  /// The span is inside the declared range and any queried type is declared.
  supported,

  /// The requested span reaches outside the declared range.
  dateUnsupported,

  /// A queried type is outside the declared set.
  typeNotDeclared,
}

/// The event types and the UTC span a source declares it can answer.
///
/// The range and types are declared in code by the source and echoed in docs,
/// never inferred from results. A query outside them is therefore reported as
/// unsupported, never as an empty list: a source whose coverage declares no
/// meteor showers never returns one, and a span outside the range is not a
/// quiet period.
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

  /// Whether [type] is in the declared set.
  bool supports(EventType type) => types.contains(type);

  /// Whether the half-open span `[startUtc, endUtc)` (and, when given, [type])
  /// is covered. A type outside the declared set is checked first.
  ///
  /// Throws [ArgumentError] for an empty or reversed span.
  EventCoverageCheck check(DateTime startUtc, DateTime endUtc,
      {EventType? type}) {
    if (!startUtc.isBefore(endUtc)) {
      throw ArgumentError.value(
          startUtc, 'startUtc', 'must be before endUtc ($endUtc)');
    }
    if (type != null && !supports(type)) {
      return EventCoverageCheck.typeNotDeclared;
    }
    if (startUtc.isBefore(this.startUtc) || endUtc.isAfter(this.endUtc)) {
      return EventCoverageCheck.dateUnsupported;
    }
    return EventCoverageCheck.supported;
  }
}
