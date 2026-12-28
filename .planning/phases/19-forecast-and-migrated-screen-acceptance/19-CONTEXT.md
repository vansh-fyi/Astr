# Phase 19: Forecast and migrated-screen acceptance - Context

**Gathered:** 2026-12-25 (events); updated 2026-12-28 (source, Forecast rows, legacy removal, acceptance)
**Status:** Ready for planning

<domain>
## Phase Boundary

Finish shared nightly state behaviour and accept the already migrated screens without another redesign (UX-01, UX-02, UX-03).

Home replaces **Tonight’s highlights** with **Events of today**. Forecast adds **Upcoming events** for the seven observing nights after Home’s selected night. Both use the same celestial-event source, visibility evaluation and Astr event rows. Forecast day rows adopt the Home nightly state/cause model. Legacy verdict/calculation paths are deleted as their callers migrate. The prediction range widens to ±10 days with a matching calendar limit (D-11, D-12). Final physical-device acceptance stays in Phase 20.

</domain>

<decisions>
## Implementation Decisions

### Events (owner-requested, 2026-12-25)

- **Events of today.** Use the selected observer’s existing noon-to-noon frame to assign observing dates and the qualified observing interval to evaluate local windows. Keep a post-midnight event in its owning observing night. Include an event whose allowed viewing interval overlaps the frame even when its exact occurrence is outside that frame, subject to the event type’s rules. The plan must specify the handling of informational, instant, bounded and multi-night events, including how they appear across dates.
- **Upcoming events.** Use civil-date offsets +1 to +7 in the observer’s IANA time zone. Group by observing date and present dates in order. Keep the phenomenon’s actual occurrence time separate from any locally recommended viewing time. Use shared rows with a name, event time or date, and the applicable rating or reason. Use the same UI and outcome semantics on Home and Forecast. Forecast coverage governs the weather disclosure, including when only astronomical guidance can be computed.
- **Evaluate visibility.** Use the Phase 18 rating and availability vocabulary and Astr’s qualified inputs. Intersect the event’s allowed window, the night’s eligible interval and the observing windows for all required targets. Rate only the resulting opportunity. Use event-type validity rules for time-critical phenomena such as eclipses. Informational records can show their occurrence time without a visibility rating. Preserve **Not visible**, **Too cloudy**, weather missing, and unsupported calculations as distinct outcomes. Only classify cloud blockage when usable weather covers the relevant clear-sky opportunity.
- **Source and acceptance.** Use Astr’s qualified calculations or a source with documented provenance and redistribution terms. Declare supported event types and date coverage. An empty period, expired catalogue, missing provider and polar/no-night result are distinct. Require independent event-time fixtures and UI/provider coverage for the shared Home/Forecast rows.

### Event source (discussed 2026-12-28)

