# Requirements: Astr — Launch Completion

**Milestone:** v1.1 (internal planning identifier)
**Defined:** 2026-10-31
**Status:** Owner approved requirements and final roadmap on 2026-10-31. Ready for phase discussion/planning; no feature implementation has started.
**Core value:** Know instantly whether tonight's sky is worth going outside — and if not, know why.

Current-baseline scope confirmed in conversation; these requirements supersede the historical GSD checklist. Completed UI/JPL work is preserved and qualified rather than rebuilt. Every requirement inherits DOC-01 and DOC-02. For each implementation step the task plan must name the affected docs, code, source mirrors and verification; no later documentation-only cleanup may be used to call an incomplete step done.

## Current milestone requirements

### Documentation and delivery

- [x] **DOC-01**: Every implementation step updates its affected specification, component/API pages, Flutter app code, working React/TypeScript component or applicable scientific-reference examples, and source mirrors before acceptance; documented React examples are backed by the actual website implementation and match supported Flutter behaviour, states, tokens and accessibility. Documentation describes actual behaviour and labels remaining assumptions and unsupported capabilities.
- [x] **DOC-02**: Every step records real test, analysis, build and visual-check results, links evidence, and leaves unrun or failing checks open; app and website changes remain separate scoped commits with no .planning or root CLAUDE.md staging.
- [x] **DOC-03**: The design-system documentation pass is reconciled with the completed 14-plan app migration and current working-tree changes, without restoring deleted legacy UI or repeating completed implementation.

### Runtime and astronomy completion

- [x] **RUN-01**: People changing location or date never see results from a superseded observer selection; open/resume, permission prompts, manual fallback and current-time behaviour satisfy the shared observer contract.
- [x] **RUN-02**: People can distinguish missing, partial, stale, offline and corrupt inputs across Home, Forecast and object details; repository failures never fabricate clean sky, Zone 1, a moonless night or a confirmed catalogue miss.
- [x] **AST-01**: Astronomy callers receive typed event absence/failure and documented time/frame/elevation conventions through the shared engine interface, including polar and unsupported-date cases.
- [x] **AST-02**: Planetary observing calculations retain the active JPL backend, independently checked accuracy/validity limits, approved barycentre semantics and truthful provenance; no Swiss code or assets return.

### Air quality and sky state

- [x] **AIR-01**: People receive Open-Meteo air-quality data for the shared selected place and instant, with validated hourly AQI/AOD fields, units, grid identity and provenance; the displayed AQI standard is explicitly named.
- [x] **AIR-02**: Air-quality requests are deduplicated and bounded with provider backoff, scientifically applicable retention, stale offline recovery and generation-safe writes; missing AQI and missing AOD remain independent states.
- [x] **AIR-03**: A documented and validated AOD550 model affects sky-state transparency, observing quality and best-window assessment consistently across moon-up/moon-down conditions, without changing the location baseline zone or treating AQI as optical depth.
- [x] **AIR-04**: An accessible AQI badge exists as an optional foot of the cloud-cover bar, with independent loading, stale and unavailable states; cloud percentage and track keep their original meaning. Home does not show it (owner decision 2026-12-08, UAT).
- [x] **AIR-05**: Atmospherics shows the AQI value with its named standard and category, and a haze readout; missing aerosol inputs produce disclosed partial/unavailable sky-state results. The valid time, the aerosol explanation and the data credit with a link are in a dialog opened by an info button on each readout (owner decision, 2026-12-08); the standard and unit are named there, not on the readout's face. The credit is also on the website Accreditation page, opened from Settings.

### Zone release

- [x] **ZREL-01**: Zone calibration uses pinned source/ground data, a verified satellite-radiance-to-sky-brightness method and adoption thresholds fixed before evaluation, with region-held-out validation.
- [x] **ZREL-02**: All 25 reference locations are rechecked against the rebuilt dataset, the three historical failures are investigated explicitly, and measured accuracy is reported separately from formula consistency.
- [x] **ZREL-03**: People receive zone data with compatible dataset/schema/model identity, validated coverage and integrity; confirmed sparse darkness is distinguishable from missing coverage and requests never mix releases.
- [x] **ZREL-04**: Interrupted dataset activation, corruption and storage failures preserve a last usable compatible release; rollback is rehearsed without deleting saved user metadata.

