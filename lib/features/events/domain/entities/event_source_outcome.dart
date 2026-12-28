import '../../../../core/error/failure.dart';
import '../../../astronomy/domain/entities/astronomy_outcome.dart'
    show AstronomyCoverageLimit;
import 'celestial_event.dart';

/// What an event source answers. The three arms are distinct values: an empty
/// period is a computed answer, an unsupported date is a coverage limit, and a
/// failure is a failure.
sealed class EventSourceOutcome {
  const EventSourceOutcome();
}

/// The source computed the period. [events] may be empty, which means a valid
/// empty period and never a failure.
final class EventsComputed extends EventSourceOutcome {
  EventsComputed(Iterable<CelestialEvent> events)
      : events = List<CelestialEvent>.unmodifiable(events);

  final List<CelestialEvent> events;
}

/// The requested span reaches outside what the source declares it covers.
final class EventsDateUnsupported extends EventSourceOutcome {
  const EventsDateUnsupported(this.limit);

  final AstronomyCoverageLimit limit;
}

/// The source failed. [recoverable] says whether a retry can succeed.
final class EventsFailure extends EventSourceOutcome {
  const EventsFailure(this.failure, {required this.recoverable});

  final Failure failure;
  final bool recoverable;
}
