# Roadmap: Astr — Launch Completion

**Milestone:** v1.1 (planning identifier; package version unchanged)
**Status:** Phase 10 is complete. Phase 11 is in progress.
**Scope:** Remaining work from the current implementation baseline. Twilight appearance prediction, camera-based AR overlays and equipment modes remain deferred. No implementation, source adoption/publication, deployment or store submission is authorised by roadmap drafting.

## Baseline and ordering

Keep the completed 14-plan Astr UI migration, empty token-guard allow-list, active JPL backend and existing observer/envelope work. Phases 1–9 remain historical numbers, with files preserved in milestones/. This roadmap starts at 10 and maps remaining work to docs/next-steps.md R/B/C/D/E/F dependencies; it does not reset their accepted product/design decisions.

The owner approved bringing Sky Map into the current app on 2026-12-08, and MAP-01 is part of the implemented baseline. Preserve the existing route, four-tab shell, sensor pointing and object interactions in subsequent phases. Phase 20 covers device qualification of the map, including continuous motion and zoom. Phase 21 covers packaged asset attribution and actual third-party Gaia and Wikipedia requests. Catalogue milestones retain their existing coverage and order. [Sky Map implementation](../docs/catalogue-spec.md#13-interactive-sky-map)

Numbering is a planning sequence, not a ban on independent work. Bounded D0 source/capacity investigation may begin during Phase 10 and Phase 12 can run alongside Phase 11; no affected production source is adopted before Phase 12 clearance. B/C and D work can proceed as their documented dependencies clear. Engine boundaries precede dependent calculations, D0/D1 precede catalogue publication/final C4, supported family and pack contracts precede final catalogue acceptance, and E precedes F. Existing graphs/screens are qualified rather than rebuilt.

## Mandatory completion gate for every step and phase

DOC-01 and DOC-02 are owned by Phase 10 to establish the workflow and then apply to EVERY phase below. Every task must name affected specification/API/component pages, app/reference code, source mirrors, tests and handoff evidence. Update docs alongside actual implementation; for UI follow website page → shared Flutter → byte-identical app mirror → screen. Refresh manifests/excerpts with the sync tool, keep scientific ports consistent, run the applicable Flutter and full website checks and review screenshots for visual changes. Distinguish physical accuracy from formula parity. No unrun check is reported passed. App and website commits remain separate within the same completed step; never stage .planning or root CLAUDE.md. No terminal documentation cleanup phase can excuse inconsistent earlier steps.

## React documentation and future PWA boundary

Owner addition, 2026-10-31: affected UI documentation must contain working React/TypeScript implementations as well as Flutter code. Each changed component/variant/state is represented in the site's live playground and source-backed React/Flutter code tabs, using the same documented tokens, interaction/accessibility semantics and availability copy. Update the React component and docs alongside the Flutter implementation, then run TypeScript, lint, both builds, consistency/HTTP and visual checks as applicable. Scientific TypeScript examples must stay aligned with the Python/Dart references where they expose the same calculation. Browser/platform differences are explicit, not hidden behind nonfunctional examples.

These components are reusable groundwork for a far-future React PWA. This milestone does not build the PWA application, service worker, installability, browser-permission infrastructure or hosting. Every phase applies this requirement to affected surfaces/examples; non-UI work documents the applicability rather than adding arbitrary React UI.

## Direct design fixes during every phase's verify-work

Owner clarification, 2026-10-31: implement in-scope design improvements directly during `$gsd-verify-work <phase>`, updating documentation and code in that same session. Do not create a separate design fix-planning round, execute-phase detour or follow-up re-verification/UAT cycle. This instruction overrides generic GSD fix-routing guidance for these design improvements.

1. Review the affected experience against website/AGENTS.md and its component contracts, including hierarchy, typography, spacing, layout, interaction states, copy, accessibility and Red Mode where relevant.
2. Record suggested improvements and apply the in-scope design fixes immediately within verify-work. Follow website page → shared Flutter component → byte-identical app mirror → screen; keep affected documentation, examples and source excerpts aligned.
3. Perform the applicable change-specific tests, analysis, required website checks and visual inspection in the same session, and record actual results. These implementation checks do not start another verify-work pass. Do not repeat unchanged checks or regenerate phase plans just to reconfirm the same design feedback.
4. Record what was fixed and any real remaining failure or limitation in the phase UAT/summary. Do not silently move actionable design feedback to a later polish backlog. Surface only actual blockers, conflicts with settled design rules or unrelated scope decisions to the owner.
5. Data/engine phases review affected downstream displays and wording; genuinely non-visual changes record why visual changes are not applicable rather than inventing cosmetic work.

No separate re-verification loop is required. Existing scientific accuracy, regression and release-qualification obligations remain; do not claim that unrun checks passed. App and website commits remain separate scoped commits within the same completed step.

## Phases

| Phase | Deliverable | Owning requirements | Status |
| --- | --- | --- | --- |
| 10 | Current baseline and runtime consistency | DOC-01, DOC-02, DOC-03, RUN-01, RUN-02 | Complete (2026-12-02) |
| 11 | Astronomy contract completion | AST-01, AST-02 | Complete    |
| 12 | Catalogue source feasibility and repository contracts | CAT-01, CAT-02 | Complete    |
| 13 | Air quality in sky state and Atmospherics | AIR-01, AIR-02, AIR-03, AIR-04, AIR-05 | Complete    |
| 14 | Rebuilt and validated zone release | ZREL-01, ZREL-02, ZREL-03, ZREL-04 | In Progress |
| 14.1 | Natural sky and aurora chance | NSKY-01–04, AUR-01–03 | Complete (2026-12-14) |
| 15 | Catalogue artifacts and owned caches | CAT-05, CAT-06 | Complete    |
| 16 | Per-family observing support | CAT-07 | Complete    |
| 17 | ISS tracking in Objects | ISS-01, ISS-02, ISS-03, ISS-04 | In Progress |
| 18 | Extensive catalogue discovery and observing details | CAT-03, CAT-04, CAT-08 | Complete    |
| 19 | Forecast and migrated-screen acceptance | UX-01, UX-02, UX-03 | Complete    |
| 20 | Physical-device release qualification | QUAL-01, QUAL-02, QUAL-03 | Not started |
| 21 | Privacy, release packaging and store submission | SHIP-01, SHIP-02, SHIP-03, SHIP-04 | Not started |

## Phase details

### Phase 10: Current baseline and runtime consistency

**Goal:** Finish the documentation reconciliation and remaining observer/data-state integration without replaying completed UI work.
**Existing-plan mapping:** R integration; A/C documentation acceptance
**Depends on:** None — current implementation baseline
**Requirements:** DOC-01, DOC-02, DOC-03, RUN-01, RUN-02
**Plans:** All 12 completed. The owner confirmed simulator acceptance on 2026-12-02. See [UAT](phases/10-current-baseline-and-runtime-consistency/10-UAT.md#2026-12-02-simulator-acceptance).

Plans:
**Wave 1**
- [x] 10-01-PLAN.md — Current-input Home cloud tracer and current-baseline/account inventory

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 10-02-PLAN.md — Typed location acquisition and truthful manual/last-known fallback
- [x] 10-03-PLAN.md — Shared dialog and toast parity, dismissal and focus behavior

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 10-04-PLAN.md — Five-minute genuine return and explicit interruption guards
- [x] 10-06-PLAN.md — Shared token-blue ring, startup star and branded composition

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 10-05-PLAN.md — Durable GPS Ignore and foreground reminder integration

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 10-07-PLAN.md — Real bootstrap/readiness, startup routing and loader removal

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 10-08-PLAN.md — Envelope/eligibility-preserving Home guidance and local recovery

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 10-09-PLAN.md — Current-input state adoption across Home cards/sheets/graphs/highlights

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 10-10-PLAN.md — Forecast availability and current-observer adapter integration

**Wave 9** *(blocked on Wave 8 completion)*
- [x] 10-11-PLAN.md — Object detail envelopes and current-observer event/graph presentation

**Wave 10** *(blocked on Wave 9 completion)*
- [x] 10-12-PLAN.md — Remaining baseline documentation reconciliation and final evidence

**Success criteria:**

1. People switching location/date or returning from permission prompts see results for the correct shared observer; late replies cannot overwrite the current selection.
2. Home, Forecast and object adapters distinguish missing, partial, stale, offline and corrupt data without fabricated defaults.
3. The 14-plan design-system migration and pre-existing website changes are reconciled; active docs, component examples and source manifest agree with existing code, with no legacy UI restored.
4. Each task names its affected docs/code/mirrors and records required checks; no implementation step closes with outstanding documentation or falsely reported verification.

**Documentation scope:** docs/runtime-contracts.md, docs/session-handoff.md, docs/next-steps.md; website component/science pages, source manifest and excerpts.
**Code scope:** Observer/context providers, existing repository adapters and current website React/TypeScript and Flutter component contracts; preserve working-tree edits. Inventory developer-account access and any account-specific store testing prerequisites early so they are not discovered only at submission.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 11: Astronomy contract completion

**Goal:** Qualify and finish the active JPL interface rather than replace the backend again.
**Existing-plan mapping:** B6 / D2 remaining interface and scientific gates
**Depends on:** Phase 10
**Requirements:** AST-01, AST-02
**Plans:** 14/14 plans complete in 13 waves. Independent plan review passed.

**Wave 1**
- [x] 11-01-PLAN.md
- [x] 11-02-PLAN.md

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 11-03-PLAN.md

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 11-08-PLAN.md

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 11-14-PLAN.md

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 11-04-PLAN.md

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 11-09-PLAN.md

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 11-10-PLAN.md

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 11-11-PLAN.md

**Wave 9** *(blocked on Wave 8 completion)*
- [x] 11-05-PLAN.md

**Wave 10** *(blocked on Wave 9 completion)*
- [x] 11-12-PLAN.md

**Wave 11** *(blocked on Wave 10 completion)*
- [x] 11-06-PLAN.md

**Wave 12** *(blocked on Wave 11 completion)*
- [x] 11-07-PLAN.md

**Wave 13** *(blocked on Wave 12 completion)*
- [x] 11-13-PLAN.md

**Success criteria:**

1. Public callers distinguish rise/set events, confirmed event absence, unsupported dates and calculation failure, including polar cases.
2. Time scales, reference frames, observer height/datum handling and approved planetary barycentre semantics are explicit through the engine boundary and its callers.
3. Pinned independent reference comparisons establish supported planetary positions/events and validity limits; Swiss code/assets remain absent.
4. API/science pages, source excerpts, model assumptions and caller behaviour agree; physical-device timing remains explicitly reserved for Phase 20.

**Documentation scope:** docs/astronomy-replacement.md, docs/runtime-contracts.md, NOTICE as needed, website planets/science excerpts.
**Code scope:** IObservingEphemeris, JPL adapters and affected astronomy/graph callers; independent fixtures.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 12: Catalogue source feasibility and repository contracts

**Goal:** Close source/coverage/cost gates and define one stable catalogue repository before production adoption.
**Existing-plan mapping:** D0 / D1; prerequisite to final C4
**Depends on:** Phase 10; bounded D0 investigation may proceed alongside Phase 11
**Requirements:** CAT-01, CAT-02
**Plans:** 15/15 plans complete in 8 waves (planned 2026-12-06; owner checkpoints in 12-05 and 12-11 may be deferred and leave gates open)

Plans:
**Wave 1**
- [x] 12-01-PLAN.md — Rights register and family x mode coverage matrix with checker (CAT-01)
- [x] 12-02-PLAN.md — ObjectId, namespaced aliases, limits and shared identity vectors (CAT-02)
- [x] 12-03-PLAN.md — Prototype core from cleared OpenNGC plus bright stars, reconciled counts (CAT-01)

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 12-04-PLAN.md — Sealed lookup contract and ICatalogLookup (CAT-02)
- [x] 12-05-PLAN.md — Genesis ID ledger and owner decision on scope model (CAT-02, one-way)
- [x] 12-06-PLAN.md — Capacity validator, budget model and on-device probe (CAT-01)

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 12-07-PLAN.md — Capabilities and provenance records (CAT-02)
- [x] 12-09-PLAN.md — Owner runbook and bucket-gate record (CAT-01)

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 12-08-PLAN.md — Redirects, identity record and device-scope minting (CAT-02)
- [x] 12-10-PLAN.md — Legacy ID table, seed adapter and lookup provider (CAT-02)
- [x] 12-11-PLAN.md — Owner gates: devices, Cloudflare steps, request status (CAT-01, owner-run)

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 12-12-PLAN.md — Route-ID boundary and saved-reference migration (CAT-02)

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 12-13-PLAN.md — Specification, runtime contract and D0 report alignment (CAT-01, CAT-02)

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 12-14-PLAN.md — Catalogue lookup page, mirrors and website chain (CAT-01, CAT-02)

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 12-15-PLAN.md — Phase evidence run and handoff (CAT-01, CAT-02)

**Success criteria:**

1. Every declared object family and exact/name/alias/prefix/typo search mode has a named coverage and rights status; unresolved permissions remain explicit gates.
2. Named-phone, storage, download and read measurements justify core/index/pack budgets and an enforceable zero-operating-cost delivery design; alerts are not treated as a cap.
3. One catalogue contract represents stable identities, namespaces, aliases, source provenance, ambiguity and supported capabilities; legacy-reference migration preserves user metadata.
4. Cleared fixture examples and repository/provider contract documentation agree, while prototypes and candidates remain labelled as such.

**Documentation scope:** docs/catalogue-spec.md, docs/catalogue-d0-report.md, docs/catalogue-search-feasibility.md and measurements; website catalogue-paths/pages.
**Code scope:** Catalogue domain/repository interfaces, identity resolution and migration boundaries; cleared source/capacity probes.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 13: Air quality in sky state and Atmospherics

**Goal:** Add validated aerosol-aware sky state and independent AQI presentation for the selected observer.
**Existing-plan mapping:** B2 and R data integration; C2/C3 component extension
**Depends on:** Phases 10 and 11; no dependency on catalogue publication
**Requirements:** AIR-01, AIR-02, AIR-03, AIR-04, AIR-05
**Plans:** 11/11 plans complete

Plans:
**Wave 1**
- [x] 13-01-PLAN.md — Tracer (recorded CAMS response drives the verdict) and the aerosol reference: Python, vectors, Dart parity
- [x] 13-07-PLAN.md — Website components: toned pill, readout placeholder, list-row subtitle lines

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 13-02-PLAN.md — Air-quality source: entities, full response validation, IAirQualitySource with provenance
- [x] 13-05-PLAN.md — Website: TypeScript aerosol port under the shared vectors and the sky-science derivation pages
- [x] 13-08-PLAN.md — Website components: cloud-bar AQI foot, conditions card, hero data-state notes

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 13-03-PLAN.md — Air-quality cache repository, Hive box, keyed providers, foreground refresh
- [x] 13-09-PLAN.md — Flutter design mirror (byte for byte) and widget tests

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 13-04-PLAN.md — Verdict integration: haze cause, defaulted-hour disclosure, non-blocking provider

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 13-06-PLAN.md — Docs: synthesis spec, runtime contract, next steps, NOTICE attribution
- [x] 13-10-PLAN.md — Screens: conditions card badge, Atmospherics readouts and rows, hero haze cause and disclosure

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 13-11-PLAN.md — Weather-clouds page, source manifest and sync, full verification and owner-confirmation list

**Success criteria:**

1. AQI and AOD550 are fetched for the shared place/time with validated units, grid/provenance, bounded cache, deduplicated refresh, backoff and safe late-write ownership.
2. A documented and independently assessed aerosol model affects transparency, sky state and usable/best-window assessment in moon-up/moon-down cases; baseline zone stays fixed and AQI is not used as optical depth.
3. The cloud-cover bar displays a named-standard AQI badge without altering cloud percentage/track; independent loading, stale and unavailable air-quality states remain accessible.
4. Atmospherics displays AQI category/value, valid time, source/freshness and an aerosol explanation; missing aerosol inputs are disclosed instead of becoming clean air.
5. Science assumptions, reference implementations, website-first badge/readout components, app mirrors and screenshot/regression evidence agree; no unvalidated formula or AQI standard is silently adopted.

**Documentation scope:** docs/air-quality-sky-state-plan.md, docs/astr_sky_synthesis.md, docs/runtime-contracts.md; website cloud-bar/conditions and Atmospherics contracts.
**Code scope:** Air-quality source/repository/provider; sky-state inputs/model; shared cloud-bar/readout components; Home and Atmospherics; affected Python/Dart/TypeScript references.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 14: Rebuilt and validated zone release

**Goal:** Deliver the mandatory calibrated zone dataset with safe versioned activation and rollback.
**Existing-plan mapping:** B3/B4 scientific and dataset-release acceptance
**Depends on:** Phases 10 and 11; atmospheric conventions from Phase 13 accounted for before accepting calibration
**Requirements:** ZREL-01, ZREL-02, ZREL-03, ZREL-04
**Plans:** 32/32 plans executed in 21 waves (gap plans 14-27 to 14-32 added 2026-12-11 for UAT gaps G-14-2 and G-14-3: zone docs describe the live release only, the launch decision is recorded, and the release tooling refuses to overwrite a release; planned 2026-12-09; gap plans 14-21 to 14-26 added 2026-12-09 for the owner's switch to the VNL 2025 input and the near-field term; 14-25, 14-26, 14-15, 14-19 and 14-20 revised 2026-12-10 when the owner dropped the 2024 raster; 14-15 resumes at its Task 2 gate after them; owner checkpoints in 14-01, 14-02, 14-04, 14-06, 14-12, 14-13, 14-15, 14-17, 14-18 and 14-22)

Plans:
**Wave 1**
- [x] 14-01-PLAN.md — Owner decides the schema-2 contract; tracer: one cell from ASTR v2 file through the R2 ranged lookup to the app parse (ZREL-03)
- [x] 14-02-PLAN.md — Step zero: free-tier budgets and the ranged-read billing measurement (ZREL-03, ZREL-04)
- [x] 14-03-PLAN.md — Cite the published ladder, bind the nine-zone edges and test the proposed 8% boundary (ZREL-01)
- [x] 14-04-PLAN.md — Owner picks ground sources; acquire, filter and freeze readings with hashes (ZREL-01)

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 14-05-PLAN.md — 25 cited reference coordinates and the three failures investigated in D-08 order (ZREL-02)
- [x] 14-06-PLAN.md — Natural-sky and haze inputs per reading; owner decides the reference atmosphere (D-18) (ZREL-01)
- [x] 14-07-PLAN.md — Worker: full schema-2 contract, coverage, legacy route on D1 or R2, legacy release bundled (ZREL-03, ZREL-04)
- [x] 14-08-PLAN.md — App model rename, Hive fields 5-9 with migration proof, complete schema-2 parse (ZREL-03, ZREL-04)

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 14-09-PLAN.md — Natural-sky subtraction, reference-atmosphere equality, feasibility gate and legacy baseline (ZREL-01)
- [x] 14-10-PLAN.md — Release-keyed app cache and the saved-metadata rehearsal harness (ZREL-03, ZREL-04)
- [x] 14-11-PLAN.md — Sky verdict consumes the release's r (ZREL-03)
- [x] 14-12-PLAN.md — Owner-gated D1-versus-R2 bounded sample and legacy route moved to R2 (ZREL-03, ZREL-04)

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 14-13-PLAN.md — Preregistration drafted, owner-approved and committed alone (ZREL-01)

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 14-14-PLAN.md — Identifiable calibration, common-station atlas benchmark, dark-site skill, and nine-versus-ten verdict (ZREL-01)

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 14-21-PLAN.md — Gap: 2025 input ignored, registered by hash, tiled and audited; tracer through both field paths; 2024 report kept at a versioned path (ZREL-01)

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 14-22-PLAN.md — Gap: preregistration version 2 with declared changes and the near-field fallback recipe, owner-approved and committed alone (ZREL-01)

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 14-23-PLAN.md — Gap: 14-14 measurement re-run on VNL 2025 (profiles, held-out evaluation, D-06, verdict, scale, benchmark) (ZREL-01)
- [x] 14-24-PLAN.md — Gap: near-field term in the fallback recipe, station and tile paths, conservative live bound (ZREL-01, ZREL-03)

**Wave 9** *(blocked on Wave 8 completion)*
- [x] 14-25-PLAN.md — Gap: release field re-measured on 2025 alone with a separate near-field step; the input-year step is recorded as not run because the owner removed the 2024 raster on 2026-12-10 (ZREL-01)

**Wave 10** *(blocked on Wave 9 completion)*
- [x] 14-26-PLAN.md — Gap: builder wired to the 2025 inputs; 2024 raster removed from the registry and every script, with a deletion-readiness gate; representative pilot re-run with a new resource budget (ZREL-01, ZREL-03)

**Wave 11** *(blocked on Wave 10 completion)*
- [x] 14-15-PLAN.md — Parallel resumable tile builder, byte-identical pilot, owner build gate, full release build and bundle (ZREL-01, ZREL-03); Task 1 done on 2024, resumes at the Task 2 gate on the 2025 pilot

**Wave 12** *(blocked on Wave 11 completion)*
- [x] 14-16-PLAN.md — 25-place recheck on measured evidence; accuracy and parity reported apart (ZREL-02)

**Wave 13** *(blocked on Wave 12 completion)*
- [x] 14-17-PLAN.md — Owner-gated upload, activation and production rollback rehearsal (ZREL-03, ZREL-04)

**Wave 14** *(blocked on Wave 13 completion)*
- [x] 14-18-PLAN.md — D1 retired; owner decides database deletion (ZREL-03)

**Wave 15** *(blocked on Wave 14 completion)*
- [x] 14-19-PLAN.md — Specs, runtime contracts, R2 release guide, NOTICE and a docs consistency test (ZREL-01..04)

**Wave 16** *(blocked on Wave 15 completion)*
- [x] 14-20-PLAN.md — Website pages and data, mirror sync, full website sequence and phase evidence run (ZREL-01..04)

**Wave 17** *(gap closure, UAT 2026-12-11; blocked on Wave 16 completion)*
- [x] 14-27-PLAN.md — Gap G-14-3 (CR-01): upload_to_r2.py refuses an uploaded, bundled, active or rollback release id and makes every R2 write conditional; fake-only tests (ZREL-03, ZREL-04)
- [x] 14-28-PLAN.md — Gap G-14-2: owner launch decision recorded (zr-20261210-legacy-1 is the launch zone dataset) in execution-readiness B3, next-steps and PROJECT.md (ZREL-01, ZREL-02)

**Wave 18** *(blocked on Wave 17 completion)*
- [x] 14-29-PLAN.md — Gap G-14-3 (CR-02): publish, build and write_bundle refuse an existing release; /light-pollution then the guides say a release id is single-use; mirrors synced (ZREL-03, ZREL-04)

**Wave 19** *(blocked on Wave 18 completion)*
- [x] 14-30-PLAN.md — Gap G-14-2: website /zone-scale rewritten as a reference page for the live release (zone-accuracy.json, ZoneAccuracyTable, check contract); /offline and overview cells in the present tense (ZREL-01..04)

**Wave 20** *(blocked on Wave 19 completion)*
- [x] 14-31-PLAN.md — Gap G-14-2: website /light-pollution rewritten with the 25-places table (zone-places-25.json); history tables and old data files removed; full website sequence (ZREL-01..04)

**Wave 21** *(blocked on Wave 20 completion)*
- [x] 14-32-PLAN.md — Gap G-14-2: zone spec, skyglow doc and runtime contract mirrors rewritten; docs consistency test on the new contract (ZREL-01..04)

**Success criteria:**

1. Pinned source/ground data and a physically justified radiance conversion are evaluated under adoption thresholds fixed before candidate results, with region-held-out validation.
2. All 25 reference locations are rechecked and the three historical failures investigated; accuracy, remaining uncertainty and formula parity are reported separately.
3. Repository/API/cache consumers use compatible dataset/schema/model identity, integrity and coverage, distinguishing confirmed sparse darkness from missing coverage.
4. Interrupted activation, corrupt artifacts and storage failures preserve a usable compatible release; rollback rehearsal protects saved metadata.
5. Zone specifications, pipeline/source provenance, release manifests, website explanations and live consumer fields agree before dataset acceptance.

6. Report aligned Astr, legacy and reference-map performance on held-out ground stations, or report an evidenced comparison blocker without claiming comparative accuracy. Only adopt ten zones if the calibrated chain and the preregistered dark-edge test pass.
7. Before global generation, a representative pilot proves byte-identical serial, parallel and interrupted/resumed builds and establishes a bounded worker, memory, scratch and wall-time budget.

**Documentation scope:** docs/astr_zone_scale.md, docs/skyglow_propagation.md, docs/runtime-contracts.md; validation records, website light-pollution/offline pages, release manifests.
**Code scope:** Zone pipeline and datasets; zone service/repository/cache schema; migration, integrity and activation/rollback code.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 14.1: Natural sky and aurora chance (INSERTED)

**Goal:** Make the live sky state's natural sky specific to place, date and time, and add an aurora chance indicator, without changing the fixed zone.
**Requirements:** NSKY-01, NSKY-02, NSKY-03, NSKY-04, AUR-01, AUR-02, AUR-03
**Depends on:** Phase 14 (fixed zone baseline and matching reference atmosphere, 14-CONTEXT D-16a, D-17, D-18)
**Plans:** 19/19 plans complete in 15 waves. [Follow-up verification](phases/14.1-natural-sky-and-aurora-chance/14.1-VERIFICATION.md) verified all nine grouped checks and closed all four implementation gaps. The owner accepted the NSKY-04 evidence after calibration. The [preregistered result](../docs/verdict_validation.md) and the [calibrated post-hoc results](../docs/calibration_before_after.md) are published separately. [UAT](phases/14.1-natural-sky-and-aurora-chance/14.1-UAT.md) passed all 57 checks.
- [x] 14.1-01-PLAN.md
- [x] 14.1-02-PLAN.md
- [x] 14.1-03-PLAN.md
- [x] 14.1-04-PLAN.md
- [x] 14.1-05-PLAN.md
- [x] 14.1-06-PLAN.md
- [x] 14.1-07-PLAN.md
- [x] 14.1-08-PLAN.md
- [x] 14.1-09-PLAN.md
- [x] 14.1-10-PLAN.md
- [x] 14.1-11-PLAN.md
- [x] 14.1-12-PLAN.md
- [x] 14.1-13-PLAN.md
- [x] 14.1-14-PLAN.md
- [x] 14.1-15-PLAN.md
- [x] 14.1-16-PLAN.md
- [x] 14.1-17-PLAN.md
- [x] 14.1-18-PLAN.md
- [x] 14.1-19-PLAN.md

**Success criteria:**

1. Zodiacal light, galactic background and solar-cycle airglow are each evaluated against cited references; a term enters the sky state only if validated and larger than the data can resolve, and remaining uncertainty is reported.
2. The natural-sky terms change only the live sky state, expressed as a deviation from the 22.0 mag/arcsec² convention, so the zone and its dataset are unchanged and nothing is counted twice.
3. Solar activity falls back to a bundled predicted cycle labelled "estimated" when the cached NOAA value is unavailable or too old; missing space-weather data for aurora is shown as unavailable, never as no aurora.
4. People see an aurora chance, only for places where it can matter, that combines geomagnetic latitude, space-weather data and the viewing conditions, reads as a chance, states its limits and credits NOAA SWPC as the source of the underlying data.
5. Python, Dart and TypeScript implementations, reference vectors, docs and website pages agree before acceptance.
6. Once the model is complete, Astr's full verdict is compared with observers' reports for past nights using that night's actual inputs (archived weather (historical forecast and ERA5 cloud) and CAMS aerosol estimates count as that night's actual inputs; owner decision 2026-12-13), under thresholds committed before the run; agreement and scatter are reported per zone band and limiting cause.

**Documentation scope:** docs/astr_sky_synthesis.md, docs/runtime-contracts.md; website sky-science and sky-brightness pages; data credits; verdict validation report.
**Code scope:** Sky model natural term (three implementations); space-weather source, repository and cache; aurora indicator using existing components.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.

### Phase 15: Catalogue artifacts and owned caches

**Goal:** Build recoverable catalogue/index artifacts and the agreed Popular/Recents lifecycle.
**Existing-plan mapping:** D3 / D4
**Depends on:** Phase 12; runtime ownership from Phase 10
**Requirements:** CAT-05, CAT-06
**Plans:** 0/7 complete

Plans:
**Wave 1**
- [x] 15-01-PLAN.md — Installed release and bounded detail lookup
- [x] 15-02-PLAN.md — Explicit detail visits and persistent Popular/Recents

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 15-03-PLAN.md — Restartable source builds and coverage reconciliation
- [x] 15-05-PLAN.md — Device upgrades, rollback and crash recovery

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 15-04-PLAN.md — Source rights, local dry runs and fake publication rollback
- [x] 15-06-PLAN.md — Owned data eviction and provisional cache budgets

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 15-07-PLAN.md — Offline examples, reproduction and execution evidence

**Success criteria:**

1. Permitted core/index/pack builds can resume and reconcile their declared coverage; versioned manifests carry identity/schema/hash information.
2. Interrupted or corrupt publication/install/upgrade preserves the prior usable version and user metadata.
3. Popular and 40 distinct Recents survive restart and alias reopen; the 41st open evicts owned temporary payloads/calculations without deleting installed packs, saved references or discoverability.
4. In-flight eviction/update races cannot resurrect removed data, and cache/build/install documentation matches the implemented ownership and recovery boundaries.

**Documentation scope:** docs/catalogue-spec.md, docs/runtime-contracts.md, pipeline/pack format and reproduction docs; website offline/catalogue states.
**Code scope:** Restartable catalogue builds, manifests, index/pack installers, migration and bounded owned caches.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 16: Per-family observing support

**Goal:** Complete launch-family computation capabilities with independent validity and accuracy evidence.
**Existing-plan mapping:** D2 remaining families; preserves completed planetary backend
**Depends on:** Phases 11 and 12; Phase 15 artifact contracts where required
**Requirements:** CAT-07
**Plans:** 9/9 plans complete across 6 waves

Plans:
**Wave 1**
- [x] 16-09-PLAN.md — Reference eligibility and acquisition ledger

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 16-01-PLAN.md — Fixed-sky astrometry through existing observing paths
- [x] 16-02-PLAN.md — Family capabilities and natural-moon discovery

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 16-03-PLAN.md — Small-body calculation and qualification
- [x] 16-04-PLAN.md — Artificial satellite calculation and geometric passes
- [x] 16-05-PLAN.md — Native orbit source clients and access policies

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 16-06-PLAN.md — Exact provider identities and owned offline orbit data

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 16-07-PLAN.md — Family science pages and runnable examples

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 16-08-PLAN.md — Source, native access and science acceptance

**Success criteria:**

1. Stars/deep-sky, planets/natural satellites, small bodies including near-parabolic/hyperbolic cases and public artificial satellites declare explicit position/event capability and validity limits.
2. Supported calculations pass pinned independent reference comparisons with frames, epochs, time scales, observer conventions and tolerances recorded.
3. Unsupported natural-satellite kernels, stale orbital solutions and missing capability never silently substitute another identity or fabricated position; catalogue identity remains accessible.
4. Family/source/model provenance and capability tables match adapters and fixtures; any source adoption still satisfies Phase 12 gates.

**Documentation scope:** docs/catalogue-spec.md, docs/astronomy-replacement.md; per-family accuracy/capability records and website science pages.
**Code scope:** Fixed-sky astrometry, small-body and satellite propagation/frame adapters; shared observing interfaces and reference fixtures.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 17: ISS tracking in Objects

**Goal:** Deliver observer-relative ISS tracking and useful pass predictions within the existing Objects flow.
**Existing-plan mapping:** D2 / D5; C4 ISS slice
**Depends on:** Phases 12, 15 and 16; reuse Phase 13 air-quality/weather availability where relevant
**Requirements:** ISS-01, ISS-02, ISS-03, ISS-04
**Plans:** 8/10 plans executed across 7 waves (17-07 halted at the orbit-limit decision; 17-10 halted at the open gates, acceptance OPEN: see 17-10-SUMMARY.md)
**Wave 1**
- [x] 17-01-PLAN.md — Predeclare the orbit comparison and start dated reference collection
- [x] 17-02-PLAN.md — Open one canonical ISS identity and preserve Recents ownership
- [x] 17-03-PLAN.md — Qualify and retain ISS observer elevation
- [x] 17-04-PLAN.md — Verify durable CelesTrak refusal and recovery with test doubles

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 17-05-PLAN.md — Classify geometric passes and likely viewing intervals

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 17-06-PLAN.md — Document and mirror shared ISS pass components

**Wave 4** *(blocked on Wave 3 completion)*
- [ ] 17-07-PLAN.md — Run matched orbit comparisons and gate the ISS age limit

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 17-08-PLAN.md — Wire the shared ISS observing provider and input ownership

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 17-09-PLAN.md — Show ISS position and passes in Objects

**Wave 7** *(blocked on Wave 6 completion)*
- [ ] 17-10-PLAN.md — Resolve provider-policy readiness and verify phase acceptance

**Success criteria:**

1. ISS, International Space Station and NORAD 25544 open one canonical object and use one Recents slot without a new tracker tab.
2. For the shared observer/instant, ISS altitude, direction/azimuth and range are correct; current-time tracking advances locally using independently validated SGP4/frame transformations.
3. Upcoming passes show local start/peak/end and maximum altitude, separating geometric passes from likely visible passes using illumination/Earth shadow and observer darkness.
4. Element epoch and fetch freshness are distinct; stale/missing/malformed elements, manoeuvre uncertainty, offline cache, no-pass and unsupported dates have explicit handling and reference tests.
5. Website-first components, orbit/pass documentation, app states and reviewed evidence agree; no map, AR, notifications or background service is added.

**Documentation scope:** docs/twilight-and-iss.md (ISS section only), docs/catalogue-spec.md, orbit validity/fixture records; website object/pass component and behaviour docs.
**Code scope:** ISS provider/propagation integration, aliases, observing/pass logic and existing Objects/detail shared components.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 18: Extensive catalogue discovery and observing details

**Goal:** Replace the static-list experience with complete declared search and progressive observing guidance.
**Existing-plan mapping:** D5 / D6 catalogue acceptance; final C4
**Depends on:** Phases 12, 15, 16 and 17; zone/sky inputs from Phases 13–14 for final guidance acceptance
**Requirements:** CAT-03, CAT-04, CAT-08
**Plans:** 21/21 plans complete in 17 verified waves. Execution follows the dependencies and qualification gates above.

Plans:
- [x] 18-18-PLAN.md
- [x] 18-19-PLAN.md
- [x] 18-20-PLAN.md
- [x] 18-21-PLAN.md

**Wave 1**
- [x] 18-01-PLAN.md — Trace Objects search to canonical detail and Recents

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 18-02-PLAN.md — Add production routing, exact preference and indexed local candidates

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 18-03-PLAN.md — Document and mirror keyboard Search on the shared text field

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 18-14-PLAN.md — Document and mirror search scope and family group components

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 18-04-PLAN.md — Gate provider operations and cancel superseded searches

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 18-05-PLAN.md — Add Sesame and Gaia DR3 discovery with scoped fallback

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 18-06-PLAN.md — Route bounded JPL discovery and keep ambiguous candidates separate

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 18-07-PLAN.md — Add SATCAT discovery and reuse the saved active satellites

**Wave 9** *(blocked on Wave 8 completion)*
- [x] 18-08-PLAN.md — Deliver bounded immutable name portions with rollback

**Wave 10** *(blocked on Wave 9 completion)*
- [x] 18-09-PLAN.md — Connect full catalogue search and Sky Map hand-over

**Wave 11** *(blocked on Wave 10 completion)*
- [x] 18-10-PLAN.md — Progressively resolve canonical identity, position and events

**Wave 12** *(blocked on Wave 11 completion)*
- [x] 18-16-PLAN.md — Provide keyed sky samples and qualified visibility trajectories

**Wave 13** *(blocked on Wave 12 completion)*
- [x] 18-11-PLAN.md — Score shared observing windows and five visibility tiers

**Wave 14** *(blocked on Wave 13 completion)*
- [x] 18-17-PLAN.md — Document and mirror the Objects visibility tag slot

**Wave 15** *(blocked on Wave 14 completion)*
- [x] 18-15-PLAN.md — Document and mirror the reusable detail guidance card

**Wave 16** *(blocked on Wave 15 completion)*
- [x] 18-12-PLAN.md — Show shared visibility progressively in Objects rows and detail

**Wave 17** *(blocked on Wave 16 completion)*
- [x] 18-13-PLAN.md — Reconcile coverage, integrated evidence and owner gates

**Success criteria:**

1. People find exact IDs/designations, names, aliases, prefixes and typo candidates across the declared online corpus; numeric suggestions require explicit choice and outages are never confirmed misses.
2. Bundled Popular metadata, cleared providers and bounded index portions merge by stable identity, with visible scope/completeness, truncation, offline and per-provider states.
3. Object details show identity immediately, then supported observer/time-specific positions, events and naked-eye guidance progressively; unknown photometry and unavailable calculations remain explicit. Objects rows progressively show a rating and local viewing window from the same guidance, with distinct Not visible, Too cloudy and unavailable states (Phase 18 context D-15 to D-17).
4. Deep/obscure, ambiguous, fragment/hyperbolic, unsupported-kernel and stale-orbit cases reconcile against the declared corpus; a first vertical slice does not stand in for full launch coverage.
5. Catalogue/search/detail component pages, source/coverage matrix and actual runtime behaviour match, including keyboard/screen-reader and narrow-layout states.

**Documentation scope:** docs/catalogue-spec.md, source/search-mode coverage and capacity records; website object/search/detail pages and source excerpts.
**Code scope:** Local/remote catalogue repository integration, search/index routing, Objects/detail UI and observing availability adapters.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 19: Forecast and migrated-screen acceptance

**Goal:** Finish shared nightly state behaviour and accept the already migrated screens without another redesign.
**Existing-plan mapping:** B5 remaining legacy cleanup; C2/C3/C5–C7 acceptance
**Depends on:** Phases 10–18 for final integrated acceptance
**Requirements:** UX-01, UX-02, UX-03
**Plans:** 41/41 plans complete: 35 in 12 waves, then six gap closure plans (19-36 to 19-41, three waves, for the two gaps of 19-VERIFICATION.md). The eight UAT gaps were fixed directly on 2026-12-31 (19-POST-UAT-CHANGES.md). Owner gates (checkpoint decisions, the Python tool install and the meteor-source clearance) sit inside the plans they affect and are recorded in 19-OWNER-DECISIONS.md.

Plans:
**Wave 1**
- [x] 19-01-PLAN.md — Shared night range, bounds and context clamp (wave 1)
- [x] 19-02-PLAN.md — Option extensions titleMaxLines, row tone and decorative tile, website first (wave 1)
- [x] 19-03-PLAN.md — Ephemeris extension spike, verified Python tools and mechanism decision (wave 1)
- [x] 19-04-PLAN.md — Event model, source interface, ownership and coverage (wave 1)
- [x] 19-30-PLAN.md — Shared JPL geometry and bounded scan-and-refine helper (wave 1)
- [x] 19-31-PLAN.md — Date-pinning tests follow the coverage constants (wave 1)

**Wave 2** *(blocked on Wave 1 completion)*
- [x] 19-05-PLAN.md — Plus or minus 10 prediction range, request limits and docs (wave 2)
- [x] 19-06-PLAN.md — Event row component, website first (wave 2)
- [x] 19-07-PLAN.md — Moon phases and seasons on the shared geometry with USNO fixtures (wave 2)

**Wave 3** *(blocked on Wave 2 completion)*
- [x] 19-08-PLAN.md — Event list and date column component, website first (wave 3)
- [x] 19-10-PLAN.md — Night-keyed sky-state family with Home as its selected member (wave 3)
- [x] 19-11-PLAN.md — Oppositions and greatest elongations with CSPICE fixtures (wave 3)

**Wave 4** *(blocked on Wave 3 completion)*
- [x] 19-09-PLAN.md — JPL Earth-orientation and time-scale coverage extension (wave 4)
- [x] 19-12-PLAN.md — Forecast day row component, website first (wave 4)
- [x] 19-14-PLAN.md — Event visibility evaluation on the Phase 18 scorer (wave 4)
- [x] 19-25-PLAN.md — Objects and object detail acceptance (wave 4)
- [x] 19-27-PLAN.md — Settings, locations and add location acceptance (wave 4)
- [x] 19-28-PLAN.md — Splash and Terms acceptance (wave 4)

**Wave 5** *(blocked on Wave 4 completion)*
- [x] 19-13-PLAN.md — Cloud-free astronomical state for nights without usable weather (wave 5)
- [x] 19-15-PLAN.md — Events of today and Upcoming events providers (wave 5)
- [x] 19-17-PLAN.md — Moon and planet conjunctions with CSPICE fixtures (wave 5)
- [x] 19-32-PLAN.md — Coverage ends and plus or minus 10 range in the narrative documents and pages (wave 5)

**Wave 6** *(blocked on Wave 5 completion)*
- [x] 19-16-PLAN.md — Home Events of today and removal of the highlights stack (wave 6)
- [x] 19-20-PLAN.md — Lunar eclipses with the bounded-eclipse rule (wave 6)

**Wave 7** *(blocked on Wave 6 completion)*
- [x] 19-18-PLAN.md — Event map control, toast and the owner's glyph decisions (wave 7)
- [x] 19-21-PLAN.md — Global solar eclipses against numpy, USNO and NASA (wave 7)

**Wave 8** *(blocked on Wave 7 completion)*
- [x] 19-19-PLAN.md — Forecast on the night-keyed model and removal of the star-rating path (wave 8)
- [x] 19-34-PLAN.md — Solar eclipse local contacts, rating and registration (wave 8)
- [x] 19-24-PLAN.md — Home, graphs and Atmospherics acceptance (wave 8)

**Wave 9** *(blocked on Wave 8 completion)*
- [x] 19-23-PLAN.md — Upcoming events on the Forecast screen (wave 9)
- [x] 19-22-PLAN.md — Meteor showers, gated on a cleared source (wave 9)

**Wave 10** *(blocked on Wave 9 completion)*
- [x] 19-26-PLAN.md — Forecast acceptance (wave 10)
- [x] 19-35-PLAN.md — Ship the cleared meteor table, or record that none ships (wave 10)

**Wave 11** *(blocked on Wave 10 completion)*
- [x] 19-33-PLAN.md — Website component and science page reconciliation (wave 11)

**Wave 12** *(blocked on Wave 11 completion)*
- [x] 19-29-PLAN.md — Documentation reconciliation, full verification and the owner-gate ledger (wave 12)

**Gap closure, Wave 1** *(after the phase verification; run with `--gaps-only`)*
- [x] 19-36-PLAN.md — The night of plus 10 inside the weather window, rated and selectable (gap 1, wave 1)
- [x] 19-37-PLAN.md — One owner decision gate, then Add location and Terms outcomes and the Splash row (gap 2, wave 1)

**Gap closure, Wave 2** *(blocked on gap closure Wave 1 completion)*
- [x] 19-38-PLAN.md — No air-quality Retry where a request can never help (gap 2, wave 2)
- [x] 19-39-PLAN.md — A failed read of the saved places and the Objects status on a small screen (gap 2, wave 2)
- [x] 19-40-PLAN.md — Time cells and the card pair on a narrow phone and with enlarged text, website first (gap 2, wave 2)

**Gap closure, Wave 3** *(blocked on gap closure Wave 2 completion)*
- [x] 19-41-PLAN.md — Full verification, the look at the running app and the shared ledgers (gaps 1 and 2, wave 3)

**Cross-cutting constraints:**
- The agreement is model comparison on one kernel, not an observation, and eclipse safety is not in scope: the app states no eye-safety advice here and adds no copy beyond the existing words.

**Success criteria:**

1. Forecast uses the same nightly sky-state/cause model as Home and honestly represents actual forecast coverage; selecting a day updates the shared context.
2. Home, graphs, Atmospherics, Objects/detail, settings, locations, Splash and Terms satisfy real-data, loading, stale/offline, error, empty, no-night/polar and responsive contracts. Home replaces Tonight’s highlights with Events of today for the selected observing night. Forecast adds Upcoming events for the seven following observing nights, grouped by date, using the same event rows and labels as Home.
3. Legacy verdict/calculation paths are deleted only after callers migrate and regression checks pass; completed Astr components and JPL backend are retained.
4. Every affected screen/component/science page and source excerpt describes the active data path and states, with no deferred documentation cleanup; final device acceptance remains Phase 20.

**Documentation scope:** docs/next-steps.md status/handoff, docs/astr_sky_synthesis.md; website forecast/screen/component/science excerpts.
**Code scope:** Forecast domain/provider and screen adapters; shared celestial-event source, visibility and Home/Forecast presentation; real-data graphs/sheets; obsolete-logic callers and guarded removal.
**Event context:** [Phase 19 event context](phases/19-forecast-and-migrated-screen-acceptance/19-CONTEXT.md) records the Asteria reference logic and the Astr decisions.

**Event acceptance:** Qualify event times against independent references and document source rights and date coverage. Show local occurrence time separately from the viewing window. For multiple targets use their common usable window. Keep Not visible distinct from Too cloudy and from unavailable data. Forecast beyond weather coverage can show a qualified astronomical window with a weather-unavailable disclosure. Verify midnight ownership, civil-date stepping across DST, observer changes, no-night cases and the difference between an empty event period and a source failure. See `docs/next-steps.md` §6.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 20: Physical-device release qualification

**Goal:** Prove the integrated app, recovery and accessibility on actual Android and iOS hardware.
**Existing-plan mapping:** E; ongoing phase tests do not replace this release gate
**Depends on:** Phases 10–19
**Requirements:** QUAL-01, QUAL-02, QUAL-03
**Plans:** Not created — ready for phase discussion/planning.

**Success criteria:**

1. Physical Android and iOS end-to-end runs cover first launch, permission fallback, place/date races, caches/migrations, provider outages, interrupted downloads and rollback. Include Sky Map alignment, continuous turns, pinch zoom, manual fallback and search tracking across pause/resume.
2. Named-device/build/network measurements meet predeclared startup/search/frame/memory and release-engine budgets; native-dependent skipped checks are resolved or explicitly accepted as limitations without waiving scientific/source gates.
3. The existing mobile visual walk-through item is closed by evidence, with narrow layouts, large text, screen readers, reduced motion and Red Mode checked and screenshots retained.
4. Qualification records and documentation describe the tested builds, observed behaviour, limits and unresolved failures truthfully; failing mandatory checks keep release acceptance open.

**Documentation scope:** Device acceptance/performance/recovery records, docs/session-handoff.md, relevant website accessibility/state notes; .planning/WINDOWS.md evidence.
**Code scope:** Only targeted fixes from qualification, each paired with its affected docs/tests/mirrors; no speculative feature work.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

### Phase 21: Privacy, release packaging and store submission

**Goal:** Prepare correctly signed, licensed, no-tracking builds and record both store submissions.
**Existing-plan mapping:** F after E
**Depends on:** Phase 20, plus all source/accuracy/recovery gates passed
**Requirements:** SHIP-01, SHIP-02, SHIP-03, SHIP-04
**Plans:** Not created — ready for phase discussion/planning.

**Success criteria:**

1. Clarity is removed and actual third-party network, location and diagnostic behaviour agrees with the privacy policy, permissions and current store declarations. Include the Sky Map's Gaia and Wikipedia requests.
2. NOTICE/release evidence verifies rights and attribution for shipped dependencies, catalogue/zone data, fonts and artwork, including Satoshi packaging, VIIRS/catalogue permissions and [Sky Map assets](../assets/sky_map/README.md).
3. Clean-checkout Android/iOS production builds have correct release signing, identifiers, permissions and assets, no Swiss components or pipeline outputs, and proven upgrade/recovery behaviour.
4. Finished-screen screenshots, icons, descriptions, age ratings and reviewed terms match the final build; current submission and account-specific testing/production-access requirements are verified at execution time and satisfied before submission.
5. After release authorisation at execution time, verified builds are submitted to both stores and submission/review status is recorded without claiming approval or publication prematurely.

**Documentation scope:** NOTICE, privacy policy, terms, store disclosures/listings, final packaging and submission evidence, handoff.
**Code scope:** Tracking/dependency removal, release signing/configuration and asset packaging; final targeted fixes and store artifacts.
**Step acceptance:** Mandatory documentation/code/mirror/evidence gate above, including working source-backed React/TypeScript and Flutter examples for affected components/calculations; include the affected files and actual checks in every task summary.
**Design verification:** Implement in-scope design improvements directly during this phase’s verify-work, with matching docs/code and necessary change-specific checks in that same session. No separate fix-planning or re-verification cycle.

## External inputs and stop conditions

- Physical Android/iOS hardware and named measurements are needed for source-capacity/device qualification; their absence does not require replaying completed local work.
- A real public JPL project contact and applicable source rights/terms must be resolved before operational adoption. No provider correspondence is sent by this plan.
- Catalogue source/search rights, exact broad coverage and enforceable zero-cost delivery remain gates; do not silently reduce scope or present alerts as a spending cap.
- Zone adoption thresholds and held-out evidence precede acceptance; failure does not permit legacy-only launch.
- AQI standard, scientifically justified AOD treatment and missing-data semantics are settled during Phase 13 planning; this roadmap adopts no invented multiplier or precise forecast accuracy.
- Signing credentials, store access and explicit final submission authorisation are needed during Phase 21 execution; this plan does not supply or expose secrets.
- Existing website working-tree edits and local planning history are preserved. Documentation and implementation are accepted together at each step.

## Release completion boundary

Completion means all agreed launch requirements are implemented and accepted, required scientific/source/cost gates pass, actual iOS/Android release builds pass device and recovery qualification, required permissions/privacy/licences/signing and store materials agree with those builds, and both submissions are recorded truthfully. Known release-blocking defects or unrun mandatory checks keep the milestone open. This is a measurable release standard, not a claim of a perfect or permanently bug-free app; store acceptance remains Apple's/Google's decision.

Check platform requirements and developer-account eligibility early and again during release. Google Play account-specific testing/production-access requirements may be external lead-time dependencies; Apple requires a complete functional submission with current metadata. Current primary references: [Apple review guidelines](https://developer.apple.com/app-store/review/guidelines/), [Apple submission](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app), [Google Play personal-account testing](https://support.google.com/googleplay/android-developer/answer/14151465). Do not freeze changing store policy numbers into future execution plans without rechecking them.

## Coverage and approval

**Coverage:** 12 phases; 38/38 approved requirements assigned to exactly one owning phase; zero unmapped requirements. DOC-01/DOC-02 additionally govern every phase.

**Approval:** Owner approved the final roadmap on 2026-10-31, including direct design fixes during verify-work, documentation/code agreement and working React/TypeScript examples alongside Flutter. No phase has started. Next: `$gsd-discuss-phase 10` (recommended) or `$gsd-plan-phase 10`.

## Backlog

### Phase 999.1: Seeing score ignores cloud cover (BACKLOG)

**Goal:** Make the hourly Seeing value agree with the sky. Today the hourly forecast in Atmospherics reads Seeing as Excellent even at 98-99% cloud (seen at the Test place, 1N 1E, Nov 21: 01:00 98% and 02:00 99% cloud, both Excellent). The score (`lib/core/services/seeing_calculator.dart`, a Pickering score from temperature and wind) does not use cloud. Decide how seeing relates to cloud (cap it, combine it, or separate seeing from transparency), update the sky docs first, then the algorithm, the hourly list and its tints (cloud and seeing are tinted by state in the hourly list).
**Requirements:** TBD
**Plans:** 0 plans

Plans:
- [ ] TBD (promote with /gsd-review-backlog when ready)

### Phase 999.2: Satellite validation for CAT-07 (BACKLOG)

**Goal:** Finish the satellite evidence deferred when Phase 16 closed (owner, 2026-12-20): measure element-age limits from captures on at least three dates (only 2026-12-19 exists) against precise orbits, choose a low-orbit reference source and a verified WGS84 height source, then enable satellite positions and passes. Also: move the pass search off the calling isolate (T-16-14), decide CelesTrak stop recovery, and decide comet coverage (16-03 D5). Details: phases/16-per-family-observing-support/deferred-items.md.
**Requirements:** CAT-07 (unchecked)
**Plans:** 0 plans

Plans:
- [ ] TBD (promote with /gsd-review-backlog when ready)
