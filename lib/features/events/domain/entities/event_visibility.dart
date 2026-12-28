// The result of rating one event on its real opportunity (CONTEXT, "Evaluate visibility").
//
// An event is rated through the Phase 18 scorer, so the ladder, the words and the tones are the
// Objects screens' own (CatalogueVisibilityClassification, CatalogueVisibilityScience). This file holds
// only the outcome an event adds around that: whether it is rated at all, whether the night exists, and
// the one-to-one mapping of the scorer's statuses. No threshold, tier or word is defined here.
import 'package:equatable/equatable.dart';

import '../../../catalog/domain/services/catalogue_visibility.dart';
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityScience;

/// The distinct outcomes of an event's evaluation. Each is a different thing to say to the observer, so
/// none is folded into another: a missing forecast is never read as cloud blockage.
enum EventVisibilityStatus {
  /// The event is an instant only (an equinox): it keeps its time and is never rated.
  informational,

  /// At least one suitable interval is left in the event's opportunity; see [EventVisibility.visibility].
  rated,

  /// Complete evidence and no clear-sky opportunity: the sky and the geometry rule it out.
  notVisible,

  /// A clear-sky opportunity exists and usable forecast cloud covers all of it.
  tooCloudy,

  /// A suitable window has passed and none is left.
  ended,

  /// Not scored: see [EventVisibility.cause].
  unavailable,

  /// The frame has no night (the Sun stays up), so a rateable event has no verdict.
  noNight,
}

/// One hour of forecast cloud over an event's window. [cloudFraction] is null where the forecast does not
/// cover the hour (outside the retained window, not covered, invalid, or no forecast at all): the cloud is
/// never assumed clear and never inferred.
final class EventCloudHour extends Equatable {
  const EventCloudHour({required this.start, required this.cloudFraction});

  /// Start of the hour, UTC.
  final DateTime start;

  /// Cloud cover, 0 to 1; null when the forecast does not cover the hour.
  final double? cloudFraction;

  @override
  List<Object?> get props => <Object?>[start, cloudFraction];
}

/// A site-specific viewing window, `[start, end)` in UTC, that a later plan's localizer supplies for an
/// event whose visibility depends on the place (an eclipse's local contacts). Null for an event with none.
final class EventLocalWindow extends Equatable {
  const EventLocalWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  @override
  List<Object?> get props => <Object?>[start, end];
}

/// What was found when an event was rated.
final class EventVisibility extends Equatable {
  const EventVisibility({
    required this.status,
    required this.reference,
    this.science,
    this.visibility,
    this.cause,
  });

  /// An informational event: no rating, no science.
  const EventVisibility.informational({required DateTime reference})
      : this(status: EventVisibilityStatus.informational, reference: reference);

  /// A frame with no night.
  const EventVisibility.noNight({required DateTime reference})
      : this(status: EventVisibilityStatus.noNight, reference: reference);

  /// No opportunity at all: the allowed window and the night do not meet, or the targets are never up
  /// together. Evidence was complete, so this is [EventVisibilityStatus.notVisible].
  const EventVisibility.noOpportunity({required DateTime reference})
      : this(status: EventVisibilityStatus.notVisible, reference: reference);

  /// The scientific result projected at [reference], with the scorer's status mapped one to one.
  factory EventVisibility.projected(
      CatalogueVisibilityScience science, DateTime reference) {
    final CatalogueVisibility projected = science.at(reference);
    return EventVisibility(
      status: switch (projected.status) {
        CatalogueVisibilityStatus.rated => EventVisibilityStatus.rated,
        CatalogueVisibilityStatus.notVisible => EventVisibilityStatus.notVisible,
        CatalogueVisibilityStatus.tooCloudy => EventVisibilityStatus.tooCloudy,
        CatalogueVisibilityStatus.ended => EventVisibilityStatus.ended,
        CatalogueVisibilityStatus.unavailable =>
          EventVisibilityStatus.unavailable,
      },
      reference: reference.toUtc(),
      science: science,
      visibility: projected,
      cause: projected.cause,
    );
  }

  final EventVisibilityStatus status;

  /// The instant the intervals were projected at: the observer's selected instant for the selected night,
  /// the night's start for any other.
  final DateTime reference;

  /// The classified science of the clipped night, when the event was evaluated. Null for an informational
  /// event, a frame with no night and an event with no opportunity.
  final CatalogueVisibilityScience? science;

  /// [science] projected at [reference]: the tier, the windows and the cloud disclosure, in the Phase 18
  /// vocabulary. Null whenever [science] is.
  final CatalogueVisibility? visibility;

  /// The typed reason, when [status] is [EventVisibilityStatus.unavailable].
  final CatalogueVisibilityCause? cause;

  /// This result projected at another [reference]. Only the classified science depends on a reference, so
  /// an informational event, a frame with no night and an event with no opportunity return themselves.
  EventVisibility at(DateTime reference) {
    final CatalogueVisibilityScience? held = science;
    if (held == null) return this;
    return EventVisibility.projected(held, reference);
  }

  @override
  List<Object?> get props =>
      <Object?>[status, reference, science?.nightStart, science?.nightEnd, visibility, cause];
}
