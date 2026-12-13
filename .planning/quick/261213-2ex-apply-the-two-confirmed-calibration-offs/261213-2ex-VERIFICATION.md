---
phase: quick-261213-2ex
verified: 2026-12-13T12:00:00Z
status: human_needed
score: 7/7 must-haves verified
covered_files:
  - .planning/quick/261213-2ex-apply-the-two-confirmed-calibration-offs/261213-2ex-PLAN.md
  - .planning/quick/261213-2ex-apply-the-two-confirmed-calibration-offs/261213-2ex-SUMMARY.md
  - docs/data/verdict/calibration-decisions.json
  - lib/core/utils/astr_sky_model.dart
  - scripts/astr_sky.py
  - test/fixtures/astr_sky_model.vectors.json
  - website/src/lib/astr-sky.ts
covered_digest: "v3:sha256:ef7a5783ea3871d2101686ab784b1de44bfbdb6e91e6bc7e744d5d1009e27491"
behavior_unverified: 0
overrides_applied: 0
human_verification:
  - test: "Review the moved test inputs (natural_hours r_art 1.25 to 0.6 in 4 vector cases; natural_tracer_test rArt and edgeRArt 1.25 to 0.6; three moon altitudes 20 to 15, 60 to 45, 60 to 40 in sky_verdict_test.dart)"
    expected: "Owner accepts that restoring each test's narrative by moving its input (rather than changing its expectation) is the right call, since the old inputs no longer produce the step the test name promises"
    why_human: "A judgment about test intent. Each new value was reproduced from the Python reference, but moving an input narrows the regime a test covers"
  - test: "Decide whether the sky-verdict-5 to sky-verdict-6 verdict cache key bump (lib/features/dashboard/presentation/providers/sky_verdict_provider.dart) is wanted"
    expected: "Owner confirms the bump. It is not in TASK.md. It is a local cache key string, with no endpoint, Worker or network change"
    why_human: "Scope decision outside the pinned text (the SUMMARY calls it OPEN DECISION B)"
  - test: "Decide whether sky-brightness.mdx and zone-scale.mdx also need the explicit 17 percent and zones 3 and 5 sentences"
    expected: "Those two pages label the calibration and link to /sky-states#calibration, which carries both statements. Owner confirms a cross-link is enough"
    why_human: "TASK.md asks to say the 17 percent and zones 3 and 5 plainly on the pages stating the mapping. The strict reading is every page, the practical reading is the page that owns the mapping"
---

# Quick 261213-2ex: calibration offsets applied. Verification Report

**Goal:** Apply the two confirmed calibration offsets (SQM 0.3104864043054718, chart -0.21063229299089667) as a labelled calibration in the Python reference, Dart and TypeScript models, with shared vectors regenerated from Python and docs first.
**Verified:** 2026-12-13
**Status:** human_needed. Every must-have was verified in the code, and three judgment items remain for the owner. No blocker was found.
**Re-verification:** No, initial verification.

I treated the SUMMARY as claims. I read the code, diffed against BASE 50784cd and re-ran the tests and checks myself.

