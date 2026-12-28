// How an event is rated on its real opportunity (CONTEXT, "Evaluate visibility"; docs/celestial-events.md,
// "Visibility evaluation").
//
// The event's allowed window, the night's eligible interval and the observing windows of every required
// target are intersected, and only the resulting opportunity is rated. The rating is the Phase 18 scorer's
// own: this file builds a CatalogueVisibilityInput for the clipped interval and calls
// CatalogueVisibilityClassification.classify. It copies no threshold, tier or word, and the
// three-implementation scorer contract (the Python reference, the Dart scorer and the website port, with
// their shared vectors) is never touched: the clip is applied here, outside the scorer, by handing it the
// intersected interval, a geometry sampled over exactly that interval and the sky hours that overlap it.
//
// A rule is chosen by event type through [eventVisibilityRuleFor]. The eclipse and meteor plans register
// their own rules in [kEventVisibilityRules] (a bounded contact interval, a radiant's altitude) without
// editing the rules below.
import 'dart:math' as math;

import '../../../astronomy/domain/entities/celestial_body.dart';
import '../../../astronomy/domain/entities/observing_night.dart';
import '../../../catalog/domain/services/catalogue_visibility.dart';
import '../../../catalog/presentation/providers/catalogue_detail_sections_provider.dart'
    show CataloguePositionLimit;
import '../../../catalog/presentation/providers/catalogue_visibility_provider.dart'
    show CatalogueVisibilityScience;
import '../entities/celestial_event.dart';
import '../entities/event_target.dart';
import '../entities/event_type.dart';
import '../entities/event_visibility.dart';
import 'eclipse_visibility_rule.dart';
import 'meteor_shower_rule.dart';

/// Everything a rule reads to rate one event on one night. A pure value: no clock, no service.
final class EventVisibilityInput {
  const EventVisibilityInput({
    required this.event,
    required this.reference,
    this.night,
    this.noNight = false,
    this.skyHours,
    this.skyCause,
    this.geometries = const <CatalogueVisibilityGeometry>[],
    this.geometryCause,
    this.geometryLimit,
    this.magnitudes = const <CatalogueVisibilityMagnitude>[],
    this.cloudHours = const <EventCloudHour>[],
    this.localWindow,
    this.cloudSavedAt,
    this.cloudStale = false,
  }) : assert(night != null || noNight,
            'A night is either an interval or a frame with no night');

  final CelestialEvent event;

  /// The night's eligible interval; null when the frame has no night ([noNight]).
  final NightInterval? night;

  /// The frame has no night (the Sun stays up).
  final bool noNight;

  /// The night's hourly sky, consecutive and one hour each, or null with [skyCause] naming why.
  final List<CatalogueSkyHour>? skyHours;
  final CatalogueVisibilityCause? skyCause;

  /// One geometry per target of [event], in target order, sampled over the clipped interval. When a
  /// target's geometry is not available, [geometryCause] (and [geometryLimit], so the words are the
  /// page's own) names why and the list is not used.
  final List<CatalogueVisibilityGeometry> geometries;
  final CatalogueVisibilityCause? geometryCause;
  final CataloguePositionLimit? geometryLimit;

  /// One brightness per target of [event], in target order.
  final List<CatalogueVisibilityMagnitude> magnitudes;

  /// The forecast cloud hour by hour over the event's allowed window, for a rule that must read daytime
  /// cloud. An hour the forecast does not cover has a null fraction.
  final List<EventCloudHour> cloudHours;

  /// A site-specific viewing window the localizer supplies for an event whose visibility depends on the place
  /// (a solar eclipse's local first to last contact); null when the event has none, or when the place has no
  /// local eclipse or the localizer could not say (then [geometryCause] and [geometryLimit] name why).
  final EventLocalWindow? localWindow;

  /// The oldest time a forecast hour used was saved, and whether the forecast is a saved copy.
  final DateTime? cloudSavedAt;
  final bool cloudStale;

