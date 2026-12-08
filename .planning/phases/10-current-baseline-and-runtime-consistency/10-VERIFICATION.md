---
phase: 10-current-baseline-and-runtime-consistency
verified: 2026-12-02T06:25:15Z
status: passed
score: 4/4 roadmap success criteria verified
initial_verified: 2026-11-03T01:00:00Z
initial_status: gaps_found
initial_covered_files:
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-01-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-01-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-02-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-02-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-03-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-03-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-04-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-04-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-05-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-05-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-06-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-06-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-07-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-07-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-08-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-08-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-09-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-09-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-10-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-10-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-11-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-11-SUMMARY.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-12-PLAN.md"
  - ".planning/phases/10-current-baseline-and-runtime-consistency/10-12-SUMMARY.md"
  - "docs/phase-10-reconciliation.md"
  - "docs/runtime-contracts.md"
  - "lib/app/router/night_picker_sheet.dart"
  - "lib/app/router/scaffold_with_nav_bar.dart"
  - "lib/core/design/astr_widgets.dart"
  - "lib/core/providers/observer_input_provider.dart"
  - "lib/features/context/presentation/providers/astr_context_provider.dart"
  - "lib/features/dashboard/presentation/providers/sky_verdict_provider.dart"
  - "lib/features/dashboard/presentation/widgets/conditions_card.dart"
  - "lib/features/forecast/presentation/providers/forecast_provider.dart"
  - "website/content/source/manifest.json"
initial_covered_digest: "v3:sha256:bb0d40367e9e4162e3ff948c1275478a44564d83264bc28d03fb12bbfcdd8b74"
behavior_unverified: 0
overrides_applied: 0
gaps: []
initial_gaps:
  - truth: "SC1 / RUN-01: People switching location/date see results for the correct shared observer (the night they selected)"
    status: failed
    reason: "CR-01 confirmed independently. The shell date stepper and the night picker emit local-midnight dates; updateDate copies hour 0 into the place-zone observer time; every Phase 10 night key (observingFrameDate, noon-to-noon) maps hour < 12 to the PREVIOUS date. The top bar label and the picker row therefore name a different night than the one the Home verdict, highlights, graph and object events are computed for. The Forecast screen selects with a 22:00 sample, so picker 'Today' and Forecast 'Today' select different nights."
    artifacts:
      - path: "lib/app/router/scaffold_with_nav_bar.dart"
        issue: "step() (lines 64-77) builds DateTime(y, m, d + days) with no time of day; pickDate onSelect passes the picker's date-only value straight to updateDate"
      - path: "lib/app/router/night_picker_sheet.dart"
        issue: "onSelect(night) where night = DateUtils.dateOnly(...) (hour 0), unlike ForecastScreen which passes a kForecastNightHour (22:00) sample"
      - path: "lib/features/dashboard/presentation/providers/sky_verdict_provider.dart"
        issue: "observingFrameDate (line 36) returns the previous date for local.hour < 12, so a 00:00 selection resolves to the prior night (correct for the frame; wrong for callers that supply midnight)"
    missing:
      - "Stepper keeps the observer's time of day (or anchors on kForecastNightHour) when stepping; picker rows anchor on the evening of the chosen date, the same rule Forecast rows use"
      - "A regression test that drives step()/NightPickerSheet and asserts observingFrameDate equals the displayed date (current tests only call updateDate with 22:00 or DateTime(2028))"
  - truth: "10-08 S4 / D-18: Retry is offered only for recoverable failures; unsupported coverage is not presented as a transient outage"
    status: partial
    reason: "WR-07 confirmed. ConditionsCard passes onCloudRetry: null for unsupported coverage, but AstrCloudBar always builds _AstrCloudRetry, which renders the literal word 'Retry' (dimmed) with no action. The word still reads as an offered recovery. Same defect in the web counterpart per the review."
    artifacts:
      - path: "lib/core/design/astr_widgets.dart"
        issue: "line 153 builds _AstrCloudRetry(onPressed: onRetry) unconditionally; line 226 always draws Text('Retry')"
      - path: "lib/features/dashboard/presentation/widgets/conditions_card.dart"
        issue: "line 59-62 correctly passes null for unsupported coverage, so the intent is right and the shared widget is the defect"
    missing:
      - "Render the retry control only when onRetry != null, in lib/core/design/astr_widgets.dart, its byte-identical website/content/flutter copy, and app-widgets.tsx"
