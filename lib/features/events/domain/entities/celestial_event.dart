import 'package:equatable/equatable.dart';

import 'event_kind.dart';
import 'event_target.dart';
import 'event_type.dart';

/// Half the viewing window of an instant event: the window is the occurrence
/// plus or minus this long.
const Duration kInstantWindowHalfWidth = Duration(hours: 12);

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

  /// An event that is an instant only: no viewing window and no rating.
  factory CelestialEvent.informational({
    required String id,
    required EventType type,
    required String name,
    required DateTime occurrenceUtc,
    Iterable<EventTarget> targets = const <EventTarget>[],
    double? detail,
  }) =>
      CelestialEvent(
        id: id,
        type: type,
        kind: EventKind.informational,
        name: name,
        occurrenceUtc: occurrenceUtc,
        targets: targets,
        detail: detail,
      );

  /// An instant with a viewing window of [occurrenceUtc] plus or minus
  /// [kInstantWindowHalfWidth], narrowed by [notBeforeUtc] and [notAfterUtc]
  /// when supplied. A bound looser than the 12 hours never widens the window.
  factory CelestialEvent.instantWindow({
    required String id,
    required EventType type,
    required String name,
    required DateTime occurrenceUtc,
    DateTime? notBeforeUtc,
    DateTime? notAfterUtc,
    Iterable<EventTarget> targets = const <EventTarget>[],
    double? detail,
  }) {
    final DateTime widestStart =
        occurrenceUtc.subtract(kInstantWindowHalfWidth);
    final DateTime widestEnd = occurrenceUtc.add(kInstantWindowHalfWidth);
    return CelestialEvent(
      id: id,
      type: type,
      kind: EventKind.instantWindow,
      name: name,
      occurrenceUtc: occurrenceUtc,
      allowedStartUtc: notBeforeUtc != null && notBeforeUtc.isAfter(widestStart)
          ? notBeforeUtc
          : widestStart,
      allowedEndUtc: notAfterUtc != null && notAfterUtc.isBefore(widestEnd)
          ? notAfterUtc
          : widestEnd,
      targets: targets,
      detail: detail,
    );
  }

  /// An event whose window is exactly its contact interval
  /// `[startUtc, endUtc)`, for example an eclipse.
  factory CelestialEvent.bounded({
    required String id,
    required EventType type,
    required String name,
    required DateTime occurrenceUtc,
    required DateTime startUtc,
    required DateTime endUtc,
    Iterable<EventTarget> targets = const <EventTarget>[],
    double? detail,
  }) =>
      CelestialEvent(
        id: id,
        type: type,
        kind: EventKind.bounded,
        name: name,
        occurrenceUtc: occurrenceUtc,
        allowedStartUtc: startUtc,
        allowedEndUtc: endUtc,
        targets: targets,
        detail: detail,
      );

  /// An event whose window is its activity period `[startUtc, endUtc)`, for
  /// example a meteor shower; [occurrenceUtc] is its peak.
  factory CelestialEvent.multiNight({
    required String id,
    required EventType type,
    required String name,
    required DateTime occurrenceUtc,
    required DateTime startUtc,
    required DateTime endUtc,
    Iterable<EventTarget> targets = const <EventTarget>[],
    double? detail,
  }) =>
      CelestialEvent(
        id: id,
        type: type,
        kind: EventKind.multiNight,
        name: name,
        occurrenceUtc: occurrenceUtc,
        allowedStartUtc: startUtc,
        allowedEndUtc: endUtc,
        targets: targets,
        detail: detail,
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