  /// The instant the intervals are projected at (see [eventReferenceFor]).
  final DateTime reference;
}

/// One way of rating an event.
// ignore: one_member_abstracts
abstract interface class EventVisibilityRule {
  EventVisibility evaluate(EventVisibilityInput input);
}

/// The part of the night in which an event can be seen: its allowed window intersected with the night.
typedef EventClip = ({DateTime start, DateTime end});

/// The intersection of the event's allowed window with [night], or null when there is none (an
/// informational event has no window; an empty intersection is no opportunity).
EventClip? clipToAllowedWindow(CelestialEvent event, NightInterval night) {
  final DateTime? allowedStart = event.allowedStartUtc;
  final DateTime? allowedEnd = event.allowedEndUtc;
  if (allowedStart == null || allowedEnd == null) return null;
  final DateTime nightStart = night.start.toUtc();
  final DateTime nightEnd = night.end.toUtc();
  final DateTime start =
      allowedStart.toUtc().isAfter(nightStart) ? allowedStart.toUtc() : nightStart;
  final DateTime end =
      allowedEnd.toUtc().isBefore(nightEnd) ? allowedEnd.toUtc() : nightEnd;
  if (!end.isAfter(start)) return null;
  return (start: start, end: end);
}

/// One geometry for several targets: at the instants every target has a sample for, the pointwise minimum
/// of their altitudes, so the scorer's usual limits give the weakest-band-at-each-instant behaviour. Null
/// (a failed calculation) when fewer than two instants are shared or any gap between shared instants is
/// longer than the coarsest step: a gap is never bridged, and a target with no sample is never padded.
CatalogueVisibilityGeometry? compositeGeometry(
    List<CatalogueVisibilityGeometry> targets) {
  if (targets.isEmpty) return null;
  if (targets.length == 1) return targets.single;
  Duration step = targets.first.step;
  for (final CatalogueVisibilityGeometry g in targets) {
    if (g.step > step) step = g.step;
  }
  final List<Map<int, double>> byTarget = <Map<int, double>>[
    for (final CatalogueVisibilityGeometry g in targets)
      <int, double>{
        for (final CatalogueGeometrySample s in g.samples)
          s.utc.toUtc().millisecondsSinceEpoch: s.altitudeDegrees,
      },
  ];
  final List<int> shared = byTarget.first.keys
      .where((int t) => byTarget.every((Map<int, double> m) => m.containsKey(t)))
      .toList()
    ..sort();
  if (shared.length < 2 || step <= Duration.zero) return null;
  for (int i = 1; i < shared.length; i++) {
    if (shared[i] - shared[i - 1] > step.inMilliseconds) return null;
  }
  return CatalogueVisibilityGeometry(step: step, samples: <CatalogueGeometrySample>[
    for (final int t in shared)
      CatalogueGeometrySample(
        DateTime.fromMillisecondsSinceEpoch(t, isUtc: true),
        byTarget.map((Map<int, double> m) => m[t]!).reduce(math.min),
      ),
  ]);
}

/// The faintest of [magnitudes], so a composite is only as bright as its dimmest target. An unknown or a
/// non-visual brightness wins, so the scorer names it instead of a wrong comparison being made.
CatalogueVisibilityMagnitude faintestMagnitude(
    List<CatalogueVisibilityMagnitude> magnitudes) {
  if (magnitudes.isEmpty) return const CatalogueVisibilityMagnitude.unknown();
  for (final CatalogueVisibilityMagnitude m in magnitudes) {
    final double? v = m.value;
    if (m.kind == CatalogueMagnitudeKind.unknown || v == null || !v.isFinite) {
      return const CatalogueVisibilityMagnitude.unknown();
    }
  }
  for (final CatalogueVisibilityMagnitude m in magnitudes) {
    if (m.kind != CatalogueMagnitudeKind.visualApparent) return m;
  }
  double faintest = magnitudes.first.value!;
  for (final CatalogueVisibilityMagnitude m in magnitudes) {
    if (m.value! > faintest) faintest = m.value!;
  }
  return CatalogueVisibilityMagnitude.visual(faintest,
      estimated: magnitudes.any((CatalogueVisibilityMagnitude m) => m.estimated));
}

