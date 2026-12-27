# Phase 19: Forecast and migrated-screen acceptance - Research

**Researched:** 2026-12-28
**Domain:** Flutter/Riverpod app. On-device celestial-event computation on the JPL DE442s chain, shared nightly sky-state model, Open-Meteo prediction range, guarded deletion of legacy verdict paths, screen acceptance sweep.
**Confidence:** MEDIUM overall. HIGH on repo facts, provider limits and call-site inventories (read or measured this session). MEDIUM/LOW on event algorithms, eclipse conventions, meteor-table rights and forecast skill at +10 days, which are `[ASSUMED]` or `[CITED]` only.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions

(Copied verbatim from `19-CONTEXT.md` `## Implementation Decisions`. Research notes on items that repo evidence shows are stale follow this block under "Stale or corrected decision text"; they do not change the lock.)

### Events (owner-requested, 2026-12-25)

- **Events of today.** Use the selected observer’s existing noon-to-noon frame to assign observing dates and the qualified observing interval to evaluate local windows. Keep a post-midnight event in its owning observing night. Include an event whose allowed viewing interval overlaps the frame even when its exact occurrence is outside that frame, subject to the event type’s rules. The plan must specify the handling of informational, instant, bounded and multi-night events, including how they appear across dates.
- **Upcoming events.** Use civil-date offsets +1 to +7 in the observer’s IANA time zone. Group by observing date and present dates in order. Keep the phenomenon’s actual occurrence time separate from any locally recommended viewing time. Use shared rows with a name, event time or date, and the applicable rating or reason. Use the same UI and outcome semantics on Home and Forecast. Forecast coverage governs the weather disclosure, including when only astronomical guidance can be computed.
- **Evaluate visibility.** Use the Phase 18 rating and availability vocabulary and Astr’s qualified inputs. Intersect the event’s allowed window, the night’s eligible interval and the observing windows for all required targets. Rate only the resulting opportunity. Use event-type validity rules for time-critical phenomena such as eclipses. Informational records can show their occurrence time without a visibility rating. Preserve **Not visible**, **Too cloudy**, weather missing, and unsupported calculations as distinct outcomes. Only classify cloud blockage when usable weather covers the relevant clear-sky opportunity.
- **Source and acceptance.** Use Astr’s qualified calculations or a source with documented provenance and redistribution terms. Declare supported event types and date coverage. An empty period, expired catalogue, missing provider and polar/no-night result are distinct. Require independent event-time fixtures and UI/provider coverage for the shared Home/Forecast rows.

### Event source (discussed 2026-12-28)

- **D-01:** Events are **computed on device from Astr’s own calculations** (Swiss Ephemeris via `sweph` and the bundled ephemeris asset), not from a third-party feed and not from a shipped precomputed catalogue. Asteria’s feed stays behaviour reference only. Coverage is therefore not tied to a catalogue end date; the supported event types and the computable date range are declared in code and docs, and an unsupported type or out-of-range date is its own state. — **Reversibility:** costly — the event provider interface is consumed by Home, Forecast and their tests, but a catalogue-backed provider could be swapped in behind the same interface.
- **D-02:** The first qualified event set, each with independent reference-time fixtures, is: **Moon phases and Moon/planet and planet/planet conjunctions or close approaches; meteor showers; solar and lunar eclipses; oppositions, elongations, equinoxes and solstices.** Multi-target events use the common usable window of all required targets.
- **D-03:** Meteor shower dates and activity windows come from a documented fixed table (published peak/active ranges, with source and licence recorded), because they are not derivable from ephemeris alone. Researcher must choose and document the source and decide the radiant-altitude handling. This is the one non-computed input; its provenance must be recorded like any other source.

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

- **D-11:** The phase **widens the prediction range to ±10 days around today** (10 days back, 10 days ahead; supersedes the earlier ±7 figure). Today weather and air quality are fetched with `forecast_days: 4` and `past_days: 3` (`lib/features/dashboard/data/datasources/open_meteo_weather_service.dart:42-43`, `open_meteo_air_quality_service.dart:40-41`), so the app predicts only about three days either way. After this phase, verdicts, nightly sky state, weather, air quality, graphs, Atmospherics and Forecast days all cover the 21 observing nights from today−10 to today+10. Researcher to confirm Open-Meteo limits per endpoint (including air quality) and hourly-resolution/accuracy limits at 10 days. Where a provider cannot supply a day, D-04’s `--:--` plus pill behaviour applies; the app must never imply coverage it lacks. — **Reversibility:** costly — changes request parameters, cache keys, pruning windows, payload size and every consumer of the weather envelope.
- **D-12:** The calendar limits selectable dates to today−10 through today+10, disabled not hidden, and the same bounds govern the shared selected-night context. **Correction (2026-12-28, verified in repo):** `AstrCalendar` (`lib/core/design/astr_calendar.dart`) already takes `first`/`last` and the app already passes today±10, so this is **not a component change**. Remaining work: one shared definition of the bounds (currently computed in three places, one with a literal 10), tests, and one sentence on `night-calendar.mdx`.
- **D-13:** The plan must cover the knock-on effects: cache keys and staleness windows (`cached_weather_repository.dart`, air-quality repository), cache pruning, background sync payloads, selected-night clamping when the day rolls over or the observer changes, and the Upcoming events window (+1 to +7, unchanged) lining up with real weather coverage. Update `docs/runtime-contracts.md` and the website forecast/calendar pages to the new range.

### Event row design (owner reference screenshot, 2026-12-28)

Reference: owner screenshot of Asteria's "Events this night" list (structure only; Astr's tokens, type and components apply, not Asteria's colours or font).

- **D-14:** Events of today is a **card list**. Each row has a leading round icon by event type (calendar for informational, conjunction/elongation glyph, meteor-shower glyph, etc.), the event name, then one line: an informational event shows only its event time ("At 8:02 AM"); a rateable event shows a **visibility tag** (word label, e.g. Fair, Excellent, plus Not visible, Too cloudy, unavailable per Phase 18 vocabulary) followed by the viewing window ("until 6:48 AM"). The tag is named by its words, never colour alone, and uses the existing Astr rating pill, not copied colours. The section title follows the Astr section-header component. Home and Forecast Upcoming events use this same row. The row says each thing once.
- **D-15:** The trailing **eye icon in the reference is replaced by a map icon**. Tapping it opens the Sky Map at the event's associated object when the map supports that object type. If the map does not support it (for example comets), show a **toast** with a short plain message such as "Comets are not supported by star map". Informational events with no object (for example Earth at perihelion) show no map icon. Use the Sky Map's existing target/search-tracking entry point; do not change Sky Map behaviour. Which object types the map supports is read from the map's real capability, not hard-coded per event.
- **D-16:** **Correction (2026-12-28, verified in repo):** the toast already exists (`website/content/components/toast.mdx`, `AstrToast`/`showAstrToast` in `lib/core/design/astr_feedback.dart`). Phase 19 only calls `showAstrToast`. The map-icon button uses an existing icon-button option; new components (event row, event list, forecast day row) and option extensions are specified in `19-UI-SPEC.md`, built website-first. The toast wording ("star map" vs "Sky Map") is an open owner item.

### Claude's Discretion

- Internal structure of the event provider, evaluation pipeline and caching; isolate offload for event scans.
- Exact meteor-shower table source, subject to D-03 provenance requirements.
- Plan ordering and wave split across event engine, Home, Forecast and acceptance work.

### Deferred Ideas (OUT OF SCOPE)

Pending owner decision (D-18): Algol minima, Moon apogee/perigee, Moon greatest declination, planet retrograde starts. Event types beyond D-02 (for example comet apparitions, ISS passes in the event list) belong in a later phase unless the owner adds them.
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| UX-01 | Forecast uses the same nightly sky-state and cause model as Home, not the legacy star-rating logic; date selection updates the shared context truthfully within actual forecast coverage; Upcoming events covers the seven observing nights after Home's selected night, grouped by local observing date, same rows as Home. | Sections Q5 (Forecast), Q1 (range and coverage), Q2/Q3 (events and evaluation), Q8 (components), "Per-night sky-state provider". |
| UX-02 | Home, graphs, Atmospherics, object details, Forecast, settings, locations, Splash and Terms meet their real-data, loading, stale/offline, error, empty, polar/no-night and responsive contracts using existing Astr components. Home replaces Tonight's highlights with Events of today for the selected observing night, including events after midnight. | Sections Q7 (acceptance inventory), Q2 (frame ownership), Q4 (map entry), Q8 (components), Validation Architecture. |
| UX-03 | Legacy verdict/calculation paths are removed only after callers migrate and regression checks pass; interface/source excerpts and narrative documentation match the active paths. | Section Q6 (grep-verified caller lists, test dependencies, docs and manifest entries), plan decomposition (deletion in the migrating plan). |
</phase_requirements>

## Project Constraints (from CLAUDE.md)

Root `CLAUDE.md` and `website/AGENTS.md` carry the same authority as locked decisions. The planner must verify each task against these.

- **Design system is the authority.** Never change a colour stop, never add a gradient, never create a one-off widget, never invent copy, labels, pills, status lines or sentences. Use the existing `Astr*` component and its options; if an option is missing: website docs first, then `lib/core/design/` (byte-for-byte mirror from `website/content/flutter/`), then the screen. After any design-system file change: `cd website && npm run sync && npm run check`.
- **Phase 18 UI guardrails** apply to Objects, object detail and satellite screens: read `18-POST-UAT-CHANGES.md` and the "Post-UAT amendments" in `18-UI-SPEC.md` first; do not restore an older plan; do exactly what the owner asks; do not extend a change to neighbouring screens.
- A row says one thing once. Unavailable values are `--:--` with one short info pill. Never express meaning by colour alone.
- Look at the running app (iPhone 17 Pro simulator, hot restart for provider changes) before reporting a screen done.
- **Do not run `dart format`** on `object_list_item.dart`, `object_detail_notifier.dart`, `catalogue_search_provider.dart` (it rewrites hundreds of lines). Run it only on newly created files.
- Dart strict mode (`strict-casts`, `strict-inference`, `strict-raw-types`), single quotes, `prefer_final_locals`, `Either<Failure, T>` for fallible async repository calls, `///` doc comments on public API, test files mirror source paths and end `_test.dart`, riverpod `@riverpod` codegen where used (`dart run build_runner build`). Feature layout `domain/data/presentation`; presentation does not import `data/` directly.
- Website `AGENTS.md`: app edits and website edits are separate commits; never stage `.planning` or the root `CLAUDE.md`; app edits are separate commits at the repository root, synced `content/source` copies and page edits are website files committed separately after the app commit; verification order `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`; "report real results, a step you did not run is reported as not run".
- Prime rules: every length is an `AstrSpace`/`AstrSize`/`AstrRadius` token, every font size an `AstrType` step, every colour a stop via `AstrRoles`/`AstrColors`/`Mag`/`AstrTone`. No pixel literals.
- GSD: file changes go through a GSD command; design fixes found in verify-work are made in that session (no separate fix-planning cycle).
- Memory-recorded owner rules: unavailable values are `--:--` plus one (i) pill with short plain copy; do exactly what is asked; never run unbounded production calls (Worker `/health` scans 37.5M D1 rows; not relevant here, the weather and air-quality clients call Open-Meteo directly, `ApiConfig.useProxy = false`).

## Summary

Phase 19 is mostly **integration and deletion work on top of a mature stack**, plus **one genuinely new subsystem (the on-device event engine)** and **one structural refactor (a night-keyed sky-state provider)** that both Forecast day rows and Upcoming events need. Five findings change the plan and must be read before planning:

1. **D-01 is stale about the ephemeris.** There is no `sweph`. The app runs on the bundled JPL DE442s kernel through `JplAstroEngine` / `JplObservingEphemeris`, and a boundary test forbids Swiss code (`test/features/astronomy/ephemeris_boundary_test.dart:32` `test('sweph is not a dependency'`). The legacy Meeus `AstroEngine` and `EngineIsolateManager` named in CONTEXT's "Reusable Assets" are referenced only by their own tests. The event engine must be built on the JPL chain, and the chain's validity window ends soon: topocentric operations at `2027-02-27` (`JplOperationCoverage.rotationEndUtc`), geocentric time scale at `2027-07-01` (`LeapSeconds.verifiedUntil`). Events therefore have a real, declared coverage end about two months after today, which the "unsupported date" state must express.
2. **Air quality cannot reach +10 days.** Open-Meteo's air-quality API allows `forecast_days` 0 to 7 and CAMS global has a 5-day forecast; a live request with 11 returned `Forecast days is invalid. Allowed range 0 to 7. Given 11.`, and a live request with 7 returned data only to about today+4. The weather API allows 16. So ±10 is achievable for weather but not for aerosol; the verdict already tolerates missing aerosol (default optical depth, disclosed as partial), so the range holds for the verdict, but the disclosure design for Forecast rows beyond about +4 is an **open owner question** (one-pill rule vs. two disclosures).
3. **The current weather window is ±2 days, not ±3.** The request is `past_days: 3, forecast_days: 4`, but `weatherWindow()` retains `today−2 .. today+2` (`observer_timezone.dart:16,18`), and that single function governs the weather cache, the air-quality cache and the eligibility check. Widening is therefore one function plus two request constants, **plus the air-quality `maxHours = 200` guard**, which would reject any ±10 response whole (a live ±10/+7 response had 408 hourly rows).
4. **Forecast day rows need a per-night verdict, which does not exist.** `skyVerdictResultProvider` and `skySamplesResultProvider` are keyed to the one selected frame (`nightPlotInputKeyProvider`). Forecast (7 nights) and Upcoming events (+1..+7 nights) need the same inputs per night. Also, `SkyVerdictCalculator.compute` withholds the verdict if any night hour lacks cloud (`SkyVerdictGap.weatherHours`), so D-04's "astronomical state beyond coverage" has no existing function. The existing `SkySample.clear` baseline plus the public `AstrSkyModel.nightState(List<SkyHour>)` give a documented way to compute it without new science, but its words need sign-off.
5. **The UI-SPEC token-guard command has a false-positive bug.** Its pattern `Colors\.` matches `AstrColors.` and `AstrGraphColors.`. With `\bColors\.` the whole `lib/features`, `lib/app` tree has exactly two hits: `forecast_screen.dart:225` (legacy rating, deleted by migration) and `sky_map_screen.dart:1622` (Sky Map, not in the migrated-screen list).

