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
/// **Logic:** frame arithmetic (`EventFrame`, `upcomingFrameDates`) and
/// ownership (`eventsOwnedBy`, `eventFramesOf`)
library;

export 'domain/entities/celestial_event.dart';
export 'domain/entities/event_coverage.dart';
export 'domain/entities/event_kind.dart';
export 'domain/entities/event_source_outcome.dart';
export 'domain/entities/event_target.dart';
export 'domain/entities/event_type.dart';
export 'domain/logic/event_frames.dart';
export 'domain/logic/event_ownership.dart';
export 'domain/services/i_celestial_event_source.dart';
