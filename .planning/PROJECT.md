# Astr

## What This Is

Astr is a free, open-source Flutter stargazing app for iOS and Android. It helps people assess the sky for a shared location and observing time, understand the limiting conditions, discover astronomical objects and plan naked-eye observation. The current work completes the existing app for store submission; it does not repeat the completed design-system migration or JPL replacement.

## Core Value

Know instantly whether tonight's sky is worth going outside — and if not, know why.

## Current Milestone: v1.1 Launch Completion

**Goal:** Close the remaining scientific, catalogue, runtime, presentation and release gaps from the actual current baseline, adding ISS tracking and air quality in sky state, then prepare and submit the app to both stores.

`v1.1` is an internal planning identifier, not a claim of a prior store release or a decision to change the app's `1.0.0+1` package version. Older GSD records are superseded planning history, not current implementation authority. Scope was confirmed in conversation on 2026-10-31; all 38 requirements were approved on 2026-10-31; the final roadmap, including subsequent design-workflow and React documentation clarifications, was approved on 2026-10-31. Planning alone does not authorise feature implementation, deployment or submission.

**Target features:**
- Scientifically validated zone data and remaining astronomy/runtime contracts.
- Extensive catalogue discovery, data delivery, observing support and cache lifecycle.
- ISS observer-relative tracking and pass predictions inside Objects.
- AOD550-based sky state/observing quality, with a separate labelled AQI badge and Atmospherics readout; no AQI-to-zone conversion.
- Shared nightly sky-state logic across Home/Forecast and acceptance of already migrated screens.
- Physical-device qualification, privacy/licences/signing, listings and store submission.
- Documentation, scientific references, website React/TypeScript components and Flutter code, live examples, source mirrors and verification evidence updated together at every step.

## Requirements

### Existing implementation baseline