/// The sky hours that overlap `[start, end)`, so the first hour starts at or before [start] and the last
/// ends at or after [end]. Hours the clip never touches are left out.
List<CatalogueSkyHour> skyHoursOverlapping(
    List<CatalogueSkyHour> hours, DateTime start, DateTime end) {
  final DateTime s = start.toUtc();
  final DateTime e = end.toUtc();
  return <CatalogueSkyHour>[
    for (final CatalogueSkyHour h in hours)
      if (h.start.toUtc().isBefore(e) &&
          h.start.toUtc().add(const Duration(hours: 1)).isAfter(s))
        h,
  ];
}

/// The reference instant of a rating, stated once: the selected night is rated from the observer's
/// selected instant, every other night from its start, so the same event reads the same on Home and on
/// Forecast for the selected night.
DateTime eventReferenceFor({
  required bool frameIsSelected,
  required DateTime selectedInstant,
  required DateTime nightStart,
}) =>
    (frameIsSelected ? selectedInstant : nightStart).toUtc();

/// An event that is an instant only: kept with its time, never rated.
final class InformationalEventRule implements EventVisibilityRule {
  const InformationalEventRule();

  @override
  EventVisibility evaluate(EventVisibilityInput input) =>
      EventVisibility.informational(reference: input.reference.toUtc());
}

/// The default rule for an event that looks at one or more bodies in a window around its occurrence
/// (a Moon phase, a conjunction, an opposition, a greatest elongation): the intersection of the allowed
/// window, the night and every target's windows is rated through the Phase 18 scorer.
final class CompositeObjectEventRule implements EventVisibilityRule {
  const CompositeObjectEventRule();

  @override
  EventVisibility evaluate(EventVisibilityInput input) {
    final DateTime reference = input.reference.toUtc();
    final CelestialEvent event = input.event;
    if (!event.isRateable) {
      return EventVisibility.informational(reference: reference);
    }
    final NightInterval? night = input.night;
    if (input.noNight || night == null) {
      return EventVisibility.noNight(reference: reference);
    }
    final EventClip? clip = clipToAllowedWindow(event, night);
    if (clip == null) return EventVisibility.noOpportunity(reference: reference);

    EventVisibility unavailable(CatalogueVisibilityCause cause,
            {CataloguePositionLimit? limit}) =>
        EventVisibility.projected(
            CatalogueVisibilityScience.unavailable(cause,
                nightStart: clip.start, nightEnd: clip.end, limit: limit),
            reference);

    final List<EventTarget> targets = event.targets;
    if (targets.isEmpty) {
      return unavailable(CatalogueVisibilityCause.unsupportedPosition);
    }
    final bool sun = targets.any((EventTarget t) =>
        t is BodyEventTarget && t.body == CelestialBody.sun);
    if (sun) return unavailable(CatalogueVisibilityCause.unsupportedFamily);

    CatalogueVisibilityGeometry? geometry;
    CatalogueVisibilityCause? geometryCause = input.geometryCause;
    if (geometryCause == null) {
      if (input.geometries.length != targets.length) {
        geometryCause = CatalogueVisibilityCause.calculationFailed;
      } else {
        geometry = compositeGeometry(input.geometries);
        if (geometry == null) {
          geometryCause = CatalogueVisibilityCause.calculationFailed;
        }
      }
    }

    final CatalogueVisibilityMagnitude magnitude =
        input.magnitudes.length == targets.length
            ? faintestMagnitude(input.magnitudes)
            : const CatalogueVisibilityMagnitude.unknown();
    // A fixed direction in the composite is a star: the dark-sky rule only, never the bright-planet
    // twilight estimate. Every target the Moon is the Moon; any other body mix is a planet.
    final CatalogueVisibilityFamily family = targets.any(
            (EventTarget t) => t is FixedEventTarget)
        ? CatalogueVisibilityFamily.star
        : targets.every((EventTarget t) =>
                t is BodyEventTarget && t.body == CelestialBody.moon)
            ? CatalogueVisibilityFamily.moon
            : CatalogueVisibilityFamily.planet;

    final List<CatalogueSkyHour>? allHours = input.skyHours;
    final List<CatalogueSkyHour>? hours = allHours == null
        ? null
        : skyHoursOverlapping(allHours, clip.start, clip.end);

    final CatalogueVisibilityClassification classification =
        CatalogueVisibilityClassification.classify(CatalogueVisibilityInput(
      nightStart: clip.start,
      nightEnd: clip.end,
      family: family,
      magnitude: magnitude,
      geometry: geometry,
      geometryCause: geometryCause,
      sky: hours,
      skyCause: input.skyCause,
    ));
    return EventVisibility.projected(
        CatalogueVisibilityScience.classified(
          classification: classification,
          geometry: geometry,
          sky: hours ?? const <CatalogueSkyHour>[],
          magnitude: magnitude.value,
          nightStart: clip.start,
          nightEnd: clip.end,
          cloudSavedAt: input.cloudSavedAt,
          cloudStale: input.cloudStale,
          limit: geometryCause == null ? null : input.geometryLimit,
        ),
        reference);
  }
}