### Natural sky and aurora

- [x] **NSKY-01**: The live sky state uses a natural sky specific to place, date and time (zodiacal light, galactic background, solar-cycle airglow), each term adopted only after a cited reference check and only if larger than the data can resolve.
- [x] **NSKY-02**: Natural-sky terms never change the fixed zone or its dataset; they are a deviation from the 22.0 mag/arcsec² convention and are not counted twice with the zone's reference.
- [x] **NSKY-03**: Solar activity comes from NOAA's 10.7 cm flux, cached, with a bundled predicted-cycle fallback labelled "estimated" when the live value is unavailable or too old; implementations, reference vectors and docs agree across Python, Dart and TypeScript.
- [x] **AUR-01**: People see an aurora chance for the selected place and time from geomagnetic latitude, space-weather data and the existing viewing conditions, worded as a chance with its limits.
- [x] **AUR-02**: Space-weather data is fetched, cached and attributed with a verified provider and terms; missing or stale data shows `--` with the (i) pill and never reads as no aurora.
- [x] **NSKY-04**: The complete sky verdict is checked against observers' reports of past nights using that night's actual weather, aerosol and Moon (archived weather (historical forecast and ERA5 cloud) and CAMS aerosol estimates count as that night's actual inputs; owner decision 2026-12-13), with thresholds committed before the run; agreement, scatter and excluded reports are published per zone band and limiting cause.
- [x] **AUR-03**: The aurora model is validated against a cited Kp-versus-geomagnetic-latitude reference with regression vectors across Python, Dart and TypeScript.

### Catalogue discovery and data

- [ ] **CAT-01**: A per-family coverage/search/source-rights matrix and measured phone/storage/read budgets establish the declared extensive corpus and enforceable zero-operating-cost delivery before production adoption/publication.
- [x] **CAT-02**: Objects use one local/remote repository with stable identities, namespaced aliases, provenance and legacy-ID migration that preserves saved references and distinguishes ambiguity from identity.
- [x] **CAT-03**: People can search exact IDs/designations, names, aliases, prefixes and typos across the declared online corpus; numeric suggestions require explicit selection, and outages never count as confirmed misses.
- [x] **CAT-04**: Search combines bundled popular metadata, cleared online providers and bounded on-demand index portions, showing scope/completeness, truncation, offline limitations and provider failures.
- [x] **CAT-05**: Restartable builds and versioned manifests produce permitted core/index/pack artifacts with integrity checks and coverage reconciliation; interrupted publication and upgrades preserve the last usable version.
- [x] **CAT-06**: Popular and at most 40 distinct opened Recents work across aliases and restart; opening the 41st evicts owned temporary details/orbits/calculations without deleting installed packs, saved metadata or discoverability.
- [ ] **CAT-07**: Supported launch families provide independently validated positions/events and capability-specific validity: stars/deep-sky, planets/natural satellites, small bodies including hyperbolic cases, and public artificial satellites; unsupported data stays discoverable with explicit capability limits.
- [x] **CAT-08**: Object details load identity immediately and progressively show observer/time-specific position, events and naked-eye observing guidance using real inputs; supported Objects rows show the same local visibility guidance as detail, in a compact rating and viewing window. Verified no window, cloud-blocked windows and missing inputs have distinct states.

### ISS tracking

- [ ] **ISS-01**: ISS, International Space Station and NORAD 25544 resolve to one identity and one Recents slot inside Objects, without a separate tracker tab.
- [ ] **ISS-02**: People see ISS observer-relative altitude, azimuth/direction and range at the shared selected instant; current-time tracking advances locally using validated SGP4 and explicit frame transformations.
- [ ] **ISS-03**: Upcoming ISS passes show local start/peak/end and maximum altitude, distinguish geometric from likely visible passes using illumination/shadow and observer darkness, and disclose missing weather or brightness evidence.
- [ ] **ISS-04**: ISS orbit epoch and retrieval freshness are distinct; stale/missing/malformed/unsupported elements, offline use and manoeuvre uncertainty have explicit handling and independently validated validity limits.

### Screens and forecast acceptance

- [x] **UX-01**: Forecast uses the same nightly sky-state and cause model as Home, rather than the legacy qualitative star-rating logic, and date selection updates the shared context truthfully within actual forecast coverage. Upcoming events covers the seven observing nights after Home’s selected night, grouped by local observing date and rendered with the same rows as Home.
- [x] **UX-02**: Home, graphs, Atmospherics, object details, Forecast, settings, locations, Splash and Terms meet their documented real-data, loading, stale/offline, error, empty, polar/no-night and responsive contracts using existing Astr components. Home replaces Tonight’s highlights with Events of today for the selected observing night, including events after midnight within that night.
- [x] **UX-03**: Legacy verdict/calculation paths are removed only after callers migrate and regression checks pass; interface/source excerpts and narrative documentation match the active paths.

### Device and release qualification

- [ ] **QUAL-01**: First launch, permissions/fallback, place/date races, caches/migrations, provider outages, download interruptions and rollback pass end-to-end qualification on physical Android and iOS devices.
- [ ] **QUAL-02**: Actual devices meet measured launch/search/frame/memory and release-engine timing budgets, with device/build/network provenance and native-dependent skipped tests resolved or explicitly accepted as limitations.
- [ ] **QUAL-03**: Mobile visual walk-through closes the existing open verification item and confirms narrow layouts, large text, screen readers, reduced motion and Red Mode preserve meaning; reviewed screenshots are retained.

### Privacy, packaging and submission

- [ ] **SHIP-01**: The shipped app implements no tracking by removing Clarity and discloses real third-party network/location/diagnostic behaviour accurately in its privacy policy and store declarations.
- [ ] **SHIP-02**: All shipped code, catalogue/zone data, fonts and artwork have verified applicable rights and attribution in NOTICE/release evidence; Satoshi packaging and VIIRS/catalogue permissions are checked explicitly.
- [ ] **SHIP-03**: Clean-checkout production Android and iOS builds use correct release signing, permissions, identifiers and assets, contain no Swiss components or accidental pipeline outputs, and preserve upgrade/recovery behaviour.
- [ ] **SHIP-04**: Finished-screen screenshots, icons, descriptions, age ratings, reviewed terms and current platform disclosures and applicable developer-account/testing prerequisites are satisfied, and the verified builds are submitted to both app stores with submission/review status recorded accurately.

## Cross-phase design acceptance — owner added 2026-10-31

Every requirement also inherits direct design fixes during `$gsd-verify-work`: apply in-scope suggested improvements immediately, keep documentation/code/mirrors aligned and perform necessary change-specific checks in the same session. Do not route design feedback into a separate fix-planning round, execute-phase detour or re-verification/UAT cycle. This owner instruction overrides generic GSD design-fix routing. Record actual fixes and unresolved failures or scope decisions; do not silently defer actionable improvements. Data/engine work reviews affected downstream displays; genuinely non-visual work records why visual changes do not apply.

## Future requirements

- **TWILIGHT-01**: Validated twilight appearance prediction and optional colour illustration in Atmospherics — explicitly deferred; research retained in docs/twilight-model-research.md.
- Camera-based augmented reality overlays remain deferred.
- **PWA-01**: A future installable React PWA, including app routing, service worker/offline behaviour, browser permissions and deployment — far-future scope; current React documentation/components prepare for reuse without claiming a working PWA.
- **EQUIP-01**: Binocular/telescope equipment modes — naked-eye guidance only for this milestone.

## Implemented baseline additions

- [x] **MAP-01**: Interactive Sky Map and sensor-based phone pointing. Implemented on 2026-12-08 with the owner's approval. [Feature contract and evidence](../docs/catalogue-spec.md#13-interactive-sky-map). Physical-device qualification remains under Phase 20 and release packaging, attribution and privacy remain under Phase 21.

## Out of scope

| Feature | Reason |
| --- | --- |
| Repeating completed design-system migration or JPL replacement | Current implementation is the baseline |
| AQI-to-zone multiplier or unvalidated dynamic artificial-skyglow correction | Health AQI does not establish optical scattering or calibrated zone changes |
| ISS notifications, separate tracking tab or background service | Not requested |
| Tracking, accounts, monetisation, tips or donation links | Product remains free and strictly non-commercial |
| Building or shipping the PWA now | Future ambition; maintain working reusable React examples without adding PWA app infrastructure |
| Feature implementation during milestone setup | Owner explicitly requested planning only |

## Traceability

Requirements approved 2026-10-31. Approved roadmap maps every requirement to exactly one owning phase. DOC-01/DOC-02 also apply as completion gates to every phase.

| Requirement | Phase | Status |
| --- | --- | --- |
| DOC-01 | Phase 10 | Complete |
| DOC-02 | Phase 10 | Complete |
| DOC-03 | Phase 10 | Complete |
| RUN-01 | Phase 10 | Complete |
| RUN-02 | Phase 10 | Complete |
| AST-01 | Phase 11 | Complete |
| AST-02 | Phase 11 | Complete |
| AIR-01 | Phase 13 | Complete |
| AIR-02 | Phase 13 | Complete |
| AIR-03 | Phase 13 | Complete |
| AIR-04 | Phase 13 | Complete |
| AIR-05 | Phase 13 | Complete |
| ZREL-01 | Phase 14 | Complete |
| ZREL-02 | Phase 14 | Complete |
| ZREL-03 | Phase 14 | Complete |
| ZREL-04 | Phase 14 | Complete |
| NSKY-01 | Phase 14.1 | Complete |
| NSKY-02 | Phase 14.1 | Complete |
| NSKY-03 | Phase 14.1 | Complete |
| NSKY-04 | Phase 14.1 | Complete |
| AUR-01 | Phase 14.1 | Complete |
| AUR-02 | Phase 14.1 | Complete |
| AUR-03 | Phase 14.1 | Complete |
| CAT-01 | Phase 12 | Partial (SC2 owner-accepted deferral: device probe, O3, O4 open) |
| CAT-02 | Phase 12 | Complete |
| CAT-03 | Phase 18 | Complete |
| CAT-04 | Phase 18 | Complete |
| CAT-05 | Phase 15 | Complete |
| CAT-06 | Phase 15 | Complete |
| CAT-07 | Phase 16 | Pending (satellites deferred, backlog 999.2) |
| CAT-08 | Phase 18 | Complete |
| ISS-01 | Phase 17 | Pending |
| ISS-02 | Phase 17 | Pending |
| ISS-03 | Phase 17 | Pending |
| ISS-04 | Phase 17 | Pending |
| UX-01 | Phase 19 | Complete |
| UX-02 | Phase 19 | Complete |
| UX-03 | Phase 19 | Complete |
| QUAL-01 | Phase 20 | Pending |
| QUAL-02 | Phase 20 | Pending |
| QUAL-03 | Phase 20 | Pending |
| SHIP-01 | Phase 21 | Pending |
| SHIP-02 | Phase 21 | Pending |
| SHIP-03 | Phase 21 | Pending |
| SHIP-04 | Phase 21 | Pending |

**Coverage:** 38 approved requirements; 38 mapped to exactly one owning phase; zero unmapped. No requirement is marked implemented or complete. Final roadmap approved 2026-10-31.

## Definition of done for every implementation step

1. Reconcile the intended change against the applicable authoritative spec and document unresolved assumptions before coding.
2. For UI, document the component/variant on the website first, with working React/TypeScript and Flutter implementations and matching live playgrounds/code tabs for variants, states, tokens and accessibility; implement shared Flutter components and byte-identical mirrors before screen adoption. Read examples from their implementation sources rather than pasting copies. Label browser/platform capability differences explicitly.
3. Implement only the agreed behaviour and update affected APIs, source excerpts, manifests, examples and narrative to match it.
4. Add meaningful acceptance/regression cases. If scientific formulas change, keep all reference ports consistent and verify independent physical accuracy separately.
5. Run the applicable Flutter and website verification sequence, including sync, both site builds, consistency/HTTP checks and visual checks for UI changes. Record actual scope/results.
6. Review docs against implementation for contradictions; record changed files, evidence and remaining limitations in the step summary and handoff.
7. Implement in-scope design feedback directly within each phase’s verify-work, updating shared components and documentation and running necessary change-specific checks in that same session; do not add separate fix-planning or re-verification cycles.
8. Validate the changed React/TypeScript examples with the required website checks and visual review; compare behaviour/state semantics against Flutter and identify any genuine browser limitations rather than claiming unsupported parity.
9. Keep app and website changes in separate scoped commits within the same completed work step; never stage .planning or root CLAUDE.md. A task stays open until both sides and required checks are complete.

*Last updated: 2026-10-31 after approved requirements and the owner’s per-phase design-verification instruction.*
