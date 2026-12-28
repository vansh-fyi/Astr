# Celestial events

The one document for the event engine (`lib/features/events/`). Each event plan extends it with its own types,
conventions and references; this file starts with the section every event shares, how an event is rated for a
night.

## Visibility evaluation

An event is rated on its real opportunity, with the same ladder, words and tones as an Objects row. Nothing in
the event code defines a threshold, a tier or a word: it builds the inputs of the Phase 18 object-visibility
scorer (`CatalogueVisibilityClassification`, documented in `planets-sky.mdx`, "Object visibility") and maps its
result.

Code: `lib/features/events/domain/logic/event_visibility_rules.dart` (the rules),
`lib/features/events/domain/entities/event_visibility.dart` (the result) and
`lib/features/events/presentation/providers/event_visibility_provider.dart` (the keyed, bounded evaluation).

### The intersection rule

The event's allowed window, the night's eligible interval and the observing windows of every required target are
intersected, and only the resulting opportunity is rated.

- The allowed window is `[allowedStartUtc, allowedEndUtc)` of the event: its occurrence plus or minus 12 hours,
  narrowed by any supplied bound, or its contact interval, or its activity period.
- The night is the shared observing night of the frame (sunset to the next sunrise, `NightInterval`).
- The clip is the intersection of those two, `clipToAllowedWindow`. When it is empty (a window that lies
  entirely in daylight, or entirely outside the night) the event has no opportunity and reads Not visible; no sky
  or trajectory is asked for.
- Each target's altitude is then taken over exactly the clip, and the sky hours that overlap the clip are handed
  to the scorer.

### Composite geometry

An event with several targets uses one geometry (`compositeGeometry`): on the instants every target has a sample
for, the pointwise minimum of the altitudes, and the faintest target's magnitude (`faintestMagnitude`). The
scorer's usual altitude, margin and cloud limits then give the weakest band at each instant, so two targets that
are up at different times have no common window and read Not visible.

- A gap between shared instants longer than the coarsest step is never bridged, and a target with no sample is
  never padded: the evaluation is then unavailable (a calculation that failed), not a guess.
- An unknown or non-visual brightness wins over a number, so the scorer names it (unknown brightness) instead of
  a wrong comparison being made.
- The family is the Moon when every target is the Moon, a star (dark-sky rule only, no bright-planet twilight
  estimate) when any target is a fixed direction, and a planet otherwise. An event that looks at the Sun, and an
  event with no target, are not scored.
- The minimum of two straight lines between samples is not itself straight; the composite is the minimum at the
  sample instants joined by straight lines, the interpolation the scorer applies to any one object. Between two
  samples where the targets cross it is an approximation of the true minimum; that has not been measured.

### The clip is applied outside the scorer

The scorer evaluates `[nightStart, nightEnd)` and its Python reference, Dart implementation and website port,
with their shared vectors, must agree interval for interval. An optional clip inside `classify` would change all
three. The evaluation therefore leaves the scorer untouched and gives it the intersected interval as its night,
a geometry that covers exactly that interval and the sky hours that overlap it, so the result is the scorer's
own for a shorter night. `catalogue_visibility_test.dart` and the shared vectors pass unchanged.

### The reference instant

`CatalogueVisibility.at(reference)` rates what is left of the opportunity from the reference. The reference is
stated once (`eventReferenceFor`): the selected night is rated from the observer's selected instant, every other
night from its start. A passed occurrence with window remaining is therefore rated from the reference forward,
and a window that is over reads Ended. Home and Forecast read the same family member for the selected night, so
the same event reads the same on both. The settled evaluation does not depend on the reference: a clock tick
re-projects it (`EventVisibility.at`) and asks for nothing.

### Outcomes

The seven outcomes (`EventVisibilityStatus`) are distinct, because each is a different thing to say.

| Status | Meaning |
|--------|---------|
| informational | An instant only (an equinox or a solstice): its occurrence time is kept, it is never rated. |
| rated | At least one suitable interval is left; the tier, windows and cloud disclosure are the scorer's. |
| notVisible | Complete evidence and no clear-sky opportunity: the geometry, the sky or the allowed window rule it out. |
| tooCloudy | A clear-sky opportunity exists and usable forecast cloud covers all of it. |
| ended | A suitable window has passed and none is left. |
| unavailable | Not scored, with a typed cause (position, orbit, brightness, zone, sky), never merged into another outcome. |
| noNight | The frame has no night (polar day): a rateable event has no verdict; an informational event is unaffected. |

A missing forecast is never read as cloud. An hour the forecast does not cover keeps its clear-sky baseline and
the result is the clear-sky tier with the note that clouds are not included (`cloudIncluded` false).

### Limits of weather coverage

Cloud is judged hour by hour with the same eligibility as Home (`WeatherGuidanceEligibility`) against the
retained weather window (today plus or minus 10 days). An hour outside it, or not in the retained forecast, has no
cloud value. Open-Meteo documents that hourly values beyond its high-resolution models are interpolated from
coarser models; the app states coverage, not skill, so a rated or Too cloudy outcome far from today says what the
forecast says and nothing more. The forecast over an event's own window (`cloudHours`, restricted to the frame)
is carried to the rules for the types that must read daytime cloud (an eclipse); the object rule reads the
night's hours only.

### Which frames list an event

An event belongs to the frame that contains its occurrence. A rateable event whose allowed window overlaps
another frame may be listed there as a secondary occurrence, and only when the clipped opportunity in that frame
is rated or Too cloudy. A Not visible secondary is dropped. The evaluation supplies the status per frame; the
lists (Events of today, Upcoming events) apply this rule using `eventsOwnedBy(includeOverlap: true)`.

### Registry

`kEventVisibilityRules` maps an `EventType` to its `EventVisibilityRule`. Equinoxes and solstices are
informational; Moon phases, conjunctions, oppositions and greatest elongations use the composite object rule. A
type with no registered rule (an eclipse, a meteor shower until its plan lands) is not scored
(`UnmodelledEventRule`, cause: no model for the family) rather than rated with a star's rule. The eclipse plan
adds a rule on the bounded contact interval, and the meteor plan one on the radiant's altitude, by adding an
entry; the rules above are not edited.

### Work and staleness

`eventVisibilityFamily` is keyed by the observing night of the frame date (place, zone, effective height, frame)
under the model `event-visibility-1` with the event id as identity, and is read through `settledForKey`
(`eventVisibilityStateFamily`): a new place, date or event is pending in the same frame, and a reply for a
superseded key is dropped. `EventVisibilityGate` bounds the work: at most four evaluations at once, one shared
in-flight evaluation per key, and a least-recently-used cache of settled results (a calculation that failed is
asked again, never remembered).