/// Placeholder for an event type whose own rule has not landed yet (a bounded eclipse, a meteor
/// shower's radiant): it states that nothing can be scored, rather than rating it with a star's rule.
final class UnmodelledEventRule implements EventVisibilityRule {
  const UnmodelledEventRule();

  @override
  EventVisibility evaluate(EventVisibilityInput input) {
    final DateTime reference = input.reference.toUtc();
    if (!input.event.isRateable) {
      return EventVisibility.informational(reference: reference);
    }
    final NightInterval? night = input.night;
    if (input.noNight || night == null) {
      return EventVisibility.noNight(reference: reference);
    }
    final EventClip? clip = clipToAllowedWindow(input.event, night);
    if (clip == null) return EventVisibility.noOpportunity(reference: reference);
    return EventVisibility.projected(
        CatalogueVisibilityScience.unavailable(
            CatalogueVisibilityCause.unsupportedFamily,
            nightStart: clip.start,
            nightEnd: clip.end),
        reference);
  }
}

/// The rule of each event type. A later plan adds its own entry here (an eclipse's contact interval, a
/// meteor shower's radiant altitude); the rules above are not edited.
const Map<EventType, EventVisibilityRule> kEventVisibilityRules =
    <EventType, EventVisibilityRule>{
  EventType.equinox: InformationalEventRule(),
  EventType.solstice: InformationalEventRule(),
  EventType.moonPhase: CompositeObjectEventRule(),
  EventType.conjunction: CompositeObjectEventRule(),
  EventType.opposition: CompositeObjectEventRule(),
  EventType.greatestElongation: CompositeObjectEventRule(),
  EventType.lunarEclipse: EclipseVisibilityRule(),
  EventType.solarEclipse: EclipseVisibilityRule(),
  EventType.meteorShower: MeteorShowerRule(),
};

/// The rule that rates an event of [type]. A type with no registered rule is [UnmodelledEventRule].
EventVisibilityRule eventVisibilityRuleFor(EventType type) =>
    kEventVisibilityRules[type] ?? const UnmodelledEventRule();

/// Rates one event with the rule of its type.
EventVisibility evaluateEventVisibility(EventVisibilityInput input) =>
    eventVisibilityRuleFor(input.event.type).evaluate(input);
