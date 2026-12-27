---
phase: "19"
slug: "forecast-and-migrated-screen-acceptance"
status: draft
nyquist_compliant: false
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
| 19-xx | TBD | TBD | UX-01 | — | Forecast row for the selected night equals Home's state and cause; beyond-coverage night shows `--:--`, one pill, not selectable | provider + widget | `flutter test test/features/forecast` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-01 | T-19 oversized response | Window ±10, request params, air-quality cap raised not removed, old cache refills, bounds clamp | unit | `flutter test test/features/dashboard/data test/features/context test/app/router` | ✅ partial | ⬜ pending |
| 19-xx | TBD | TBD | UX-01 | — | Upcoming events +1..+7 civil offsets across DST, chronological groups, empty period vs source failure vs no night vs unsupported date | unit + widget | `flutter test test/features/events` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | — | Events of today: post-midnight ownership, remaining window, disjoint two-target windows, Too cloudy vs weather missing vs Not visible, informational, restricted contacts | unit + widget | `flutter test test/features/events test/features/dashboard/presentation/pages/home_screen_test.dart` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | T-19 deep-link | Map button: supported navigates, unsupported toasts, objectless has no button | widget | `flutter test test/features/events/presentation` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | — | Calendar: ±10 selectable, ±11 not, clamp on rollover and observer change | widget | `flutter test test/app/router test/features/context` | ✅ partial | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | — | Screen matrix by applicable state, 200% text, Red Mode | widget | per-screen test files | ✅/❌ per cell | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | — | New components and options: event row, list, day row, titleMaxLines, tone, decorative | widget + website | `flutter test test/core/design`; `cd website && npm run check` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-02 | T-19 unlicensed data | Event times vs independent references within declared tolerance; meteor table validated on load | fixture validator | `dart run scripts/ephemeris/validate_events_<type>.dart` | ❌ W0 | ⬜ pending |
| 19-xx | TBD | TBD | UX-03 | — | Zero remaining callers before each deletion; regression green; docs, manifest and excerpts match | grep + test + website | `rg` caller commands, `flutter test`, `node website/scripts/sync-source.mjs --check` | ✅ | ⬜ pending |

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

- [ ] All tasks have `<automated>` verify or Wave 0 dependencies
- [ ] Sampling continuity: no 3 consecutive tasks without automated verify
- [ ] Wave 0 covers all MISSING references
- [ ] No watch-mode flags
- [ ] Feedback latency < 30s
- [ ] `nyquist_compliant: true` set in frontmatter

**Approval:** pending