These are built capabilities with the evidence below, not blanket scientific/device acceptance:
- JPL DE442s backend is active through the existing engine providers; Swiss Ephemeris has been removed.
- ✓ Astronomy contract (AST-01, AST-02) — Phase 11, 2026-12-06: one typed site-qualified observing interface and provider; typed absence, indeterminacy, unsupported date, height requirement and recoverable failure reach every caller; CSPICE model comparison published with per-operation date and height limits (verification 64/64, UAT 54/54).
- Four-tab shell, Home, graphs, sheets, Objects/detail, Forecast, Settings, location management, Splash and Terms use shared Astr components.
- **Interactive Sky Map (MAP-01)** — implemented on 2026-12-08 following owner approval. The centre nav action opens a full-screen map with phone pointing, manual pan and zoom, constellation artwork, object search and tracking, and Wikipedia trivia. See the [implementation and qualification boundaries](../docs/catalogue-spec.md#13-interactive-sky-map).
- Fourteen design-system migration plans completed at `89bc56f`; legacy UI token aliases were removed and the token guard allow-list is empty.
- Shared observer selection, observing-night handling and weather/zone data envelopes exist; remaining integrations still need acceptance.
- Red Mode and token mirrors have automated coverage. The full migration's recorded baseline is 887 passing tests, 12 skips, zero failures and 545 analysis findings with zero errors; these historical results were not rerun for milestone planning.

- ✓ Natural sky and aurora chance (NSKY-01–04, AUR-01–03) — Phase 14.1, 2026-12-14. Solar-cycle airglow is part of the sky verdict. Eligible places have a separate NOAA Kp-based aurora indicator. The validation report publishes the original preregistered result and the later calibration separately. [Verification](phases/14.1-natural-sky-and-aurora-chance/14.1-VERIFICATION.md).

- ✓ Forecast and migrated-screen acceptance (UX-01, UX-02, UX-03) — Phase 19, 2026-12-31. Forecast and Home share one nightly sky state, both show celestial events, and the owner passed the UAT after eight gaps were fixed directly. Physical-device evidence stays with Phase 20. [Changes after UAT](phases/19-forecast-and-migrated-screen-acceptance/19-POST-UAT-CHANGES.md).

### Active

- [ ] Requirements in REQUIREMENTS.md: remaining release work only, with precise completion evidence.
- [ ] Documentation/implementation agreement is required for every task and phase, with no deferred documentation cleanup.
- [ ] Existing mobile visual acceptance and scientific/source/capacity gates remain open until verified.

### Out of Scope

- Twilight appearance prediction, ML acquisition/training and physical colour previews — owner deferred.
- Camera-based AR overlays and binocular/telescope equipment modes — later release.
- A full React PWA — far-future scope; working reusable React documentation/components are required now, not PWA infrastructure.
- New accounts, tracking, monetisation, donation links or social features — incompatible with current product scope.
- Rebuilding completed UI/JPL foundations — retain and qualify existing work.
- AQI-driven baseline zone changes or unvalidated dynamic artificial-skyglow correction — AQI is not an optical scattering measurement.
- ISS notifications or a new background tracking service — not requested.

## Context and Authority

Follow docs/next-steps.md (especially section 11), docs/runtime-contracts.md, website/AGENTS.md and docs/session-handoff.md, with the owner's latest explicit decisions taking precedence. The handoff and old GSD files contain historical checkpoints: check code and the quick-task summaries before replaying any task.

Current remaining-code evidence: the catalogue repository still serves a static list; the zone cache identifies its dataset as legacy-unversioned; Clarity is present; Android release signing still selects the debug key. Air quality and ISS tracking are planned, not implemented.

The website has extensive pre-existing uncommitted documentation/component changes. Preserve and reconcile these during execution; do not overwrite them or claim that the documentation pass has been accepted. `.planning/quick/261012-p4h-full-app-redesign-onto-design-system/SUMMARY.md` and its 14 summaries establish the completed UI work. WINDOWS entry 1 records the open device visual walk-through.

## Constraints

- **Implementation:** Flutter/Riverpod/GoRouter in place; no new app rewrite.
- **Design:** website page → shared Flutter component in content/flutter → byte-identical lib/core/design mirror → screen. Existing tokens and component contracts are binding.
- **Science:** distinguish implementation parity from physical accuracy; document assumptions, input provenance and validity. Missing data cannot imply clean air, a clear sky or non-existence. Separately, an absent cell in the validated global zone table is implicit Zone 1 (a dark site, by owner decision of 2026-11-07); transport failure, timeout, offline and server errors stay unavailable and do not yield Zone 1.
- **Scope:** extensive catalogue discovery remains a launch requirement. Sky Map search uses the map's own data and coverage. Naked-eye guidance only.
- **Cost:** strictly non-commercial, no catalogue server and no operating cost beyond store fees. Resolve measured delivery limits; alerts are not spending caps.
- **Git:** app and website changes use separate scoped commits; never stage root CLAUDE.md or .planning. commit_docs remains false. Preserve existing working-tree edits.
- **Completion:** each implementation step includes affected docs, code, tests, source mirrors and real verification; a skipped check stays explicitly unrun and open.
- **Design acceptance:** implement in-scope design improvements directly during each phase’s verify-work, updating docs/code and running necessary change-specific checks in the same session. No separate design fix-planning or re-verification loop; no deferred polish backlog. This owner clarification overrides generic GSD design-fix routing.

## Key Decisions

| Decision | Rationale | Status |
| --- | --- | --- |
| Reconstruct the baseline from current code and authoritative docs | Old milestone state predates major completed work | Confirmed by owner |
| Launch Completion covers remaining release gaps plus ISS and AOD/AQI | Finish the current product without replaying completed work | Requirements and final roadmap approved; phase work not started |
| AOD affects sky state, AQI is displayed separately, baseline zone stays fixed | Optical inputs and a health index have different meanings | Confirmed by owner |
| Documentation and implementation must match at every step | Prevent another disconnected documentation backlog | Confirmed by owner |
| Design fixes are implemented directly during verify-work | Keep docs/code aligned in the same session; avoid separate fix-planning and re-verification cycles | Confirmed by owner |
| Working React/TypeScript examples alongside Flutter docs | Reusable, tested component groundwork for a far-future PWA; no PWA build in this milestone | Confirmed by owner |
| Earth-rotation support ends 2027-02-27 and is a published product limit | From that date topocentric results read Date not supported until a newer NAIF/IERS comparison ships | Recorded Phase 11; extension still open |
| Screen chrome from Phase 11 UAT: screen header 34 above / 21 below, title centred, header controls on the 21 margin; tab screens scroll their header away with an optional pinned strip; the shell clips pages 13 inside the nav bar | Owner direction during verify-work, implemented website-first | Confirmed by owner 2026-12-06 |
| Twilight deferred | No validated distributable model selected; owner chose to defer | Confirmed by owner |
| Interactive Sky Map in the current app | The owner approved bringing the map forward on 2026-12-08 | Implemented baseline; device and release qualification remain open |
| zr-20261210-legacy-1 is the launch zone dataset | Owner accepted the live release with its published measured accuracy and limits; docs describe the live release only (UAT 2026-12-11) | Confirmed by owner |

| Use solar-cycle airglow and a Kp-based aurora indicator | The natural-sky evidence supported the airglow term. Aurora chance follows the accepted eligibility, forecast age and viewing-note rules. | Accepted in Phase 14.1 UAT. Airglow constants and aurora chance levels remain unvalidated for Astr. |

## Evolution

At each phase transition update implemented capabilities, remaining requirements, verification evidence and material decisions. At milestone boundaries review scope and actual implementation; preserve superseded plans as history without claiming shipment. Update this document when facts change.

---
*Last updated: 2026-12-31 after Phase 19*
