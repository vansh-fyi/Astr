# Next steps: building the Astr app on the design system

Prepared 2026-10-10. This is the plan for turning the current Flutter app into the finished Astr app, using everything the design system, the specifications and the old app give us.

Read `website/AGENTS.md` first. Its rules apply to every line of Flutter below. The short version: every colour is a stop, every length is a Fibonacci step, every font size is a type step, and components are specified on the website before app implementation. Several required components still need pages (section 6).

## 1. Where we are

**Current status, 2026-12-29 (end of Phase 19 after the gap plans 19-36 to 19-41; not yet verified again by the phase verifier).** Phase 19 built the night-keyed sky model that Home and Forecast share (one place plus frame date family, the astronomical state of a night, weather retained for today plus or minus 10 local days, to local noon of day plus 11 so the night of plus 10 is rated), the on-device event engine (Moon phases, seasons, oppositions, greatest elongations, conjunctions, lunar and solar eclipses) with Events of today on Home and Upcoming events on Forecast, and a screen-by-screen acceptance of Home, the graphs and Atmospherics, Objects and object detail, Forecast, Settings, Locations, Add location, Splash and Terms. The star rating, `ForecastLogic`, the highlights stack and the qualitative condition service were deleted after zero-caller checks. The Earth-rotation end is 2027-05-20 (a stated bound, not a comparison) and the time-scale end 2027-07-01. All of this is checked by tests, fixtures and the simulator only: no physical device has run it, and the verification records are `.planning/ui-reviews/phase-19/astr-19-29-evidence.md` and, for the final tree after the gap plans, `astr-19-41-evidence.md`. **Closed by the gap plans (2026-12-29):** the +10 night is rated and opens Home (finding 3.1, plan 19-36); the Retry that could never succeed beside the air-quality note at plus 6 is gone (3.2, 19-38); the rise and set cells stand two by two and the VISIBILITY and MOON cards stack on a narrow phone or at larger text (3.3 and 3.4, plan 19-40, owner rows GAP2-3.3 and GAP2-3.4); Objects overflow at 320 wide and 200 percent text for the one status and the spinner (3.5, 19-39); Add location says "No results found" or "Couldn't search right now" (3.6, 19-37, GAP2-3.6); a failed read of the saved places says unavailable (3.7, 19-39); Terms shows an error toast for a failed write and Splash stays as documented (3.8, 19-37, GAP2-3.8A and 3.8B). **Open at the end of Phase 19:** meteor showers are built but not offered because no source is cleared (D-03); the event types of D-18 (Algol minima, Moon apogee and perigee, Moon greatest declination, planet retrograde starts, Earth perihelion and aphelion) are not built; the Tier B legacy code (Meeus `AstroEngine`, `EngineIsolateManager`, unwired background sync, cache pruning and prefetch, `getDailyForecast`) is not deleted and the legacy Darkness and Prime View calculators still feed Atmospherics (OQ-10, report-only); one Sky Map token-guard hit remains (OQ-11, report-only); and a list of owner-visible findings is in [the session handoff](session-handoff.md#phase-19-acceptance-record-2026-12-29). Requirements UX-01, UX-02 and UX-03 are not marked complete: the verifier decides. Physical-device qualification, the measured frame budget for event scans and narrow-device and large-text runs are Phase 20.

**Earlier status, 2026-11-02 (Phase 10, after plan 10-11).** The fourteen-plan design-system migration and the JPL DE442s engine are the baseline. Phase 10 has implemented the shared-observer and data-state contracts for Home, Forecast and object detail: scientific-input keys, typed location causes with local recovery, the five-minute return reset, the durable GPS-off reminder, real startup readiness, weather and zone eligibility with a local Retry, and truthful catalogue lookups. These are covered by controlled tests only; no simulator or physical device has run them, so mobile visual acceptance stays open. What is still ahead keeps the order in section 11: typed astronomy events and heights (Phase 11), catalogue sources, breadth and caches (Phases 12 to 18), the nightly Forecast model and migrated-screen acceptance (Phase 19), physical-device qualification (Phase 20) and store submission (Phase 21). See [the session handoff](session-handoff.md), [the runtime contracts](runtime-contracts.md) and [the reconciliation ledger](phase-10-reconciliation.md). The figures and lists below are historical evidence, not the current state, unless this paragraph says otherwise.

**Verified checkpoint, 2026-10-11 (historical); paused for a new session at the owner’s request.** On `feat/reliability-foundation`, the current suite passes 537 tests (29 skipped), Worker tests pass all 14 cases, and website consistency checks pass. Application analysis has 673 findings and no errors. R2/R3 and the full A foundation remain incomplete; automated success is not visual/device or contract acceptance. Resume from [the session handoff](session-handoff.md), which records the latest verification, unverified edits and next actions. Existing code is evidence to audit, not a design or correctness authority.

### Discussion state — 2026-10-11

Planning discussion resumed on 2026-10-11. Product behaviour is substantially agreed; catalogue D0 feasibility is still open. Prerequisite R and bounded D0 investigation can begin; dependent implementation and launch remain gated as recorded in [execution readiness](execution-readiness.md). Implementation is authorised within these decisions; consult the handoff before continuing. The search-index delivery and typo-handling decisions below are accepted and do not need to be asked again.

**Owner decision — 2026-10-11: rebuilding and validating the zone database is a launch requirement.** Apply the documented zone model consistently, recheck all 25 reference locations and investigate the three historical failures, verify the satellite-measurement-to-sky-brightness conversion, show “zone unavailable” for missing data, and preserve a rollback dataset. Rebuilding alone does not prove accuracy. The rule that validation and adoption criteria must be met before launch, and that the legacy chain cannot ship first, is replaced by the owner decision of 2026-12-11 below. Existing unknown-data recovery requirements remain agreed independently.

**Owner decision — 2026-12-11: zr-20261210-legacy-1 is the launch zone dataset.** It has been live since 2026-12-10. It is released with its measured accuracy and limits, which the [zone specification](astr_zone_scale.md) states. Zones 7 to 9 are not validated.

**Owner decision — 2026-10-11: follow the guidelines built in `website/` as binding design authority.** Do not reopen choices those guidelines already settle. Use Satoshi for headings, component labels and the wordmark, Inter for body text, the documented navigation components, and the prescribed proportions, scales, materials and interaction states. The old app is not an alternative design authority. Font embedding rights are verified in [execution readiness](execution-readiness.md). Remaining work in section 10 is catalogue evidence, baseline contracts and release validation. Continue ordinary planning; no GSD workflow has been requested.

Previously agreed: permit a separate search index of names, aliases and object-ID/source pointers, independent of the 40-object Recents detail cache. Eviction deletes fetched details/orbits/calculations, not the ability to find the object again. This accepts the metadata mechanism in principle, not a provider, full-corpus download or unmeasured storage budget. The detailed contract is in [catalogue spec, cache lifecycle](catalogue-spec.md#cache-lifecycle--popular-and-40-object-recents).

Already settled: extensive catalogue with exact/name/prefix/typo discovery; search + Popular + at most 40 Recents; naked-eye launch guidance; one shared location/time selection defaulting to current location/current time on open/resume. The interactive Sky Map is implemented in the current app. Weather retains today ±10 local days (plus or minus 10, revised from ±2 on 2026-12-28) for the selected location plus two recent other locations, refreshes on open/resume and every 30 minutes in the foreground, and removes extra-location weather after six days without a visit. The acquisition/fallback and race-handling details below remain part of these decisions.

**Search-index delivery agreed:** bundled popular-object names/aliases, online provider search, and small on-demand static index portions to fill gaps. Downloaded portions use a separate bounded cache with least-recently-used eviction; failed updates preserve the previous usable index version. Numerical budgets and update frequency require measurement. Numeric-ID typo behaviour is agreed: exact match first; on a confirmed miss, offer clearly labelled possible matches for user selection, never silently change digits or open another identity. Continue with the remaining product decisions; measure realistic corpus size/downloads/read counts before closing D0. Quaero is a candidate, not an adopted source. Confirm source rights, fixed-sky/satellite coverage and numeric-ID typo handling before closing D0. Then reconcile the website's older local-only fuzzy-search description and return to the remaining owner decisions in section 10.

Evidence: [search feasibility report](catalogue-search-feasibility.md), [measurement record](data/catalogue-search-feasibility.json), and [offline prototype](../scripts/catalogue_search_feasibility.py). The OpenNGC experiment and bounded provider probes do not establish global fuzzy coverage or guaranteed zero cost at scale. Raw inputs/responses in `/tmp/astr-d0` and `/tmp/astr-search-feasibility` are temporary; check availability before rerunning and use the recorded versions/hashes if reacquiring them. No production search integration or new provider adoption was completed. Existing working-tree changes remain uncommitted.

**Existing foundations (historical verification; not a launch certification)**

- The design system site (`website/`): colour stops, opacity ladder, gradients, spacing, type, layout, and (at the time) 13 component pages with live playgrounds, React and Flutter code, API tables and token tables; 33 component pages exist at 2026-11-02. Checked by `npm run check`.
- The sky science, written as specifications with test vectors and three matching implementations (Python, Dart, TypeScript):
  - Zone scale v2.0: `docs/astr_zone_scale.md`, `lib/core/utils/astr_zone_scale.dart`, `scripts/astr_zone.py`.
  - Sky synthesis v1.0 (moonlight, usable hours, best window, six states, the cause): `docs/astr_sky_synthesis.md`, `lib/core/utils/astr_sky_model.dart`, `scripts/astr_sky.py`.
  - Skyglow propagation: `docs/skyglow_propagation.md`.
- Flutter design tokens, mirrored from the site: `website/content/flutter/astr_colors.dart`, `astr_opacity.dart`, `astr_gradients.dart`, `astr_spacing.dart`, `astr_type.dart`, `astr_layout.dart`.
- Flutter components built only from those tokens, analyser-clean: `website/content/flutter/astr_glass.dart` (`AstrGlassTile`, `AstrGlassButton`, `AstrGlassToggle`, `AstrGlassTextField`, `AstrGlassCard`) and the other `astr_*.dart` files, mirrored byte for byte into `lib/core/design/` (they were proposals at the first checkpoint; the app now uses them).
- Apache-2.0 licence and `NOTICE`.

**The app today** (the numbers matter, they are the size of the job)

| Fact | Number |
| --- | --- |
| Dart files in `lib/features` | 150 (dashboard 60, profile 27, catalog 20, astronomy 11, data_layer 11, context 8, splash 7, forecast 6) |
| Test files | 83 |
| Hex colour literals in `lib` | 114 |
| `Colors.*` references in `lib` | 401 |
| Numeric `fontSize` in `lib` | 109 |
| References to `AppColors`, `AppSpacing`, `AppTypography` | 212 |
| Routes | splash, tos, add-location, and a four-tab shell: home, catalog (with object detail), forecast, settings (with locations) |

The planning state (`.planning/STATE.md`) says phase 3 (design system and home screen) was open and not approved, with 2 of 9 phases complete. This plan replaces phases 3 to 7 of the old roadmap. Phase 1 (archive) stands. Phase 2 remains evidence for the old dataset, not certification of new zone data: its UAT records 22/25 location matches and three accepted failures. Phases 8 and 9 (testing, store submission) become the last two phases here. Testing accompanies every phase; phase E is release qualification.

**Known problems in the old app** (from the sky science pages, which read the real code). Status at 2026-11-02: `AltitudeGraph`, `CloudCoverGraphPainter`, the darkness card and the zone bar were deleted in the migration, and the dashboard's zone words are now one set on the visibility card, with the darkness readout wording the computed brightness instead (the sky state remains a third description, see the Graphs page). The other items below stand unless a later section says otherwise.

- Three different label sets exist for one zone.
- Status at 2026-12-08: the sky verdict now models the Moon, elevation and aerosols (Phase 13 adds the aerosol optical depth at 550 nm from the CAMS forecast, with a disclosed default when it is missing; see the sky synthesis §5), over the night's hours and not the current hour alone. The legacy Darkness readout and Prime View do not include aerosols; Phase 19 did not replace them, so they are still in the Atmospherics sheet and still open (see the 2026-12-29 status above).
- `DarknessCalculator`, `QualitativeConditionService`, `BortleMpsasConverter`, `QualityCalculator` and `StargazingLogic` are the old verdict logic. The last three are unused or marked for removal.
- `AltitudeGraph` plots a mock sine curve. `CloudCoverGraphPainter` is unused. The object graph computes optimal windows and never draws them.
- The prime view window is a weighted average that is always three to five hours and is dropped above a fixed score.
- The stored zone data is built from radiance thresholds (the legacy chain), not the ratio ladder.
- Naming debt: the JSON field and the Dart field called `bortle`/`ratio` do not hold what they say (see "Names to fix" on the zone scale page).
- The active catalogue repository serves a hard-coded list; the tiny bundled SQLite seed is a separate path. Expanding the seed alone does not expand the screen.
- A cell absent from the zone table is implicit Zone 1 (virtual zero light pollution). A transport failure, timeout or offline request stays unavailable and never produces a pristine-sky verdict. Redeploy the Worker so it answers absent cells with 200 `implicit: true`; until then the app handles the 404 `missing_coverage`.
- Some forecast paths use a longitude-based timezone approximation; cache date normalisation reconstructs date fields rather than converting instants.
- The site component overview still lists old tokens and says the app is authoritative. Reconcile this with the website-first rules before migration.
- The plan promises no tracking, but `lib/main.dart` initialises Clarity. Resolve implementation and policy together.

## Launch scope agreed on 2026-10-10

The launch includes the dependable planner **and extensive catalogue discovery**, including obscure stars and deep-sky objects, comets, minor bodies and interstellar visitors. The scope also covers planets, natural satellites and publicly catalogued artificial satellites as specified in [the catalogue specification](catalogue-spec.md).

On 2026-12-08 the owner approved bringing the interactive Sky Map into the current app, where it is now available from the centre navigation action. The catalogue breadth requirement still applies. Online searchable coverage is distinct from bundled/downloaded coverage. The catalogue has no operating cost beyond the app-store fees and Astr is strictly non-commercial (no advertising, purchases, tips or donation links tied to it); where Astr does not host a source, the device asks the service that does.

The catalogue specification is authoritative for Phase D scope, contracts, staged delivery and outstanding source decisions. Its numerical budgets and architecture are proposals until benchmarked. It does not claim those systems exist today.

## 2. Principles for this work

### Launch scope update — owner confirmed 2026-10-30

- **Twilight sky-colour prediction is future scope.** The owner deferred it after the model investigation. It does not block this release: no model acquisition/training, specialised CAMS ingestion, twilight component or B7 acceptance is required now. Preserve [the requirements](twilight-and-iss.md) and [research](twilight-model-research.md) for later.
- **ISS tracking in Objects.** Make the existing artificial-satellite scope concrete with ISS search, observer-relative tracking and upcoming pass predictions. Deliver through D2/D5 and C4, with fresh orbital elements, validated propagation and explicit visibility/freshness states. See [the requirements](twilight-and-iss.md) and the catalogue's ISS acceptance contract.
- **Air quality in sky state — subsequent owner clarification, plan only.** Alongside ISS, plan Open-Meteo AOD550 integration into observing quality and sky state, an AQI badge in the cloud-cover bar, and air-quality details in Atmospherics. The owner explicitly means sky state, not an Astr index or a change to the baseline light-pollution zone. AQI is displayed separately; physical aerosol inputs affect calculations. Implementation is not authorised yet. See [the air-quality plan](air-quality-sky-state-plan.md). Twilight remains future scope; an expanded dynamic artificial-skyglow correction is not added by this decision.
- **Phase 13 note — air quality in the sky state (2026-12-08).** The owner has since authorised and decided it: AOD550 enters the sky verdict, the US AQI is display only and never enters the calculation (D-07), and the baseline zone is unchanged. See [the air-quality plan](air-quality-sky-state-plan.md), [the sky synthesis](astr_sky_synthesis.md#5-extinction-and-aerosols) and [the runtime contract](runtime-contracts.md#air-quality-input-phase-13). **Moonlight baseline shift.** Before Phase 13 the moonlight term used the extinction at AOD 0 (`k_V` 0.122 at sea level); it now uses AOD 0.05 (`k_V` 0.176) when there is no forecast, so moon-up results move even in clean air. The reference vectors give, at sea level with the observer at the zenith (AOD 0 then AOD 0.05, natural units): full Moon at a zenith angle of 20 degrees 45.2 then 60.6; 50 degrees 20.1 then 26.3; 70 degrees 12.6 then 15.7; 80 degrees 9.84 then 11.5; half Moon at 50 degrees 1.83 then 2.39. That costs 0.11 to 0.27 magnitudes of limiting magnitude at a zone 1 site. With the Moon down nothing moves. No existing verdict or model test expectation changed. Limits: legacy Darkness and Prime View exclude aerosols (Phase 19 did not replace them; still open); automatic transport recovery for air quality is deferred; column AOD overstates aerosol above high sites; the default 0.05, the haze cause rule, the tested range 0.5 and the 3 h refresh and 12 h stale constants are proposals, and there is no hazy-sky validation.

1. **In place, not a rewrite.** Keep the logic layers that work. Rebuild the presentation layer on the design system. Do not start a new project.
2. **Tokens first, then widgets, then screens.** Nothing is built on the old tokens again.
3. **Logic follows the specifications.** The zone scale and sky synthesis implementations already pass the shared vectors. Wire the app to them, do not reimplement.
4. **One widget at a time.** A widget is done when it uses only Astr tokens, has all its states, has a widget test, and its component page says so.
5. **The site is the design authority.** Figma gives layout intent. Values come from the scale. When Figma and the scale disagree, use the nearest step and flag it. **Owner confirmed 2026-10-11: follow the design system strictly for proportions and scale.** Spacing, dimensions, radii and layout proportions use the documented tokens and composition rules; font size, leading and tracking use the documented type steps together. Keep token sizes fixed and layout liquid. Adapt the structure when content does not fit; do not invent intermediate sizes or scale components to the viewport. Mini cards use the documented 144 by 165 dimensions (`f144` by `f144 + f21`), replacing 164 by 154. The owner also confirmed that all website design guidelines are binding, including font roles and documented components. Do not ask for reconfirmation of established design decisions; verify external constraints such as font embedding rights separately.
6. **Nothing ships on a guess.** Anything unverified stays marked unverified in the app's copy as well.
7. **Small commits, each verified.** `flutter analyze` and the relevant tests pass before every commit.
8. **Documentation and implementation move together — owner confirmed 2026-10-31.** Every implementation step names and updates its affected specifications, component/API pages, examples, manifests, source mirrors and app code so they agree before the step is complete. UI continues website → shared Flutter component → screen. Scientific changes keep reference ports and evidence consistent. Record the actual verification results and remaining limits; do not leave a documentation cleanup backlog or claim a proposed feature is implemented. App and website edits remain separate scoped commits within the same completed step. Launch Completion planning lives in `.planning/PROJECT.md` and `.planning/REQUIREMENTS.md`; historical GSD state is not implementation authority.
9. **Design improvements are implemented directly during verify-work — owner clarified 2026-10-31.** Each phase includes review of its affected experience; apply in-scope design suggestions immediately within that verify-work session through the website-first component pipeline, updating docs/code/mirrors together. Run the necessary change-specific tests, analysis, required website checks and visual inspection in the same session and record real results. Do not introduce separate design fix-planning rounds, execute-phase detours or re-verification/UAT cycles. This instruction overrides generic GSD routing for design fixes. Record actual remaining failures or scope/design-system conflicts rather than silently deferring actionable improvements. Data/engine phases review affected downstream UI; genuinely non-visual work records why visual changes are not applicable.

10. **React documentation is maintained alongside Flutter — owner confirmed 2026-10-31.** Each affected component/variant/state needs working React/TypeScript and Flutter implementations, live previews/playgrounds and source-backed code tabs that match the documented behaviour, design tokens and accessibility semantics. Update the React implementation and docs in the same work step, not just a static snippet; run the required website checks and inspect the result. Keep scientific TypeScript references aligned with Python/Dart where applicable and label platform differences. This prepares reusable components for a far-future React PWA; building, installing, deploying or claiming a complete PWA is outside the present milestone.

## 3. Keep, replace, rebuild, delete

| Area | Decision | Notes |
| --- | --- | --- |
| `core/engine` (AstroEngine, isolates, rise/set, coordinate maths) | Audit and adapt | Consolidate engine contracts; JPL-based replacement is a launch dependency (B6/D2), not an unspecified later change. |
| `features/astronomy` | Replace engine dependency | Preserve useful interfaces only after caller inventory and reference tests; remove distributed Swiss Ephemeris code/assets. |
| `features/data_layer` (H3, zone repository, remote zone service, Hive cache) | Harden | Distinguish confirmed implicit dark cells, missing coverage, stale data and request failures; version datasets and caches (R/B3). |
| Weather (`core/services/weather`, Open-Meteo service, cached repository, pruning, background sync) | Audit and harden | Specify freshness/coverage, correct timezone handling and invalidation; add required atmosphere inputs. |
| `features/context` (selected place and date) | Keep | Restyle `LocationSheet`. |
| `features/profile` locations repository and providers | Keep | Rebuild its screens. |
| `features/splash` init sequence | Keep | Rebuild the screen. |
| `features/catalog` (currently a hard-coded repository) | Replace data path, adapt presentation | One local/remote catalogue repository, stable IDs, search, upgrades and per-family observing support (D0–D6). |
| `core/utils/astr_zone_scale.dart`, `astr_sky_model.dart` | Keep, wire up | These are the new verdict logic. |
| `DarknessCalculator`, `QualitativeConditionService`, `prime_view_calculator` | Replace | By `hourQuality`, `bestWindow`, `skyState`, `why` from `astr_sky_model.dart`. Delete after the replacement passes. |
| `BortleMpsasConverter`, `QualityCalculator`, `StargazingLogic`, `bortle_bar.dart` | Delete | Verify no references first. |
| `AltitudeGraph` (mock), `CloudCoverGraphPainter` (unused) | Delete | Their replacements are the documented graph components. |
| `AppColors`, `AppSpacing`, `AppTypography`, `AppTheme` | Replace | By the Astr tokens (phase A). |
| Every dashboard, catalog, forecast, profile and splash widget | Rebuild | In the order in section 6. |
| `GlassPanel`, `GlassToast`, `CosmicLoader`, `RedModeOverlay` | Restyle | Red mode stays and must be tested against the new tokens. |

## Reliability prerequisite R: define before wiring new screens

Retain the A–F labels for continuity. This prerequisite specifies the data behaviour that A/C presentation work consumes; no time estimate is credible until this baseline is established. The [runtime contracts](runtime-contracts.md) define the implementation interfaces, cache ownership and acceptance scenarios; [execution readiness](execution-readiness.md) records evidence and dependencies.

- **R1 — authoritative baseline:** inventory active providers, engine interfaces, database paths and existing test failures. Reconcile the site overview and architecture documents. Record what is implemented, proposed and independently validated separately.
- **R2 — observer context (owner confirmed):** one app-wide selected location and observing date shared by Home, Forecast and object details; changes from any screen update all screens, with no per-screen overrides. Context includes real timezone, elevation, civil observing date and UTC interval. Define tonight across midnight, DST, fractional offsets and polar cases. Test rapid place/date changes and ignore obsolete async responses.
- **Owner decision — open/resume context:** start at the device's current location and current time, shared across Home, Forecast and object details; do not silently restore a manually selected place or historical/future date. Derive the observing date from the resolved location's timezone. Current-time mode advances with the clock; manual selections remain shared while the app is in use and reset on the next open/resume. A successful open at the current location counts as a visit for recent-location caching. Permission prompts, a cancelled picker or a brief system interruption must not repeatedly reset an active interaction. When fresh location is unavailable or permission is denied, do not label a previous fix as current or substitute a default place silently. Owner-approved fallback: offer manual location search and, when available, an explicitly labelled last-known location. Let the user choose; never silently substitute it for a current fix. Show its recorded age when available. On first launch without a usable fix or previous location, offer manual selection. Current time remains the default, with local dates derived once the location is resolved. Owner-approved acquisition policy: show available cached content immediately with its actual location and update time, while attempting a current fix for at most 10 seconds. Count this timeout from the acquisition attempt, excluding time spent answering the OS permission prompt. Manual location selection is always available. On timeout, offer manual search or the labelled last-known location; permission denial offers the fallback immediately. Never mix cached content from one location with another location label. Cancel or ignore late fixes after a fallback/manual choice so they cannot overwrite the shared selection.
- **R3 — data/cache contract:** for zones, weather, catalogue identity and orbits, specify key, source/schema/model version, fetch time, validity interval, freshness, stale limits, refresh, eviction, concurrent request deduplication and migration. Distinguish unknown, partial, stale, offline and confirmed absence. No network failure may become Zone 1 or an empty successful search.
- **R4 — recovery:** test cold offline launch, corrupt cache, failed persistence, partial forecast, resume after midnight and denied location permission. Background sync is opportunistic; foreground operation must recover independently.

**Owner decision — offline and weather cache:** offline mode shows Popular and cached Recents, calculates only with scientifically valid inputs, and identifies unavailable live search/weather. For each eligible location, retain weather for two days before today, today and two days after today (five local calendar days). Interpret the window relative to today's date in that location's timezone, not an arbitrary date selected for viewing. The owner revised selected-only caching: retain the selected location plus the two most recently visited distinct other locations (at most three locations total). An extra location is eligible only while less than six elapsed days have passed since its last visit. A visit means explicitly selecting/opening that location in the app, not physically travelling there; background refresh and prefetch never update last-visited time. The selected location remains eligible while selected. Other saved locations are not prefetched or periodically refreshed. The today-based anchor is the working interpretation of the requested ±2-day window. On 2026-12-28 the owner revised the window to plus or minus 10 days (D-11): weather is retained from today minus 10 to today plus 10 local days (requests of 11 past and 12 forecast days), and aerosol reaches only about today plus 4 days, with the rest defaulted and disclosed (D-19).

Show cached weather immediately and request a refresh for eligible locations on app open/resume, then every 30 minutes while foregrounded, prioritising the selected location. Deduplicate overlapping requests, stop the foreground timer when suspended, and refresh on return; background work remains opportunistic, not a promise of execution every 30 minutes while closed. On a location switch, load the new selected location’s weather and fetch missing or stale coverage. Recompute the eligible set after a location switch: the previous location may remain as one of the two recent extras. Disable refresh and remove weather payloads for locations displaced from that set or reaching six days without a visit. Check eligibility on open/resume, switches and refresh cycles; if the app is suspended when a cutoff passes, perform cleanup on its next run. Discard late cache writes for ineligible locations and superseded UI responses; saved location metadata remains intact. Never display the previous location’s weather as the new location’s data. Provider errors/rate limits use backoff and never erase the last successful cache or relabel it fresh.

Persist hourly timestamps, source, location/timezone, coverage and last successful fetch time. Roll the window at local midnight using timezone-aware calendar boundaries, including daylight-saving transitions. Merge valid refreshed hours, retain usable prior hours when responses are partial, and prune hours outside the retained window. The two past days must be fetched when supported, including first installation; never pretend previously cached forecasts are verified observations. The documented endpoint supports this date window; see [weather evidence](execution-readiness.md#weather). Actual DST-boundary coverage and free-tier request volume still require validation.

Weather storage is separate from the 40-object Recents cache. Evicting an object does not delete shared weather. Offline displays show the last update time and distinguish stale/missing weather from valid astronomical calculations; dates outside cached coverage cannot receive a fabricated weather-based verdict. Acceptance covers first-open coverage of the retained window (±2 days when decided, plus or minus 10 since 2026-12-28), immediate cached rendering, refresh/open-timer deduplication, a failed refresh, partial data, offline restart, location changes, deduplication of the selected location from recent extras, eviction on a fourth distinct visit, six-day expiry without background-refresh renewal, midnight and daylight-saving boundaries.

- **R5 — evidence and operations:** choose representative physical devices, capture current startup/query/frame/memory behaviour, define diagnostics with location redaction, and record CI/release checks. Catalogue-specific budgets are in its specification.

Acceptance: contracts and fixture cases exist, current defects are tracked, and automated failure-path tests are in place before dependent screens are accepted. A fresh-looking UI alone cannot close R.

## 4. Phase A: foundations

Goal: the app compiles on the new tokens, and nothing can be written on the old ones.

**A1. Branch and workflow.** Work on an implementation branch. Root instructions require GSD only when explicitly invoked; this plan does not implicitly invoke it.

**A2. Bring the tokens in.** Copy the six `astr_*.dart` files from `website/content/flutter/` to `lib/core/design/`. The website copy is the source. Add a test that fails if the two copies differ. Keep `astr_glass.dart` beside its relative token imports, or change the authoritative website layout first and mirror that structure. A byte-identical copy into a different directory must not break imports. Add the same match test for it.

**A3. Fonts — design settled.** Follow the website font roles: Satoshi for headings, component labels and the wordmark; Inter for body text. The app currently ships Satoshi only. Add Inter and apply the documented type steps, leading and tracking. Run the fonts script with its application flag on a fresh checkout; do not commit Satoshi font files. **Rights verified 2026-10-11:** the official Satoshi archive includes FFL 2.0, explicitly permitting app embedding; Inter is OFL 1.1. See [evidence and build obligations](execution-readiness.md#fonts). Preserve original Satoshi files without subsetting/conversion, keep them out of git, and include the required font notices.

**A4. The bridge, then the replacement.**

1. Re-point the old tokens at the new ones so every widget changes at once and the app compiles: make `AppColors`, `AppSpacing` and `AppTypography` thin deprecated aliases of the Astr tokens, using the table in the appendix.
2. Replace `AppTheme` with a `ThemeData` built from `AstrColors`, `AstrType` and `AstrRadius`. Remove the `FlexColorScheme` dependency if nothing else needs it.
3. Migrate widgets off the aliases one at a time (section 6). When the last one is off, delete the aliases.

**A5. The token guard.** Add a test (or a custom lint rule) that fails on `Color(0x`, `Colors.` other than `Colors.transparent`, numeric `fontSize`, numeric `EdgeInsets` and numeric `SizedBox` in `lib/features` and `lib/core/widgets`. Start it as an allow-list of files not yet migrated, and shrink the list as phase C goes. This is what stops regression.

**A6. Finish the component set before screens need it.** The site has pages for tile, button, toggle, text field, nav bar, cloud bar, visibility card, moon card, conditions card, sky state background, and the three graphs. The Flutter side still needs these built from `astr_glass.dart`:

- `AstrNavBar` (bottom bar with notch and round action; top bar). Port the app's existing `ScaffoldWithNavBar`, `NavBarClipper` and `NotchShinePainter` onto the tokens.
- The documented cards (`CloudBar`, visibility, moon, conditions, sky state) rebuilt on `AstrGlassCard`.
- The three graph painters on the tokens, with the NOW pulse and the label pills.

**A7. Red mode.** Keep `RedModeOverlay`. Add a widget test that renders each component under it and asserts no meaning is carried by hue alone.

**Acceptance for phase A:** `flutter analyze` is clean, all existing tests pass, the token copies match the site, the guard test runs, and the app launches with the new look through the aliases.

## 5. Phase B: logic correctness (can run alongside A and C)

Goal: the verdict the app shows is the one the specifications define.

**B1. Wire the sky model.** Build one provider that produces, for the selected place and date, the list of hourly inputs (dark or not, cloud, artificial ratio, moon brightness) and the outputs `bestWindow`, `nightState`, `instantState` and `why`. The hero uses the night state and the window, the chip uses the instant state, and the cause line uses `why`. The test vectors in `test/fixtures/` already pin the behaviour. Do not reimplement the maths.

**B2. Moon inputs.** For each hour compute the moon altitude, azimuth and illuminated fraction from the engine and feed them to the moonlight model. Extinction uses surface pressure and, when available, aerosol optical depth. Aerosol data is wired in as of Phase 13: the hourly AOD at 550 nm from Open-Meteo Air Quality (CAMS) drives the extinction, and where it is missing the documented default 0.05 is used and the verdict says it is partial. The default is a proposal, a clean-air reference and not a typical value.

**B3. Zone data — launch dataset (owner decision 2026-12-11).** The live zone release is zr-20261210-legacy-1. It classifies the ratio r on the zone ladder. It carries a versioned manifest with coverage and hash, and it keeps a rollback release. It publishes its measured accuracy and limits. The owner accepted it for launch on 2026-12-11. Relabelling data does not establish physical accuracy, so accuracy is always reported separately from formula consistency. See the [zone specification](astr_zone_scale.md).

**B4. One zone vocabulary.** Delete the three label sets. Show the zone number, the sky brightness and, where room allows, the limiting magnitude.

**B5. Delete the old logic** once B1 passes: `DarknessCalculator`, `QualitativeConditionService`, `prime_view_calculator` and the unused helpers.

**B6. Astronomy replacement.** Deliver D2 from the catalogue specification before release: inventory all `sweph` callers, select JPL data and the implementation, establish supported date ranges and per-family accuracy/validity limits, and test against independent reference fixtures. This is shared infrastructure for home, forecast and catalogue.

**B7. Twilight sky-colour prediction — deferred, not a launch gate.** Preserve [the feature requirements](twilight-and-iss.md) and [model investigation](twilight-model-research.md) for a future release. No twilight implementation or model research is required to finish A–F now.

**Acceptance for phase B:** shared Python/Dart/TypeScript vectors pass; real observer-context integration passes; the live zone release is published with its measured accuracy and limits, the 25 reference places are rechecked, integrity, coverage and rollback evidence is recorded, and accuracy is reported separately from formula consistency (owner decision 2026-12-11); the reference-tested replacement serves the required launch capabilities. Five manual places alone cannot establish correctness.

## 6. Phase C: screens, one at a time

For every screen, in this order: confirm the components it needs exist, build the screen from them, write widget tests for each state (loading, data, stale, offline, error, empty), check under the red overlay, then mark its widgets migrated and update the component pages.

| Order | Screen | Components | Notes |
| --- | --- | --- | --- |
| C1 | Navigation shell | `AstrNavBar` bottom and top | Four working tabs and an active centre action that opens Sky Map above the shell and returns to the same tab. [Navigation component](../website/content/components/nav-bar.mdx) |
| C2 | Home | Sky state background, hero label with zone, conditions card, visibility card, moon card, Events of today (replaced the highlights feed in Phase 19 plan 16), hourly list, weather summary | The hero shows the best window state, the chip shows now, the cause line is always present. |
| C3 | Atmospherics sheet | Conditions graph, cloud graph, tiles, hourly list | Prime view band near the top. Show the best window, not the old three-to-five-hour average. Twilight prediction is future scope. Accepted by test and simulator in plan 19-24 (states, the plus 6 aerosol limit, 320 wide and 200 percent text); the plus 10 night is held whole (plan 19-36, F1 closed) and the Retry beside the air-quality note is offered only where a new request can fill the hours (plan 19-38, F2 closed), both seen on the simulator in plan 19-41; open: the DARKNESS readout and the Prime View still use the legacy `DarknessCalculator` and `PrimeViewCalculator` (Phase 19 did not replace them). |
| C4 | Objects (catalogue) and object detail sheet | Object list item, object visibility graph (both variants), time cells, stats | Depends on D1 contracts and D2–D5 capabilities. Include global search, aliases, partial/offline results, pack states and real observing windows; a hard-coded list is not acceptance. State acceptance by test and simulator is plan 19-25; the one status and the spinner now scroll instead of overflowing at 320 wide and 200 percent text (`_inView` in `catalog_screen.dart`, plan 19-39); open: the "Loading objects" body overflows by 114 px in the first frames at 320 wide, 200 percent text and height 700 (finding 3.27). |
| C5 | Forecast | Forecast day rows | Each day gets the night state and cause, not just cloud. Done in Phase 19 plan 19-19: the rows read the night-keyed state Home reads, and the legacy star rating, `ForecastLogic` and the qualitative condition service were removed. Upcoming events (plan 19-23) follow the day rows, built as the shared event list with the date column; the narrow-width and Red Mode acceptance of the whole screen is plan 19-26. |
| C6 | Settings, locations, add location, location sheet | Text field, toggle, button, list rows | Search uses the text field's search type. State acceptance is plan 19-27. Closed on 2026-12-29: Add location says "No results found" or "Couldn't search right now" (plan 19-37) and a failed read of the saved places says "Locations unavailable" (plan 19-39). |
| C7 | Splash and terms of service | Loader, button | Keep the init sequence. State acceptance is plan 19-28. Closed on 2026-12-29 (plan 19-37): a failed write of the Terms answer shows the toast "Couldn’t save your answer. Try again."; Splash keeps naming only the running step and its checklist row is corrected to n/a (owner row GAP2-3.8B). |

**Open findings on the migrated screens at the end of Phase 19 (nothing here was decided by the owner beyond the GAP2 rows):** at 320 wide and 200 percent text the conditions card's compact Explore button label is clipped and "Cloud Cover" wraps (finding 3.26, plan 19-40); the "Loading objects" body overflows at 320 wide, 200 percent text and height 700 (3.27, plan 19-39); the air-quality hours between about today plus 4 and the end of the requested days keep a Retry on the assumption that a later model run can fill them (3.28, plan 19-38); Red Mode makes the dimmer controls (the filled `AstrGlassButton` and the outline button) hard to read; the ISS pass list and its disclosure row are built but no screen draws them; Moon phase, equinox and solstice rows carry a map button (plan 19-18), which the owner may not want; and the day-offset words on Upcoming events rows repeat the date column. The list with sources is in the Phase 19 record of [the session handoff](session-handoff.md#phase-19-acceptance-record-2026-12-29).

**Components with no page yet** (write the page and the Flutter before the screen needs them, on the website first, one at a time): hourly forecast list, weather summary card, object list item, forecast day row, list row, bottom sheet, toast, the loader, the atmospherics sheet layout and the location sheet. Each follows the eight-step "Adding or changing a component" list in `website/AGENTS.md`.

**Acceptance for each screen:** zero hex, `Colors.*`, numeric size or numeric font in its files; every state has a test; a screenshot at one phone width and one narrow width is reviewed; no regressions in the other tests.

### Object visibility and the event calendar

- **Phase 18, Objects.** Add a text visibility label to the object row using the same observer-specific guidance as object detail. Use the selected place and observing night. Show the next or current observing window in local time where supported. Account for the target's brightness and the observer's sky conditions so a planet above the horizon does not imply naked-eye visibility. Give missing photometry, unavailable positions and missing weather explicit states. Compute labels progressively for visible rows and reuse results for the same scientific inputs.
- **Phase 19, Home (done in plan 19-16: Home shows Events of today and the highlights stack is deleted).** Replace Tonight's highlights with **Events of today**. Use the selected observing night so an event after midnight can still belong to that night's list. Show the event name, local event time, and visibility or the best local viewing window when supported. Keep the event's occurrence time and its viewing window as separate facts. Use Astr's shared event rows and pills.
- **Phase 19, Forecast (built in plan 19-23; plan 19-26 accepts it).** Add **Upcoming events** for the seven observing nights following Home's selected night. Group events by observing date and use the same rows, visibility guidance and state handling as Home. Use civil date arithmetic in the observer's zone. A valid empty period, a missing event catalogue and weather beyond forecast coverage each need their own state. When conditions cannot be forecast, show the astronomical window with weather marked unavailable.

Home and Forecast need one event source with documented provenance, supported event types and date coverage. Use Astr's own qualified calculations or a source with redistribution terms. Evaluate overlapping visibility for events with multiple targets. Qualify the first event types against independent reference times, and test event ownership across midnight and DST, location and date changes, no-night cases and incomplete weather coverage. Asteria's public calendar and client code informed the feature structure. Astr uses its own observing model and component system.

## 7. Phase D: extensive catalogue and observing support (launch requirement)

Implementation contract: [Extensive catalogue specification](catalogue-spec.md). The former combined corpus/star-map phase is replaced by:

Evidence: [D0 source and capacity investigation](catalogue-d0-report.md), including real source samples, local prototypes of three lookup paths (local index, static blocks, live lookups) and the site page [Catalogue lookup](../website/content/catalogue-paths.mdx). D0 is still open: laptop measurements do not establish source clearance, reconciled deep coverage or phone and object-storage performance.

**Hosting decision (2026-10-10):** no catalogue server and no operating cost. Packs and static index files share the R2 allowance the zone data already uses (716 MB of 10 GB, bucket contents unchecked); Gaia is reached by live lookup (VizieR, ESA archive as backup) and is not hosted; comets, asteroids and satellites are looked up live from the device. Multiple Cloudflare accounts are not part of the design. The earlier $77–117/month scenarios are withdrawn. Remaining costs are the store fees; R2 overage is billed to the card on file and is not capped, so usage alerts and a local fall-back are required.

Contract follow-up: explicit namespace routing and family refinement replace number-length guessing; completeness is scoped independently of connectivity. Range corruption must never become absence. Offline Python/Dart routing, state and corruption tests run with `npm run check:catalogue` from `website/`; the website build only checks displayed source, not those tests. Production domain/range-cache validation and zero-spend enforcement remain open gates (R2 alerts are not a cap).

| Stage | Deliverable |
| --- | --- |
| D0 | Exact source/coverage and rights matrix; three-path lookup prototype; measured size. Narrowed by Phase 12, not complete: the owner-gated remainder (provider requests unsent, physical-device runs not measured, Cloudflare bucket gate partial with O3 and O4 deferred) is recorded as open in the matrix in the D0 report |
| D1 | Stable identities, aliases, local/remote repository and migration contracts. Phase 12 delivered the contracts, fixtures and migration boundary; the repository over local, static and live paths is still to build (Phases 15 and 18) |
| D2 | Shared astronomy replacement and per-family reference validation (also B6) |
| D3 | Restartable build pipeline (local or GitHub Actions), block and index files, names and aliases, coverage manifest, atomic publication by release pointer |
| D4 | Bundled core, optional packs, offline retention and recoverable upgrades |
| D5 | Object search/detail and naked-eye observing guidance on Astr components |
| D6 | Coverage, recovery, performance and release qualification |

D0/D1 must precede final C4 implementation. D2 and D3 may proceed after contracts stabilise. Build one complete search-to-observing flow, then expand through the required corpus; the first slice is not the launch scope. Website pages for catalogue behaviour and states precede UI implementation.

The owner example `C/2025 R3` was verified against JPL as `C/2025 R3 (PANSTARRS)`, SPK ID `1004093`, and passes local designation-resolution checks. Production search and observing calculations still require implementation and validation. Source selection must include deep stellar and deep-sky coverage; a popular-object seed or OpenNGC alone does not satisfy the scope.

The implemented Sky Map uses a viewport catalogue while the full Objects catalogue continues through the stages above. Preserve the map's own object search, ten recent targets, and cached Gaia zoom layers during catalogue integration. [Sky Map implementation](catalogue-spec.md#13-interactive-sky-map)

## 8. Phase E: release qualification (tests also run in every stage)

- Inventory the existing test files and actual cases; record the baseline. Preserve valid behaviour tests and replace obsolete expectations deliberately, rather than equating file count with coverage.
- Add a widget test per component and per screen state, and a golden test per component variant that matters.
- Keep the shared vector tests (zone scale, sky synthesis) in CI for all three languages.
- Add the token guard and the token-copy match test (A2, A5).
- Add a red-mode test (A7).
- An integration test for the first-launch flow: splash, terms, home, switching place and date (the two known provider staleness bugs from the old roadmap must be covered).

Additional release gates: source/pack contract tests, independent ephemeris fixtures, location/date races, unknown-zone handling, partial/stale forecasts, dataset/API/cache upgrades, full catalogue coverage reconciliation, interrupted downloads, restore/rollback, and measured search/startup/frame/memory/cost results. Exercise real Android/iOS devices with large text, screen readers, reduced motion and red mode. A widget render alone does not prove that meaning survives the overlay.

Include Sky Map in physical Android and iOS qualification. Exercise the lift-to-align prompt, a continuous 360-degree turn, pinch zoom while aligned, manual operation without sensor data, and search tracking across pause/resume. Measure rendering and tile-loading behaviour on the devices used for release qualification.

## 9. Phase F: store submission

- Licences: confirm and record every dependency and asset in `NOTICE`. Include the [Sky Map asset credits and licences](../assets/sky_map/README.md) in the bundled-asset review. Open items: the VIIRS nighttime lights licence for the 2024 composite (marked unverified on the site), font packaging and licence notices (A3; embedding rights verified), the catalogue licences (phase D).
- Privacy: intended policy is no account and no tracking. Remove Clarity initialisation and its dependency to implement that intent before making the claim. Document actual third-party requests, including Sky Map's Gaia tile queries and Wikipedia trivia, plus diagnostics and permissions, when writing store disclosures.
- Monetisation: none in the app. No tips, purchases or donation links in the app or on the store listings. Any support is handled outside the app (Reddit, Ko-fi) and is not referenced in the app or public documentation.
- Store assets: icons, screenshots from the finished screens (dark only), descriptions, age rating.
- Terms of service screen content reviewed.
- Release builds on both platforms from a clean checkout, with background sync tested on a real device. Verify `sweph` is absent from release dependencies, bundled assets and native binaries, in accordance with `NOTICE`. Rehearse data rollback and recovery before submission.

Catalogue discussion update: exact designation, name/alias and exploratory prefix/typo searches are all required across the declared online corpus. The owner requires fetching, calculations, caching and automatic cache removal. The previous local-only fuzzy-search restriction is superseded; provider/index feasibility remains open. The catalogue keeps search and Popular, with a Recents tab capped at 40 distinct opened objects. Reopening moves an object to the top; opening the 41st evicts the oldest and deletes its temporary fetched/calculated cache. Bundled data and installed packs survive; saved references do not implicitly pin temporary payloads. Freshness and technical byte/time limits remain separate from this retention rule. See the catalogue specification, sections 5 and 7. Website/prototype descriptions of local-only fuzzy matching must be reconciled when that retrieval design is selected.

Owner decision: launch observing assessments are naked-eye only. Binocular/telescope modes and equipment controls are deferred; extensive catalogue search is unchanged.

Search feasibility follow-up: [provider capabilities and index experiment](catalogue-search-feasibility.md). Quaero returned PANSTARRS candidates for name, prefix and typo probes. The owner accepted separate names/alias search metadata in principle, without changing the 40-object detail-cache policy. Fixed-sky/global numeric typo coverage, source rights, index implementation and static-index read budgets remain open. Delivery is agreed as bundled metadata plus providers and bounded on-demand portions; numeric suggestions require explicit selection. No new provider is selected yet.

## 10. Remaining evidence and decisions

The website guidelines settle typography, navigation styling, component choice, proportions and scale. Apply them without asking the owner to choose again. Preserve the four tabs and the active Sky Map action in the documented navigation component and website-first process (C1).

1. Font embedding rights are verified; implement and check the packaging obligations in [execution readiness](execution-readiness.md).
2. Complete D0 source rights, coverage, phone performance and storage/read measurements. Establish catalogue core and pack budgets from that evidence (the storage ceiling is proposed at 5 GB of the shared 10 GB R2 allowance). Extensive catalogue discovery, no operating cost, and strictly non-commercial distribution are already decided.

**Settled 2026-12-11:** the owner accepted zr-20261210-legacy-1 as the launch zone dataset; see B3 and phase B acceptance. This replaces the 2026-10-11 rule that a validated rebuild must come first. **Settled 2026-10-11:** follow all design guidelines in `website/`, including Satoshi headings and component labels, Inter body text, documented navigation styling and mini cards at 144 by 165 (on 2026-12-29 the owner made 165 the least height of a card: the cards grow with their words, and the VISIBILITY card stacks above the MOON card when two cards at least 144 wide do not fit; row GAP2-3.4). These decisions do not need another owner confirmation.

## 11. Execution order

**Status after Phase 19 (2026-12-29).** Phase 19 and its gap plans 19-36 to 19-41 are executed and await the verifier. The phases ahead are Phase 20 (physical Android and iOS qualification: device runs, a measured frame budget for event scans, narrow-device and large-text checks, the weather payload size, the open findings above) and Phase 21 (store submission). The owner's open gates (meteor source, D-18, Tier B, the Sky Map line) are listed in the session handoff (F1 was closed by plan 19-36); whether any of them must close before Phase 20 is the owner's decision. The steps below are the original sequence and are history.

**Current owner-authorised priority:** A3–A6, C1 and part of C2 have been implemented (see the handoff). Continue B6/D2's engine boundary and JPL replacement before expanding astronomy-dependent graphs. Preserve completed work. Do not treat the historical starting sequence below as an instruction to redo foundations or extend Swiss Ephemeris.

1. Start R1 baseline and R2–R3 contracts; execute the bounded D0 evidence tasks in [execution readiness](execution-readiness.md). Freeze catalogue-specific choices only when their evidence gates pass. Reconcile authoritative docs. Start GSD only if explicitly requested.
2. A2: copy the tokens and add the match test.
3. A4 step 1 and 2: the aliases and the new theme. Run the app and the tests.
4. A5: the token guard with the allow-list.
5. A6: `AstrNavBar` and the card components.
6. C1: the navigation shell on the new nav bar.
7. B1: wire the sky model behind the home screen's hero and chip (it can be developed against the existing home screen).
8. C2: one complete home flow using R/B contracts, then component-by-component completion. Progress D1–D4 before final C4; do not postpone catalogue architecture until all screens are built.
9. At each step: `flutter analyze`, the tests, a screenshot, a commit. Update the component page for each migrated widget.

## Appendix A: old token to new token

Use this for the bridge in A4 and for reading old code. Do not add new code against the old names.

| Old | New | Notes |
| --- | --- | --- |
| `AppColors.surface`, `oledBlack` | `AstrColors.spaceGrey[950]` | Pure black ground. |
| `AppColors.surfaceOverlay`, `surfaceGlass` | the card material: `AstrGlassCard` | A sheen over the ink at `Mag.m1`, not a flat fill. |
| `AppColors.accent`, `accentSecondary` | `AstrColors.deepSpace[200]` | One accent. |
| `AppColors.borderPrimary`, `borderSubtle`, `borderSurface` | space grey fifty at `Mag.m5` | One hairline. |
| `AppColors.textPrimary` | `AstrColors.spaceGrey[50]` | |
| `AppColors.textSecondary`, `textMuted` | `AstrColors.spaceGrey[300]` | |
| `AppColors.textSubdued` | `AstrColors.spaceGrey[400]` | |
| `AppColors.zonePillFill`, `zonePillText` | deep space two hundred at `Mag.m4`, deep space fifty | |
| `AppColors.ratingBarActive`, `cloudTrack`, `ratingBarInactive` | deep space two hundred, space grey five hundred at `Mag.m4` | |
| `AppColors.glowShadow` | the button glow in `AstrGlassButton` | Glow only on buttons, tiles and toggles. |
| `AppSpacing.kCardRadius` (16), `kInnerRadius` (12) | `AstrRadius.f21`, `AstrRadius.f13` | |
| `AppSpacing.kMiniCardWidth`, `kMiniCardHeight` (164, 154) | `AstrSpace.f144`, `AstrSpace.f144 + AstrSpace.f21` | |
| `AppSpacing.kConditionsCardWidth`, `Height` (345, 242) | a width up to 377, height from content | Flow layout. |
| `AppSpacing.kCardPadding` (16) | `AstrSpace.f13` | |
| `AppSpacing.kCloudTrackHeight`, `kRatingBarHeight` (8, 5) | `AstrSpace.f8`, `AstrSpace.f5` | |
| `AppSpacing.kSunMoonCellHeight` (64) | `AstrSize.control` (55) | |
| `AppSpacing.kPillHeight`, `kExploreButtonHeight` (28, 27) | `AstrSize.controlCompact` (34) | Compact button. |
| `AppSpacing.xs` to `xxxl` (4 to 64) | `f3` or `f5`, `f8`, `f13`, `f21` or `f34`, `f55` | See the cheat sheet in AGENTS.md. |
| `AppTypography.display` (72) | `AstrType.s6` (68) | |
| `AppTypography.title` (28) | `AstrType.s2` (26) or `s3` (33), by role | |
| `AppTypography.heading`, `body` (16) | `AstrType.s0` | |
| `AppTypography.labelMd` (12) | `AstrType.sNeg1` (13) | |
| `AppTypography.labelSm`, `micro`, `nav` (10, 8, 8) | `AstrType.sNeg2` (10) | |
| `GraphTheme.moonColor`, moon fill and stroke | deep space three hundred at `Mag.m4`, deep space two hundred | |
| `GraphTheme.objectCurveColor` | the chosen tone (`AstrTone`) | |
| `GraphTheme.nowIndicatorColor` | sodium airglow four hundred | |
| `GraphTheme.primeViewColor` | aurora green four hundred | |
| moon rise purple | aurora pink four hundred | |

## Appendix B: old widget to new component

| Old widget | New | Status |
| --- | --- | --- |
| `CloudBar` | cloud bar (page exists) | documented, app not migrated |
| `VisibilityMiniCard` | visibility card | documented, layout already updated in the app, tokens not migrated |
| `MoonMiniCard` | moon card | documented, quarter artwork fixed, tokens not migrated |
| `ConditionsCard` | conditions card, with the small filled button for Explore | documented |
| `SkyStateBackground` | sky state background | documented |
| `ConditionsGraph` | conditions graph | documented |
| `VisibilityGraphWidget`, `VisibilityGraphPainter` | object visibility graph, visibility variant | documented |
| `AltitudeGraph` | object visibility graph, altitude variant | the app's version is a mock: rebuild it on real data |
| `CloudCoverGraphPainter` | cloud cover graph | rebuild on the conditions graph |
| `ScaffoldWithNavBar`, `NavBarClipper`, `NotchShinePainter`, `_NavBarItem` | nav bar | documented, app not migrated |
| `GlassPanel`, `GlassToast` | card material, toast (page to write) | |
| `BortleBar`, `DarknessCalculator` callers | delete | old verdict |
| `MoonPhaseCard`, `DataCard`, `TimeCard`, `SummaryText`, `SkyPortal`, `NebulaBackground`, `DashboardHeader`, `DashboardGrid` | check usage, then rebuild or delete | not documented yet |
| `HeroConditionLabel` | hero label (page to write) | |
| `HourlyForecastList`, `WeatherSummaryCard` | pages to write first | |
| `HighlightsFeed` | migrated to `AstrHighlights` (website: Highlights feed); tonight's brightest objects. Removed in Phase 19 plan 16: Home shows Events of today, and `AstrHighlights` is retained, unused by a screen | 2026-10-12, removed 2026-12-28 |
| `AtmosphericsSheet`, `CelestialDetailSheet` | sheet layouts (pages to write first) | |
| `ObjectListItem` | page to write first | |
| `LocationSheet`, locations and add-location screens, ToS and splash screens | rebuild from text field, button, toggle | |

## Appendix C: commands

Website (from `website/`): `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run build:turbo`, `npm run check`, `npm run check -- --http prod`.

Flutter (from the repository root): `flutter analyze`, `flutter test`, and `dart run build_runner build` after changing a provider, model or adapter.

Specifications: the Python tests in `scripts/` and the Dart tests under `test/core/utils/` must pass before the site's checks after any change to a specification or reference implementation.
