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
/// **Providers:** `celestialEventSourceProvider` (the one event source), `eventsOfNightStateFamily` (the
/// settled, keyed events of one observing night), `eventsOfTodayStateProvider` and
/// `upcomingEventsStateProvider` (Home's selected night and the seven after it),
/// `eventVisibilityStateFamily` (the settled, keyed rating of one event on one night) and the bounded
/// `EventVisibilityGate`
///
/// **Widgets:** `EventsOfToday` (Home's section) and `eventRowContent`, `eventRowWidget`, `eventGlyph`,
/// `eventTimeLine` (one event as the content and the row of `AstrEventRow`), with its map control
/// `eventMapTarget`, `openEventOnMap` and `openMapTarget` (the Map opens by `skyMapHolds`, else one toast)
///
/// **Logic:** frame arithmetic (`EventFrame`, `upcomingFrameDates`),
/// ownership (`eventsOwnedBy`, `eventFramesOf`) and visibility evaluation
/// (`EventVisibility`, `evaluateEventVisibility`, `eventVisibilityRuleFor`,
/// `compositeGeometry`, `clipToAllowedWindow`, `eventReferenceFor`)
library;

export 'domain/entities/celestial_event.dart';
export 'domain/entities/event_coverage.dart';
export 'domain/entities/event_kind.dart';
export 'domain/entities/event_night.dart';
export 'domain/entities/event_source_outcome.dart';
export 'domain/entities/event_target.dart';
export 'domain/entities/event_type.dart';
export 'domain/entities/event_visibility.dart';
export 'domain/logic/event_frames.dart';
export 'domain/logic/event_ownership.dart';
export 'domain/logic/event_visibility_rules.dart';
export 'domain/services/i_celestial_event_source.dart';
export 'presentation/providers/event_source_provider.dart' show celestialEventSourceProvider;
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
export 'presentation/providers/events_provider.dart'
    show
        eventsOfNightFamily,
        eventsOfNightInputKeyFamily,
        eventsOfNightModel,
        eventsOfNightStateFamily,
        eventsOfTodayStateProvider,
        retryEventsOfNight,
        retryEventsOfNightIn,
        upcomingEventsStateProvider;
export 'presentation/widgets/event_map_target.dart'
    show EventMapTarget, eventMapTarget, eventMapTargetOf, kEventMapNameLimit, openEventOnMap, openMapTarget;
export 'presentation/widgets/event_row_model.dart'
    show EventRowContent, eventGlyph, eventRowContent, eventRowWidget, eventTimeLine;
export 'presentation/widgets/events_of_today.dart' show EventsOfToday;
