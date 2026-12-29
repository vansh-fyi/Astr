---
phase: "19"
slug: "forecast-and-migrated-screen-acceptance"
status: draft
nyquist_compliant: true
wave_0_complete: false
created: "2026-12-28"
---

# Phase 19 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution. Source: `19-RESEARCH.md` § Validation Architecture.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | `flutter_test` (Flutter 3.35.1) with `mocktail`/`mockito`/`riverpod_test`; website `node scripts/check-docs.mjs`; scientific parity vectors in Python/Dart/TS |
| **Config file** | `analysis_options.yaml`, `lint_rules.yaml`, `website/scripts/check-docs.mjs` (no new framework) |
| **Quick run command** | `flutter test <touched test files>` (forecast, night-picker and night-date suites: 55 tests, about 4 s) |
| **Full suite command** | `flutter test` and `flutter analyze` (gate on no new findings) plus `cd website && npm run sync && npm run check` when a design-system or mirrored source file changed |
| **Estimated runtime** | quick about 30 s; full suite several minutes |

---

## Sampling Rate

- **After every task commit:** `flutter test` on the touched suites and the `\bColors\.` / hex / numeric-size token guard on touched files
- **After every plan wave:** `flutter test test/features test/app test/core/design`, `flutter analyze`, website sync and check when needed
- **Before `/gsd-verify-work`:** full `flutter test`, `flutter analyze`, full website verification order, screenshots reviewed
- **Max feedback latency:** 30 seconds

---

## Per-Task Verification Map

Task IDs are filled in by the planner; rows below are the requirement-level contract.

