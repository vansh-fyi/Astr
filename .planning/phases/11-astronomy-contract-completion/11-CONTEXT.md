# Phase 11 · Astronomy contract completion

**Gathered** 2026-12-02  
**Status** Ready for planning

<domain>

## Phase boundary

Complete and qualify the public observing contracts on the active JPL DE442s engine (AST-01 and AST-02). Carry typed results, observer site and datum, time scales, frames, and target provenance through the engine and its callers. Qualify supported positions and events against pinned independent references. Retain the approved Mars-to-Pluto system barycentres, the shared observer, the existing graph layouts and the Swiss removal guard.

</domain>

<decisions>

## Implementation decisions

### Event outcomes

- **D-01:** Distinguish computed crossings, confirmed absence, unsupported dates, and calculation failures. Show confirmed absence in the event row. Use “No rise today” or “No set today” for the observer’s current local date and date-appropriate wording for other dates. Use “Stays above the horizon” or “Stays below the horizon” only with a confirmed whole-day result under the standard event convention.
- **D-02:** When only one crossing occurs, keep its time in the observing place’s time zone and show date-specific absence for the other event.
- **D-03:** Show “Date not supported” locally when the date falls outside qualified coverage. Offer a local Retry only for a recoverable calculation failure. Keep content with independently valid inputs visible.
- **D-04:** Keep a valid visibility curve when the body stays above or below the event horizon. Omit absent event markers and keep the explanation in the event rows. Retain the existing distinct polar-day no-observing-night state for night-dependent views.

### Horizon convention

- **D-05:** Adopt the documented standard event thresholds on geometric topocentric centre altitude. Use −0.8333° for the Sun, −34′ minus the topocentric lunar semidiameter for the Moon, and −34′ for planets and stars.
- **D-06:** A rise or set requires a crossing. A touch that stays on the same side produces no time or marker. Qualify the search before it reports confirmed absence, including short crossing pairs near grazing cases.
- **D-07:** Keep existing altitude curves geometric. Explain on the relevant science and graph pages why a standard rise/set marker can occur below 0° geometric altitude. Keep the graph layout.

### Observer height

- **D-08:** Use the same verified ellipsoidal height consistently for site-dependent astronomy for the shared observer. Carry the datum and provenance through the engine boundary. Weather-grid mean-sea-level elevation requires a verified datum conversion before it can supply ellipsoidal height.
- **D-09:** When verified ellipsoidal height is unavailable, allow 0 m on WGS84 only for cases that independent checks qualify against the accuracy target. Carry the assumption in result provenance and document it on the science page. An ordinary result using a qualified fallback needs no extra status message.
- **D-10:** If the missing height puts a result outside verified fallback limits, explain locally that the result requires verified height and keep independently supported astronomy visible.

### Time and date support

- **D-11:** Retain UT1 = UTC wherever independent checks qualify it against the accuracy target. Document the approximation, its limits, and the distinct roles of UTC, TAI, TT, TDB, and UT1. Preserve offline operation without a live Earth-orientation feed.
- **D-12:** Require a verified UTC-to-TAI offset for the requested instant. If the bundled time data cannot verify the date, report “Date not supported” locally and preserve the selected date and independently supported content. Extend support when verified time data ships. Kernel coverage and the qualified accuracy range also constrain support.
- **D-13:** Require full operation coverage for whole-night claims. When coverage ends during a requested interval, mark whole-night results unsupported and retain independently valid facts or instants. Whole-day event absence likewise requires coverage of the entire local civil day.
- **D-14:** Keep shared calendar selection independent of astronomy coverage. Apply date limits to affected astronomy results and let other features apply their own coverage.

### Research and planning

- Select reference cases, fixture sources and implementation details within the approved policies. Define operation-specific validity and accuracy limits before claiming support. Include polar and near-grazing cases, single and multiple crossings where applicable, civil-day boundaries, DST, and verified and fallback height cases. Separate independent reference comparisons from formula parity.
- Update the applicable API, science, component and source-backed examples alongside implementation. Follow the existing website-to-shared-Flutter-to-screen pipeline for affected UI states and keep React and Flutter examples aligned.

</decisions>

<canonical_refs>

## Canonical references

Read these before planning or implementing.

### Scope and runtime

- `docs/next-steps.md` §11 provides the execution order and B6/D2 priority.
- `docs/runtime-contracts.md` defines the shared observer, current-input handling, availability and B6/D2 observer and time conventions.
- `.planning/ROADMAP.md` defines Phase 11 and the per-phase evidence, documentation and design gates.
- `.planning/REQUIREMENTS.md` defines AST-01 and AST-02 and carries forward DOC-01 and DOC-02.
- `docs/session-handoff.md` records the active JPL baseline and remaining B6/D2 work.
- `.planning/phases/10-current-baseline-and-runtime-consistency/10-CONTEXT.md` records the shared observer and local availability decisions.

### Scientific evidence and design

- `docs/astronomy-replacement.md` documents the event and Earth-orientation models, pinned reference evidence, JPL adoption and Swiss removal.
- `docs/data/topocentric-checkpoint.json`, `docs/data/event-checkpoint.json` and `docs/data/barycentre-offset-bound.json` record the existing reference evidence and its scope.
- `scripts/ephemeris/README.md` describes the ephemeris evidence tools. `NOTICE` records attribution.
- `website/AGENTS.md` defines the design and component pipeline.
- `website/content/planets-sky.mdx` documents time, frame, site and event conventions.
- `website/content/components/object-graph.mdx` and `website/content/components/status.mdx` cover existing graph and status behavior.

</canonical_refs>

<code_context>

## Existing code

- `lib/features/astronomy/domain/services/i_observing_ephemeris.dart` exposes nullable rise/set/transit results today. Coordinate the contract change across `lib/features/astronomy/data/jpl_observing_ephemeris.dart` and `lib/features/astronomy/data/jpl_astro_engine.dart`.
- `lib/core/engine/ephemeris/horizon_events.dart` already has typed internal crossing and above/below outcomes. Reuse the event definitions and qualify the search near grazing cases before promising absence. `lib/features/astronomy/domain/logic/observing_night_logic.dart` owns existing observing-night interval rules.
- `lib/core/engine/ephemeris/topocentric.dart` accepts explicit ellipsoidal height. `lib/features/context/domain/entities/observer_elevation.dart` represents mean-sea-level elevation with provenance. `lib/core/engine/ephemeris/leap_seconds.dart` reports whether an offset is verified. The adapter currently reads the offset without checking that flag.
- Follow the shared observer and keyed availability pattern in `lib/features/dashboard/presentation/providers/home_facts_provider.dart`, `lib/features/catalog/presentation/providers/rise_set_provider.dart` and `lib/features/catalog/presentation/providers/visibility_graph_notifier.dart`. Audit `lib/features/catalog/data/services/visibility_service_impl.dart` and other consumers of the old contract.
- Reuse the pinned inputs under `test/fixtures/ephemeris/` and the generators and validators under `scripts/ephemeris/`. The older codebase maps describe Swiss and predate the active JPL implementation.

</code_context>

<specifics>

## Specific examples

- A date with a Moon rise and no set still shows the rise time and a date-specific absence in the set row.
- A valid altitude curve stays visible when an object is above the event horizon for the whole day.
- A night crossing the verified time-data cutoff has no supported whole-night result. Independently qualified instants can still appear.

</specifics>

<deferred>

## Deferred scope

- Phase 19 owns nightly Forecast model acceptance. Phase 20 owns physical-device release qualification, including timing.
- Catalogue expansion, ISS tracking, and twilight remain in their existing roadmap positions.

</deferred>