deferred:
  - truth: "Selectable date range (+/-10 days) and its copy disagree with the retained weather window (about [today-2, today+3))  (WR-02)"
    addressed_in: "Phase 19"
    evidence: "UX-01 (Phase 19): 'date selection updates the shared context truthfully within actual forecast coverage'. Candidate only; not a Phase 10 must-have."
human_verification: []
initial_human_verification:
  - test: "Simulator or device: cold start, OS location permission prompt, disabled services, denial, ten-second timeout, last-known and manual fallback"
    expected: "Distinct GPS-off, denied and timeout recovery; manual search always reachable; no invented place; prompt time does not consume the acquisition budget"
    why_human: "Native Android/iOS prompts cannot be driven by flutter test (WINDOWS.md entry 3)"
  - test: "GPS-off reminder dialog on device: Ignore persists across restart until explicit retry; Understood re-prompts no sooner than 10 minutes; dialog deferred behind pickers"
    expected: "One dialog, Ignore then Understood, durable Ignore, no pressure to enable location, manual selection never contingent on accepting reminders"
    why_human: "Platform back gesture, screen reader announcement and OS large text not run (WINDOWS.md entry 4); also needed for the descriptor-less prohibition about location pressure"
  - test: "Five-minute genuine return: background the app on device for <5 min and >=5 min, with and without an open permission prompt / date picker / location picker"
    expected: "Under five minutes preserves manual place/date; at or above resets to current location/time; interruptions are exempt"
    why_human: "Real lifecycle and OS prompts (WINDOWS.md entry 5); only controlled-clock tests ran"
  - test: "Home, Forecast and object detail at rapid place/date switches on a device or simulator, including loading/partial/unsupported-coverage/offline states"
    expected: "No flash of previous-selection values; partial inputs shown locally; no fabricated clean sky, Zone 1, moonless night or catalogue miss"
    why_human: "RUN-02 end-to-end behaviour across real providers; tests use controlled fakes"
  - test: "Mobile visual review: narrow layout, 200% text, Red Mode, reduced motion, screen reader on startup, dialog, toast, spinner, Home sheets"
    expected: "Meaning preserved in each mode; token-blue ring and startup star static under reduced motion"
    why_human: "WINDOWS.md entries 1, 2, 4, 6; QUAL-03 is Phase 20 but Phase 10 owner acceptance remains open"
  - test: "Browser review of corrected website pages: Graphs altitude example, Icon tile, Nav bar, Spinner, Pressable, graph helper pages, playground controls, keyboard focus, 200% text, Red Mode, reduced motion"
    expected: "Live examples match Flutter states, tokens and accessibility; source tabs populated"
    why_human: "10-12 viewed only /graphs at 1440 wide; DOC-03 acceptance"
  - test: "Judgment prohibitions (10-12 PLAN): (1) GPS recovery must not pressure people to enable location or make manual selection contingent on accepting reminders; (2) presentation must not claim scientific certainty, a current location or a confirmed catalogue miss without evidence"
    expected: "Owner confirms copy and flows on device; both remain flagged unverified-prohibition, human review recommended"
    why_human: "Judgment-tier prohibitions are descriptor-less (status unresolved); no wired enforcement exists, so they are flagged, not passed"
---

# Phase 10 verification

## Final verification — 2026-12-02