- **D-01:** Events are **computed on device from Astr's own calculations**, not from a third-party feed and not from a shipped precomputed catalogue. **Correction (2026-12-28, from 19-RESEARCH.md, verified in repo):** the app does not use Swiss Ephemeris (`sweph`); it runs on the JPL DE442s chain, and `test/features/astronomy/ephemeris_boundary_test.dart:32` forbids Swiss code. The event engine is built on the JPL geometry (extract the private `_Geometry` from `jpl_astro_engine.dart`). The legacy Meeus `AstroEngine`/`EngineIsolateManager` are referenced only by their own tests. Asteria's feed stays behaviour reference only. — **Reversibility:** costly — the event provider interface is consumed by Home, Forecast and their tests.
- **D-02:** The first qualified event set, each with independent reference-time fixtures, is: **Moon phases and Moon/planet and planet/planet conjunctions or close approaches; meteor showers; solar and lunar eclipses; oppositions, elongations, equinoxes and solstices.** Multi-target events use the common usable window of all required targets.
- **D-03:** Meteor shower dates and activity windows are not derivable from ephemeris alone, so they need a documented fixed table with recorded provenance and redistribution terms. **Owner decision (2026-12-28): find a source other than the IMO Working List** (no reuse licence, "© International Meteor Organization"). Research on alternatives found none cleared: the CAMS Meteor Shower Look-up Table (Mendeley) is CC BY NC 3.0, reserves text/data-mining rights and lacks radiant RA/Dec, ZHR and per-shower peak; the NASA/JPL Meteor Streams page states no licence and lists only a peak MM-DD for 39 streams (no radiant, speed, ZHR); the IAU MDC states no terms. Meteor showers are therefore the **last and gated item** of the first event set: all other D-02 types ship regardless, and a `checkpoint:human-action` before showers requires the owner to choose and clear a source (permission request to a publisher, or an owner-approved alternative). Showers do not ship until a source with recorded terms is cleared. **Owner update (2026-12-28, later): use the Arlt & Rendtel working list.** The source is Rainer Arlt and Jürgen Rendtel, "A new Working List of meteor showers", WGN, Journal of the International Meteor Organization, vol. 34, no. 3 (2006), pp. 77–84 (the list a competing app credits; that app's own JSON is not a source and is never copied). Values come only from the published paper, supplied by the owner, with its SHA-256 recorded. The paper is an IMO publication, so the gate narrows but stays: the owner records the terms or permission under which the table may ship (docs/catalogue-owner-gates.md) and the required attribution wording; without that record the table does not ship.

### Forecast day rows (discussed 2026-12-28)

- **D-04:** Each Forecast day row shows the **night’s sky state and one cause line**, from the same nightly sky-state/cause model as Home (no legacy star rating). Days beyond Open-Meteo coverage still show the astronomical state, with weather values as `--:--` and one short (i) pill; no cloud value is invented or extrapolated.
- **D-05:** **Tapping a day updates the shared selected observing night**, so Home, graphs and Atmospherics follow it. Only days with real coverage can be selected; days without coverage are not selectable and carry the same single info pill. Provider staleness on place/date change must be covered by tests.
- **D-06:** Forecast rows and Upcoming events use existing `Astr*` components and the website → design-system → screen pipeline. Where a Forecast day row component page does not yet exist, write the website page first. No one-off widgets, no new colour stops, no per-row sentences.

### Legacy removal gate (discussed 2026-12-28)

- **D-07:** Delete each legacy path **in the same plan that migrates its last caller**, once a repository grep shows zero remaining callers and its regression tests pass. No single end-of-phase cleanup. Known candidates: `lib/features/forecast/domain/logic/forecast_logic.dart` (star rating) and its `QualitativeConditionService` callers; `lib/features/dashboard/domain/logic/highlights_logic.dart`, `tonight_highlights_provider.dart`, `tonight_highlights.dart` and `highlights_feed.dart` once Events of today lands. Researcher must verify the real caller list before any deletion. Completed Astr components and the JPL backend are retained.
- **D-08:** Each deletion plan updates the affected interface/source excerpts and narrative docs in the same plan; no deferred documentation cleanup.

### Acceptance sweep (discussed 2026-12-28)

- **D-09:** Each migrated screen (Home, graphs, Atmospherics, Objects/detail, Forecast, settings, locations, Splash, Terms) is accepted with: widget tests for loading, data, stale/offline, error, empty and polar/no-night states; the token guard (zero hex, `Colors.*`, numeric size or numeric font in its files); screenshots at one phone width and one narrow width on the iPhone 17 Pro simulator, reviewed under Red Mode; and no regressions in other tests. Screenshots are looked at in the running app before a screen is called done. Physical-device runs remain Phase 20.
- **D-10:** Design improvements found during verify-work are implemented directly with matching docs, code and mirrors in that session, per the roadmap; no separate fix-planning cycle. Do exactly what is asked and do not extend changes to neighbouring screens (Phase 18 UI guardrails apply to Objects, object detail and satellite screens).

### Prediction range (owner correction, 2026-12-28)

- **D-11:** The phase **widens the prediction range to ±10 days around today** (10 days back, 10 days ahead; supersedes the earlier ±7 figure). Today weather and air quality are fetched with `forecast_days: 4` and `past_days: 3` (`lib/features/dashboard/data/datasources/open_meteo_weather_service.dart:42-43`, `open_meteo_air_quality_service.dart:40-41`), so the app predicts only about three days either way. After this phase, verdicts, nightly sky state, weather, air quality, graphs, Atmospherics and Forecast days all cover the 21 observing nights from today−10 to today+10. Researcher to confirm Open-Meteo limits per endpoint (including air quality) and hourly-resolution/accuracy limits at 10 days. Where a provider cannot supply a day, D-04's `--:--` plus pill behaviour applies; the app must never imply coverage it lacks. — **Reversibility:** costly — changes request parameters, cache keys, pruning windows, payload size and every consumer of the weather envelope.
- **D-12:** The calendar limits selectable dates to today−10 through today+10, disabled not hidden, and the same bounds govern the shared selected-night context. **Correction (2026-12-28, verified in repo):** `AstrCalendar` (`lib/core/design/astr_calendar.dart`) already takes `first`/`last` and the app already passes today±10, so this is **not a component change**. Remaining work: one shared definition of the bounds (currently computed in three places, one with a literal 10), tests, and one sentence on `night-calendar.mdx`.
- **D-13:** The plan must cover the knock-on effects: cache keys and staleness windows (`cached_weather_repository.dart`, air-quality repository), cache pruning, background sync payloads, selected-night clamping when the day rolls over or the observer changes, and the Upcoming events window (+1 to +7, unchanged) lining up with real weather coverage. Update `docs/runtime-contracts.md` and the website forecast/calendar pages to the new range.

### Event row design (owner reference screenshot, 2026-12-28)

Reference: owner screenshot of Asteria's "Events this night" list (structure only; Astr's tokens, type and components apply, not Asteria's colours or font).

- **D-14:** Events of today is a **card list**. Each row has a leading round icon by event type (calendar for informational, conjunction/elongation glyph, meteor-shower glyph, etc.), the event name, then one line: an informational event shows only its event time ("At 8:02 AM"); a rateable event shows a **visibility tag** (word label, e.g. Fair, Excellent, plus Not visible, Too cloudy, unavailable per Phase 18 vocabulary) followed by the viewing window ("until 6:48 AM"). The tag is named by its words, never colour alone, and uses the existing Astr rating pill, not copied colours. The section title follows the Astr section-header component. Home and Forecast Upcoming events use this same row. The row says each thing once.
- **D-15:** The trailing **eye icon in the reference is replaced by a map icon**. Tapping it opens the Sky Map at the event's associated object when the map supports that object type. If the map does not support it (for example comets), show a **toast** with a short plain message such as "Comets are not supported by star map". Informational events with no object (for example Earth at perihelion) show no map icon. Use the Sky Map's existing target/search-tracking entry point; do not change Sky Map behaviour. Which object types the map supports is read from the map's real capability, not hard-coded per event.
- **D-16:** **Correction (2026-12-28, verified in repo):** the toast already exists (`website/content/components/toast.mdx`, `AstrToast`/`showAstrToast` in `lib/core/design/astr_feedback.dart`). Phase 19 only calls `showAstrToast`. The map-icon button uses an existing icon-button option; new components (event row, event list, forecast day row) and option extensions are specified in `19-UI-SPEC.md`, built website-first. The toast wording ("star map" vs "Sky Map") is an open owner item.

### Range and coverage decisions (2026-12-28, from 19-RESEARCH.md)

- **D-19:** Air quality (Open-Meteo CAMS) allows `forecast_days` 0 to 7 and returns data only to about today+4, so it cannot reach +10. **Owner decision: weather, verdicts and graphs cover ±10 days; the aerosol line shows `--:--` with the one short info pill for nights beyond its data.** Researcher's recommended parameters: weather `past_days=11`/`forecast_days=12`, air quality `past_days=11`/`forecast_days=5`, `weatherWindow` widened to day−10 .. day+11 exclusive (`observer_timezone.dart`); the air-quality `maxHours = 200` guard must be raised with its two tests updated.
- **D-20:** The JPL ephemeris qualification ends 2027-02-27 (topocentric, `jpl_operation_coverage.dart:26`) and 2027-07-01 (geocentric time scale, `leap_seconds.dart:12`), so Upcoming events would show `Date not supported` from about 2027-02-20. **Owner decision: extend the coverage in this phase** (Earth-orientation and time-scale qualification) so events keep working. The plan needs a task for this, including a `checkpoint:human-verify` for installing the Python generator tools (`spiceypy`, `pyerfa`) via the offline-wheel procedure.
- **D-21:** Forecast day rows need a night-keyed sky-state provider that does not exist yet (today's providers are keyed to the one selected frame). Beyond-coverage astronomical-state wording, whether nights +8 to +10 are rated at all, and the other research open questions OQ1 to OQ12 are planner/owner gates; the planner places `checkpoint:decision` gates and does not decide them.

### Claude's Discretion

- Internal structure of the event provider, evaluation pipeline and caching; isolate offload for event scans.
- Exact meteor-shower table source, subject to D-03 provenance requirements.
- Plan ordering and wave split across event engine, Home, Forecast and acceptance work.

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Roadmap and requirements
- `.planning/ROADMAP.md` Phase 19 and `.planning/REQUIREMENTS.md` UX-01 to UX-03.
- `.planning/phases/18-extensive-catalogue-discovery-and-observing-details/18-CONTEXT.md` D-15 to D-17 and Asteria reference logic; `18-POST-UAT-CHANGES.md` and the Post-UAT amendments in `18-UI-SPEC.md` before touching Objects/detail/satellite screens.

### Contracts and design system
- `docs/next-steps.md` §6 (screens C1–C7, “Object visibility and the event calendar”) and §11.
- `docs/runtime-contracts.md` on observer selection, observing dates and data envelopes.
- `website/AGENTS.md` for the component pipeline (website docs → `lib/core/design/` → screen; `cd website && npm run sync && npm run check`).
- `docs/astr_sky_synthesis.md` for the nightly sky-state model.

### Asteria reference (behaviour evidence only)
- [Asteria’s public event feed](https://asteria.waddensky.com/celestial_events.json), [public app bundle](https://asteria.waddensky.com/main-Y7XXJYGP.js), [visibility and event-window module](https://asteria.waddensky.com/chunk-R53URWEF.js), [event row formatter](https://asteria.waddensky.com/chunk-UUI3RU2Y.js).

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `lib/features/context/domain/entities/observing_night_date.dart` and `lib/features/dashboard/presentation/providers/night_window_provider.dart`: observing-night frame and window for event ownership.
- `lib/features/forecast/` (domain, data, presentation): `forecast_repository.dart`, `forecast_provider.dart`, `forecast_screen.dart`, `daily_forecast.dart`, to be moved onto the Home nightly state model.
- `lib/core/design/` `Astr*` components and `astr_widgets.dart`; Phase 18 rating/availability vocabulary.
- `sweph` Swiss Ephemeris wrapper and `lib/core/engine/` (`AstroEngine`, `EngineIsolateManager`) for on-device event computation.

### Established Patterns
- Unavailable values render `--:--` with one short (i) pill; verdict tones are named by words, never colour alone.
- Repositories return `Either<Failure, T>`; providers expose `AsyncValue`; heavy computation offloads to isolates.
- Feature layout `domain/data/presentation`; presentation does not import data directly.

### Integration Points
- Home: `lib/features/dashboard/presentation/home_screen.dart` swaps `highlights_feed.dart` for Events of today.
- Forecast: `forecast_screen.dart` gains state/cause rows, Upcoming events, and day selection wired to the shared astr context.
- Legacy to remove after migration: `forecast_logic.dart`, highlights logic/provider/entity/widget (verify callers first; `test/features/forecast/data/forecast_envelope_test.dart` references forecast logic).

</code_context>

<specifics>
## Asteria reference logic for event lists

Static inspection of the public build and its data on 2026-12-25. The feed snapshot contained 1,193 precomputed entries through December 2027. How the publisher generated the catalogue is unverified.

1. **Load and resolve.** The browser fetches `celestial_events.json`, parses and sorts supported records by occurrence time, then resolves the target slugs against its catalogues. Records can contain an occurrence instant, allowed start and end times, target identifiers, an extra numeric value or special eclipse elements. Unresolved required targets are dropped.
2. **Build the event window.** For ordinary events, Asteria uses occurrence time ±12 hours and clips that interval to any narrower supplied start/end bounds. Meteor shower start/end records have a separate noon-based day interval. Informational events use their occurrence instant. Solar and lunar eclipses have local geometry and contact logic.
3. **List events this night.** Asteria uses its own observing-day interval between successive local sunrise calculations, with a fallback derived from solar transit. It matches ordinary events whose allowed windows overlap that interval, clips the calculation to the overlap, and includes informational events when their time is inside. When no clear-sky opportunity exists, it includes an ordinary event in the non-visible list if its reference time falls inside the observing day. When an opportunity exists, it considers whether a forecast-adjusted window still remains. **Too cloudy** distinguishes the case where a clear-sky window remains but the forecast has removed it.
4. **Evaluate all targets together.** For an event such as the Moon close to Jupiter, Asteria combines the target timelines by taking the weakest band at each instant. Two objects visible at different times do not create an observable close approach. Ordinary event rows use the same object duration rating profile as planet rows. Eclipse rows can use local eclipse contact times instead.
5. **List upcoming events.** Asteria selects the next 100 catalogue records at or after the selected reference time and evaluates local windows for those records. The visible-only control excludes informational entries and entries with no forecast-adjusted window. The displayed day can be taken from the best viewing window, while the original list order comes from the catalogue. This can put the displayed days out of order. Astr uses seven observing dates in order as specified above.

Verification cases for the plan: event after midnight, an event with a past occurrence and remaining viewing window, disjoint windows for two targets, a window blocked entirely by clouds, weather outside forecast coverage, a daylight or otherwise unobservable event, an informational event and an event with restricted contact times. Verify chronological date groups across DST, exact boundary assignment, observer changes and a complete empty period.

</specifics>

<deferred>
## Deferred Ideas

Pending owner decision (D-18): Algol minima, Moon apogee/perigee, Moon greatest declination, planet retrograde starts. Event types beyond D-02 (for example comet apparitions, ISS passes in the event list) belong in a later phase unless the owner adds them.

</deferred>

---

*Phase: 19-forecast-and-migrated-screen-acceptance*
*Context gathered: 2026-12-25, updated 2026-12-28*