## Observable truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | The SQM offset is a brightness factor G on the total. r_art = G(n+r)-n, r_eq = G(n+r+b)-1 | VERIFIED | `scripts/astr_sky.py`: `calibrated_ratios` returns `(G(n+r)-n, G b)`. `r_eq = max(0, r_art_cal + b_cal + (n-1))` expands to G(n+r+b)-1. `sqm_effective` subtracts the offset once, on raw ratios. Dart (`calibratedRatios`, `sqmEffective`, `hourQuality`) and TS (`calibratedRatios`, `sqmEffective`, `hourQuality`) are line-for-line equivalent. |
| 2 | The chart offset acts only on the reported limiting-magnitude scale (readout, usable cutoff, star-count utility). It never enters r_eq or any state | VERIFIED | In all three languages `nelm = nelm_sqm + CHART_OFFSET` feeds only `usable` and `utility`. `r_eq` is built from `nelm_sqm` on the haze path and from the calibrated ratios otherwise. `NELM_USABLE_MIN` is untouched. `scripts/calibration_before_after.py::assert_instant_invariance` runs the model on every night hour with the chart offset real against 0 and stops on any difference in state, r_art, b_moon or r_eq. |
| 3 | One `CALIBRATION_ENABLED` switch, shipped true, pinned to `docs/data/verdict/calibration-decisions.json` in all three languages | VERIFIED | Python: `CALIBRATION_ENABLED = True`. Dart: `static const bool calibrationEnabled = true`. TS: `export const CALIBRATION_ENABLED = true`. `test_astr_sky.py` asserts it equals `decisions["enable"]["calibration"]` and the two constants equal `frozenConstants`. Dart and TS check `calibration_constants` in the shared vectors, plus the literal digits. The vectors say `enabled: true`, `sqm_offset_mag 0.3104864043054718`, `chart_offset_mag -0.21063229299089667`. The research scripts' `constants()` path works: my own script ran model_hour with and without it. |
| 4 | State thresholds, zone edges, cloud thresholds, stored zone, zone release, Worker and network paths are unchanged versus BASE | VERIFIED | `git diff 50784cd HEAD --quiet` exits 0 on `cloudflare`, `data`, `docs/data/zones`, `scripts/astr_zone.py`, `lib/core/utils/astr_zone_scale.dart`, `website/src/lib/astr-zone.ts` and `test/fixtures/astr_zone_scale.vectors.json`. The model diffs touch no `CLOUD_*`, `NELM_USABLE_MIN`, `sky_state` or edge constant. `sky_verdict.dart` is unchanged. The only `lib` change besides the model is the cache key string. The regenerate script imports no network module (tested) and no network call was made. |
| 5 | No frozen artifact changed versus BASE | VERIFIED | `git diff --quiet` is clean for preregistration.json, offset-confirmation-prereg.json, acquisition-receipts.json, verdict-check.json, offset-confirmation-results.json, offset-confirmation-aerosol.json, verdict-inputs.csv, exclusions-acquisition.json, verdict_check.py, verdict_prereg.py, verdict_bias_diagnostic.py, astr_zone.py, offset_confirmation_prereg.py and offset_confirmation_score.py. Only three existing script tests changed: `test_astr_sky.py`, `test_verdict_check.py` (one test pinned off plus a calibrated twin) and `test_verdict_prereg.py` (the hash test re-expressed). |
| 6 | The calibrated before/after is published as new labelled post-hoc files only, and its figures are reproducible | VERIFIED | New files: `docs/calibration_before_after.md`, `calibration-before-after.json`, `verdict-check-after.json` (`"label": "post-hoc"`). `calibration_before_after.py --check` exits 0 (byte-identical). `verdict_check.py --check --post-hoc` exits 0. `verdict_check.py --check` refuses by design (model hash) with exit 1. |
| 7 | Docs are honest: calibration not a physical explanation, evidence and limits, 17 percent, zones 3 and 5, false sentence gone, preregistered results are the uncalibrated model at its frozen commit | VERIFIED (with a caveat) | See "Docs honesty" below. The caveat is judgment item 3 in the frontmatter. |

**Score:** 7/7 truths verified, 0 behavior-unverified.

## Independent reproduction of the headline numbers