The owner confirmed the [simulator checklist](10-UAT.md#2026-12-02-simulator-acceptance) passed. The date picker, stepper and Forecast now select the same observing night, and unsupported coverage omits Retry. The full Flutter suite reported 1,515 passes and 12 skips. The design-system documentation pass was checked against the live React previews, the 17 canonical Flutter files and the 91 app source copies. See [closeout evidence](../../../docs/phase-10-reconciliation.md#closeout--2026-12-02).

DOC-01 through DOC-03 and RUN-01 through RUN-02 are complete. Forecast coverage remains in Phase 19. Physical-device release qualification remains in Phase 20.

## Initial verification — 2026-11-03

**Phase Goal:** Finish the documentation reconciliation and remaining observer/data-state integration without replaying completed UI work.
**Verified:** 2026-11-03
**Status:** gaps_found
**Re-verification:** No, initial verification

## Goal Achievement

The observer-keyed architecture (keys captured before awaits, generation rejection, `CurrentInput`/`settledForKey`, envelopes preserved) is real, wired, and test-backed. The documentation reconciliation is real and mechanically consistent. Two defects in the delivered integration contradict stated must-haves, so the phase goal is not fully achieved: CR-01 (date selection lands on a different night than shown) and WR-07 (a futile "Retry" word is still drawn for unsupported coverage). Neither requires replaying UI work; both are small, local fixes.

### Roadmap Success Criteria (non-negotiable contract)

| # | Success criterion | Status | Evidence |
|---|-------------------|--------|----------|
| SC1 | Switching location/date or returning from permission prompts shows results for the correct shared observer; late replies cannot overwrite the current selection | PARTIAL, FAILED on date | Late-reply rejection and location switching VERIFIED (keyed `CurrentInput`, generation checks, 99 targeted tests pass). Date selection FAILED: CR-01 below |
| SC2 | Home, Forecast and object adapters distinguish missing, partial, stale, offline, corrupt without fabricated defaults | VERIFIED (code and tests); device behaviour human | `settledForKey`/`CurrentInput` used in 23 lib files across dashboard, forecast, catalog; `forecast_envelope_test`, `object_input_state_test`, `conditions_card_test`, `conditions_graph_test`, `highlights_feed_test` pass. One UI blemish (WR-07) |
| SC3 | 14-plan migration and website changes reconciled; docs, examples and manifest agree with code; no legacy UI restored | VERIFIED mechanically; visual acceptance human | `sync-source.mjs --check`: 87 copies match, 0 missing; `astr_widgets/astr_feedback/astr_screen` byte-identical to `website/content/flutter` (cmp); reconciliation ledger present; 10-12 audited identifiers/constructors/usage |
| SC4 | Each task names affected docs/code/mirrors and records checks; no step closes with outstanding docs or falsely reported verification | VERIFIED | 12 SUMMARYs carry coverage blocks; unrun checks left open in `.planning/WINDOWS.md` (6 open entries, none waived); no TBD/FIXME/XXX in lib files changed since baseline `89bc56f` |

### Observable Truths (merged PLAN must_haves, condensed by plan)

| Plan | Truth theme | Status | Evidence |
|------|-------------|--------|----------|
| 10-01 | First-visible-frame cloud replacement; same-input quiet refresh; byte-identical mirrors | VERIFIED | `ObserverInputKey`/`CurrentInput` at `lib/core/providers/observer_input_provider.dart:9,96,150`; `conditions_card_test` passes; cmp identical |
| 10-02 | Typed acquisition outcomes, prompt time excluded from 10 s budget, manual/last-known reachable | VERIFIED (code and controlled tests); device HUMAN | `device_location_service.dart` artifact passes; WR-11 concurrency window recorded as warning |
| 10-03 | Shared dialog/toast, dismissal distinct from Ignore, replace-not-stack | VERIFIED (render tests); platform behaviour HUMAN | artifacts pass; `astr_feedback.dart` mirror identical |
| 10-04 | Five-minute genuine return and interruption exemptions | VERIFIED under controlled clock (`observer_lifecycle_test`, 80 cases pass incl. picker lease); real lifecycle HUMAN | |
| 10-05 | Durable GPS Ignore, coalesced reminders | VERIFIED in code/tests; WR-04 (wedge on non-Exception) and WR-05 (not deferred behind in-shell pushed routes) contradict the "defers behind existing prompt" truth only in edge paths | Warnings, not blockers |
| 10-06 | Token-blue ring, startup star, branded composition | VERIFIED (artifacts, mirrors); visual HUMAN | |
| 10-07 | Real bootstrap readiness, Terms enforced, late result never moves user | VERIFIED | `startup_routing_test` (5 cases) pass |
| 10-08 | Envelope-preserving guidance; Retry only if recoverable | PARTIAL | Gating verified; WR-07 draws Retry label for unsupported coverage |
| 10-09 | Home regions reject old-observer values in first changed frame | VERIFIED | graph/highlights/cards tests pass |
| 10-10 | Forecast availability/identity adapters, no fabricated ratings | VERIFIED; WR-09 (forecast starts at civil date, skipping the night in progress 00:00-12:00) is a warning inconsistent with other keys | |
| 10-11 | Object detail envelopes, observer-keyed events/graph, retry cannot be overwritten | VERIFIED | `object_input_state_test` passes |
| 10-12 | Doc reconciliation, evidence ledger, scoped commits, D-23 preserved | VERIFIED for committed pages; owner-uncommitted pages not independently committed (by owner design) | |

**Score:** 3 of 4 roadmap criteria verified, SC1 failed in part. 0 behavior-unverified (no behavior-dependent truth was left on presence alone; device-only items are routed to human verification below).

### Independent CR-01 assessment (as requested)

Confirmed by code reading, not by the review text:

- `scaffold_with_nav_bar.dart:66-67`: `next = DateTime(selectedDate.year, selectedDate.month, selectedDate.day + days)` (hour 0).
- `night_picker_sheet.dart:26-29`: rows use `DateUtils.dateOnly(...)`, `onSelect(night)` (hour 0).
- `astr_context_provider.dart:225-236`: `updateDate` rebuilds a `TZDateTime` from the supplied hour/minute/second, so hour 0 persists, and `isCurrentTime` becomes false.
- `sky_verdict_provider.dart:36`: `DateTime.utc(local.year, local.month, local.hour < 12 ? local.day - 1 : local.day)`. Every night-keyed provider (verdict, highlights, home facts, object graph, rise/set) uses this frame.
- `forecast_screen.dart:~193` and `forecast_provider.dart:49` select with `kForecastNightHour = 22`, so Forecast "Today" and picker "Today" select different nights.
- Test gap: all `updateDate` test calls use 22:00 or `DateTime(2028)`; no test drives the stepper or `NightPickerSheet` through to `observingFrameDate`.
- Provenance: the date-only stepper predates Phase 10 (blame: Oct 11-13), but the noon-to-noon frame keyed on the selected instant is Phase 10 work (10-08/10-09/10-11). The defect is therefore introduced at the Phase 10 integration seam and falls inside RUN-01 ("changing ... date" must satisfy the shared observer contract) and SC1 ("results for the correct shared observer").

Verdict: contradicts SC1/RUN-01. Reported as a gap (BLOCKER for marking RUN-01 complete), not hidden. It does not invalidate the superseded-reply guarantees (stale results are still rejected); it concerns which night a correct, non-stale selection resolves to.

### Required Artifacts

`verify.artifacts` passed for all 12 plans (every declared artifact exists and meets its pattern). `verify.key-links` could not evaluate because the plans declare descriptive, non-file `from` values; links were checked manually instead (keyed projection into `ConditionsCard`, `SmartLaunchController`, lifecycle owner, bootstrap to readiness: present and consumed per grep and passing tests). Not a failure of wiring.

### Behavioral Spot-Checks

| Behavior | Command | Result | Status |
|----------|---------|--------|--------|
| Cloud first-frame race, lifecycle, forecast envelope, object input, startup routing, graph, highlights | `flutter test` over 7 named files | 99 passed, 0 failed | PASS |
| Source mirror integrity | `node website/scripts/sync-source.mjs --check` | 87 match, 0 absent | PASS |
| Canonical vs app mirrors | `cmp lib/core/design/{astr_widgets,astr_feedback,astr_screen}.dart website/content/flutter/...` | identical | PASS |
| Debt markers | grep TBD/FIXME/XXX over lib files changed since 89bc56f | none | PASS |
| Full suite (orchestrator, not re-run) | flutter test | 1205 passed, 12 skipped, 0 failed, taken from orchestrator and 10-12 | NOT RE-RUN BY VERIFIER |
| Analyzer (orchestrator, not re-run) | flutter analyze lib test | 0 errors | NOT RE-RUN BY VERIFIER |

### Requirements Coverage

All five IDs in PLAN frontmatter appear in REQUIREMENTS.md, and REQUIREMENTS.md maps no additional ID to Phase 10 (no orphans).

| Requirement | Source | Assessment | Status |
|-------------|--------|------------|--------|
| DOC-01 | 10-01..10-12 | Docs, canonical Flutter, mirrors and working React agree for touched components (87 copies match; byte-identical cmp; 10-12 audits). Browser review of corrected pages not done; WR-12/IN-05 sit in owner-uncommitted web code | SATISFIED on automated evidence; marked Complete in REQUIREMENTS.md, acceptable |
| DOC-02 | 10-01..10-12 | Real results recorded; unrun checks left open (WINDOWS.md 6 open, none waived); .planning not staged | SATISFIED; marked Complete, acceptable |
| DOC-03 | 10-12 | Page-by-page reconciliation exists and is mechanically consistent; no legacy UI restored (sync check); visual and browser acceptance not performed; owner-untracked pages remain uncommitted | NEEDS HUMAN (documentation evidence supports it; leave Pending until browser review) |
| RUN-01 | 10-02, 10-04, 10-05, 10-07 | Location switching, late-reply rejection, open/resume, permission, manual fallback and current-time behaviour have code and controlled tests. Date change is wrong at the stepper/picker (CR-01); updateDate drops place-name resolution and pending persistence (WR-01) | BLOCKED by CR-01; do not mark Complete |
| RUN-02 | 10-08..10-11 | Envelope/provenance distinctions preserved across Home, Forecast, object details; no fabricated defaults found in sampled paths. Blemishes: WR-07 (futile Retry word), WR-09 (Forecast skips night in progress). Device-level confirmation outstanding | SATISFIED in code, with one PARTIAL (WR-07); NEEDS HUMAN for end-to-end; leave Pending until WR-07 fixed |

### Anti-Patterns Found

| File | Line | Pattern | Severity | Impact |
|------|------|---------|----------|--------|
| lib/app/router/scaffold_with_nav_bar.dart | 64-77, 80-98 | date-only selection into a noon-to-noon frame (CR-01) | BLOCKER | wrong night for stepper and picker |
| lib/core/design/astr_widgets.dart | 153, 226 | Retry label drawn with null callback (WR-07) | WARNING | futile control for unsupported coverage |
| lib/features/context/presentation/providers/astr_context_provider.dart | 237 vs 306, 321 | `updateDate` bumps place generation, discarding reverse-geocode and queued persist (WR-01, confirmed) | WARNING | place name missing, last location not saved after a quick date tap |
| lib/features/forecast/presentation/providers/forecast_provider.dart | 40 | civil date instead of `observingFrameDate` (WR-09, confirmed) | WARNING | Forecast omits the night in progress before noon |
| lib/features/dashboard/presentation/providers/sky_verdict_provider.dart | 152 | `DateTime.now()` bypasses observer clock (WR-08, confirmed by grep) | WARNING | verdict "now" not injectable |
| lib/app/router/scaffold_with_nav_bar.dart | 27, 65, 81 | +/-10-day range/copy vs weather retention; phone date vs observer date (WR-02, WR-03) | WARNING | misleading copy, spurious toast; WR-02 candidate for Phase 19 |
| gps_reminder_provider / gps_recovery_host | 213-239, 51-60 | WR-04, WR-05 | WARNING | not independently re-traced by verifier; accepted from review for edge paths |

The other review findings (WR-06, WR-10, WR-11, WR-12, IN-01..06) were not independently re-traced; they are carried in `10-REVIEW-DISPOSITION.md` (all 19 still `open`) and none contradicts a must-have beyond those listed above.

### Human Verification Required

See the `human_verification` frontmatter list (7 items): device GPS/permission flows, GPS-off reminder lifecycle, five-minute return, end-to-end Home/Forecast/object data states, mobile visual review (200% text, Red Mode, reduced motion), browser review of corrected documentation pages, and the two judgment-tier prohibitions (flagged unverified-prohibition, human review recommended; they are not passed). These map to open `.planning/WINDOWS.md` entries 1 to 6.

### Gaps Summary

1. **CR-01 (BLOCKER, RUN-01/SC1):** fix the stepper and picker so the selected night equals the displayed night (keep time of day, or anchor on the 22:00 evening like Forecast), and add a test that drives `step()`/`NightPickerSheet` to `observingFrameDate`. Small, local change; can ship with the design-fix-in-verify-work rule (D-23).
2. **WR-07 (WARNING, RUN-02/10-08):** render Retry only when a callback exists, in Dart, the byte-identical website copy and the TSX counterpart.
3. Recommended with the same fix: WR-01 (separate place generation from date change) and WR-09 (use `observingFrameDate` in the Forecast key), since both bear on observer consistency.

After these are closed, RUN-01 and RUN-02 can be marked Complete once the device and simulator items are run or accepted as open limitations in WINDOWS.md. DOC-03 remains Pending until the browser review of the corrected pages. DOC-01 and DOC-02 Complete markings are supported.

---

_Verified: 2026-11-03T01:00:00Z_
_Verifier: Claude (gsd-verifier)_