**Primary recommendation:** Build the event engine as a new `lib/features/events/` feature on the JPL geometry (extracting the private `_Geometry` helper), evaluate visibility by **reusing `CatalogueVisibilityClassification` with a min-altitude composite geometry and an allowed-window clip** (meteor showers need their own small rule), generalise `_gatherNightInputs` into a night-keyed family that Forecast and Upcoming events share, widen the range in one shared definition (`weatherWindow` plus two request constants plus `maxHours`), build the three new components and three option extensions website-first, and **delete each legacy path in the plan that migrates its last caller** (Home plan deletes the highlights stack; Forecast plan deletes `ForecastLogic`, `QualitativeConditionService`, the dead condition-quality provider and `BortleMpsasConverter`).

## Stale or corrected decision text (does not reopen the lock)

| Where | Text | Evidence | Effect on planning |
|-------|------|----------|--------------------|
| D-01 | "Swiss Ephemeris via `sweph`" | `pubspec.yaml` has no sweph; `test/features/astronomy/ephemeris_boundary_test.dart:24` forbids `package:sweph/` imports and `:32` asserts `test('sweph is not a dependency'`; `docs/astronomy-replacement.md:3` "the app runs on the JPL chain and Swiss Ephemeris is removed" `[VERIFIED: repo reads]` | Event engine uses DE442s via `SpkType2`. REQUIREMENTS AST-02 says "no Swiss code or assets return". Intent of D-01 (on-device, own calculations) stands. |
| CONTEXT Reusable Assets | "`sweph` ... `lib/core/engine/` (`AstroEngine`, `EngineIsolateManager`)" | `AstroEngine` (core/engine) and `EngineIsolateManager` are referenced only by `test/core/engine/*`; `astroEngineProvider` returns `JplAstroEngine` (`docs/astronomy-replacement.md:11`) `[VERIFIED: rg this session]` | No isolate manager exists for the JPL chain. "Isolate offload" is a design task, not a reuse. |
| D-11 | "predicts only about three days either way" | `weatherWindow` retains `local.day - 2` to `local.day + 3` (exclusive), so the retained window is today−2..today+2 (`lib/features/context/domain/entities/observer_timezone.dart:16,18`) `[VERIFIED]` | The jump is from ±2 to ±10, with the existing 1-day guard on each side of the request preserved. |
| D-12 | "computed in three places, one with a literal 10" | `scaffold_with_nav_bar.dart:31` `static const Duration _dateRange = Duration(days: 10);` used at `:101-102` and `:119-122`; `sky_map_screen.dart:1069-1070` literal `today.day - 10` / `today.day + 10` `[VERIFIED]` | Confirmed. D-12's "not a component change" also confirmed. |
| UI-SPEC section B guard | `Colors\.` pattern | Matches `AstrColors.spaceGrey` (`catalog_screen.dart:340`) and `AstrGraphColors.` (painters) `[VERIFIED: rg]` | Use `\bColors\.` (and `\bAppColors`) in the guard so the acceptance command is meaningful. |
| UI-SPEC OPEN 6 | toast wording "star map" vs "Sky Map" | The Sky Map already toasts `Not on the Sky Map` when a `find` misses (`sky_map_screen.dart:725`) `[VERIFIED]` | A wording precedent exists for owner sign-off; the planner still must not choose. |

## Architectural Responsibility Map

| Capability | Primary Tier | Secondary Tier | Rationale |
|------------|-------------|----------------|-----------|
| Event computation (phases, conjunctions, oppositions, elongations, equinox/solstice, eclipses) | Engine/Data (`lib/features/astronomy/data`, `lib/core/engine/ephemeris`) | Domain (event types, rules) | Needs the DE442s kernel, light-time, precession-nutation; pure geometry, no UI. |
| Meteor-shower table | Data (bundled asset with provenance) | Domain (activity/radiant rule) | Only non-computed input (D-03). Radiant altitude comes from the existing fixed-direction trajectory. |
| Event ownership, DST, midnight, polar | Domain (pure functions on `ObservingNight`, `observingFrameOf`) | Provider (keyed by frame) | Must reuse one frame definition; no second night definition. |
| Visibility evaluation of an event | Domain (`CatalogueVisibilityClassification` reuse, common-window composite) | Provider (night sky set) | Scoring is a pure function with a documented three-port contract. |
| Per-night sky state and cause | Provider (night-keyed family) | Domain (`SkyVerdictCalculator`, `AstrSkyModel`) | Forecast rows and Upcoming events both need N nights of the Home model. |
| Prediction range (weather and air quality) | Data (request constants, `weatherWindow`, validators) | Provider (eligibility) | One window function drives cache, pruning and eligibility. |
| Selected-night bounds and clamp | Domain (`observing_night_date.dart`) | Provider (`AstrContextNotifier`), Presentation (stepper, sheet, Sky Map) | Three callers compute bounds today. |
| Event row, event list, forecast day row, date column | Presentation (`lib/core/design/` components) | Website docs/React (source of truth) | Website-first pipeline; screens never draw their own. |
| Map button and not-supported toast | Presentation (composes `AstrGlassTile`, `showAstrToast`) | Sky Map route (`/sky-map?find=`, unchanged) | Capability read from `skyMapHolds`. |
| Legacy deletion | Repo-wide | Website (manifest, MDX excerpts), docs | Same plan as the last caller migration. |

## Standard Stack

No new runtime or dev package is required for this phase `[VERIFIED: UI-SPEC "No third-party ... package is added"; repo reads]`. Everything below already exists in `pubspec.yaml`.

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Flutter / Dart | 3.35.1 / 3.9.0 `[VERIFIED: flutter --version, dart --version]` | App and tests | Project platform (CLAUDE.md constraint). |
| `flutter_riverpod` | ^2.6.1 (`pubspec.yaml:38`) | Keyed providers, families, `AsyncValue` | Established state pattern; the night-keyed family follows `siteNightKey` / `settledForKey`. |
| `go_router` | ^16.2.4 (`pubspec.yaml:47`) | `/sky-map?find=` navigation | Existing route (`app_router.dart:97`). |
| `timezone` + `lat_lng_to_timezone` | ^0.10.1 / ^0.2.0 (`pubspec.yaml:72-73`) | Civil-date arithmetic in the observer zone, DST | Already used by `observerTimezone`, `ObservingNight.frame`. |
| `tabler_icons_plus` | 3.56.0 (`pubspec.yaml:37`) | Event-type glyphs, map glyph | All nine UI-SPEC candidate glyphs exist: `circlesRelation`, `meteor`, `sunMoon`, `moon2`, `calendarStar`, `arrowsLeftRight`, `planet`, `moon`, `map` `[VERIFIED: grep of pub-cache 3.56.0 sources]`. |
| `equatable`, `fpdart`, `intl` | existing | Value types, `Either`, date formats | Repo conventions. |

### Supporting (in-repo building blocks to reuse, not libraries)
| Component | Location | Purpose | When to Use |
|-----------|----------|---------|-------------|
| JPL chain | `lib/core/engine/ephemeris/*` (`spk_type2.dart`, `light_time.dart`, `earth_orientation.dart`, `horizon_events.dart`), `lib/features/astronomy/data/jpl_*.dart` | Geometry for events | New event module extracts `_Geometry` from `jpl_astro_engine.dart:310`. |
| Qualified interfaces | `i_observing_ephemeris.dart` (`altitudeTrajectory`, `fixedTrajectory`, `observingNightForSite`, `dailyEvents`) | Geometry for visibility | Per-target altitude curves for the common-window composite. |
| `CatalogueVisibilityClassification` | `lib/features/catalog/domain/services/catalogue_visibility.dart` | Rating ladder and windows | Event rating (excellent..very poor), windows, `Too cloudy` vs `Not visible`. |
| `CatalogueVisibilityTag` | `catalogue_visibility_provider.dart:927` | Word-to-tone map for the pill | The one tone mapping; never re-typed. |
| `SkySampleSet`, `SkyVerdictCalculator`, `AstrSkyModel` | `sky_verdict.dart`, `astr_sky_model.dart` | Hourly sky inputs and states | Per-night sky inputs for events and Forecast rows. |
| `ObserverInputKey`, `CurrentInput`, `settledForKey` | `core/providers/observer_input_provider.dart` | Keyed, race-safe state | Every new provider. |
| `showAstrToast`, `AstrSectionHeader`, `AstrListRow`, `AstrPill`, `AstrGlassTile`, `AstrCalendar` | `lib/core/design/` | UI | Composed per UI-SPEC. |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| On-device JPL events (D-01) | Bundled precomputed catalogue | Locked out by D-01; reversible behind the provider interface only. |
| IMO working list for showers | IAU MDC established list | Both unlicensed on their download pages (see Meteor table). Owner/rights action decides. |
| New scorer family for meteor showers | Extend `CatalogueVisibilityFamily` | Extending touches the Python reference, the web port and shared vectors (three-port contract); a separate small pure function does not. |

**Installation:** none. Fixture regeneration reuses the pinned `scripts/ephemeris/requirements.txt` (`spiceypy==8.2.0`, `numpy==2.5.4`, `pyerfa==2.0.1.5`).

**Version verification:** versions above were read from `pubspec.yaml` and the local toolchain this session. No registry lookup was needed because no package is added.

## Package Legitimacy Audit

No package is installed by this phase. The only external packages touched are the **pre-existing, version-pinned fixture-generator dependencies** from Phase 11 (`scripts/ephemeris/requirements.txt`). The legitimacy seam was run for completeness:

| Package | Registry | Age | Downloads | Source Repo | Verdict | Disposition |
|---------|----------|-----|-----------|-------------|---------|-------------|
| spiceypy | PyPI | latest publish 2026-11-11 `[VERIFIED: gsd-tools package-legitimacy]` | unknown (PyPI gives none) | github.com/AndrewAnnex/SpiceyPy | SUS (reason `unknown-downloads` only) | Pre-existing Phase 11 pin, dev/fixture-only, never shipped. Flagged: planner adds a `checkpoint:human-verify` before any fresh install; the README's offline-wheel-with-SHA procedure (`docs/astronomy-replacement.md:145`) is the accepted install path. |
| pyerfa | PyPI | latest publish 2024-11-11 | unknown | github.com/liberfa/pyerfa | SUS (`unknown-downloads` only) | Same as above. |

**Packages removed due to [SLOP] verdict:** none.
**Packages flagged as suspicious [SUS]:** spiceypy, pyerfa (dev-only fixture generators; not in the app). `spiceypy` is **not installed** in the repo venv today (`ModuleNotFoundError`), see Environment Availability.

## Q1. Prediction range (D-11, D-12, D-13)

### Provider limits `[CITED: open-meteo.com docs, fetched this session]` and live measurement `[VERIFIED: curl this session]`

| Endpoint | Parameter | Documented | Measured |
|----------|-----------|-----------|----------|
| Forecast `api.open-meteo.com/v1/forecast` | `forecast_days` | default 7, "Up to 16 days of forecast are possible" `[CITED: open-meteo.com/en/docs]` | `forecast_days=11&past_days=10` returned 504 hourly rows (21 days), all five variables non-null through the last row. |
| Forecast | `past_days` | 0 to 92 `[CITED: open-meteo.com/en/docs]` | 10 accepted. |
| Air quality `air-quality-api.open-meteo.com/v1/air-quality` | `forecast_days` | default 5, "Up to 7 days of forecast are possible"; CAMS global "Forecast length is 5 days" `[CITED: open-meteo.com/en/docs/air-quality-api]` | `forecast_days=11` returned `{"error":true,"reason":"Forecast days is invalid. Allowed range 0 to 7. Given 11."}`. With `forecast_days=7&past_days=10`, 408 rows, `us_aqi` last non-null at index 361 and `aerosol_optical_depth` at 360, i.e. about today+4 (non-null stops at 2027-01-01 00:00 UTC for a request made on the 2026-12-27 UTC day). |
| Air quality | `past_days` | 0 to 92 `[CITED]` | 10 accepted. |
| Air quality | resolution | European domain hourly, **global domain 3-hourly**; data from Aug 2022 `[CITED]` | The app pins `domains=cams_global` (`open_meteo_air_quality_service.dart:16-17` `static const String domain = 'cams_global';`). Existing validator already accepts quarter-hour marks. |

