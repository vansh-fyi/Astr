/// Events - the pure celestial-event model.
///
/// Defines what an event is, what a source declares it covers, and which
/// observing night owns an event. A JPL-backed source implements
/// `ICelestialEventSource`; nothing here names a feed or a shipped catalogue.
///
/// **Entities:** `CelestialEvent`, `EventType`, `EventKind`, `EventTarget`,
/// `EventCoverage`, `EventSourceOutcome`
///
/// **Service interface:** `ICelestialEventSource`
///
/// **Providers:** `eventVisibilityStateFamily` (the settled, keyed rating of one event on one night) and
/// the bounded `EventVisibilityGate`
///
/// **Logic:** frame arithmetic (`EventFrame`, `upcomingFrameDates`),
/// ownership (`eventsOwnedBy`, `eventFramesOf`) and visibility evaluation
/// (`EventVisibility`, `evaluateEventVisibility`, `eventVisibilityRuleFor`,
/// `compositeGeometry`, `clipToAllowedWindow`, `eventReferenceFor`)
library;

export 'domain/entities/celestial_event.dart';
export 'domain/entities/event_coverage.dart';
export 'domain/entities/event_kind.dart';
export 'domain/entities/event_source_outcome.dart';
export 'domain/entities/event_target.dart';
export 'domain/entities/event_type.dart';
export 'domain/entities/event_visibility.dart';
export 'domain/logic/event_frames.dart';
export 'domain/logic/event_ownership.dart';
export 'domain/logic/event_visibility_rules.dart';
export 'domain/services/i_celestial_event_source.dart';
export 'presentation/providers/event_visibility_provider.dart'
    show
        EventVisibilityGate,
        EventVisibilityRequest,
        eventCloudHoursFor,
        eventReferenceFamily,
        eventVisibilityFamily,
        eventVisibilityGateProvider,
        eventVisibilityInputKeyFamily,
        eventVisibilityModel,
        eventVisibilityStateFamily;
