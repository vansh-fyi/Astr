---
gsd_state_version: "1.0"
milestone: v1.1
current_phase: 13
current_phase_name: Air quality in sky state and Atmospherics
status: executing
stopped_at: Completed 13-05-PLAN.md
last_updated: "2026-12-08T14:55:15.809Z"
last_activity: 2026-12-08
last_activity_desc: Phase 13 execution started
state_head: 2a8c88c9dd0744371266bb375a7ef2fee0694465
progress:
  total_phases: 12
  completed_phases: 2
  total_plans: 52
  completed_plans: 45
milestone_name: Launch Completion
---

# Project State

## Project Reference

See: .planning/PROJECT.md (updated 2026-12-08)

**Core value:** Know instantly whether tonight's sky is worth going outside — and if not, know why.
**Current focus:** Phase 13 — Air quality in sky state and Atmospherics

**Baseline update, 2026-12-08:** The owner-approved interactive Sky Map is implemented in the current app. Future phases should preserve the centre nav route, shared observer selection, sensor and touch controls, map search/tracking and attribution. The map's search and tile caches have their own coverage. Keep the Objects catalogue work and the map's device and release qualification in their existing phases. [Sky Map implementation and evidence](../docs/catalogue-spec.md#13-interactive-sky-map)

## Current Position

Phase: 13 (Air quality in sky state and Atmospherics) — EXECUTING
Plan: 5 of 11
Status: Ready to execute
Last activity: 2026-12-08 — Phase 13 execution started
Next step: Discuss or plan Phase 12.

## Performance Metrics

**Velocity:**

- Total plans completed: 29
- Average duration: — min
- Total execution time: 0 hours

**By Phase:**

| Phase | Plans | Total | Avg/Plan |
|-------|-------|-------|----------|
| 11 | 14 | - | - |
| 12 | 15 | - | - |

**Recent Trend:**

- Last 5 plans: —
- Trend: —

*Updated after each plan completion*
| Phase 02-zone-data-validation P01 | 2 | 2 tasks | 2 files |
| Phase 02-zone-data-validation P03 | 72 | 1 tasks | 0 files |
| Phase 03-design-system-home-screen P01A | 10 | - tasks | - files |
| Phase 03-design-system-home-screen P01A | 10 | 1 tasks | 5 files |
| Phase 03-design-system-home-screen P01B | 15 | - tasks | - files |
**Per-Plan Metrics:**

| Plan | Duration | Tasks | Files |
|------|----------|-------|-------|
| Phase 10 P03 | 26 min | 2 tasks | 7 files |
| Phase 10 P04 | 2h 42m | 2 tasks | 16 files |
| Phase 10 P06 | 2h 42m | 2 tasks | 13 files |
| Phase 10 P05 | 16 min | 2 tasks | 19 files |
| Phase 10 P07 | 31 min | 3 tasks | 30 files |
| Phase 10 P08 | 32 min | 3 tasks | 37 files |
| Phase 10 P09 | 4h 42m | 3 tasks | 54 files |
| Phase 10 P10 | 1h 35m | 2 tasks | 19 files |
| Phase 10 P11 | 23 min | 2 tasks | 33 files |
| Phase 10 P12 | 25 min | 3 tasks | 11 files |
| Phase 11 P01 | 13 min | 2 tasks | 9 files |
| Phase 11 P02 | 36min | 2 tasks | 10 files |
| Phase 11 P08 | 12 min | 2 tasks | 14 files |
| Phase 11 P14 | 15 min (continuation) | 2 tasks | 11 files |
| Phase 11 P04 | 5h 18m | 2 tasks | 25 files |
| Phase 11 P09 | 48 min | 2 tasks | 18 files |
| Phase 11 P10 | 260 min | 2 tasks | 18 files |
| Phase 11 P11 | 19 min | 2 tasks | 31 files |
| Phase 11 P05 | 11h 24m | 2 tasks | 48 files |
| Phase 11 P06 | 10 min | 2 tasks | 12 files |
| Phase 11 P07 | 17 min | 2 tasks | 21 files |
| Phase 11 P13 | 15 min | 2 tasks | 5 files |
| Phase 12 P01 | 4 min | 3 tasks | 4 files |
| Phase 12 P02 | 4 min | 3 tasks | 8 files |
| Phase 12 P03 | 8 min | 3 tasks | 2 files |
| Phase 12 P04 | 20 min | 3 tasks | 7 files |
| Phase 12 P05 | continuation | 3 tasks | 3 files |
| Phase 12 P06 | 25 min | 3 tasks | 5 files |
| Phase 12 P07 | 4 min | 2 tasks | 8 files |
| Phase 12 P09 | 2min | 2 tasks | 3 files |
| Phase 12 P08 | 45 min | 3 tasks | 9 files |
| Phase 12 P10 | 4 min | 3 tasks | 8 files |
| Phase 12 P12 | 12 min | 2 tasks | 7 files |
| Phase 12 P13 | 7 min | 3 tasks | 6 files |
| Phase 13 P01 | 5 min | 2 tasks | 10 files |
| Phase 13 P07 | 35 min | 3 tasks | 10 files |
| Phase 13 P02 | 20 min | 2 tasks | 7 files |
| Phase 13 P05 | 50 min | 2 tasks | 9 files |

## Accumulated Context

> Historical context preserved by the milestone switch. These entries refer to superseded plans and must not override the current PROJECT.md baseline, REQUIREMENTS.md or authoritative docs. Current carried-forward verification: WINDOWS entry 1 (mobile visual acceptance). New milestone research reuses existing findings; detailed source/library/science research belongs in phase planning.

### Decisions

Decisions are logged in PROJECT.md Key Decisions table.
Recent decisions affecting current work:

- [Phase 11]: Site-aware position and observing APIs share a qualified WGS84 frame. A change of effective height or source invalidates the topocentric key. Geocentric Moon phase follows verified UTC and kernel coverage.
- Roadmap: Phase 3 (Design System + Home Screen) combines DS and HOME because tokens and home screen must be built together — home screen is the token proof-of-concept
- Roadmap: Bug fixes (Phase 5) placed after Objects screen (Phase 4) so fixes land on the new UI, not the old one
- Roadmap: ATMO, SPLASH, TOS, TOS-02 grouped into Phase 7 as remaining surfaces after core screens are complete
- [Phase ?]: zones.db gitignored (913 MB); generated standalone from zones_accumulator.db
- [Phase ?]: 11/25 zone mismatches found; scatter parameter tuning (SCATTER_FRACTION) needed in Plan 03
- [Phase ?]: MAX-semantics accumulator: scatter retune requires reset
- [Phase ?]: Use static const constants for colors and spacing to ensure compile-time safety
- [Phase ?]: Maintain a private constructor on AppColors, AppTypography, and AppSpacing to enforce static-only usage
- [Phase ?]: Preserved legacy constants in AppTheme to prevent breaking existing code during migration waves
- [Phase 10]: 10-03: Concurrent dialog requests queue per navigator/page; each caller gets only its own AstrDialogResult (never another dialog's action), so durable Ignore is written only on an explicit secondary.
- [Phase 10]: 10-03: showAstrDialogResult/AppDialog.onActionResult are the APIs for durable choices; showAstrDialog stays bool (only primary true) for existing callers.
- [Phase 10]: 10-03: Toasts report one known event only; blank shows nothing, text wraps in full, screen readers can dismiss; Home launch-recovery toasts remain for plan 10-07 to delete.
- [Phase 10]: 10-04: ObserverLifecycleController is the single lifecycle owner; a genuine return is an uninterrupted absence of at least five minutes (equality resets) and resets place and time via resetToCurrentSelection with an automatic origin
- [Phase 10]: 10-04: Permission prompts and pickers are ObserverInterruptionLeases owned by the controller; a lease open at leave, opened while away or open at resume marks the interval; pickers are leased at the caller via showObserverPickerSheet; the add-location screen is not leased
- [Phase 10]: 10-06: Ordinary spinner ring draws in the accent (deep space 200); the startup star is AstrSpinnerShape.star / shape=star of the same spinner, not a separate loader
- [Phase 10]: 10-06: AstrStartup/AppStartup is the one startup composition: actual icon at 89, display(4) Astr, extinction sky deep space 300 at m3, 300 ms brand fade, controlled status/failure/onRetry, scrolls instead of clipping; route adoption is 10-07
- [Phase 10]: 10-05: Only LocationServicesDisabledFailure arms the GPS-off reminder; services are probed again before every prompt; Understood and dismissal set one due instant ten minutes ahead (equality eligible); nothing runs in the background and missed periods coalesce to one on return
- [Phase 10]: 10-05: Ignore is the only persisted reminder state (GpsReminderSuppression under gps_reminder_v1, written never deleted); only explicitCurrentAttempt clears it, issued by AstrContextNotifier for explicitCurrent attempts; a failed write keeps it in memory with persistenceLimited
- [Phase 10]: 10-05: GpsRecoveryHost is mounted once in ScaffoldWithNavBar and presents only while the shell route is current and no interruption lease is open; MyApp keeps gpsReminderProvider alive and feeds setForeground(!isAway) from the shared lifecycle owner
- [Phase 10]: 10-07: Startup readiness latches when the shared observer acquisition is resolved or needs a fallback choice; sky data, weather, zones and the smart-launch warm-up never block, and StartupState.failed comes only from required bootstrap work (time zones, localization, storage).
- [Phase 10]: 10-07: The router is built once and redirects only on Terms or usable changes; Terms come first, every terminal location outcome opens the shell recovery, and launch results no longer route or toast.
- [Phase 10]: 10-07: Native launch screen left unchanged (static, no progress claim) but still shows legacy assets/img/logo.png; replacing it needs an owner artwork decision and device-verified platform resources.
- [Phase 10]: 10-08: Weather guidance eligibility comes from the supported window, covered hours and validated values; age policy is unresolved (no cutoff) and the 30-minute cadence is maintenance only; unsupported coverage has no Retry.
- [Phase 10]: 10-08: The sky verdict is keyed by place and observing frame and runs only with usable zone and weather; otherwise one local InputLimit per input. Home hero and background read skyVerdictStateProvider; the legacy envelope adapter is removed.
- [Phase 10]: 10-08: AstrSkyHero has no stale state; local Retry uses AstrBusyAction/AppBusyAction (disabled, In progress), one at a time, routed to WeatherNotifier.refresh and VisibilityNotifier.retry, recovering quietly.
- [Phase 10]: 10-09: Every Home card fact, open-sheet region, graph layer and highlight follows a CurrentInput keyed by exactly its inputs (day events place+date; night, night Moon, Prime View, highlights place+frame; weather hours place; darkness place+UTC hour; moon phase UTC hour); astronomy never waits for weather.
- [Phase 10]: 10-09: Darkness needs this place's usable zone, the Moon's phase and position; the -90 degree Moon fallback is removed. Highlights no longer depend on observerSelectionProvider; failure, computed empty and no night stay distinct.
- [Phase 10]: 10-09: Graph labels, hourly rows and celestial sheet times use observerTime; hourly rows start at the selected time; catalogue riseSetProvider/visibilityGraphProvider remain for 10-11.
- [Phase 10]: 10-10: Forecast nights are ForecastDayState values with independent keyed weather/Moon/rating facts; the existing 22:00 rating appears only when cloud, Moon and zone are all valid (Phase 19 replaces the sample).
- [Phase 10]: 10-10: Nights outside the today ±2 weather window read unsupported with no Retry; the selected date stays and the Moon still shows. One shared busy Retry above the nights covers recoverable weather/zone failures; same-key recovery is quiet.
- [Phase 10]: 10-11: getObjectData keeps lookup outcomes; a seed miss is missing coverage, confirmed absence needs a complete source, offline and corrupt data are never not-found
- [Phase 10]: 10-11: object events and the visibility graph are CurrentInputs keyed by object, place and date or night; a null event is unknown and a thrown failure is unavailable
- [Phase 10]: 10-11: locationOffsetLabelProvider is null until the place resolves and is never the phone's offset; TimezoneHelper.formatOffset sign bug fixed
- [Phase 10]: 10-12: owner untracked pages and owner hunks stay uncommitted; committed pages must not document or link to uncommitted owner work
- [Phase 10]: 10-12: DOC-01 and DOC-02 marked complete on automated evidence; DOC-03, RUN-01, RUN-02 left for verify-work (flagged classification)
- [Phase 11]: 11-14: A trajectory is a whole-interval claim (15-min samples plus exact end; unsupported endpoint or target segment rejected before sampling; any thrown or non-finite sample is a calculation failure); daily markers stay separate
- [Phase 11]: 11-14: The kernel memo clears only a recoverable failure of the same attempt; concurrent callers share each load; a malformed kernel stays memoised (T-11-07)
- [Phase 11]: 11-14: The object graph moon value stays a compatibility projection off the typed contract
- [Phase 11]: 11-04: Time cells show only a time or --:--; one quiet info pill under them states every missing event and confirmed answer; the card never swaps cells for a status block
- [Phase 11]: 11-04: Times Retry sits beside the pill only for a recoverable body failure (AstronomyFailure.recoverable); it reruns only dayEventSlotsResultProvider for the same key, busy while reloading, quiet recovery
- [Phase 11]: 11-09: Celestial sheet RISE AND SET reads the typed day through the shared AstrEventTimes and the conditions card helpers
- [Phase 11]: 11-09: Moon card loading pulses the crescent Mag 3 to Mag 1, f144 each way on orbit in-out, with Loading… heard once; unavailable dims the new moon to Mag 2 (disabled rule) with a short pill heard in full; Retry stays on the dimmed moon
- [Phase 11]: 11-10: The Atmospherics graph reads its own typed night (observingNightAtSite) keyed by place, zone, effective height and frame; Prime View keeps the coordinate-only night
- [Phase 11]: 11-10 owner: a missing night keeps the empty plot (AstrGraphEmpty) with one info pill under the graph and Retry only when recoverable; never a status in the frame
- [Phase 11]: 11-10 owner: one pill under the graph joins a missing Moon curve and an uncertified moonrise on the night's other date; certified-only markers
- [Phase 11]: Home's one qualified night lives in night_window_provider.dart; nightWindowProvider, the verdict, night facts, Prime View and highlights project it (11-11)
- [Phase 11]: Astronomy limits on guidance: unsupported and heightRequired never retry; calculationFailed retries only when recoverable; hero words Date not supported, Needs verified height, Night unavailable, Moon phase unavailable (11-11)
- [Phase 11]: Object events are the qualified typed day on the observer's civil date (dailyEvents / fixedDailyEvents at -34'), checked against site, date and target before display
- [Phase 11]: Owner 2026-12-04: the Retry beside an info pill is the small replay icon (AstrBusyAction icon); a running Retry is the component's Loading variant; a busy Status is the spinner alone; no busy look anywhere
- [Phase 11]: Celestial sheet TRANSIT/SET are --:-- plus one info pill; the Atmospherics graph Retry is the small icon
- [Phase 11]: 11-06: A Forecast night with a withheld Moon phase keeps its date and covered cloud, shows Moon --% lit and one quiet info pill at the row's end (ForecastScreen.nightNote), never a status block; unsupported dates never retry, calculation failures retry only when recoverable via the one shared Retry
- [Phase 11]: 11-06: Forecast Moon phase is geocentric at the night's UTC 22:00 sample; a missing cloud also shows Cloud --%
- [Phase 11]: 11-07: IQualifiedObservingEphemeris (init plus six site-qualified operations) is the only observing interface; IObservingEphemeris is its typedef alias, so mocks and migrated callers keep their names
- [Phase 11]: 11-07: qualifiedObservingEphemerisProvider is the same provider object as observingEphemerisProvider; startup and every feature caller share one JPL instance and kernel load, and overriding either name overrides both
- [Phase 11]: 11-07: coordinate-only observing methods and projections removed (calculateRiseSetTransit, raw curves, moon value, getMoonPhase, getObservingNight, observingNightFor); a boundary test fails if one returns
- [Phase 11]: 11-13: Phase 11 CSPICE agreement on the shared DE442s is published as model comparison, not observational validation; per-operation date and height limits are one table in runtime-contracts and Planets and the sky
- [Phase 11]: 11-13: Earth-rotation support ends 2027-02-27 (85 days out) and is a published product limit; extending it needs a newer qualified NAIF/IERS comparison
- [Phase 11]: UAT 2026-12-06 owner: screen header 34 above / 21 below, centred title, controls on the 21 margin; tab screens scroll the header away (Objects chips pinned); shell clips pages 13 inside the nav bar; graph legend shares the title row; celestial sheet drops its RISE AND SET header and TIMEZONE readout.
- [Phase 11]: 11-13: NOTICE lists Swiss as removed; ERFA and Astronomy Engine ship in binaries but lib/main.dart licence registry lacks their notices (release gate)
- [Phase 12]: 12-01: live-only cells backed by a lookup service that is not a registered source use live-only-uncleared with empty source_refs; cleared cells must cite cleared sources — Keeps SIMBAD probe evidence visible without implying clearance
- [Phase 12]: 12-01: AT-HYG carries licence_chain_unresolved and stays candidate-not-adopted; upstream terms are never relabelled — Checker-enforced guard on the Gaia/Hipparcos CC BY-NC to CC BY-SA licence chain
- [Phase 12]: 12-02: ObjectId is string-only (13-char Crockford Base32, no int form); NamespacedAlias rejects empty namespace wire; recentsCap = 40 is defined once in CatalogueLimits
- [Phase 12]: 12-03: Dup rows with both NGC and IC values resolve to the single real-object candidate; Dup candidates are ignored, never followed
- [Phase 12]: 12-03: Bright stars recorded as not included (owner has not staged bright-stars.csv); OpenNGC alias statistics kept separate from HIP aliases
- [Phase 12]: 12-04: CatalogAmbiguous is a capped factory (50, truncated flag) with no object getter; bare number only in the test double, never in ICatalogLookup
- [Phase 12]: 12-04: PANSTARRS and PAN-STARRS are distinct prototype-1 keys; comet fragment fixtures are synthetic, not recorded
- [Phase 12]: 12-05: genesis identity ledger approved by owner (approve-two-scope); 34 objects, 49 lines, head 909af1b2...; devices mint scope-1 IDs for live-only objects
- [Phase 12]: 12-06: capacity validator accepts only physical profile or release phone runs; cost framed as design-bounded exposure with a kill switch, never a guarantee; probe has no built-in URL
- [Phase 12]: 12-07: ObjectCapabilities throws on a missing capability from a factory (not an assert), and SourceRecord/FieldPrecedence validate through tryCreate returning null, so licence and capability checks hold in release builds
- [Phase 12]: 12-09: bucket-gate state is computed from the fields; a hand-typed state that disagrees makes the record invalid — A deferred owner step must read open and never be mistaken for recorded
- [Phase 12]: 12-08: redirect chains cap at 8 merge hops with cycle checked first; a malformed chain, tampered retirement or under-resolved split is CatalogUnavailable(malformedResponse), never a miss
- [Phase 12]: 12-08: identity record is rejected whole above 512 bytes; the worst realistic 8-alias record measures 410 bytes, eight 39-byte aliases measure 598 and are rejected (cap and 1,000-record container stay flagged A4)
- [Phase 12]: 12-10: legacy ID table is generated from the approved ledger (--emit-dart/--check-dart); LegacyCatalogLookupAdapter maps Availability with an exhaustive 7-arm switch; seed or table miss is an incomplete scope, never a confirmed miss
- [Phase 12]: 12-12: routeObjectKey maps only strict canonical IDs to seed slugs and passes everything else (including Polaris and unknown device IDs) through so the repository answers missing coverage; the saved-reference migrator writes only when a reference migrated and keeps unresolvable ones untouched
- [Phase 12]: 12-13: budget lock stays open (device state not-measured); G5 narrowed (bucket gate partial), G4 and G6 open, none closed — Validators computed the states: device not-measured, bucket partial; locked numbers need measured physical-device runs
- [Phase 13]: aodReference 0.05 is the clean-air reference and missing-data default (proposal, not typical); stellar loss charges only the excess and moonlight uses real k per hour
- [Phase 13]: aodTestedMax 0.5 flags results outside tested territory, never clamps (unverified proposal); haze cause ordered cloud, haze, moon, light
- [Phase 13]: Plan 13-07: pill tone, readout placeholder and list-row subtitleMaxLines added website first; web list rows now clamp the subtitle to two lines by default to match Flutter
- [Phase 13]: Plan 13-02: hour cap 200 and AOD cap 5.0 are public named constants (proposals); stamps must be quarter-hour multiples of 900 s so +05:30 and +05:45 zones pass; oversize responses are rejected whole
- [Phase 13]: 13-05: computed tables on the sky-science pages are registered components reading the TypeScript port and vectors; new section 'aerosols' on sky-brightness holds the aerosol paths, baseline and limits

### Pending Todos

- Phase 03 UAT: Systematic Figma comparison (figma/home/Home.png + spacing specs 1-3) — pixel-level audit needed
- Phase 03 UAT: Moon mini-card visual polish
- Phase 03 UAT: HighlightsFeed visual polish
- Phase 03 UAT: Header layout refinements
- Phase 03 UAT: Overall spacing + typography audit
- Phase 03 UAT: User sign-off required — "not happy with how it has turned out"

### Blockers/Concerns

- [Phase 11] Earth-rotation coverage ends 2027-02-27 (83 days from 2026-12-06); after it every topocentric position, event, night and curve reads Date not supported until a newer NAIF/IERS qualification ships.
- [Phase 11] Release gate: ERFA and Astronomy Engine notices are in NOTICE but not yet in the app licence registry (lib/main.dart).
- Phase 3: Figma specs for Objects, Forecast, Settings screens are not yet available — will be provided per screen during planning. Home screen spec is ready.
- Phase 2: Zone validation requires access to reference data sources (djlorenz.github.io or equivalent) — confirm availability before planning
- ZONE-03 not fully resolved: scatter retune (SCATTER_FRACTION=0.06) had no effect on existing accumulator due to MAX-semantics. 14/25 PASS unchanged. Fix requires accumulator reset + regeneration (~10-20h). Developer decision needed.

### Quick Tasks Completed

| # | Description | Date | Commit | Status | Directory |
|---|-------------|------|--------|--------|-----------|
| 261012-p4h | Full app redesign onto the Astr design system; 14 plans complete, mobile visual acceptance pending | 2026-10-13 | 89bc56f | Complete; visual review pending | [261012-p4h-full-app-redesign-onto-design-system](./quick/261012-p4h-full-app-redesign-onto-design-system/) |
| 261103-1nr | Fix Phase 10 verification gaps: night stepper/picker (CR-01), WR-01, WR-07, WR-08, WR-09 | 2026-11-03 | 555bd9f | — | [261103-1nr-fix-phase-10-verification-gaps-night-ste](./quick/261103-1nr-fix-phase-10-verification-gaps-night-ste/) |
| 261107-vnt | Fix Phase 10 UAT gaps G-10-1..G-10-10 (10 plans; verifier and device checks not run) | 2026-11-08 | db2bf04 | Needs Review | [261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des](./quick/261107-vnt-fix-phase-10-uat-gaps-g-10-1-g-10-10-des/) |
| 261108-fvd | Add Kepler-based time foundation page, orbit easing and startup proposal to the website docs (docs only; gate passed, unpushed) | 2026-11-08 | 503219f | Needs Review | [261108-fvd-add-foundational-kepler-based-time-rule-](./quick/261108-fvd-add-foundational-kepler-based-time-rule-/) |
| 261108-kji | Adopt the Time rules across the whole design system: web and Flutter motion on the ladder, startup/logo loader/compact cloud bar components, Timing sections on 33 pages, layout fixes (all gates passed; screens' work and owner decisions open; unpushed) | 2026-11-09 | 217e61b | Needs Review | [261108-kji-adopt-the-time-rules-across-the-whole-de](./quick/261108-kji-adopt-the-time-rules-across-the-whole-de/) |
| 6 | Align docs, mirrors, tests and check-docs with the space grey 950 ground and new docs shell (47056b1, a7653eb) | 2026-12-03 | a7653eb | — | — |
| 261203-p2m | Documented clear button on the Text field; docs search uses it | 2026-12-03 | ea8046d | — | [261203-p2m-add-a-documented-clear-button-to-the-tex](./quick/261203-p2m-add-a-documented-clear-button-to-the-tex/) |
| 261208-ilo | Switch icon pack from Ionicons/CupertinoIcons to Tabler across website, Flutter app and sky map | 2026-12-08 | cea52ec | — | [261208-ilo-switch-icon-pack-from-ionicons-cupertino](./quick/261208-ilo-switch-icon-pack-from-ionicons-cupertino/) |

## Deferred Items

| Category | Item | Status | Deferred At |
|----------|------|--------|-------------|
| *(none)* | | | |

## Session Continuity

Last session: 2026-12-08T14:55:15.731Z
Stopped at: Completed 13-05-PLAN.md
Resume file: None
Documentation gate: Keep working source-backed React/TypeScript and Flutter examples aligned; future PWA implementation remains deferred.
Design gate: Implement in-scope design fixes directly within verify-work, updating docs/code and necessary checks in the same session; no separate fix-planning or re-verification cycle.
Next action: Plan Phase 12 (Catalogue source feasibility and repository contracts).