Free-tier limits `[CITED: open-meteo.com/en/pricing and /en/terms]`: 600 calls/minute, 5,000/hour, 10,000/day, 300,000/month, per IP and per application, non-commercial. A request for "more than 2 weeks of data for a single location" counts as multiple calls, fractionally (2 weeks with 15 variables is 1.5 calls; the page's calculator shows 14 days is 1.0). The app calls Open-Meteo **directly** (`ApiConfig.useProxy = false`, `api_config.dart:7`), so limits are per device IP. A 21 to 23-day weather request is about 1.5 to 1.6 calls (inference from the fractional rule `[ASSUMED]` on the exact formula); the foreground refresh is every 30 minutes (`cached_weather_repository.dart:64` `static const Duration refreshInterval = Duration(minutes: 30);`), so one device uses well under 100 call-units a day against a 10,000/day IP limit.

Payload `[VERIFIED: curl]`: weather `past_days=10&forecast_days=11`, five variables, 14,891 bytes raw and 4,233 bytes gzip (504 rows). Air quality 408 rows was 8,149 bytes. The Hive entry stores about 9 fields per hour as JSON (`cached_weather_repository.dart` `_write`); 504 hours is on the order of 100 KB per place `[ASSUMED]` size estimate.

### Hourly resolution and skill at +10 days
- Open-Meteo documents that for models without hourly output "data are interpolated to hourly values" and that where the highest-resolution model's length is exceeded "the next coarser model fills the gap" `[CITED: open-meteo.com/en/docs]`; ICON is 7.5 days, GFS 16, ECMWF IFS 15 `[CITED]`. So at +8..+10 days the hourly cloud series comes from a coarser, interpolated model. The Open-Meteo pages state no cloud-cover accuracy by lead time. That cloud-cover skill at 8 to 10 days is low is general meteorological knowledge `[ASSUMED]`. Whether a rated state should be shown at those leads is a **product question** (see OQ3): the app's rule "never imply coverage it lacks" is about coverage, not skill.

### Recommended exact parameters (preserving the existing one-day guard on each side)
| Constant | Today | Recommended | Why |
|----------|-------|-------------|-----|
| Weather `past_days` (`open_meteo_weather_service.dart:43`) | `3` | `11` | Retained window is today−10; the 1-day guard for DST/local-day boundaries is existing practice (doc comment `:33` "Request guard days for DST boundary offsets"). |
| Weather `forecast_days` (`:42`) | `4` | `12` | Retained window ends today+10 inclusive plus one guard day; within the documented 16 cap. |
| `weatherWindow` (`observer_timezone.dart:16,18`) | `day - 2` / `day + 3` | `day - 10` / `day + 11` (end exclusive, so today+10 inclusive) | One function governs the weather cache `_withinWindow`/`_complete`, the air-quality `_withinWindow` and `weatherSupportedWindowProvider`. |
| Air quality `past_days` (`open_meteo_air_quality_service.dart:41`) | `3` | `11` | Same window start. |
| Air quality `forecast_days` (`:40`) | `4` | `5` | CAMS global forecast length is 5 days; asking for 7 returns nulls the validator drops, with no benefit. |
| Air quality `maxHours` (`:25`) | `200` | about `400` (16 days = 384 hours, plus fractional-zone headroom; a proposal, one constant) | At 200 any ±10 response is rejected whole (`:66` `if (times.length > maxHours) throw`). The doc comment at `:23-24` ("covers 7 days (168 hours)") must be updated. |
| Shared range constant | literal 10 in three places | one `kObservingNightRangeDays = 10` beside `kObservingNightHour` in `observing_night_date.dart` | Consumed by `weatherWindow`, the stepper, the picker sheet and the Sky Map picker. |

Exact values for the two guard constants and `maxHours` are proposals the planner may adjust, but they must satisfy two invariants proven by the code: **(a)** the weather request must cover the whole `weatherWindow`, otherwise `_complete()` (`cached_weather_repository.dart:227-238`) is permanently false, the envelope is `Availability.partial`, and `getForecast` re-fires `refreshForecast` on every read (`:210-211`); **(b)** air-quality `maxHours` must exceed the request's hour count or every response fails.

### Every place that assumes the old window (grep-verified)
| Place | Evidence | Action |
|-------|----------|--------|
| Weather request constants | `open_meteo_weather_service.dart:42-43` | Change; update `test/...` only where asserted (none for weather; see AQ). |
| Air-quality request constants and cap | `open_meteo_air_quality_service.dart:25,40-41`; asserted at `test/features/dashboard/data/datasources/open_meteo_air_quality_service_test.dart:55-56` and `test/features/dashboard/domain/logic/aerosol_tracer_test.dart:30-31` | Change and update both tests. |
| `weatherWindow` | `observer_timezone.dart:13-21`; callers `cached_weather_repository.dart:153,228`, `cached_air_quality_repository.dart:191`, `weather_provider.dart:101` | One edit. Tests that call it (`cached_weather_repository_test`, `cached_air_quality_repository_test`, `air_quality_provider_test`, `input_recovery_provider_test`, `iss_observer_site_provider_test`) recompute from the function, so mostly adapt. |
| Cache keys | `locationKey(p)` is `'${lat}:${lon}'` (`cached_weather_repository.dart:84`); entries are keyed per place, not per window | **No key change and no migration needed.** Old entries hold ±2 days; after widening `_complete()` is false, availability is `partial`, a background refresh fills the rest and merges same-grid hours (`:262-290`). |
| Staleness constants | weather `refreshInterval` 30 min; air quality `refreshInterval` 3 h, `staleAfter` 12 h (`cached_air_quality_repository.dart:63,68`) | Independent of window width; unchanged. |
| Extra-place retention | `Duration(days: 6)` (`cached_weather_repository.dart:90`) | Independent; leave, but doc line must not imply it tracks the window. |
| Pruning | `WeatherCachePruningService` ("older than Today 09:00") is referenced **only by its own test** | Not wired: no pruning-window work; `_withinWindow` trims on every write. |
| Background sync | `callbackDispatcher` is a **deliberate no-op** (`background_sync_handler.dart:16-24`); `WeatherBackgroundSyncService` and `LocationPrefetchService` are instantiated nowhere in `lib` | No payload to resize. Document "background sync is deferred; no change". |
| Weather consumers of hour lists | `nightHours` uses `forecast.hours.first` only for the minute phase (`night_window_provider.dart:51`); `iss_tracking_provider.dart:437` loops `payload.hours` | Safe at 504 hours. |
| Forecast list length | `kForecastNights = 7` (`daily_forecast.dart:14`) | Row count is UI-SPEC OPEN 1; unchanged by default. |
| Calendar bounds | `scaffold_with_nav_bar.dart:31,101-102,119-122`; `sky_map_screen.dart:1069-1070` | One shared helper (below). |
| Selected-night clamp | `updateDate` (`astr_context_provider.dart:248-266`) never validates range; `advanceClock` (`:315-326`) only moves when `isCurrentTime` | **New**: clamp to nearest bound on `updateDate`, on `updateLocation` (zone change), and on rollover for a non-current selection. |
| Docs naming the old window | `docs/runtime-contracts.md:234,254,304,438,439`; `docs/session-handoff.md:429`; `docs/astr_sky_synthesis.md:581`; `docs/next-steps.md:130`; `website/content/weather-clouds.mdx:30,71,79,135`; `website/content/offline.mdx:26,208`; `website/content/components/night-calendar.mdx` (add one sentence) | Update in the same plan (D-08, D-13). Run `node scripts/sync-source.mjs` after any mirrored file changes. |

Coverage the app may claim is therefore: **weather** today−10..today+10; **aerosol** to about today+4 (rest defaulted and disclosed); **astronomy** limited by the JPL window; **zone** unaffected.

## Q2. Event engine (D-01, D-02, D-03)

### What exists and what does not
- **Exists** `[VERIFIED: read]`: geocentric, light-time-corrected position (`lightTimeCorrectedPosition`), precession-nutation (`precessionNutationMatrix`, `nutation2000B`, `meanObliquity2006`), the private `_Geometry` (geocentric AU, phase angle, ecliptic longitude and latitude of date) in `jpl_astro_engine.dart:269-326`, the Moon's phase angle and illuminated fraction (`getMoonPhaseInfo`, `:209-243`), topocentric altitude/azimuth (`TopocentricFrame.body`), altitude trajectories every 15 minutes, rise/set events with certified crossings (`JplObservingEphemeris`), fixed-direction trajectories and events (`fixedTrajectory`, `fixedDailyEvents`), the qualified observing night (`observingNightForSite`).
- **Does not exist**: any root-finding of phases, equinoxes, conjunctions, oppositions or elongations; any eclipse geometry; any event model. `IQualifiedObservingEphemeris` (`i_observing_ephemeris.dart:16-63`) exposes only `dailyEvents`, `fixedDailyEvents`, `observingNightAtSite`, `observingNightForSite`, `altitudeTrajectory`, `fixedTrajectory`. `CelestialBody` is `sun, moon, mercury, venus, mars, jupiter, saturn, uranus, neptune, pluto` (`celestial_body.dart`); Mars to Pluto resolve to system barycentres, with the centre offset bounded below 60″ (`docs/data/barycentre-offset-bound.json` `"displayTargetArcsec": 60.0`) `[VERIFIED]`, which is negligible for event timing.

### Coverage is bounded by the engine (declare it in code)
`JplOperationCoverage.rotationEndUtc = DateTime.utc(2027, 2, 27)` (`jpl_operation_coverage.dart:26`) and `LeapSeconds.verifiedUntil = DateTime.utc(2027, 7)` (`leap_seconds.dart:12`). Geocentric events (instants) are supported to the leap-second limit; **topocentric** visibility windows to 2027-02-27; the DE442s inventory is checked by `qualifiedKernelWindow`. STATE records this as a "published product limit" (`.planning/STATE.md:273`). Consequence: Upcoming events (+7) and Events of today go `Date not supported` from about 2027-02-20 (ahead of the cliff) unless a newer Earth-orientation qualification ships. The event provider must **return the typed `AstronomyDateUnsupported` outcome** and map it to the existing short words `Date not supported` (`HomeSkyHero.limitLabel`).

### Algorithms (recommended; precision numbers are proposals)
All of the following reuse the same ecliptic-of-date geometry; each is "scan at a coarse step, bracket a sign change, refine to about 1 second" `[ASSUMED: standard approach]`. The repo already has a golden-section maximiser (`_refineMaximum`, `jpl_observing_ephemeris.dart:530`, private) and a horizon search; a small shared scan-and-refine helper in the new module is cleaner than exposing those.

| Event | Quantity | Scan step | Note |
|-------|----------|-----------|------|
| Moon phases | Moon-Sun ecliptic longitude difference equals 0, 90, 180, 270 (matches `getMoonPhaseInfo` `phaseAngle`) | 6 h | Moon moves about 12°/day. |
| Equinoxes, solstices | Sun apparent ecliptic longitude of date equals 0, 90, 180, 270 | 1 day | Apparent, true equinox of date, as USNO defines them `[ASSUMED]`. |
| Oppositions | Planet minus Sun ecliptic longitude equals 180 | 1 day (outer planets) | Mars..Pluto are barycentres (above). |
| Greatest elongation | Extremum of angular Sun-planet separation (Mercury, Venus) | 6 h to 1 day | Use the existing golden-section pattern. |
| Conjunctions / close approaches | Convention is a decision: equal ecliptic longitude, equal right ascension, or minimum angular separation; geocentric or topocentric | 6 h | Moon parallax is up to about 1°, so a geocentric and a topocentric conjunction can differ by hours. See OQ5. |
| Solar eclipses | New Moon with small Moon ecliptic latitude, then topocentric Sun-Moon separation against the sum of angular radii for local contacts | 1 min near contacts | No engine support; mean radii constants are a documented choice. |
| Lunar eclipses | Full Moon, Earth-shadow geometry (umbra/penumbra radii), contacts from separation against shadow radius | 1 min near contacts | Shadow-enlargement convention differs between sources (it moves contact times by minutes) `[ASSUMED]`; declare it and the tolerance. |

Extraction needed: promote the private `_Geometry`/`_geometry` of `JplAstroEngine` into a public shared helper (for example `lib/core/engine/ephemeris/solar_system_geometry.dart`), keeping `getMoonPhaseInfo` byte-for-byte behaviour (regression-tested by existing `jpl_astro_engine_test.dart`).

### Isolate offload (Claude's discretion)
The 32 MB kernel is loaded once in the main isolate (`BundledKernel.shared()`, `bundled_kernel.dart:30-40`) from `rootBundle`, and no isolate manager serves the JPL chain. A background isolate would need its own kernel copy and asset access (`BackgroundIsolateBinaryMessenger` for `rootBundle`, `[ASSUMED]`). **Recommendation:** compute on the main isolate in bounded slices with `await` yields, cache results per (place, frame), and offload only if a measured frame budget is exceeded (the measured-budget gate belongs to Phase 20, QUAL-02). The scan cost is small: a 7-night window needs about 7 to 28 short scans.

### Frame ownership, DST, midnight, polar (reuse, do not redefine)
- Frame: `observingFrameOf(local)` returns the UTC-midnight civil date of the noon-to-noon frame; before 12:00 local it belongs to the previous date (`observing_night_date.dart:34-35`) `[VERIFIED]`. `ObservingNight.frame(location, civilDate)` builds `[local noon D, local noon D+1)` with `tz.TZDateTime`, so a 23/25-hour DST day is handled (`observing_night.dart`). The night itself is `NightInterval` (`start`, `end`, `hasSunset`, `hasSunrise`, half-open `contains`) or `NoNight` for polar day; Home's single source is `nightPlotResultProvider` (`night_window_provider.dart`).
- Upcoming offsets: civil arithmetic `DateTime.utc(frame.year, frame.month, frame.day + d)` as in `forecastNights` (`forecast_provider.dart:48-61`), never `+ Duration(days: d)`.
- Ownership rule to implement and test: an event belongs to the frame that contains its occurrence instant, half-open `[noon, next noon)`; an event whose **allowed viewing interval** overlaps a frame is also listed in that frame subject to its type rule (CONTEXT).
- Polar and no-night: a `NoNight` frame lists informational events and gives rateable events no verdict, with the existing no-night pill; a `NightInterval` with `hasSunset == false` (Sun already down at noon) is clipped by `frameStart`, never an invented sunset.

### Event-kind taxonomy the plan must specify (CONTEXT requires it)
| Kind | Examples | Occurrence | Allowed viewing window | Rated? | Appears on |
|------|----------|-----------|------------------------|--------|-----------|
| Informational instant | equinox, solstice | exact instant | none | no | the frame containing the instant |
| Instant with viewing window | Moon phase, opposition, greatest elongation, conjunction | exact instant | occurrence ±12 h (Asteria's convention is behaviour evidence only) `[VERIFIED: CONTEXT specifics #2]` clipped by night | yes, on the common window of its targets | frames overlapped by the window, subject to type rule |
| Bounded (time-critical) | eclipses | contact times | contact interval only | yes, on the local contact interval | frames containing the contact interval |
| Multi-night activity | meteor showers | peak instant (from table) | activity period | yes, on radiant altitude and dark sky | **product decision**: peak night only vs every active night (OQ4) |

Whether Moon phases are "informational" or "rateable" is an owner-visible rule (UI-SPEC says it is set by the type rule, never the screen); the plan must record it.

### Meteor-shower table source (D-03)
- **Recommended source: the IMO "Working List of Visual Meteor Showers" (Table 5 of the IMO Meteor Shower Calendar), with the IAU Meteor Data Center for designations.** Evidence `[VERIFIED: IMO 2027 calendar PDF, pages 1, 25, 28, read this session]`: Table 5 lists, per shower, activity dates, maximum date and solar longitude λ☉, radiant α and δ, V∞, population index r and ZHR (for example `Quadrantids (010 QUA)` activity `Dec 28-Jan 12`, maximum `Jan 04`, `283°.15`, radiant `230° +49°`, V∞ 41, r 2.1, ZHR 80+). Table 6 gives radiant drift through the year. The calendar states maxima are "not known more precisely than ... the nearest degree of solar longitude" and that year-to-year variation makes them "only a guide"; the Working List is "continuously updated".
- **Rights problem `[VERIFIED: PDF page 28]`:** the calendar ends `© International Meteor Organization, 2026.` with **no stated reuse licence**. The IAU MDC downloads page (`ta3.sk/IAUC22DB/MDC2022`, files such as `streamestablisheddata2026.txt`) states **no licence or citation terms** `[VERIFIED: fetched]`. Absence of a licence statement is silence, not permission. Dates and coordinates are facts, but the compiled table is a rights question: **the owner must obtain written permission (IMO contacts are in the calendar, for example `visual@imo.net`) or otherwise clear the table before it ships** (SHIP-02 and the `NOTICE` file apply). The planner must put a `checkpoint:human-action` (permission) before any shipped asset; engine and fixtures can proceed against a clearly marked placeholder file with provenance fields.
- **Year independence:** store each shower's peak as solar longitude and convert to a date per year with the Sun's apparent longitude (already computable). Verify the equinox reference of the IMO λ☉ (J2000.0 vs of-date differs by about 0.36° ≈ 8.6 h at today's epoch) before converting `[ASSUMED: IMO uses J2000.0]`. Activity start and end are given only as calendar dates; keep them as month/day windows.
- **Radiant-altitude handling (proposal):** treat the radiant as a stored J2000 direction and reuse `fixedTrajectory`; rate on dark-sky time with radiant altitude above a threshold, because the hourly rate scales with the sine of radiant altitude `[ASSUMED: standard ZHR correction]`. Meteor showers have no point-source magnitude, so they cannot use the star/planet limiting-magnitude comparison; they need a **separate small pure rule** reusing `CatalogueSkyHour` and the tier words. All thresholds are proposals to be labelled as such in the docs (website `AGENTS.md`: "every design choice that is not a measurement as a proposal").

### Independent fixtures (qualification requirement)
| Source | Covers | Terms | Use |
|--------|--------|-------|-----|
| USNO Astronomical Applications API `aa.usno.navy.mil/api/` `[VERIFIED: fetched index]` | `moon/phases/year` and `moon/phases/date` (1700-2100), `seasons` (1700-2100, equinoxes and solstices, apsides), `eclipses/solar/year` (1800-2050); `eclipses/solar/date` local circumstances only **2017-2024** | The API page states no licence, rate limit or attribution; a US Government source (public-domain status `[ASSUMED]`) | Phases and seasons fixtures; solar eclipse list for date checks. Cannot give 2026-2027 local contacts. |
| NASA GSFC Eclipse site (Espenak) `[CITED: eclipse.gsfc.nasa.gov copyright page via search, not opened in full]` | Global and local eclipse circumstances | "Permission is granted to reproduce the data" with acknowledgment "Eclipse Predictions by Fred Espenak, NASA/GSFC Emeritus"; exact current credit line must be re-read on the live copyright page; the site says it will not be updated | Eclipse contact fixtures and global times. |
| SPICE geometry finder via SpiceyPy (`gfsep`, `gfposc`, `gfpa` `[ASSUMED: names from training]`) on the **same pinned kernel** | Conjunctions, oppositions, elongations, phases | Repo precedent: `scripts/ephemeris/generate_*_reference.py` plus `validate_*.dart`; fixtures in `docs/data/` | Independent implementation of the geometry (model comparison only; `docs/astronomy-replacement.md:155`: "Every comparison uses the same unmodified DE442s ... It is model comparison, not observational validation") |
| JPL Horizons API `[VERIFIED: doc page fetched]` | Observer tables | Page states no limits or licence; ecliptic longitude and elongation columns not confirmed from the page | Spot checks only, not bulk fixtures. |
| IMO calendar | Shower peak dates and radiants | © IMO, see above | Table provenance; peak-date sanity fixtures. |

Tolerances for the fixtures are a proposal to declare per type in the fixture file (the Phase 11 ledgers declare predeclared limits before comparison; follow that pattern: `docs/data/astronomy-phase-11-event-qualification.json`). USNO phases are published to the minute `[ASSUMED]`, so a one-minute-scale tolerance for phases and seasons is the natural bound.

## Q3. Visibility evaluation (reuse map)

| Need | Existing class or function | Evidence | Gap |
|------|---------------------------|----------|-----|
| Rating ladder (Excellent, Good, Fair, Poor, Very poor) and window | `CatalogueVisibilityTier`, `_tierWords` | `catalogue_visibility.dart:135`, `catalogue_visibility_provider.dart:1108-1114` | none |
| Distinct outcomes `rated`, `notVisible`, `tooCloudy`, `ended`, `unavailable` | `CatalogueVisibilityStatus` | `catalogue_visibility.dart:116-131` | none |
| Cloud blocking only when usable cloud covers a clear-sky opportunity | `CatalogueVisibilityClassification.at` `tooCloudy` branch (`!_cloudMissing && clearR.isNotEmpty`) | `catalogue_visibility.dart:750-756` | none; `Clouds not included` already produced when `_cloudMissing` |
| Pure classification from altitude samples plus hourly sky | `CatalogueVisibilityClassification.classify(CatalogueVisibilityInput)` | `:429-600`; header says Python, Dart and the web port must agree (`:7-9`) | Single object, single geometry |
| Words and tone | `projectCatalogueVisibility`, `CatalogueVisibilityTag.tone` | `catalogue_visibility_provider.dart:927-953,1119-1328` | Tag words only for objects; event copy must call the same functions |
| Sky for the selected night | `skySamplesResultProvider` (`SkySampleSet`) | `sky_verdict_provider.dart` | **One night only** (frame-keyed) |

How to reuse for events:
1. **Multi-target common window.** Build one composite geometry as the **pointwise minimum altitude of the targets** on a shared sample grid and use the **faintest target's magnitude**; the existing strong/usable thresholds (altitude 10 and 30 degrees, magnitude margin 0 and 1, cloud limits) then yield the weakest-band-at-each-instant behaviour that CONTEXT asks for (Asteria's "weakest band" `[VERIFIED: CONTEXT specifics #4]`). Disjoint windows give `notVisible`.
2. **Allowed-window clip.** The classifier evaluates `[nightStart, nightEnd)`; events need `[allowedStart, allowedEnd) ∩ night`. Passing the intersected interval as `nightStart/nightEnd` is not enough because geometry must cover it and the sky hours must cover it (`:474-516`). Cleanest: add an optional clip to `classify`. **This changes a three-implementation contract** (`scripts/astr_object_visibility.py`, `website/src/lib/astr-object-visibility.ts`, `docs/data/object-visibility-vectors.json`, checked by `website/scripts/check-object-visibility.mjs`), so either update all three with new vectors in the same plan, or clip outside the scorer by intersecting the returned `usableWindows`/`strongWindows` with the allowed window and recomputing the tier from the clipped totals using the same ladder (kept in a new pure function). The planner chooses; the second leaves the shared contract untouched.
3. **Eclipses** use their own validity rule (local contact interval, altitude of Sun/Moon at contacts), not the star-style margin test.
4. **Meteor showers** use the separate rule described in Q2.
5. **Per-night sky.** `skySamplesResultProvider` is selected-frame only. Upcoming events need the same `SkySampleSet` for nights +1..+7; use the night-keyed family below.
6. **Rating reference instant.** `CatalogueVisibility.at(reference)` rates the *remaining* interval from the reference (`:682-707`). For a past event or another night, the reference must be chosen by a stated rule (the selected instant for Home, the night start for Upcoming) so the same event reads the same on Home and Forecast.

## Q4. Sky Map entry point (D-15)

- Route `/sky-map` takes `find` (text up to 80 characters, `app_router.dart:97-110`) or `satellite` (a NORAD number); object detail builds `Uri(path: '/sky-map', queryParameters: <String, String>{'find': object.name})` (`object_detail_screen.dart:434`) `[VERIFIED]`.
- The Map resolves `find` by name against its own `SkySearchIndex` and guides to it; a miss toasts `Not on the Sky Map` (`sky_map_screen.dart:715-726`).
- Capability rule: `skyMapHolds(CelestialObject)` (`sky_search.dart:60-69`): true when the object's name matches a `CelestialBody` name (Sun, Moon, planets, Pluto), for galaxies, nebulae and clusters with a stored direction, for constellations and stars; `CelestialType.planet || CelestialType.satellite => false` after the name check, so only named solar-system bodies pass as planets. **Meteor-shower radiants and comets are not `CelestialObject`s and the Map cannot hold them**; the not-supported toast therefore fires only for a radiant or a future type. `[VERIFIED: read]`
- Entry-point limitation: `find` carries **no time**; the Map opens on its live or previewed time, so an Upcoming event's map button shows the sky as of now, not at the event. The task says do not change Sky Map behaviour; record it as a limitation for the owner (OQ8).
- Toast: `showAstrToast(context, message, {kind, duration})` (`astr_feedback.dart:120`); one toast at a time, a blank message shows nothing. Wording is UI-SPEC OPEN 6.
- Resolving an event's object to a `CelestialObject` for `skyMapHolds` requires a catalogue lookup (seed or repository by body name); do not hard-code a per-event list (D-15).

## Q5. Forecast (D-04, D-05)

### Current behaviour `[VERIFIED: read]`
- `ForecastScreen` (`forecast_screen.dart`) lists `kForecastNights = 7` nights from the frame date; each night is `observingNightInstant(frame + d)` (22:00) placed in the zone (`forecast_provider.dart:48-61`). A row shows `Cloud n%`, `Moon n% lit` and a 1 to 5 rating from `ForecastLogic.calculateStarRating`; a withheld input becomes one quiet info pill (`nightNote`); the list has one shared Retry. The key is `forecastInputKeyProvider` (`'forecast-nights-v1'`, frame date). Tapping a row calls `astrContextProvider.notifier.updateDate(night)` then `context.go('/')` (`forecast_screen.dart:212-213`).
- `forecast_logic.dart` maps `QualitativeConditionService.evaluate` to stars (via `BortleMpsasConverter`), the legacy model Home no longer uses.
- `ForecastDayState` already carries independent keyed facts (weather, Moon, rating) and is reused by the repository `ForecastRepository` (`getForecastData`), which `forecast_envelope_test.dart` (528 lines) tests.

### Feeding Home's nightly model into day rows
- Home's model = `SkyVerdict` (`state`, `cause.primary`, window, dark hours) from `SkyVerdictCalculator.compute`, words via `HomeSkyHero.stateLabel` / `causeLabel` (`home_sky_hero.dart:28-43`). It is built by `_gatherNightInputs` for **one** `nightKey` read from `nightPlotResultProvider`. **Refactor needed**: parametrise by night (a family keyed by place plus frame date) sharing the place-level inputs (zone, weather envelope, aerosol, solar flux) and gathering per-night inputs (qualified night, Sun and Moon curves, Moon illuminated fraction). Home must keep reading the same code path so a Forecast row for the selected night equals Home's hero (add that equality as a test).
- **Moon instant**: Home's illumination is that of `observer.selectedDate` (`home_facts_provider.dart:235-255`: `getMoonPhaseInfo(time: observer.selectedDate)`), the live time on today's current-time view but 22:00 local on a selected night; the Forecast row for "today" would sample a different instant. Define one anchor rule (for example the night's 22:00 anchor for both) or accept and test the sub-percent difference. `[VERIFIED: read]`
- **Beyond weather coverage (D-04)**: `compute` returns `(null, SkyVerdictGap.weatherHours)` when any hour lacks cloud (`sky_verdict.dart:329-331`). `SkyVerdictCalculator.samples` keeps every hour with a clear-sky baseline `SkySample.clear` and an omission reason, and `AstrSkyModel.nightState(List<SkyHour>)` is public (`astr_sky_model.dart:463`). **The astronomical (cloud-free) state is derivable** by running `nightState` over the `clear` hours and `AstrSkyModel.why` with zero cloud; the cause can never be `cloud`. This is a model-documentation addition (website sky-states page and `docs/astr_sky_synthesis.md`) and the row's words must say weather is not included via the existing pill. OQ2.
- **Partial coverage inside the range**: weather covers the whole range but aerosol ends about +4 (Q1). The verdict is computed on the default aerosol depth and is `Availability.partial` (`aerosolDefaultedHours`); Home discloses it with `HomeSkyHero.partialNotes`. A Forecast row for those nights would carry a second disclosure beside `Weather unavailable`-type pills, conflicting with "one short pill". OQ1.

### Day selection and staleness
- Selection: `updateDate(DateTime)` replaces `selectedDate` with a `tz.TZDateTime` in the place's zone, sets `isCurrentTime: false`, increments `generation` (`astr_context_provider.dart:248-266`). It does not check bounds or coverage. D-05 therefore needs the "only covered nights selectable" guard in the Forecast row (static row with the pill when not covered, UI-SPEC section 5) and the shared bounds clamp in the context.
- The "two known provider staleness bugs" named in the task are **not recorded in any repository artefact I could find** (grep of `.planning`, `docs`, `lib`, `test` for forecast/staleness found only the WR-09 and CR-01 key-frame notes and generic cache staleness). The existing guarantees and tests to keep and extend: key-per-place-and-frame with `settledForKey` so a new key is pending in the same frame (`forecast_provider.dart:187-189`); tests `a new place shows its own nights loading in the first frame` (`forecast_screen_test.dart:235`), `a new date starts the list at that night in the first frame` (`:278`), `a new date retains its own covered weather while Moon calculations are pending` (`:502`), and `before local noon the key is the night in progress` (`forecast_envelope_test.dart:390`). Treat D-05's staleness requirement as: for every new provider (night-keyed verdict, events), add a place-change and a date-change test asserting the old selection's rows are never shown under the new key, with a late reply for a superseded key rejected.

### Where weather coverage ends
Eligibility for a night is the same per-hour decision Home uses: `WeatherGuidanceEligibility.evaluate(envelope, instants: nightHours, now, supported)` against `weatherSupportedWindowProvider`. After the widening that window is today−10..today+10; a night is covered only when every night hour is covered (the verdict's rule). The Forecast list is a **row-per-night** list of 7; the selectable range is ±10 (calendar); how many rows to list is UI-SPEC OPEN 1.

## Q6. Legacy removal (D-07, D-08), grep-verified

Method: `rg` over `lib`, `test`, `docs`, `website/content`, `website/scripts`, `website/src` this session.

### Tier A: in the CONTEXT list
| Path | Callers in `lib` | Tests referencing | Must migrate first | Docs / website |
|------|------------------|-------------------|--------------------|----------------|
| `lib/features/forecast/domain/logic/forecast_logic.dart` (`ForecastLogic`) | `forecast_repository.dart` (ctor arg), `forecast_provider.dart` (`forecastLogicProvider`) | `test/features/forecast/data/forecast_envelope_test.dart` | Forecast rows on the night-keyed verdict; `ForecastRepository` rating step removed | `docs/runtime-contracts.md`, `docs/astr_sky_synthesis.md` mention `ForecastLogic`; mirrored copies `website/content/source/lib/features/forecast/data/repositories/forecast_repository.dart` and `.../forecast_provider.dart` (manifest lines 88-90) |
| `lib/core/services/qualitative/qualitative_condition_service.dart` | `forecast_logic.dart`, `condition_quality_provider.dart` | `test/core/services/qualitative/qualitative_condition_service_test.dart` | Delete with `ForecastLogic` | `docs/session-handoff.md`, `docs/astr_sky_synthesis.md`, `docs/next-steps.md`, `website/content/sky-states.mdx:219,222`; manifest line 60 and its source copy |
| `lib/features/dashboard/presentation/providers/condition_quality_provider.dart` (`conditionQualityProvider`, `qualitativeConditionServiceProvider`) | **none** (only its own file) | none | none; **dead** | none beyond the above |
| `lib/core/engine/models/condition_quality.dart`, `condition_result.dart` | `qualitative_condition_service.dart`, `forecast_logic.dart`, `condition_quality_provider.dart` | the qualitative test | Delete with the service | `docs/data/reliability-checkpoint.json` records them historically (leave) |
| `lib/core/utils/bortle_mpsas_converter.dart` | `forecast_logic.dart` only | none | Delete with `ForecastLogic`; `sky-states.mdx:222` already lists it as `removed` | `docs/next-steps.md`, `docs/astr_sky_synthesis.md` |
| `lib/features/dashboard/domain/logic/highlights_logic.dart` (`HighlightsLogic`) | `tonight_highlights_provider.dart` | `test/features/dashboard/domain/logic/highlights_logic_test.dart` | Events of today on Home | `website/content/graphs.mdx:267` `<SourceExcerpt file=".../highlights_logic.dart" symbols={["HighlightsLogic"]} />` (a missing symbol fails the build); manifest line 85 and source copy; `docs/phase-10-reconciliation.md` |
| `.../providers/tonight_highlights_provider.dart` | `highlights_feed.dart` | `test/.../tonight_highlights_provider_test.dart` **and** three other tests import its `Observer` fixture: `test/features/astronomy/data/fixed_sky_observing_test.dart:39`, `jpl_observing_ephemeris_test.dart:38`, `test/features/catalog/presentation/providers/object_input_state_test.dart:47` | **Relocate the `Observer` test helper first**, else three unrelated suites break | `website/content/components/highlights.mdx`, `docs/runtime-contracts.md`; manifest line 144 |
| `.../entities/tonight_highlights.dart` (`TonightHighlights`) | provider, feed, logic | provider/logic tests | with the provider | none |
| `.../widgets/highlights_feed.dart` (`HighlightsFeed`) | `home_screen.dart:100` (`const HighlightsFeed()`) | `highlights_feed_test.dart`, `home_screen_test.dart` (also asserts "the highlights f34 after the pair", line 413) | `home_screen.dart` swaps to Events of today | `website/content/components/highlights.mdx` "app uses today" cells (UI-SPEC pipeline ledger step 7); `docs/next-steps.md`; manifest line 145; `website/src/components/app/app-widgets.tsx` (the React `AppHighlights` stays: completed component) |

Retained per D-07: `AstrHighlights` and `highlights.mdx` (components), `CelestialDetailSheet` (also used by `sky_map_screen.dart`), `AstrRatingBars` (the Visibility card uses it), the JPL backend.

### Tier B: additional dead or legacy candidates found (not in D-07; owner/planner scope decision)
Grep shows zero `lib` callers for each (tests only or none): the legacy Meeus `AstroEngine` / `EngineIsolateManager` / `RiseSetCalculator` and `lib/core/engine/interfaces/i_astro_engine.dart` (only `test/core/engine/*`); `WeatherBackgroundSyncService`, `WeatherCachePruningService`, `LocationPrefetchService` and `locationPrefetchServiceProvider` (own tests or none); `IWeatherRepository.getDailyForecast` and `DailyWeatherData` (reached only from the unwired sync/prefetch services and `cached_weather_7day_test.dart`). UX-03 says "legacy verdict/calculation paths", so these are candidates, but deleting them was not requested; list them for the owner rather than deleting by assumption.

### Deletion discipline for the plan
Each deletion task: (1) `rg` proves zero remaining callers in `lib` and `test`, (2) the replacing path's regression tests pass, (3) remove manifest entries and `SourceExcerpt` uses, run `node website/scripts/sync-source.mjs` (it throws `manifest lists X but the repository has no such file` otherwise, `sync-source.mjs:37`), (4) update docs in the same plan, (5) `flutter analyze` and `flutter test` green.

## Q7. Acceptance sweep (D-09)

### Screen and test inventory `[VERIFIED: file counts and keyword greps; keyword counts are a heuristic, not a behavioural audit]`
| Screen | Source | Existing tests (tests/keyword hits) | Likely missing states |
|--------|--------|--------------------------------------|-----------------------|
| Home | `home_screen.dart` plus hero, conditions card, mini cards | `home_screen_test.dart` (11), `home_sky_hero_test.dart`, `conditions_card_test.dart`, `visibility_mini_card_test.dart`, `moon_mini_card_test.dart`, `sky_state_background_test.dart`; no-night appears in `conditions_card_test` and `highlights_feed_test` | Events of today (all states), stale on the screen-level file, 200% text and Red Mode at screen level |
| Graphs | `conditions_graph.dart`, `cloud` graph | `conditions_graph_test.dart` (7 tests, 1 "empty" hit); graph states live mostly in `atmospherics_sheet_test.dart` | graph-level loading/error/stale/no-night rows |
| Atmospherics | atmospherics sheet | `atmospherics_sheet_test.dart` (49 tests; loading 36, stale 8, error 11, no-night 16, narrow 5) | Red Mode capture; range widening impacts |
| Objects / detail | catalogue screens | `catalogue_search_screen_test.dart` (31), `object_detail_screen_test.dart` (64), `catalog_screen_typing_test.dart`, `iss_*` | mostly covered; no-night in detail not found by keyword; **Phase 18 guardrails: do not restyle** |
| Forecast | `forecast_screen.dart` | `forecast_screen_test.dart` (13), `forecast_envelope_test.dart` | rewrite for new rows; empty period, polar |
| Settings | `profile_screen.dart` | `profile_screen_test.dart` (**1 test**) | data, error |
| Locations / add location | `locations_screen.dart`, `add_location_screen.dart` | `locations_screen_test.dart` (3), `add_location_screen_test.dart` (3), `location_options_sheet_test.dart` | loading, narrow, 200% |
| Splash | `splash_screen.dart` | `splash_screen_test.dart` (11), `initialization_provider_test.dart`, `startup_intro_provider_test.dart` | stale/offline, narrow |
| Terms | `tos_screen.dart` | `tos_screen_test.dart` (**2 tests**) | error, narrow |

Per UI-SPEC "Applicable states by screen" table each cell is Y or n/a with a recorded reason; the plan summaries must record the real command output.

### Token guard (UI-SPEC check B)
Use `rg -n "\bColors\.|Color\(0x|#[0-9a-fA-F]{3,8}\b|fontSize:|fontWeight:|\bAppColors|AppSpacing|AppTypography|EdgeInsets\.(all|symmetric|only)\(\s*[0-9]|SizedBox\((width|height):\s*[0-9]" <files> --glob '!*.g.dart' --glob '!*.freezed.dart'`. Baseline measured this session over `lib/features lib/app lib/main.dart lib/my_app.dart`: exactly two hits, `lib/features/forecast/presentation/forecast_screen.dart:225` (`copyWith(fontWeight: FontWeight.w700)` in the legacy rating) and `lib/features/sky_map/sky_map_screen.dart:1622` (`.copyWith(fontWeight: FontWeight.bold)`, Sky Map, outside the nine named screens; report it to the owner, do not fix without being asked). Without `\b` the command reports about 24 false positives from `AstrColors.` and `AstrGraphColors.`.

### Screenshots
- Repo evidence: reviewed evidence lives under `.planning/ui-reviews/phase-NN/` (`phase-15` exists; names such as `astr-15-07-tracer-*`, `docs/session-handoff.md:255`); an earlier simulator run is described in `.planning/phases/11-astronomy-contract-completion/11-13-SUMMARY.md:187` (a QA simulator, `simctl privacy grant`). No scripted capture procedure is recorded.
- Available now `[VERIFIED: xcrun simctl list]`: two simulators both named `iPhone 17 Pro` (UDIDs `731CA02B-EAEB-44D7-93A6-7D077B10BEBE` and `AFE4A784-B300-4835-9042-C6F733A02EE2`), both Shutdown. Capture with `xcrun simctl io <UDID> screenshot <path>` `[ASSUMED: standard simctl usage]`; pick one UDID explicitly because the name is ambiguous. Hot restart for provider changes (CLAUDE.md).
- The simulator's native width is the phone width; the **narrow width and how it is captured is UI-SPEC OPEN 10** (an iPhone 17 Pro cannot be resized; earlier phases used widget-rendered captures, `docs/phase-10-reconciliation.md:115-119`, labelled "widget-rendered evidence, not native OS/device screenshots"). Red Mode is `lib/core/widgets/red_mode_overlay.dart` toggled from Settings (`settings_provider.dart`).

## Q8. New components (UI-SPEC)

State today `[VERIFIED: rg and file reads]`:
| Item | Website page | `website/content/flutter/` | `lib/core/design/` | Status |
|------|--------------|---------------------------|--------------------|--------|
| `event-row.mdx` | absent (42 component pages listed in `website/content/components/`, none named event-row, event-list or forecast-day-row) | absent | absent | NEW, website first |
| `event-list.mdx` (date column, states) | absent | absent | absent | NEW |
| `forecast-day-row.mdx` | absent | absent | absent | NEW (layout gated by UI-SPEC OPEN 2) |
| `AstrListRow.titleMaxLines` | `list-row.mdx` exists, option absent (`rg titleMaxLines` finds only `subtitleMaxLines`) | `astr_list.dart` row title hard-coded `maxLines: disclosure ? null : 1` (`lib/core/design/astr_list.dart:323` `maxLines: disclosure ? null : 1,`) | same | extend |
| `AstrRowVisibility.tone` | `list-row.mdx`, `pill.mdx` | `AstrRowVisibility(label, {window, note, quiet, spoken})`, slot draws `AstrPill(slot.label, quiet: slot.quiet, info: slot.quiet)` with no tone (`astr_list.dart:133-148,423`) | same | extend |
| `AstrGlassTile.decorative` | `icon-tile.mdx` exists | `AstrGlassTile` has `onPressed` only; a null callback draws disabled (`astr_glass.dart:341-367`) | same | extend |
| `AstrCalendar` bounds | `night-calendar.mdx` has `first`/`last` | `astr_calendar.dart` | same | no change (one sentence on the page) |
| Toast | `toast.mdx` | `astr_feedback.dart:120` | same | no change |
| Mirror state | `diff -rq lib/core/design website/content/flutter` differs only by three website-only example files | | | byte-identical today |

Other facts: `AstrSize.mark = 55` (`astr_layout.dart:66`), so a medium (55) tile fits `AstrListRow.leading` (`SizedBox.square(dimension: AstrSize.mark, ...)`); a trailing map button sits in the row's trailing `Wrap`, capped at `AstrLayout.major` (0.618) of the row width, so a long name plus the date column at 320 px is tight (UI-SPEC OPEN 10).

Website procedure per `website/AGENTS.md` ("Adding or changing a component", eight steps): roles in `app-ui.css`, React in `src/components/app/`, Flutter in `content/flutter/astr_*.dart`, MDX page, playground in `playground.tsx`, registration in `src/mdx-components.tsx` / `src/app/components/<name>/page.tsx` / `src/lib/docs-nav.ts` / `scripts/check-docs.mjs` / the Components overview, manifest entry, sync. Commands: `cd website && npm run sync && npm run check` (scripts `"sync": "node scripts/sync-source.mjs"`, `"check": "node scripts/check-docs.mjs"`, `website/package.json`), then the full ordered list (`npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`). The website is **not** a separate git repository; app and website changes are separate commits in the same repo.

## Architecture Patterns

### System Architecture Diagram

```
                      observer (place, zone, selectedDate)  ──► astrContextProvider ──► clamp(first,last)  [new, shared bounds]
                                   │
        ┌──────────────────────────┼───────────────────────────────────────────────┐
        │                          │                                               │
  frame D (noon..noon)      Open-Meteo weather (−10..+10, hourly)        Open-Meteo CAMS aerosol (−10..~+4)
  observingFrameOf /               │                                               │
  ObservingNight.frame      cached_weather_repository                 cached_air_quality_repository
        │                          └──────── weatherWindow (one definition) ───────┘
        │                                               │
        ▼                                               ▼
  nightPlot (NightInterval | NoNight)        WeatherGuidanceEligibility (per hour)
        │                                               │
        └──────────────► night-keyed sky inputs  [new family: place + frame date] ◄── zone, solar flux
                                   │   (Sun/Moon curves, Moon illumination, hours)
                 ┌─────────────────┴──────────────────┐
                 ▼                                    ▼
        SkyVerdict (state, cause)               SkySampleSet (hourly, clear baseline)
        Home hero, Forecast day rows            event visibility inputs
        (no weather => nightState over `clear`)                │
                                                               ▼
 JPL DE442s ─► event engine [new lib/features/events] ─► CelestialEvent{kind, instant, allowed window, targets}
 meteor table (provenance) ─┘                                  │
                                                               ▼
                         owning frame(s) ─► evaluate: composite min-altitude geometry ∩ allowed window ∩ night
                                                    ─► CatalogueVisibilityClassification ─► tier / Too cloudy / Not visible / unavailable
                                                               │
                              ┌────────────────────────────────┴────────────────────────┐
                              ▼                                                         ▼
                 Home: AstrSectionHeader + AstrEventRow list              Forecast: day rows + AstrEventList (+1..+7, date column)
                              │  map button ──► skyMapHolds ──► /sky-map?find=<name>  |  showAstrToast (not supported)
                              └─ tap day (covered only) ──► astrContextProvider.updateDate
```

### Recommended Project Structure
```
lib/features/events/
├── domain/        # CelestialEvent, EventKind (informational|instant|bounded|multiNight), EventRule,
│                  # EventWindow, ownership (frame assignment), common-window evaluation (pure)
├── data/          # JPL event source (scan+refine on shared geometry), meteor table reader + provenance
└── presentation/  # providers (night-keyed events, keyed by place + frame), AstrEventRow/List composition
lib/core/engine/ephemeris/solar_system_geometry.dart   # extracted _Geometry (public)
lib/features/dashboard/presentation/providers/         # night-keyed sky inputs (generalised _gatherNightInputs)
lib/features/context/domain/entities/observing_night_date.dart  # + kObservingNightRangeDays, bounds, clamp
assets/events/meteor_showers.<ext>                     # only after the rights gate; provenance fields inline
docs/data/events-*.json  scripts/ephemeris/generate_event_*_reference.py  scripts/ephemeris/validate_events_*.dart
```

### Pattern 1: Night-keyed provider family (key by place plus frame date)
**What:** generalise `_gatherNightInputs` so the night is a parameter, not `nightPlotResultProvider`'s selected frame; reuse `ObserverInputKey`/`siteNightKey`/`settledForKey`.
**When to use:** Forecast rows, Upcoming events, and (unchanged behaviour) Home.
**Example (existing pattern to follow):**
```dart
// Source: lib/features/dashboard/presentation/providers/night_window_provider.dart (read this session)
ObserverInputKey siteNightKey(AstrContext observer, AstronomyObserverSite site, {required String model}) =>
    ObserverInputKey.fromAstronomySite(site,
        model: model,
        effectiveHeight: const JplOperationCoverage().effectiveHeight(site),
        instant: observingFrameDate(observer),
        identity: site.timeZoneId);
```
The new family uses the same key shape with `instant` set to the requested frame date; the first-frame-pending rule (`settledForKey`) must apply per key.

### Pattern 2: Common window by pointwise minimum
Compose `CatalogueGeometrySample`s at the same instants as `min(altA, altB)` and pass the faintest `CatalogueVisibilityMagnitude.visual`; classify once; tier and windows are the common-window answer. Disjoint targets give no usable interval.

### Pattern 3: Shared night-range definition
```dart
// Proposed (one place), lib/features/context/domain/entities/observing_night_date.dart
const int kObservingNightRangeDays = 10;
// (first, last) = civil dates today-10 .. today+10 in the observing place; clamp(selected) -> nearest bound.
```
Read by `weatherWindow`, `scaffold_with_nav_bar.dart` (stepper, picker), `sky_map_screen.dart`, and `AstrContextNotifier` (`updateDate`, `updateLocation`, rollover for a non-current selection).

### Anti-Patterns to Avoid
- **A second night definition.** Never compute a frame with `Duration(days: n)` arithmetic (DST). Use `observingFrameOf`, `ObservingNight.frame`, civil `DateTime.utc(y, m, d + n)`.
- **Re-typing the verdict-tone map** for events; always call `CatalogueVisibilityTag.tone` (UI-SPEC finding 4).
- **Hard-coding which event objects the Sky Map holds** (D-15).
- **A third copy of the sky model** for Forecast. One calculator, two callers.
- **Treating missing cloud as clear.** The existing contract: "A cloud is never assumed clear" (`docs/astr_sky_synthesis.md`, samples section); beyond-coverage state must be labelled cloud-free/astronomical, not "clear".
- **Dart-formatting old files.** Format new files only.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Planet/Moon/Sun geometry | A new analytic ephemeris, Meeus code, a Swiss port | `SpkType2` + `lightTimeCorrectedPosition` + `precessionNutationMatrix` (JPL chain) | Qualified against CSPICE; Swiss code is forbidden by test and AST-02. |
| Observing night, noon frame, DST | Another frame or `Duration(days:)` stepping | `observingFrameOf`, `ObservingNight.frame`, `observingNightForSite` | Already tested across DST (`docs/astronomy-replacement.md:135`). |
| Rating ladder and Too cloudy vs Not visible | New thresholds or words | `CatalogueVisibilityClassification` and `projectCatalogueVisibility` words | Three-port contract, owner-approved vocabulary. |
| Verdict tone mapping | Colour switch in event code | `CatalogueVisibilityTag.tone` | UI-SPEC finding 4, Red Mode safe. |
| Weather coverage decision | A new covered-hour test | `WeatherGuidanceEligibility.evaluate` | Same decision Home uses; per-hour. |
| Race-safe keyed state | Ad-hoc `FutureProvider` flags | `ObserverInputKey`, `CurrentInput`, `settledForKey` | Pending in the same frame; late reply rejected. |
| Bounded concurrent per-item calculation | Unbounded `Future.wait` over rows | A scheduler modelled on `CatalogueVisibilityScheduler` (max four, LRU, same key shares in-flight) | Already proven for lists. |
| Toast | Snack bar or dialog | `showAstrToast` | One toast at a time, existing design. |
| Calendar bounds | A new picker | `AstrCalendar(first,last)` via `NightPickerSheet` | Already disables out-of-range dates. |
| Meteor-shower data | Scraped or invented dates | A documented table with rights cleared (IMO/IAU) | D-03; unlicensed data cannot ship. |

**Key insight:** every hard part of this phase (frame, DST, coverage, rating, tone, toast, calendar) already has one owner in the repo; the risk is creating a second one. The new work is geometry root-finding, the night-keyed generalisation, and the table's rights.

## Runtime State Inventory

This phase includes a range-widening migration and deletions, so the five categories are answered explicitly.

| Category | Items Found | Action Required |
|----------|-------------|------------------|
| Stored data | Hive boxes `weatherCache` and `airQualityCache` hold per-place JSON hours for the old ±2-day window (`hive.dart:25-26`; key `'lat:lon'`, no window in the key) | **No key change, no data migration.** After widening, entries read `Availability.partial` until a refresh fills the new days (`_complete()` false), then merge by grid id. Code edit only: `weatherWindow`, request constants. Add a test for "old narrow cache + widened window refreshes and becomes available". Selected-night persistence: `AstrContext.selectedDate` is session state; clamp on read. |
| Live service config | Open-Meteo is keyless, called direct (`useProxy = false`); no server-side parameter whitelist (the Cloudflare Worker proxy `cloudflare/worker.js` is not used for weather or air quality) | None. If `useProxy` is ever switched on, the proxy must forward `past_days`/`forecast_days` (not checked here: Worker not read). |
| OS-registered state | WorkManager task `com.astr.weatherSync`: `callbackDispatcher` is a deliberate no-op and `initializeBackgroundSync` retires earlier registrations (`background_sync_handler.dart:16-24`) | None; no payload to resize. |
| Secrets / env vars | None for Open-Meteo, USNO or the meteor table | None. |
| Build artifacts / installed packages | `website/content/source/` mirrors of deleted app files and `manifest.json` entries (lines 60, 85, 144, 145 and the forecast files); `.g.dart` files are not touched; `spiceypy` not installed in `venv/` | On each deletion: remove the manifest entry and source copy, fix `graphs.mdx:267`, run `node scripts/sync-source.mjs`. Fixture regeneration needs the pinned offline wheels. |

## Common Pitfalls

### Pitfall 1: Air-quality `maxHours` rejects the widened response
**What goes wrong:** the AQ service throws `FormatException('Air-quality response has too many hours')` for any response over 200 hours; a ±10 request returns about 384 to 408.
**Why:** the cap was sized for 168 hours (comment at `open_meteo_air_quality_service.dart:23-25`).
**Avoid:** raise the constant with the request, update the comment and `open_meteo_air_quality_service_test.dart:55-56`, `aerosol_tracer_test.dart:30-31`.
**Warning signs:** every night reads "Haze unavailable, assuming clear air" after the change.

### Pitfall 2: Request covers less than the retention window
**What goes wrong:** `_complete()` stays false so the envelope is partial forever and `getForecast` re-fires a refresh on every read.
**Avoid:** request guard days beyond the window on both sides; assert in a test that a fresh fetch yields `Availability.available`.

### Pitfall 3: Forecast row for the selected night disagrees with Home
**What goes wrong:** different Moon instants (live now vs 22:00 anchor) or a different hours list yield different state or cause.
**Avoid:** one night-keyed code path for both; add an equality test for the selected night (`state`, `cause.primary`, window).

### Pitfall 4: "Astronomical state" mistaken for "clear sky"
**What goes wrong:** a beyond-coverage row reads like a clear forecast.
**Avoid:** derive from the `clear` baseline, show weather as `--:--` plus the one existing pill, never claim cloud; wording needs sign-off (OQ2).

### Pitfall 5: Deleting the highlights test file breaks three suites
`tonight_highlights_provider_test.dart` exports the shared `Observer` fixture (imported by `fixed_sky_observing_test.dart`, `jpl_observing_ephemeris_test.dart`, `object_input_state_test.dart`). Move it to a shared test support file in the same plan, before deleting.

### Pitfall 6: Website build breaks on a deleted source file
The manifest and `SourceExcerpt` (`graphs.mdx:267`) reference deleted files; `sync-source.mjs` throws. Update the manifest, remove excerpt and rerun sync and both builds.

### Pitfall 7: Per-night work storm
Seven nights times (night search + two curves + Moon phase + verdict + events) per place change can flood the main isolate. Bound concurrency, share place-level inputs, key everything so a superseded place's work is dropped.

### Pitfall 8: Coverage cliff reads as an outage
Near 2027-02-27 topocentric work returns `AstronomyDateUnsupported`; it must map to `Date not supported` (no Retry), not to the load-failure copy and never to an empty period (UI-SPEC: four distinct states).

### Pitfall 9: Selected night outside new bounds after rollover or place change
`updateDate` does no clamping and `advanceClock` ignores non-current selections. Clamp in the context, not in each widget; test rollover and a zone change.

### Pitfall 10: Meteor table shipped without rights
SHIP-02 requires verified rights for catalogue/zone data; IMO is `© International Meteor Organization, 2026` with no licence statement and the MDC page states none. Do not bundle until cleared.

### Pitfall 11: The token-guard false positives
Use `\bColors\.`; otherwise every plan "fails" on `AstrColors.`.

## Code Examples

### Existing: where the bounds are computed today (to centralise)
```dart
// Source: lib/app/router/scaffold_with_nav_bar.dart:31, 101-102 [VERIFIED: read]
static const Duration _dateRange = Duration(days: 10);
// ...
first: DateTime(now.year, now.month, now.day - _dateRange.inDays),
last: DateTime(now.year, now.month, now.day + _dateRange.inDays),
```
```dart
// Source: lib/features/sky_map/sky_map_screen.dart:1069-1070 [VERIFIED: read]
first: DateTime(today.year, today.month, today.day - 10),
last: DateTime(today.year, today.month, today.day + 10),
```

### Existing: the one window function to widen
```dart
// Source: lib/features/context/domain/entities/observer_timezone.dart:13-21 [VERIFIED: read]
(DateTime, DateTime) weatherWindow(GeoLocation location, DateTime now) {
  final tz.TZDateTime local = observerTime(location, now);
  return (
    tz.TZDateTime(local.location, local.year, local.month, local.day - 2).toUtc(),
    tz.TZDateTime(local.location, local.year, local.month, local.day + 3).toUtc(),
  );
}
```

### Existing: how the Sky Map is opened on an object
```dart
// Source: lib/features/catalog/presentation/screens/object_detail_screen.dart:432-436 [VERIFIED: read]
if (object != null && skyMapHolds(object)) {
  return Uri(path: '/sky-map', queryParameters: <String, String>{'find': object.name}).toString();
}
```

### Existing: tone is a word-to-tone map (do not re-type)
```dart
// Source: lib/features/catalog/presentation/providers/catalogue_visibility_provider.dart:940-950 [VERIFIED: read]
AstrTone? get tone => quiet ? null : switch (label) {
  'Excellent' => AstrTone.auroraGreen,
  'Good' => AstrTone.deepSpace,
  'Fair' => AstrTone.sodiumAirglow,
  'Poor' || 'Very poor' => AstrTone.oxygenAirglow,
  'Too cloudy' || 'Not visible' || 'Ended' => AstrTone.spaceGrey,
  _ => null,
};
```

### Existing: shared clear-baseline state, usable without new science
```dart
// Source: lib/features/dashboard/domain/logic/sky_verdict.dart (SkySample.clear) and lib/core/utils/astr_sky_model.dart:463
// final SkyHour clear;                       // "The hour with no cloud: the clear-sky baseline."
// static NightSky? nightState(List<SkyHour> hours)
```

### Proposed: bounds helper (shape only)
```dart
// New, observing_night_date.dart. Civil-date arithmetic only, so DST cannot move a bound.
({DateTime first, DateTime last}) observingNightBounds(DateTime placeToday) => (
  first: DateTime(placeToday.year, placeToday.month, placeToday.day - kObservingNightRangeDays),
  last: DateTime(placeToday.year, placeToday.month, placeToday.day + kObservingNightRangeDays),
);
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Swiss Ephemeris (`sweph`) events | JPL DE442s via a typed, site-qualified interface | Phase 11 (2026-10/12) `[VERIFIED: docs/astronomy-replacement.md:3]` | Event engine must use the JPL chain; coverage ends 2027-02-27 (topocentric). |
| 1 to 5 star rating via `QualitativeConditionService` | Six sky states with a cause from `AstrSkyModel` | Phase 10/13 | Forecast still on the old model; Phase 19 migrates it. |
| Tonight's highlights (nautical-twilight, magnitude 6 filter) | Events of today with the Phase 18 rating | Phase 19 | Highlights stack deleted with its last caller. |
| Weather `past_days 3, forecast_days 4`, retained ±2 | ±10 with guard days | Phase 19 | Widen window, request, AQ cap. |

**Deprecated/outdated:** `AstroEngine`/`EngineIsolateManager` (Meeus; tests only), `WeatherBackgroundSyncService` and `WeatherCachePruningService` (unwired), Forecast `7-Day Outlook` subtitle (UI-SPEC OPEN 1).

## Assumptions Log

| # | Claim | Section | Risk if Wrong |
|---|-------|---------|---------------|
| A1 | Cloud-cover forecast skill at +8..+10 days is low, so a rated state at those leads is questionable | Q1 | Owner may want or not want the long-range rows rated; a product call either way. |
| A2 | The fractional free-tier call formula is days/14 (21-23 days is about 1.5 to 1.6 calls) | Q1 | Slightly different weights; still far under limits. |
| A3 | Hive weather entry is about 100 KB per place at 504 hours | Q1 | Storage estimate only. |
| A4 | SpiceyPy exposes `gfsep`, `gfposc`, `gfpa` for event finding | Q2 | Fixture generator may need other CSPICE calls. |
| A5 | Standard scan-and-bisect with a 6 h step brackets each event type without missing a root | Q2 | A missed or doubled root; verify against fixtures. |
| A6 | Moon parallax (up to about 1°) makes geocentric and topocentric conjunctions differ by hours | Q2 | Affects which convention to document (OQ5). |
| A7 | Eclipse contact times differ by minutes between shadow-enlargement conventions | Q2 | Fixture tolerance and the declared convention. |
| A8 | IMO λ☉ is J2000.0, not of date (about 0.36° ≈ 8.6 h difference) | Q2 | Wrong peak dates if converted with the wrong equinox. |
| A9 | Meteor hourly rate scales with the sine of radiant altitude | Q2 | Rating rule shape. |
| A10 | USNO outputs are public-domain US Government data; NASA eclipse permission wording is current | Q2 | Fixture redistribution and credit line. |
| A11 | `BackgroundIsolateBinaryMessenger` is needed for `rootBundle` in an isolate | Q2 | Isolate-offload design only. |
| A12 | `xcrun simctl io <UDID> screenshot` is the capture command | Q7 | Procedure only. |
| A13 | USNO phases are published to the minute | Q2 | Tolerance choice. |

## Open Questions

1. **OQ1: Aerosol beyond about +4 days.**
   - Known: CAMS global covers about 5 days; weather covers +10; the verdict defaults aerosol and is `partial`; Home discloses it.
   - Unclear: how a Forecast row (and Events evaluation) discloses it under the one-pill rule next to `Weather unavailable`.
   - Recommendation: owner decision before the Forecast row plan; default to no extra row pill and keep the disclosure on Home's selected night (this is a proposal, not decided here).
2. **OQ2: Meaning and words of the beyond-coverage "astronomical state".**
   - Known: derivable from `SkySample.clear` + `AstrSkyModel.nightState`; cause can never be cloud.
   - Unclear: owner-approved words and the model-doc entry (sky-states page, synthesis doc).
3. **OQ3: Whether +8..+10 nights are rated at all.** Skill caveat above; D-11 requires coverage, not a policy on skill.
4. **OQ4: Event-kind display across dates.** Meteor showers: peak night only vs every active night; Moon phases informational vs rateable; how a bounded eclipse shows across dates.
5. **OQ5: Conjunction definition.** Ecliptic longitude vs right ascension vs minimum separation; geocentric vs topocentric.
6. **OQ6: Eclipse conventions.** Shadow enlargement, radii constants, contact definitions, tolerance, and which local-circumstance reference to adopt (USNO local circumstances end 2024).
7. **OQ7: Meteor table rights.** IMO permission (or IAU MDC clearance) before shipping; until then a placeholder with provenance.
8. **OQ8: Sky Map opens at the live time, not the event time.** `find` carries no time; Sky Map behaviour is not to change.
9. **OQ9: Provider staleness bugs named in the task** are not recorded in the repo; confirm with the owner what they were (the plan covers the generic place/date-change contract regardless).
10. **OQ10: Tier B dead code** (section Q6): delete or leave? Not requested.
11. **OQ11: Sky Map `fontWeight.bold`** (`sky_map_screen.dart:1622`) violates the token guard but is outside the nine screens: report, do not fix unasked.
12. **OQ12: Event data coverage end.** Is 2027-02-27 (topocentric) acceptable as the declared range, or does the owner want the Earth-orientation qualification extended in or before this phase (it is outside Phase 19's scope today)?

## Environment Availability

| Dependency | Required By | Available | Version | Fallback |
|------------|------------|-----------|---------|----------|
| Flutter / Dart | All code, tests | yes | 3.35.1 / 3.9.0 | none |
| Node.js | `website` checks and sync | yes | v25.8.2 | none |
| `rg` (ripgrep) | Token guard, caller greps | yes | `/opt/homebrew/bin/rg` | `grep -rE` |
| Python 3 | Fixture generators | yes | 3.14.6 | none |
| `spiceypy` 8.2.0 (+ `pyerfa`, pinned numpy) | Independent event fixtures | **no** (`ModuleNotFoundError` in `venv/`; not in system pip) | - | Install offline wheels per `docs/astronomy-replacement.md:145` after `checkpoint:human-verify` (SUS: unknown downloads); or use USNO/NASA published values only for the types they cover |
| iPhone 17 Pro simulators | Screenshots (D-09) | yes, two, both Shutdown | - | Widget-rendered captures (labelled as such) |
| Network to `open-meteo.com`, `aa.usno.navy.mil`, `imo.net` | Research and fixture pulls | yes (reached this session) | - | none |
| NASA eclipse site | Eclipse reference | reachable via search only; page not opened in full | - | Re-read the live copyright page for the exact credit line |

**Missing dependencies with no fallback:** none.
**Missing dependencies with fallback:** spiceypy (offline wheels), simulator narrow width (widget-rendered capture or a different device: UI-SPEC OPEN 10).

## Validation Architecture

`workflow.nyquist_validation` is `true` in `.planning/config.json`, so this section is required.

### Test Framework
| Property | Value |
|----------|-------|
| Framework | `flutter_test` (Flutter 3.35.1) + `mocktail` ^1.0.4 / `mockito` ^5.4.6 / `riverpod_test` ^0.1.9; website: `node scripts/check-docs.mjs`; scientific parity: Python/Dart/TS vectors |
| Config file | none beyond `analysis_options.yaml` / `lint_rules.yaml`; `website/scripts/check-docs.mjs` |
| Quick run command | `flutter test <changed test files>` (the forecast, night-picker and night-date suites, 55 tests, ran in about 4 s this session) |
| Full suite command | `flutter test` and `flutter analyze` (the repo carries pre-existing analyzer info/warnings; gate on **no new findings**, `docs/session-handoff.md:521` records 869 findings, zero errors at that time) |
| Website | `cd website && npm run sync && npm run check`; full ordered list in Q8 |

### Phase Requirements to Test Map
| Req ID | Behaviour | Test Type | Automated Command | File Exists? |
|--------|-----------|-----------|-------------------|-------------|
| UX-01 | Forecast row for the selected night equals Home's state/cause | provider/unit | `flutter test test/features/forecast` | ❌ Wave 0 (new test) |
| UX-01 | Beyond-coverage night shows astronomical state, `--:--`, one pill, not selectable | widget | `flutter test test/features/forecast/presentation` | ❌ rewrite of `forecast_screen_test.dart` |
| UX-01 | Tapping a covered night calls `updateDate`; place/date change shows no stale rows | widget/provider | same | ✅ partial (`:533`, `:235`, `:278`) adapt |
| UX-01 | Upcoming events: +1..+7 civil offsets across a DST change, chronological date groups, empty period vs source failure vs no night vs unsupported date | unit + widget | `flutter test test/features/events` | ❌ Wave 0 |
| UX-01 | Prediction range: window ±10, request params, AQ cap, old cache refills, bounds/clamp | unit | `flutter test test/features/dashboard/data test/features/context test/app/router` | ✅ partial; ❌ new cases |
| UX-02 | Events of today owns a post-midnight event; past occurrence with remaining window; disjoint two-target windows; all clouds (Too cloudy) vs weather missing vs Not visible; daylight event; informational event; restricted contact times | unit + widget | `flutter test test/features/events test/features/dashboard/presentation/pages/home_screen_test.dart` | ❌ Wave 0 |
| UX-02 | Map button: supported navigates, unsupported toasts, objectless has no button | widget | `flutter test test/features/events/presentation` | ❌ Wave 0 |
| UX-02 | Calendar: ±10 selectable, ±11 not, arrows disable, stepper toast, clamp on rollover and observer change | widget | `flutter test test/app/router test/features/context` | ✅ partial (`night_picker_sheet_test`, `scaffold_date_stepper_test`); ❌ clamp |
| UX-02 | Screen matrix: Home, graphs, Atmospherics, Objects/detail, Forecast, settings, locations, Splash, Terms by applicable state; 200% text; Red Mode | widget | per-screen test files (Q7 table) | ✅/❌ per cell |
| UX-02 | New components: event row, list, day row, option extensions (titleMaxLines, tone, decorative) | widget + website check | `flutter test test/core/design`; `cd website && npm run check` | ❌ Wave 0 |
| UX-03 | Zero remaining callers before each deletion; regression tests green; docs/manifest/excerpts match | grep + test + website check | `rg` caller commands (Q6), `flutter test`, `node website/scripts/sync-source.mjs --check` | ✅ (commands) |
| UX-02 / events fixtures | Event times vs independent references within declared tolerance | fixture validator | `dart run scripts/ephemeris/validate_events_<type>.dart` (new, pattern of `validate_phase11_events.dart`) | ❌ Wave 0 |
| scorer clip/composite | If `classify` changes: three-port vectors agree | parity | `flutter test test/features/catalog/domain/services/catalogue_visibility_test.dart`; `python3 scripts/astr_object_visibility.py`; `node website/scripts/check-object-visibility.mjs` | ✅ (only if the scorer is changed) |

### Sampling Rate
- **Per task commit:** `flutter test` on the touched suites (under about 30 s) plus `rg` token guard on touched files.
- **Per wave merge:** `flutter test test/features test/app test/core/design` and `flutter analyze` (no new findings); `cd website && npm run sync && npm run check` when a design-system file or mirrored source changed.
- **Phase gate:** full `flutter test`, `flutter analyze`, full website verification order, screenshots reviewed, before `/gsd-verify-work`.

### Wave 0 Gaps
- [ ] `test/features/events/**` (domain ownership, DST, polar, common window, provider keys, widgets) covering UX-01/UX-02.
- [ ] Shared test support extracting the `Observer` fixture (from `tonight_highlights_provider_test.dart`) before the highlights deletion.
- [ ] Event fixture generators and validators under `scripts/ephemeris/` plus `docs/data/events-*.json` (USNO phases/seasons, NASA eclipses, SPICE gf outputs), with predeclared tolerances.
- [ ] Night-keyed verdict test (Forecast equals Home for the selected night).
- [ ] Window/range tests: `weatherWindow` ±10, request parameters (update `open_meteo_air_quality_service_test.dart:55-56`, `aerosol_tracer_test.dart:30-31`), `maxHours`, old-cache refill, bounds helper, context clamp.
- [ ] New component tests (`test/core/design/`): event row, list (date column, narrow, 200%), forecast day row, `titleMaxLines`, `tone`, `decorative`.
- [ ] Token guard script or documented command using `\bColors\.`.
- [ ] `spiceypy` offline install (checkpoint) if SPICE-generated fixtures are used.

## Security Domain

`security_enforcement` is `true` and `security_asvs_level` is `1` in `.planning/config.json`; this section is included.

### Applicable ASVS Categories
| ASVS Category | Applies | Standard Control |
|---------------|---------|-----------------|
| V2 Authentication | no | No accounts (REQUIREMENTS out of scope). |
| V3 Session Management | no | none |
| V4 Access Control | no | none |
| V5 Input Validation | yes | Existing strict response validators (grid identity, array lengths, strictly increasing quarter-hour stamps, value ranges, `maxHours`); validate the meteor-table file on load (schema, finite coordinates, date ranges); the `find` deep-link parameter is already bounded to 80 characters (`app_router.dart`). |
| V6 Cryptography | no new use | Integrity hashes for bundled assets follow existing practice (the kernel's SHA-256 is pinned); do not hand-roll. |
| V8 Data Protection | yes | Events compute on device; **no location is sent anywhere new**. Do not send the user's coordinates to USNO, Horizons or IMO from the app (fixtures are generated offline from fixed public test sites). Research requests this session used a generic point (51.5, 0). |
| V12 Files and Resources | yes | Bundled table is read-only asset data with provenance fields; no dynamic code. |
| V13 API / Web Service | yes | HTTPS to Open-Meteo, timeouts already 10 s send/receive; keep them on the larger request. |

### Known Threat Patterns for this stack
| Pattern | STRIDE | Standard Mitigation |
|---------|--------|---------------------|
| Oversized or malformed provider response (now up to about 500 hourly rows) | Denial of service / Tampering | Keep whole-response rejection (`maxHours` raised, not removed), length-equality checks, timestamp monotonicity; never truncate. |
| Stale or foreign-place data shown under a new selection | Information disclosure / spoofing | Keyed providers with `settledForKey`; tests for place and date change. |
| Unlicensed data shipped | Repudiation / legal | Rights gate before the meteor table ships; `NOTICE` entry. |
| Deep-link injection to the Sky Map | Tampering | Existing length bound and exact-name resolution; no new route parameters. |
| Supply chain of fixture tooling | Tampering | Pinned versions and SHA-256 wheel verification (`docs/astronomy-replacement.md:145`); tooling never ships. |

## Recommended plan and wave decomposition

Order rule: website-first for new components; each legacy deletion in the plan that migrates its last caller; owner-open items gate only the plans they affect.

| Plan | Scope | Requirements | Depends on | Notes |
|------|-------|--------------|-----------|-------|
| 19-01 | Shared night range and bounds: `kObservingNightRangeDays`, `observingNightBounds`, stepper/picker/Sky Map read it, context clamp (updateDate, updateLocation, rollover), tests, `night-calendar.mdx` sentence | UX-01, UX-02 | none | Wave 0 |
| 19-02 | Prediction range: `weatherWindow`, weather and AQ request constants, `maxHours`, tests, `runtime-contracts.md`, `weather-clouds.mdx`, `offline.mdx`, `session-handoff`/synthesis lines, source sync | UX-01, UX-02 | 19-01 (shared constant) | Wave 0 |
| 19-03 | Website-first design-system extensions (`titleMaxLines`, `AstrRowVisibility.tone`, `AstrGlassTile.decorative`) and pages `event-row`, `event-list` (+ date column) with mirrors | UX-02 | none | Wave 0, parallel with 19-01/02; blocked by owner on OPEN 3, 4, 5, 10 only for those details |
| 19-04 | Event domain: kinds, ownership, DST/polar handling, provider contract, declared coverage, scan-and-refine helper, shared geometry extraction, fixture generator scaffolding | UX-01, UX-02 | none | Wave 1 |
| 19-05 | Night-keyed sky inputs family (`_gatherNightInputs` generalised), per-night verdict and samples, Home unchanged, clear-baseline state (after OQ2) | UX-01 | 19-02 | Wave 1; gate: owner words for the beyond-coverage state |
| 19-06 | Geocentric events with fixtures: Moon phases, equinoxes/solstices, oppositions, greatest elongations, conjunctions | UX-01, UX-02 | 19-04 | Wave 2; gate: conjunction convention (OQ5) |
| 19-07 | Eclipses (solar and lunar) with local contacts and fixtures | UX-02 | 19-04 | Wave 2; gate: eclipse conventions |
| 19-08 | Meteor showers: table loader with provenance, λ☉ conversion, radiant rule | UX-02 | 19-04 | Wave 2; **gate: rights permission** (`checkpoint:human-action`) |
| 19-09 | Event visibility evaluation: composite min-altitude geometry, allowed-window clip, per-night sky, words via the Phase 18 functions | UX-01, UX-02 | 19-04, 19-05 | Wave 2 |
| 19-10 | Events UI and **Home swap**: `AstrEventRow`/`AstrEventList` in `lib/core/design/` (mirrored), map button and toast, Events of today on Home; **delete the highlights stack in this plan** (after relocating the `Observer` fixture), update `highlights.mdx` cells, manifest, `graphs.mdx`, docs | UX-02, UX-03 | 19-03, 19-06 (minimum event types), 19-09 | Wave 3 |
| 19-11 | `forecast-day-row.mdx` and `AstrForecastDayRow` website-first, then Forecast: day rows on the night-keyed model, selectability by coverage, Upcoming events, day selection; **delete `ForecastLogic`, `QualitativeConditionService`, `ConditionQuality`/`ConditionResult`, `conditionQualityProvider`, `BortleMpsasConverter` here**; rewrite forecast tests; docs and manifest | UX-01, UX-03 | 19-05, 19-10 | Wave 3; gate: UI-SPEC OPEN 1, 2, 7 and Q2 |
| 19-12..19-N | Acceptance sweep, one plan per screen group (Home+graphs+Atmospherics; Objects/detail with Phase 18 guardrails; Forecast; settings+locations+add location; Splash+Terms): state matrix tests, token guard, screenshots (phone width + narrow), Red Mode review, docs/`next-steps.md` status | UX-02 | 19-10, 19-11 | Wave 4, parallel by screen; narrow-width method gated on OPEN 10 |
| 19-last | Final docs reconciliation (`next-steps.md` handoff, `astr_sky_synthesis.md`, website forecast/screen/component/science excerpts), full verification order, evidence record | UX-01..03 | all | Wave 5 |

## What each undecided item would affect (not decided here)

| Item | Affects |
|------|---------|
| UI-SPEC OPEN 1 (subtitle, row count, section order) | 19-11 layout and tests; `kForecastNights`; the `7-Day Outlook` string |
| OPEN 2 (day row arrangement, Moon and cloud percent) | `AstrForecastDayRow` page and component, 19-11 |
| OPEN 3 (occurrence time on a rateable row) | `AstrEventRow` content and copy |
| OPEN 4 / 4b (glyph set; which object a conjunction or shower opens) | event-type mapping, map button rule, 19-06/08/10 |
| OPEN 5 (12 vs 24 hour) | every event time string, tests |
| OPEN 6 (toast wording) | 19-10 copy; precedent `Not on the Sky Map` exists |
| OPEN 7 (after-tap behaviour, selected mark) | 19-11 `onPressed`, row selected state |
| OPEN 8 (per-row note vs one section pill for no weather) | event list state design, tests |
| OPEN 9 (empty-period and Forecast no-night captions) | event list copy |
| OPEN 10 (date column, narrow width, capture method) | `event-list.mdx`, acceptance screenshots |
| OPEN 11 / D-18 (Algol, apsides, greatest declination, retrograde starts, perihelion/aphelion) | event set, glyphs, kinds; nothing here assumes them. USNO `seasons` also returns apsides if later added. |
| OQ1 to OQ12 above | 19-05, 19-06, 19-07, 19-08, 19-09, 19-11 gates as listed |

## Sources

### Primary (HIGH confidence)
- Repository files read this session (cited by path and line in the text): `lib/features/forecast/**`, `lib/features/dashboard/**` providers and data, `lib/features/astronomy/**`, `lib/core/engine/ephemeris/**`, `lib/features/catalog/domain/services/catalogue_visibility.dart`, `catalogue_visibility_provider.dart`, `lib/features/sky_map/sky_search.dart`, `sky_map_screen.dart`, `lib/app/router/*`, `lib/core/design/*`, `docs/runtime-contracts.md`, `docs/astronomy-replacement.md`, `docs/next-steps.md`, `website/AGENTS.md`, `.planning/*`.
- Live Open-Meteo requests (forecast with `forecast_days=11&past_days=10`; air quality with 11 and with 7), results quoted above.
- IMO 2027 Meteor Shower Calendar PDF, pages 1, 2, 3, 25, 26, 28 (`https://www.imo.net/files/meteor-shower/cal2027.pdf`).
- `gsd-tools query package-legitimacy check` for spiceypy and pyerfa.

### Secondary (MEDIUM confidence)
- [Open-Meteo forecast documentation](https://open-meteo.com/en/docs): `forecast_days` max 16, `past_days` max 92, model horizons, interpolation note.
- [Open-Meteo air-quality documentation](https://open-meteo.com/en/docs/air-quality-api): `forecast_days` max 7, CAMS global 5 days, 3-hourly global, `past_days` max 92.
- [Open-Meteo pricing](https://open-meteo.com/en/pricing) and [terms](https://open-meteo.com/en/terms): free limits and call weighting.
- [USNO Astronomical Applications API](https://aa.usno.navy.mil/data/api): endpoints and ranges listed above.
- [IAU MDC downloads page](https://www.ta3.sk/IAUC22DB/MDC2022/): file list, no licence statement.
- [JPL Horizons API documentation](https://ssd-api.jpl.nasa.gov/doc/horizons.html): capabilities, no stated terms.

### Tertiary (LOW confidence, needs validation)
- Web search result summaries for the NASA eclipse site permission wording ([NASA GSFC Eclipse copyright information](https://eclipse.gsfc.nasa.gov/SEpubs/copyright.html), not opened in full) and the IMO/AMS peak-night differences.
- Training knowledge for event-finding algorithms, eclipse conventions and SpiceyPy function names (marked `[ASSUMED]`).

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH, no new packages; versions read from `pubspec.yaml` and the toolchain.
- Architecture: MEDIUM-HIGH, the night-keyed refactor and event module structure follow existing patterns, but the event engine itself is new.
- Range and coverage: HIGH on limits (documented and measured), MEDIUM on forecast skill (assumed).
- Pitfalls: HIGH for repo-derived ones (maxHours, completeness, test fixture dependency, manifest), MEDIUM for event-algorithm ones.
- Event qualification sources and meteor rights: MEDIUM (rights unresolved by design).

**Research date:** 2026-12-28
**Valid until:** 2027-01-27 for repo facts; Open-Meteo limits and the 2027-02-27 coverage cliff are time-sensitive (re-check at plan time, 7 days for the latter if an Earth-orientation update lands).