I wrote my own script (not the project's) that loads the 3,448 kept rows, runs `verdict_check.model_hour` with the switch on and off, and tabulates:

- 573 of 3,448 hours change state (0.1662). Transitions: planetsVisible to fewStars 218, milkyWayVisible to starrySkies 192, starrySkies to planetsVisible 118, fewStars to tooMuchLight 45. This matches the docs.
- Set A (n 1,893): exact 0.4342 to 0.5737, within one 0.9245 to 0.9477. This matches 0.434 to 0.574.
- Set B (n 792 non-cloudy pairs): exact 0.1705 to 0.2172, within one 0.6023 to 0.6843. This matches 0.170 to 0.217.

Night-state measurement (N1 and N2): not circular. `night_effect` builds each night, runs the real model twice (real chart offset against `CHART_OFFSET_MAG` patched to 0 via `constants()`), and compares `night_state`, `best_window`, usable counts. N1 is an estimate on constructed nights at real places and dates, N2 is a synthetic probe, and both are labelled so. The invariance assertion is executed on every hour, so the "0 hours differ" row is enforced rather than just claimed. The docs state that N1 cannot be a real observed night and that the Sun and Moon altitudes come from the airless screening model.

## Required artifacts and wiring

| Artifact | Status | Details |
|----------|--------|---------|
| `scripts/astr_sky.py`, `lib/core/utils/astr_sky_model.dart`, `website/src/lib/astr-sky.ts` | VERIFIED | Substantive, wired. Dart `SkyVerdict` builds from `hourQuality`, so `h.rArt`, `rEq` and `bMoon` are the calibrated values. `why()` measures losses without the offset, so the offset is never counted twice. |
| `docs/data/verdict/calibration-decisions.json` | VERIFIED | Constants, the prereg hash, BASE commit, the four uncalibrated model hashes. Asserted by tests. |
| `test/fixtures/astr_sky_model.vectors.json` (regenerated) and `test/fixtures/astr_sky_model.uncalibrated.vectors.json` | VERIFIED | `regenerate_sky_vectors.py --check` exits 0, so the vectors are exactly what the Python reference produces. The uncalibrated copy's hash equals the preregistered one. |
| Website mirrors (4 files) | VERIFIED | `node website/scripts/sync-source.mjs --check` is ok, 118 copies match. |
| `scripts/calibration_before_after.py`, `regenerate_sky_vectors.py`, `calibration_research_note.md`, two new test files | VERIFIED | Present and passing. |

## Test results (re-run by me)

| Suite | Result |
|-------|--------|
| `flutter test --no-pub` (full) | 2644 passed, 12 skipped, 0 failed |
| Every `scripts/test_*.py` (30 files, run individually) | all exit 0, nothing red. `test_astr_sky.py` 108, `test_verdict_check.py` 68, `test_verdict_prereg.py` 17, `test_calibration_before_after.py` 21, `test_calibration_guards.py` 7 |
| `regenerate_sky_vectors.py --check` | exit 0. Smallest distance from a state-determining ratio to a zone edge is 5.85e-3 (zone 5, 5.14997 against 5.12), so the state assignments are not razor-edge |
| TS vectors (`assertAstrVectors()` run directly after tsc to a scratch dir) | OK |
| `npx tsc --noEmit`, `npm run lint`, `npm run check` (website) | clean, exit 0 |
| `flutter analyze` on the model, sky_verdict, provider and model test | no issues |

I did not re-run `npm run build`, `build:turbo`, the BASE-worktree reproduction of the frozen studies, or a browser render. I rely on the SUMMARY for the BASE-worktree proof, and the claim is plausible because the guards refuse on the live tree exactly as the SUMMARY describes. I did confirm that `verdict_check.py --check` refuses with the model-hash message.

## Changed test expectations: Python-reference reasons and judgment flags

Vector-driven expectations (sqm_effective, aerosol_hours, natural_hours, window cases) all come from the regenerated Python vectors, and the script's `--check` proves it. Every hand-coded expectation I read in the diff carries a Python-reference reason in its comment. I found none that is loosened or lacks a reason.

Judgment calls to flag for the owner. These move the input, not the expectation:

1. **natural_hours r_art 1.25 to 0.6** (2 cases and 2 window cases, table `INPUT_FIXES` in `regenerate_sky_vectors.py`) and **`natural_tracer_test.dart` default `rArt` and `edgeRArt` 1.25 to 0.6**. At the calibrated ratio, 1.25 reads Starry sky at both fluxes, so the "200 sfu crosses a ladder edge" narrative is lost. The input is changed to keep that narrative. This is defensible, but the old input regime (zone ratio 1.25 under calibration) is no longer covered by those cases.
2. **Three moon altitudes in `sky_verdict_test.dart`**: 20 to 15, 60 to 45, 60 to 40. The SUMMARY records the Python result for each. For example, at 60 degrees with a full moon the calibrated clear night has no window at all, since reported nelm is below 3.5 on every hour. This is a real, visible consequence of the chart offset on the usable cutoff, and it is also evidence that bright-moon nights lose usable windows sooner than before.
3. Two further expectation moves that are not input moves: `lightLoss` 0 changed to 0.14579490330785738 (a zone-0 place now has calibrated r_art = G-1 = 0.331, so an unpolluted site no longer reads as zero artificial light). This follows from the pinned design and is worth the owner knowing.

## Docs honesty

- The calibration is labelled "a calibration to Globe at Night reports, not a physical explanation" in the synthesis (4 times), offset_confirmation, verdict_validation, verdict_bias_diagnostic, sky-states, sky-brightness, sky-science and the decisions JSON.
- The evidence and limits are present in `docs/astr_sky_synthesis.md` (lines 455 to 464 and 605 to 607) and `sky-states.mdx#calibration`: gate passed at 0.201 mag on 395 reports, partial prior exposure, zone band 7-9 at 0.301 (above 0.30), only North America (192 cells) and Europe (25 cells) validated and mostly a North American result, 2025 error larger (-0.564 against -0.491), same observer population, integer chart value. The statement that the offset_confirmation conclusions "stand as written" is included.
- The 17 percent statement (573 of 3,448, 16.6 percent) and the four transitions are in the synthesis, offset_confirmation, sky-states and sky-science. The zones 3 and 5 statement is in the synthesis and sky-states. offset_confirmation says a zone 3 place and a zone 5 place change.
- The false sentence "the zone and the verdict never disagree on a moonless night" is gone from both the synthesis and sky-states. The text now says "the verdict can sit one zone worse than the stored zone". The remaining "can never disagree" hits are about two views using the same `sky_state` function, which is true and unrelated. The `conditions-card.mdx` hit is unrelated prose.
- The preregistered results are described as the uncalibrated model at commit 50784cd in offset_confirmation, verdict_validation, verdict_bias_diagnostic, sky-brightness and `calibration_before_after.md`.
- The cause-column hybrid in `verdict-check-after.json` is disclosed (the frozen script passes raw zoneR to `why()` while r_eq is calibrated).
- Set A is stated to be in-sample for the offsets, and the Set B error is stated to remain large ("not a fix").

## Anti-patterns and gaps the SUMMARY did not fully surface

No blockers. Warnings and notes:

1. **Verdict key bump (WARNING, scope):** `sky_verdict_provider.dart` `sky-verdict-5` to `sky-verdict-6`, with `docs/runtime-contracts.md` updated and tests changed. It is not in the pinned TASK text. It is disclosed in the SUMMARY (OPEN DECISION B) and the diff is only a key string with no network effect. It is reasonable, since otherwise cached verdicts from the old model would be shown as the new one. Listed in `human_verification`.
2. **BASE commit reachability (WARNING, durability):** `test_verdict_prereg.py::test_the_calibrated_files_match_their_blobs_at_the_uncalibrated_commit` and the whole reproduction path need commit 50784cd to exist. A squash merge or shallow clone makes that test fail on purpose (it never skips). Any squash-merge of this branch needs the commit recorded elsewhere. This is disclosed in the test's failure message but not as a merge risk in the SUMMARY.
3. **Four frozen studies no longer run on the live tree (by design, disclosed):** `verdict_prereg --check --models`, `verdict_check --check`, `offset_confirmation_prereg --check --inputs` and `offset_confirmation_score --check` refuse on the calibrated tree. The docs say so. The `docs/offset_confirmation.md` text "The four reproduction commands above exit 0" is qualified as "at that commit", so it is not false.
4. **Coverage of the 17 percent and zones 3 and 5 sentences (WARNING, minor):** `sky-brightness.mdx` and `zone-scale.mdx` label the calibration and link to `/sky-states#calibration` but do not repeat the 17 percent sentence. Listed in `human_verification`.
5. **Minor:** the comment in the calibrated twin test in `test_verdict_check.py` says "zone 2" for `zoneR=0.0`, which is cosmetic. The `.planning/state.json` modification and the untracked quick-task directory are outside the task.
6. **Not independently verified by me:** a visual render of the website tables, `npm run build` and `build:turbo`, and the BASE-worktree reproduction. I did verify `tsc`, lint, `npm run check`, the sync check and the TS vectors directly.

## Gaps summary

None blocking. The implementation matches the pinned design in all three languages, the frozen evidence is byte-identical to BASE, the headline numbers reproduce from an independent script, and every suite I ran is green. The remaining items are owner judgments (moved test inputs, the cache key bump, whether a cross-link suffices on two website pages) and one merge-time durability risk (squash and the BASE commit).

---

_Verified: 2026-12-13_
_Verifier: Claude (gsd-verifier)_