| Task ID | Plan | Wave | Requirement | Threat Ref | Secure Behavior | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|------------|-----------------|-----------|-------------------|-------------|--------|
| 19-01-T1/T2 | 19-01 | 1 | UX-01, UX-02 | T-19-01 | Shared bounds, clamp on update, place change and rollover; plus 10 selectable, plus 11 not | unit + widget | `flutter test --no-pub test/features/context test/app/router` | partial; new cases in plan | pending |
| 19-05-T1/T2 | 19-05 | 2 | UX-01 | T-19-02, T-19-03 | Window plus or minus 10, request params, air-quality cap raised not removed, old cache refills | unit | `flutter test --no-pub test/features/context test/features/dashboard test/core/providers test/features/forecast` | partial; new cases in plan | pending |
| 19-02-T1..T3 | 19-02 | 1 | UX-02 | T-19-04 | titleMaxLines, tone, decorative: defaults unchanged, options mirrored | widget + website | `flutter test --no-pub test/core/design`; full website order | Wave 0 in plan | pending |
| 19-06-T2, 19-08-T2, 19-12-T2 | 19-06, 19-08, 19-12 | 2-4 | UX-01, UX-02 | T-19-05, T-19-06, T-19-07 | Event row, list with date column, forecast day row: states, narrow, 200 percent text | widget + website | `flutter test --no-pub test/core/design`; full website order | Wave 0 in plan | pending |
| 19-03-T1..T4 | 19-03 | 1 | UX-02 | T-19-08, T-19-09 | Spike evidence, verified wheels, mechanism decision | file check + import smoke | `test "$(rg -c '^## ...' 19-EPHEMERIS-SPIKE.md)" = 6`; `/tmp/astr-spice-validation/bin/python -c "import spiceypy, numpy, erfa"` | Wave 0 in plan | pending |
| 19-31-T1 | 19-31 | 1 | UX-02 | T-19-37 | The six suites that pin the Earth-rotation and time-scale ends derive their boundaries from the two constants and still pass before any constant moves | unit | `flutter test --no-pub test/features/astronomy/data/fixed_sky_observing_test.dart test/features/catalog/data/services test/features/dashboard/presentation/widgets/moon_mini_card_test.dart test/features/sky_map/sky_map_test.dart` | in plan | pending |
| 19-09-T1/T2 | 19-09 | 4 | UX-02 | T-19-10 | Coverage ends equal the evidence the owner's mechanism supports (keep-current only when the spike found none); ledger test; engine boundary test; runtime contract states the ends | unit | `flutter test --no-pub test/features/astronomy test/features/catalog/data/services` | Wave 0 in plan | pending |
| 19-32-T1/T2 | 19-32 | 5 | UX-01, UX-02 | T-19-38 | Narrative documents and pages state the ledger's ends and the plus or minus 10 range | docs + website | `rg -q astronomy-phase-19-extension docs/astronomy-replacement.md` and the full website order | in plan | pending |
| 19-04-T1..T3 | 19-04 | 1 | UX-01, UX-02 | T-19-11 | Ownership across midnight, DST, polar; four distinct states; D-18 exclusion | unit | `flutter test --no-pub test/features/events/domain` | Wave 0 in plan | pending |
| 19-30-T1/T2 | 19-30 | 1 | UX-02 | T-19-13 | Extracted geometry returns identical results; scan and refine are bounded and every failure mode is typed | unit | `flutter test --no-pub test/features/astronomy/data/jpl_astro_engine_test.dart test/core/engine/ephemeris test/features/events/data/scan_refine_test.dart` | in plan | pending |
| 19-07, 19-11, 19-17, 19-20, 19-21, 19-34, 19-22, 19-35 | event source plans | 2-10 | UX-02 | T-19-12, T-19-14 to T-19-19, T-19-36 | Event times vs independent references within declared tolerances; a solar eclipse is registered only after its rule exists; meteor table validated on load and shipped only when cleared | fixture validator + unit | `dart run scripts/ephemeris/validate_events_astronomical.dart`, `validate_events_geometry.dart`, `validate_events_eclipse.dart` | Wave 0 in plan | pending |
| 19-10-T1..T3 | 19-10 | 3 | UX-01 | T-19-21 | Forecast row for the selected night equals Home's state and cause; no stale rows; bounded work | provider | `flutter test --no-pub test/features/dashboard/presentation/providers/night_keyed_inputs_test.dart` | Wave 0 in plan | pending |
| 19-13, 19-14, 19-15 | 19-13, 19-14, 19-15 | 4-5 | UX-01, UX-02 | T-19-20, T-19-22, T-19-23 | Beyond-coverage astronomical state; event evaluation distinct outcomes; Events of today and Upcoming events keyed and distinct states | provider | `flutter test --no-pub test/features/events test/features/dashboard/presentation/providers` | Wave 0 in plan | pending |
| 19-16-T1/T2, 19-18-T2, 19-19-T2, 19-23-T1 | 19-16, 19-18, 19-19, 19-23 | 6-9 | UX-01, UX-02 | T-19-24, T-19-25, T-19-27, T-19-35 | Home swap, map control navigates or toasts, Forecast rows selectable only when covered, Upcoming events | widget | `flutter test --no-pub test/features/events test/features/forecast test/features/dashboard/presentation/pages/home_screen_test.dart` | Wave 0 in plan | pending |
| 19-16-T2, 19-19-T3 | 19-16, 19-19 | 6, 8 | UX-03 | T-19-26, T-19-28 | Zero remaining callers before each deletion, in the plan that migrates the last caller; regression green; docs, manifest and excerpts match | grep + test + website | `test -z "$(rg -l ...)"`, `flutter test --no-pub`, `node website/scripts/sync-source.mjs --check` | in plan | pending |
| 19-24..19-28 | acceptance plans | 4-10 | UX-02 | T-19-29 to T-19-33 | Screen matrix by applicable state, narrow width, 200 percent text, token guard, Red Mode captures | widget + manual | per-screen test files and the `rg` token guard in each plan | Wave 0 in plan | pending |
| 19-33-T1 | 19-33 | 11 | UX-01, UX-02, UX-03 | T-19-39 | Website component and science pages and excerpts match the finished code | website | the website order | in plan | pending |
| 19-29-T3 | 19-29 | 12 | UX-01, UX-02, UX-03 | T-19-34 | Full analyze, full test, mirrors, validators, website order, gate ledger | full | `flutter analyze && flutter test --no-pub` and the website order | in plan | pending |
| 19-36-T1 | 19-36 | gap closure 1 | UX-01 | T-19-40 | The window ends at local noon of plus 11, the horizon counts from the place's civil date, plus 10 is rated and selectable, a night with missing hours is not | unit + provider + widget | `flutter test --no-pub test/features/context/domain/observer_timezone_test.dart test/features/dashboard/presentation/providers/night_sky_state_test.dart test/features/forecast/presentation/forecast_night_rows_test.dart` | existing files; new cases in plan | pending |
| 19-36-T2 | 19-36 | gap closure 1 | UX-01 | T-19-40, T-19-41 | Caches keep 516 hours, an entry of the older window reads partial and is refilled once, the skipped plus 10 test runs | repository + widget | `flutter test --no-pub test/features/dashboard test/features/forecast test/features/context test/features/events test/core/providers` | existing files; new cases in plan | pending |
| 19-36-T3 | 19-36 | gap closure 1 | UX-03 | T-19-40 | Comments, the contract and three pages state the window the code has | website | `node website/scripts/sync-source.mjs --check` and the website order | in plan | pending |
| 19-37-T1 | 19-37 | gap closure 1 | UX-02 | T-19-43 | The owner answers four questions; five rows are recorded; nothing is assumed | owner gate | none (blocking human decision) | n/a | pending |
| 19-37-T2 | 19-37 | gap closure 1 | UX-02 | T-19-42, T-19-44 | Add location tells a failed search from an empty one in the owner's words; a late older answer is dropped | widget + manual | `flutter test --no-pub test/features/profile` | existing files; new cases in plan | pending |
| 19-37-T3 | 19-37 | gap closure 1 | UX-02 | T-19-43, T-19-44 | A failed write on Terms is said, consent stays not given; the Splash row matches its contract | widget + website | `flutter test --no-pub test/features/splash test/features/profile test/app/router test/navigation` and the website order | existing files; new cases in plan | pending |
| 19-38-T1/T2 | 19-38 | gap closure 2 | UX-02 | T-19-45, T-19-46 | No Retry for an hour the request can never return, whether it is missing or the fetch throws, also for the late hours of plus 4; the words are unchanged | unit + provider + widget | `flutter test --no-pub test/features/dashboard test/features/catalog/presentation/providers` | existing files; new cases in plan | pending |
| 19-38-T3 | 19-38 | gap closure 2 | UX-02 | T-19-45 | The contract and the page state when a Retry is offered | website | the website order | in plan | pending |
| 19-39-T1 | 19-39 | gap closure 2 | UX-02 | T-19-47, T-19-48 | A failed read of the saved places is an error on both screens, and a place can still be saved | widget | `flutter test --no-pub test/features/profile test/features/context` | existing files; new cases in plan | pending |
| 19-39-T2 | 19-39 | gap closure 2 | UX-02 | T-19-47 | The Objects status and spinner do not overflow at five heights at 320 wide and 200 percent, and do not move where they fit | widget + website | `flutter test --no-pub test/features/catalog/presentation/screens` and the website order | existing files; new cases in plan | pending |
| 19-40-T1/T2 | 19-40 | gap closure 2 | UX-02 | T-19-49, T-19-50 | Time cells and the card pair in the owner's form, unchanged at normal text on a phone, measured with the real Satoshi files; mirrors byte for byte | widget + mirror + website | `cmp website/content/flutter/astr_widgets.dart lib/core/design/astr_widgets.dart && flutter test --no-pub test/core/design test/features/dashboard/presentation` and the website order | existing files; new cases in plan | pending |
| 19-40-T3 | 19-40 | gap closure 2 | UX-02 | T-19-50 | Home, or the one component the owner did not accept as it is, at 320 wide and 200 percent and at 390 and 150 percent | widget + manual | `flutter test --no-pub test/features/dashboard test/core/design` | existing files; new cases in plan | pending |
| 19-41-T1 | 19-41 | gap closure 3 | UX-01, UX-02, UX-03 | T-19-51 | The whole suite, the analyzer on lib, the mirrors and the website order on the final tree | full | `flutter test --no-pub`, `flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings lib` and the website order | in plan | pending |
| 19-41-T2 | 19-41 | gap closure 3 | UX-01, UX-02 | T-19-53 | Every changed screen seen in the state its finding was about, plain and under Red Mode, with fake sources | manual | the evidence file names the simulator; the tree is clean | in plan | pending |
| 19-41-T3 | 19-41 | gap closure 3 | UX-03 | T-19-52 | The handoff, next steps, defect register and review ledger agree with the code; an override exists only for an owner's acceptance and cannot match the whole gap 2 truth | ledger check | `rg` counts of the fixed rows in `.planning/WINDOWS.md` and `19-REVIEW-DISPOSITION.md` | in plan | pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] `test/features/events/**` — domain ownership, DST, polar, common window, provider keys, widgets (UX-01, UX-02)
- [ ] Shared test support extracting the `Observer` fixture from `tonight_highlights_provider_test.dart` before the highlights deletion
- [ ] Event fixture generators and validators under `scripts/ephemeris/` plus `docs/data/events-*.json`, with predeclared tolerances
- [ ] Night-keyed verdict test (Forecast equals Home for the selected night)
- [ ] Window and range tests: `weatherWindow` ±10, request parameters (update `open_meteo_air_quality_service_test.dart:55-56`, `aerosol_tracer_test.dart:30-31`), `maxHours`, old-cache refill, bounds helper, context clamp
- [ ] New component tests under `test/core/design/`
- [ ] Token guard command using `\bColors\.`
- [ ] `spiceypy` offline install (checkpoint) if SPICE-generated fixtures are used
- [ ] Ephemeris coverage extension tests past 2027-02-27 (owner decision D-20)

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Screens at phone and narrow width under Red Mode | UX-02 | Visual review is required by CLAUDE.md | Run on the iPhone 17 Pro simulator (select the UDID explicitly, two share the name), screenshot each screen at both widths, view with Red Mode on |
| Meteor-shower source clearance | UX-02 | Owner action, legal | Owner chooses and clears a source with recorded terms before showers ship |
| Python tooling install for fixtures | UX-02 | Supply-chain check | Offline-wheel procedure in `docs/astronomy-replacement.md` |

---

## Validation Sign-Off

- [x] All tasks have `<automated>` verify or Wave 0 dependencies
- [x] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 30s
- [x] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
