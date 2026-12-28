import 'package:equatable/equatable.dart';

import 'event_kind.dart';
import 'event_target.dart';
import 'event_type.dart';

/// One celestial event, defined entirely in UTC instants.
///
/// An informational event has no viewing window ([allowedStartUtc] and
/// [allowedEndUtc] are null). Every other kind carries a half-open allowed
/// window `[allowedStartUtc, allowedEndUtc)`.
class CelestialEvent extends Equatable {
  CelestialEvent({
    required this.id,
    required this.type,
    required this.kind,
    required this.name,
    required this.occurrenceUtc,
    this.allowedStartUtc,
    this.allowedEndUtc,
    Iterable<EventTarget> targets = const <EventTarget>[],
    this.detail,
  })  : targets = List<EventTarget>.unmodifiable(targets),
        assert(occurrenceUtc.isUtc, 'occurrenceUtc must be a UTC instant'),
        assert(
          kind == EventKind.informational ||
              (allowedStartUtc != null &&
                  allowedEndUtc != null &&
                  allowedStartUtc.isBefore(allowedEndUtc)),
          'A non-informational event needs an allowed window with start before end',
        );

  /// Stable identity, the same for the same event across recomputation.
  final String id;
  final EventType type;
  final EventKind kind;

  /// The display name, for example Full Moon.
  final String name;

  /// The exact instant of the event (the peak, for a multi-night event).
  final DateTime occurrenceUtc;

  /// Start of the allowed viewing window; null for an informational event.
  final DateTime? allowedStartUtc;

  /// End (exclusive) of the allowed viewing window; null for an informational
  /// event.
  final DateTime? allowedEndUtc;

  /// What the event looks at, used by the visibility evaluation.
  final List<EventTarget> targets;

  /// An optional figure for the event, for example a shower's zenithal hourly
  /// rate.
  final double? detail;

  /// Whether the visibility evaluation rates this event.
  bool get isRateable => kind.isRateable;

  @override
  List<Object?> get props => <Object?>[
        id,
        type,
        kind,
        name,
        occurrenceUtc,
        allowedStartUtc,
        allowedEndUtc,
        targets,
        detail,
      ];
}
