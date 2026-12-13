---
phase: quick-261213-2ex
plan: 01
status: complete
subsystem: sky-model-calibration
tags: [calibration, python-reference, dart, typescript, shared-vectors, docs-first, post-hoc]
requirements: [QUICK-261213-2ex]
progress: "Tasks 1, 2 and 3 complete; every gate green"
plan_head_before: 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6
plan_head_after: 660b29593d1ce858011565421869672b2f1eed20
commits: 8
actuals:
  tasks: 3
  commits: 8
---

# Quick 261213-2ex: the two confirmed calibration offsets applied as a labelled calibration

Python reference, Dart and TypeScript models at parity on shared regenerated vectors behind one switch
(`CALIBRATION_ENABLED`, shipped true), docs and website pages first, the preregistered evidence untouched and still
reproducible at BASE, and the calibrated before/after published as new labelled post-hoc files. All three tasks are done
and every gate is green; the headline results are in "Final results" at the end.

## Task 1: docs first, Python reference behind CALIBRATION_ENABLED, regenerated vectors

BASE is 50784cd7724b7f61b68ab7e933a9a4ed3cb03ea6 (HEAD at start; the four preregistered model blobs still hashed to the
recorded values, so BASE stands).

### Commits

| # | Hash | Subject |
|---|------|---------|
| 1 | f9273c9 | docs(quick-261213-2ex): document the sky model calibration before any code |
| 2 | 0dd3f78 | docs(website): state the sky model calibration, its evidence and its limits |
| 3 | f21e816 | feat(quick-261213-2ex): apply the two confirmed calibration offsets behind CALIBRATION_ENABLED |

Order followed: docs (commit 1), website pages (commit 2), RED tests, GREEN code, regenerated vectors, commit 3.
Commit 1 and 2 were made before any code changed; `npm --prefix website run check` and
`scripts/test_zone_docs_consistency.py` passed before them.

### Baseline (Step 0) and final statuses

Baseline at BASE: every scripts/test_*.py exited 0 (28 files), `verdict_check.py --check` exit 0,
`verdict_prereg.py --check --models` exit 0. The uncalibrated copy was taken before any edit and its sha256 is
`59a3b391081abbaffe726917a755d92d82295e4ae127bcfe85d976a5e7c577b1`, equal to the value in
docs/data/verdict/preregistration.json (read only).

After Task 1: every scripts/test_*.py exits 0 except ONE, as decided:
`scripts/test_verdict_prereg.py` `ModelHashTests.test_the_committed_model_files_still_match` (ERROR, a PreregError naming
scripts/astr_sky.py; Task 3 re-expresses it). No other test is red.

### RED (Step 2)

`scripts/test_astr_sky.py` extended first, run against the unchanged model: 104 of 108 tests errored. 100 with
`AttributeError: astr_sky does not have the attribute 'CALIBRATION_ENABLED'`, 2 with `ModuleNotFoundError:
regenerate_sky_vectors`, the rest `KeyError` on the missing `calibration_*` vector sections. After GREEN: 108 of 108 pass.

### Vector-driven tests now run twice

SkyModel, Aerosol and NaturalTerm test classes became mixins run in two configurations: switch on against the
regenerated vectors, switch patched off (unittest.mock.patch.object) against
test/fixtures/astr_sky_model.uncalibrated.vectors.json. The four hand-coded identities keep their old form in
`UncalibratedIdentitiesTest` (switch off) and have calibrated twins in `CalibrationTest`
(test_no_aerosol_loss_keeps_r_eq_exact_and_nelm_falls_by_the_loss, test_haze_can_flip_usable,
test_r_eq_carries_the_natural_deviation, test_omitted_natural_is_bit_identical). The haze twin uses (r 0.1, b 38) with
reported nelm 3.5109 (usable, then unusable at 1.0 mag of haze); the original inputs (b 40) now flip usable at zero
haze through the chart offset alone and are the "chart offset only" vector case.

New tests (CalibrationTest and RegenerationScriptTest): the nine representative zones (only zones 3 and 5 change, with
their calibrated ratios 1.5358 and 5.1500), the uncalibrated copy hash, hour_quality identities, calibrated_ratios,
the chart offset never reaches a state (16,200-hour grid, at least one usable flip), the utility factor 10^(0.48 o_chart),
r_eq with haze uses the limiting magnitude without the chart offset, why() unchanged (vectors why, aerosol_why and
natural_why are equal to the uncalibrated ones), constants equal the frozen constants, calibration-decisions.json and
the vectors, the regenerate script imports no network module and writes one file (VECTORS_PATH), the committed vectors
equal the reference output, and the uncalibrated copy round-trips byte for byte with the switch off.

### GREEN (scripts/astr_sky.py) and the decisions file

Added `CALIBRATION_ENABLED = True`, `SQM_OFFSET_MAG`, `CHART_OFFSET_MAG` (digits equal frozenConstants),
`sqm_brightness_factor()`, `calibrated_ratios()`, a private `_sqm_without_offset()`, the offset in `sqm_effective`,
the reported nelm in `hour_quality`, and `why()` measuring losses without the offset. With the switch off every path
branches (no zero is added), and the uncalibrated vectors reproduce byte for byte. Created
docs/data/verdict/calibration-decisions.json (enable, constants, frozenSource with the prereg hash, BASE commit, the four
model file hashes, the vectors copy hash, label, evidence, limits, rule).

### Regeneration (scripts/regenerate_sky_vectors.py --write, then --check, then --diff)

The file is written only by the script; `--check` exits 0 after `--write`. Smallest relative distance between any
state-determining ratio and a zone edge: 5.85e-3 (calibration_zone_states zone 5, 5.14997 against 5.12), far above the
1e-9 refusal threshold. Round trip: `recompute` of the uncalibrated copy with the switch off equals the copy byte for
byte.

Every changed existing row (section / case: field old -> new, reason: the SQM offset lowers sqm by 0.3105, nelm and
r_eq follow from the calibrated total; a state moves only where the calibrated r_eq crosses an edge):

- sqm_effective / 5 rows: sqm 22.0 -> 21.6895, 21.2474 -> 20.9369, 20.4949 -> 20.1844, 21.4629 -> 21.1524, 17.9419 -> 17.6314 (minus 0.3105 each)
- aerosol_hours / zone 3 moonless, AOD at the reference: nelm 6.282 -> 5.9007; r_eq 0.9 -> 1.529; state milkyWayVisible -> starrySkies
- aerosol_hours / zone 3 moonless, AOD 0.15: nelm 6.1734 -> 5.7922; r_eq 1.284 -> 2.0068 (state starrySkies both)
- aerosol_hours / zone 1 moonless, AOD 0.30: nelm 6.3059 -> 5.9458; r_eq 0.8225 -> 1.3491; state milkyWayVisible -> starrySkies
- aerosol_hours / zone 1 moonless, AOD 0.60: nelm 5.9802 -> 5.6201; r_eq 2.1146 -> 2.9088
- aerosol_hours / zone 1 moonless, AOD 0.03: nelm 6.5773 -> 6.2172; r_eq 0.1 -> 0.4642
- aerosol_hours / zone 1 full moon 40, AOD 0.60 is unusable: nelm 3.3652 -> 2.8912; r_eq 74.9816 -> 98.9515 (still unusable, narrative holds)
- aerosol_hours / zone 1 half moon 40, AOD 0.30: nelm 5.4183 -> 5.0028; r_eq 5.9932 -> 8.1575
- aerosol_hours / zone 1 full moon 40, AOD at the reference: nelm 4.3027 -> 3.8367; r_eq 26.4078 -> 35.4811 (still usable)
- aerosol_hours / not dark, AOD 0.30: nelm 6.3059 -> 5.9458; r_eq 0.8225 -> 1.3491
- natural_hours / zone 1, natural 1.0: INPUT r_art 1.25 -> 0.6; sqm 21.1195 -> 21.1792; nelm 6.1824 -> 6.0046; r_eq 1.25 -> 1.1297
- natural_hours / zone 1, natural at 200 sfu: the state is worse: INPUT r_art 1.25 -> 0.6; sqm 21.0267 -> 21.0508; nelm 6.1306 -> 5.9335; r_eq 1.4509 -> 1.3971
- natural_hours / natural exactly 1.0 equals the hour with no natural term: sqm 21.1439 -> 20.8335; nelm 6.1959 -> 5.809; r_eq 1.2 -> 1.9283; state milkyWayVisible -> starrySkies
- natural_hours / dark site, quiet sun: sqm 22.0956 -> 21.7852; nelm 6.6674 -> 6.3144; r_eq 0.0 -> 0.2188
- natural_hours / zone 3 with a moon, natural at 150 sfu: sqm 21.1168 -> 20.8063; nelm 6.1809 -> 5.7931; r_eq 1.2557 -> 2.0024; state milkyWayVisible -> starrySkies
- natural_hours / aerosol loss and natural at 200 sfu: sqm 21.7144 -> 21.4039; nelm 6.2196 -> 5.8529; r_eq 1.1141 -> 1.7313; state milkyWayVisible -> starrySkies
- natural_hours / aerosol loss and natural 1.0: sqm 21.8965 -> 21.586; nelm 6.3059 -> 5.9458; r_eq 0.8225 -> 1.3491; state milkyWayVisible -> starrySkies
- natural_hours / not dark: sqm 21.7144 -> 21.4039; nelm 6.491 -> 6.1244; r_eq 0.3009 -> 0.7316
- natural_hours window_cases / zone 1 night at 129 sfu and zone 1 night at 200 sfu: worse state: INPUT r_art 1.25 -> 0.6 on all 8 hours each; expected window and state unchanged (milkyWayVisible at 129 sfu, starrySkies at 200 sfu)

Unchanged expectations (as the prototype predicted): sky_state, night_state, best_window, instant_state, aerosol_night_state,
why, aerosol_why, natural_why, moon_hours and the constants. New sections: calibration_constants, calibration_ratios (8
cases), calibration_zone_states (9 cases), calibration_hours (9 cases: two haze, two chart-offset-only, two zone 9
boundary, a no-light zone 1, a natural-term moon case and a not-dark case).

Input changes (the only edits to inputs, table INPUT_FIXES in the script, applied by `regenerate()` and never by
`recompute()`): the two natural_hours cases and the two natural_hours window cases moved r_art from 1.25 to 0.6. Reason:
their narrative is "the hour sits just under a ladder edge and the 200 sfu flux crosses it". At the calibrated ratio the
old 1.25 reads Starry sky at both fluxes (calibrated r_eq 1.995 and 2.2625), so `test_a_flux_moves_the_state_at_a_ladder_edge`
and the "worse state" night would have lost their meaning. At 0.6 the calibrated r_eq is 1.1297 (zone 3, Milky Way) at
129 sfu and 1.3971 (zone 4, Starry sky) at 200 sfu, crossing the 1.28 edge.

### Test outcome changes versus the decided list

- scripts/test_astr_sky.py: all outcomes as decided; test_numeric_tables (sqm_effective rows), test_aerosol_hours,
  test_natural_hours and test_natural_hours_window_cases are driven by the regenerated rows and pass in both configurations.
- scripts/test_verdict_check.py: exactly one edit, as decided. `ModelHourTests.test_a_dark_clear_unpolluted_sky_gives_the_reference_limiting_magnitude`
  pins `vc.constants({"CALIBRATION_ENABLED": False})` (expected 6.6247, the 22.0 sky NELM), and a calibrated twin
  `test_a_dark_clear_unpolluted_sky_gives_the_calibrated_limiting_magnitude` asserts sqm 22.0 minus the SQM offset, nelm =
  nelm_from_sqm(that sqm) plus the chart offset = 6.268284214 (the plan's 6.2683), state milkyWayVisible, cause none.
  This also adds `import astr_zone` to the test file.
- scripts/test_verdict_prereg.py: the one expected red test, untouched (Task 3).
- Differences from the decided list: none.

### Reproduced measured numbers

Using `verdict_check.model_hour` with and without `verdict_check.constants({"CALIBRATION_ENABLED": False})` over the
3448 non-excluded frozen hours (read-only, scratchpad script):

- 573 of 3448 hours change state (0.166); by stored zone band 1-3 208 of 914, 4-6 132 of 1360, 7-9 233 of 1174.
- Transitions: planetsVisible to fewStars 218, milkyWayVisible to starrySkies 192, starrySkies to planetsVisible 118,
  fewStars to tooMuchLight 45.
- Usable flag flips on 130 hours; mean limiting-magnitude change -0.425 (range -0.49 to -0.36).

All equal the plan's acceptance numbers. (The state-agreement ladder tables, the night-state measurement and the
post-hoc files are Task 3.)

### Frozen artifacts

`git diff --quiet 50784cd -- ` over preregistration.json, offset-confirmation-prereg.json, acquisition-receipts.json,
verdict-check.json, offset-confirmation-results.json, offset-confirmation-aerosol.json, verdict-inputs.csv,
exclusions-acquisition.json, scripts/astr_zone.py, scripts/verdict_check.py, scripts/verdict_prereg.py,
scripts/verdict_bias_diagnostic.py, cloudflare and data exits 0.

Captured refusals on the calibrated tree (by design):
- `verdict_check.py --check`: `verdict check refused to run: CheckError: model file scripts/astr_sky.py changed since the preregistration (recorded 3da19d3a..., now 9e2326e7...)`
- `verdict_prereg.py --check --models`: `preregistration check failed: model file scripts/astr_sky.py changed since the preregistration (recorded 3da19d3a..., now 9e2326e7...)`

### Docs-first content

docs/astr_sky_synthesis.md (version 1.3; section 2 calibration subsection with the equation, section 7 reported nelm,
section 8 "Calibration" with the nine-zone table, 573 of 3448, the chart offset and the usable cutoff stated plainly and
pointing at docs/calibration_before_after.md, the old coincidence claim replaced; section 10 worked-example table recomputed
by the calibrated reference; sections 13 and 15), docs/astr_zone_scale.md, docs/offset_confirmation.md,
docs/verdict_bias_diagnostic.md, docs/verdict_validation.md and docs/runtime-contracts.md (sky-verdict-6), and the four
website pages (sky-states with a new Calibration section, sky-brightness, sky-science, zone-scale). The paragraph-scoped
search for "never disagree" and "zone and the verdict" finds nothing in either file. Two forward references are dangling
until Task 3 writes the files: docs/calibration_before_after.md and scripts/calibration_research_note.md.

### Deviations from the plan

1. [Rule 2 - correctness] Section 10 of docs/astr_sky_synthesis.md (worked-example table) and a clause in
   website/content/sky-brightness.mdx (SQM_eff "stays the physical sky brightness") would have stated pre-calibration
   numbers; both were updated in Task 1 (computed from a scratch prototype that reproduces the old table exactly), not
   deferred. The remaining website cells and 6.2 / 5.5 statements stay for Task 2 as planned.
2. Four natural_hours inputs moved (see "Input changes"), as the plan allowed for a narrative that stopped being true.
3. Docs reference `docs/calibration_before_after.md` and `scripts/calibration_research_note.md` before they exist
   (both are Task 3 outputs by plan).

Not done in Task 1 by design: Dart and TypeScript ports, the sky-verdict-6 code change, the sync script, the
post-hoc files, test_verdict_prereg re-expression, calibration guards test, final gates.

## Self-Check (Task 1)

- FOUND: scripts/regenerate_sky_vectors.py, docs/data/verdict/calibration-decisions.json, test/fixtures/astr_sky_model.uncalibrated.vectors.json
- FOUND commits f9273c9, 0dd3f78, f21e816
- `regenerate_sky_vectors.py --check` exit 0; `test_astr_sky.py` 108 of 108 OK

## Task 2: Dart and TypeScript ports at parity, mirrors by the sync script, website in its own commit

Task 2 base is f21e816 (Task 1 head). Both languages reproduce the Python reference on the regenerated vectors: same
states, windows and usable flags on every row, numbers inside the vectors' tolerances. No tolerance, vector, check or hash
was edited.

### Commits

| # | Hash | Subject |
|---|------|---------|
| 4 | 76fac2c | feat(quick-261213-2ex): Dart sky model calibration at parity with the Python reference (root: model, key bump, tests) |
| 5 | 46b975a | feat(website): TypeScript sky model calibration at parity, demos on the calibrated hour (website only, includes the four mirrors) |

Order followed in each language: tests first and seen RED, then the port. Dart RED: the new group failed to compile
(`Member not found: 'sqmBrightnessFactor'`, `calibrationEnabled`), and on the unchanged model the regenerated vectors failed
5 existing tests (numeric tables, aerosol hours, natural hours, natural window cases, natural_tracer vector test). TypeScript
RED: `npx tsc --noEmit` failed on `sky.CALIBRATION_ENABLED`, `SQM_OFFSET_MAG`, `CHART_OFFSET_MAG`, `sqmBrightnessFactor`,
`calibratedRatios` (sky-vectors.ts extended and the mirrors synced before the port was applied). GREEN: the port, then
`assertAstrVectors()` executed directly (tsc to a scratch dir, node) printed OK, and both builds render the pages that call it.

### Dart (lib/core/utils/astr_sky_model.dart)

Added `calibrationEnabled` (const true), `sqmOffsetMag`, `chartOffsetMag` (the frozen digits), static getter
`sqmBrightnessFactor`, `calibratedRatios(rArt, bMoon, {natural})` returning a `(double, double)` record, a private
`_sqmWithoutOffset`, the offset in `sqmEffective` (branch, never adds a zero), the changed `hourQuality` (reported nelm =
nelmSqm + chart offset, usable and utility from it, `rArt` and `bMoon` of the SkyHour carry the calibrated ratios, `rEq`
from the calibrated sum or from nelmSqm, never the chart-shifted value), and `why()` using the offset-free helper. SkyHour
and class doc comments updated. `skyState`, cloud, window, `nelmUsableMin`, zone files, `sky_verdict.dart` logic and every
widget are untouched (git diff vs BASE shows no changed threshold; the only match for `nelmUsableMin` in the diff is a doc
comment). `sky_verdict_provider.dart`: `sky-verdict-5` to `sky-verdict-6` (OPEN DECISION B). `grep sky-verdict-5 lib test`
finds nothing.

New Dart group `calibration (2026-12-13)` in test/core/utils/astr_sky_model_test.dart (9 tests, mirrors CalibrationTest):
constants equal `calibration_constants` and the frozen digits; `calibratedRatios` equals every `calibration_ratios` row; the
nine `calibration_zone_states` rows under the shipped switch (only zones 3 and 5 change); `hourQuality` equals every
`calibration_hours` row field by field; hour identities (offset once, chart offset on the reported scale); chart offset never
reaches a ratio, a state or r_eq (grid, at least one usable flip); utility carries 10^(0.48 o_chart); r_eq with haze excludes
the chart offset; why() carries no offset.

### Dart and website expectations that changed, one by one, with the Python value that justifies each

The vector-driven Dart groups (numeric tables, aerosol hours, natural hours, natural window cases, natural_tracer vector
test) needed no code change: they read the regenerated rows, which Python wrote.

Hand-coded identities in test/core/utils/astr_sky_model_test.dart (calibrated twins of the Python ones):

1. aerosols / `without aerosol loss rEq is exactly rArt + bMoon and sqm is never dimmed`: old `h0.rEq == 0.9 + 0.3` is now
   `h0.rEq == G (1 + 0.9 + 0.3) - 1` and `== h0.rArt + h0.bMoon` (Python test_no_aerosol_loss_keeps_r_eq_exact...: r_eq =
   G*2.2-1 = 1.9283). The old trailing usable checks moved to the new test below.
2. new test `haze can flip usable at the reported cutoff` (Python test_haze_can_flip_usable): (rArt 0.1, bMoon 38) reported
   nelm 3.5109 usable, unusable at 1.0 mag of haze; the old pair (bMoon 40) is now unusable with no haze at all (reported
   nelm 3.4644, the vectors' "chart offset only" case).
3. natural / `rEq carries the natural deviation and is never negative`: old `0.9+0.3+0.2` and `0.9+0.3-0.5` are now
   `G (1.2+0.9+0.3) - 1` and `G (0.5+0.9+0.3) - 1` (Python test_r_eq_carries_the_natural_deviation); the third check (0.0)
   is unchanged.
4. natural / `omitting natural is bit-identical to natural 1`: `a.rEq == 0.9 + 0.3` is now `a.rEq == a.rArt + a.bMoon` (the
   calibrated keys; Python test_omitted_natural_is_bit_identical).

Other Dart tests changed (each has no vector row, so the Python reference was run on the same inputs):

5. test/features/dashboard/domain/logic/natural_tracer_test.dart, default `rArt` 1.25 to 0.6 (affects `a 200 sfu night is
   strictly worse...`, which expects Milky Way at 129 sfu). Python night_state on the same 12-hour night: rArt 1.25 gives
   starrySkies at 129 and 200 sfu (r_eq 1.9949 and 2.2623), rArt 0.6 gives milkyWayVisible at 129 (r_eq 1.1297) and
   starrySkies at 200 (1.3971). Same narrative fix as the four natural_hours vector inputs of Task 1.
6. same file, `a quiet 60 sfu sun ... never beats the natural limit`: `darkest.sqm > 22.0` and `<= 22 - 2.5 log10(0.5)` become
   `> 22.0 - o_sqm` and `<= 22 - 2.5 log10(0.5) - o_sqm`. Python sqm_effective(0, natural=natural_term(60)) = 21.88271359569453
   (the Dart value), the convention less the offset is 21.6895, the floor 22.4421.
7. test/features/dashboard/domain/logic/sky_verdict_test.dart, `a hazy moonless night at a dark site...names haze`:
   `lightLoss == 0` becomes `closeTo(0.14579490330785738)`. A zone ratio of 0 is a calibrated r_art of G - 1 = 0.331; Python
   why() on the same hour means gives light_loss 0.14579490330785738 (below the 0.25 naming threshold, cause still haze).
8. same file, `moon up at 20 degrees: a modest haze takes the state from planets to few stars` renamed `moon up at 15
   degrees` with moon 20 to 15. Python: at 20 degrees the calibrated night is fewStars at AOD 0.05 and 0.15 (the step is
   gone); at 15 degrees it is planetsVisible at 0.05 and fewStars at 0.15.
9. same file, `a bright high moon: the clear night keeps its window and hazy hours remove it`, moon 60 to 45 degrees.
   Python: at 60 degrees the calibrated night has no window at 0.05 or 0.15; at 45 degrees window (2, 10) at 0.05 and none at
   0.15, cause moon at 0.15.
10. same file, `hazy hours near a high moon drop out of the window and shorten it`, late-moon altitude 60 to 40 degrees.
    Python: at 60 degrees the clear night already loses the two moonlit hours (window (2, 8)); at 40 degrees the window is
    (2, 10) at AOD 0.05 and (2, 8) at 0.15.
11. same file, `200 sfu is strictly worse than 129 sfu for a Zone 1 night near a ladder edge`, `edgeRArt` 1.25 to 0.6 (same
    Python values as item 5).
12. test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart: header comment, the assertion near line
    745, the test name near line 960 and its assertion, `sky-verdict-5` to `sky-verdict-6` (OPEN DECISION B).

Items 8 to 11 and 5 restore the narrative of a test by moving its input to a value the Python reference computes. The
alternative, keeping the input and changing the expectation to the new Python value, would leave tests whose names promise a
step that no longer exists; the orchestrator accepted the same move for the four vector inputs. No expectation was loosened.
No website page text had to change for these.

### TypeScript and website

- `website/src/lib/astr-sky.ts`: `CALIBRATION_ENABLED`, `SQM_OFFSET_MAG`, `CHART_OFFSET_MAG`, `sqmBrightnessFactor()`,
  `calibratedRatios()` (returns a pair), private `sqmWithoutOffset`, calibrated `sqmEffective`, `hourQuality`, `why`; doc
  comments updated.
- `website/src/lib/sky-vectors.ts`: checks `calibration_constants`, `calibration_ratios`, `calibration_zone_states` (only
  zones 3 and 5 change), `calibration_hours`, the hour identities, r_eq with haze without the chart offset and why() without
  the offset. One hand expectation rewritten: `omitted natural leaves r_eq exactly r_art + b_moon` now compares with the
  calibrated hour keys (same reason as Dart item 4). All existing checks stay and run against the regenerated rows.
- Consumers: `sky-tables.tsx` moon-by-site table now takes state, sky brightness and limiting magnitude from
  `hourQuality(true, cloud, r, b)` (state from `skyState(cloud, h.rArt, h.rEq)`, nelm = reported value); the haze table and
  natural table keep their calls. `sky-calculators.tsx` state and cause from the hour's calibrated ratios. `science.tsx`
  night summary feeds `why` the hour means of rArt, bMoon and rEq; the moon chart reads sky brightness and the reported nelm
  from `hourQuality`; its dashed state guides stay at `sqmFromRatio(edge)` because a calibrated state edge sits at exactly
  that brightness on the calibrated scale (checked algebraically: total (1+E)/G gives 22 - 2.5 log10(1+E)).
  The unused `nelmFromSqm` import was removed.
- Page prose: Task 1 already carries the 6.2 / 5.5 statements and says the reported limiting magnitudes sit about 0.4 mag
  below them; the worked-example sentence in sky-brightness.mdx (a high full moon takes a pristine site to about a zone 8
  city) still holds on the calibrated numbers (zone 1 full moon 70 degrees reported nelm 3.20 against zone 8 no moon 3.72).
  No mdx edit was needed in Task 2.
- Mirrors: only `node website/scripts/sync-source.mjs` (run once), exactly the four manifest files changed
  (`astr_sky.py`, `astr_sky_model.dart`, `astr_sky_model.vectors.json`, `sky_verdict_provider.dart`), then `--check`.

### Results (real runs)

- `flutter test --no-pub` (full suite): 2644 passed, 12 skipped (pre-existing), 0 failed. astr_sky_model_test.dart 36 to 46
  tests. Suite total before my additions 2634 passed (derived: 2644 minus the 10 tests added; not run at BASE). Between the
  port and the test edits the suite showed 6 failures (items 6, 7, 8, 9, 10 and 11 above; item 5 was applied before that run), all resolved by the listed edits.
- `flutter analyze --no-pub` on lib/core/utils/astr_sky_model.dart, sky_verdict.dart, sky_verdict_provider.dart and the five
  touched tests: BASE baseline 2 infos (sky_verdict_provider_test.dart directives_ordering, lines 26 and 28); now 3 infos,
  the same two plus `sky_verdict_test.dart:5 directives_ordering`, which exists at BASE (not in the plan's baseline file
  list; I did not touch its imports). No new finding. One new info from my own test (redundant argument) was fixed.
- Python: every scripts/test_*.py exits 0 (28 files) except `scripts/test_verdict_prereg.py` `ModelHashTests.
  test_the_committed_model_files_still_match` (PreregError naming scripts/astr_sky.py, the Task 3 test).
  `scripts/regenerate_sky_vectors.py --check` exit 0.
- `node website/scripts/sync-source.mjs --check`: ok, 118 copies match. In website/: `npx tsc --noEmit` clean, `npm run lint`
  clean, `npm run check` exit 0, `npm run build` exit 0, `npm run build:turbo` exit 0. `npm run check -- --http prod`: not run
  (no production server). Not looked at in a browser: the tables render, but no screenshot was taken.
- Frozen artifacts, zone files, Worker and data: `git diff --quiet 50784cd --` over the Task 1 frozen list plus
  `lib/core/utils/astr_zone_scale.dart`, `website/src/lib/astr-zone.ts`, `test/fixtures/astr_zone_scale.vectors.json`,
  `cloudflare`, `data`, `docs/data/zones` exits 0. `git worktree list`: only the main checkout.

### Deviations (Task 2)

1. [Rule 1 - expected calibration consequence] Eleven existing Dart tests changed, listed above with the Python value for each;
   items 5, 8, 9, 10, 11 move an input to restore the test's narrative (flagged for the owner), items 6 and 7 move an
   expectation to the calibrated value.
2. The analyzer baseline file list in the plan omits `sky_verdict_test.dart` and `natural_tracer_test.dart`, which I touched; I
   analyzed them too (no new finding).

Not done by design (Task 3): frozen-evidence handling and the BASE worktree proof, `calibration_before_after.py`, the guards
test, `test_verdict_prereg.py` re-expression, the night-state measurement, the post-hoc files and the final gates.
(All done in Task 3, below.)

## Task 3: frozen-evidence handling, the post-hoc before/after with the night-state measurement, the guards, final gates

Task 3 base is 46b975a (Task 2 head), a retry of an executor that was cut off before changing anything.

### Commits

| # | Hash | Subject |
|---|------|---------|
| 6 | 01cb1c6 | feat(quick-261213-2ex): post-hoc calibrated before/after, night-state measurement and the diagnostic guards (root: the script, its two test files, the research note, the re-expressed prereg test, calibration-before-after.json, docs/calibration_before_after.md with `git add -f`, the three docs that cite the figures) |
| 7 | 145fcb3 | feat(quick-261213-2ex): labelled post-hoc verdict check on the calibrated model (docs/data/verdict/verdict-check-after.json) |
| 8 | 660b295 | docs(website): state the measured night-state effect of the chart offset (website/content/sky-states.mdx only) |

Whole task, BASE..HEAD: 8 commits (f9273c9, 0dd3f78, f21e816, 76fac2c, 46b975a, 01cb1c6, 145fcb3, 660b295).

### Step 1: the guard reading and the frozen-evidence proof

Read from the code: `verdict_check.constants()` only sets attributes of the imported module, but
`verdict_prereg.verify_model_unchanged` pins the BYTES of four files and runs in `guards()` before any model call (skipped
only with `--post-hoc`); `offset_confirmation_prereg.verify_inputs_unchanged` and the scorer call the same guard with no
post-hoc path and also pin `scripts/verdict_bias_diagnostic.py`. So the preferred path (frozen studies running the
uncalibrated model through the switch with `--check` verifiable on the live tree) is impossible without editing a frozen
file. The owner's fallback, the labelled `--post-hoc` path, needs no frozen-file edit and is what was used.

Reproduced on a worktree of BASE (one shell invocation: `mktemp -d` outside the repo, an EXIT trap that removes the
symlink, runs `git worktree remove --force`, `git worktree prune` and `rm -rf` of the directory; the checkout's own
`scripts/.venv/bin/python` by absolute path). All six exit 0 at BASE:

- `verdict_prereg.py --check --models` 0 (prints df9fb5ae...), `verdict_check.py --check` 0 ("byte-identical to a fresh
  run (A 1893, B 1555 reports)"), `offset_confirmation_prereg.py --check --inputs` 0,
  `zone_ground/offset_confirmation_inputs.py --check` 0, `offset_confirmation_score.py --check` 0,
  `offset_confirmation_score.py --check-report` 0.

On the calibrated live tree the same commands:

| Command | Live tree |
|---|---|
| `verdict_prereg.py --check --models` | exit 1, "model file scripts/astr_sky.py changed since the preregistration (recorded 3da19d3a..., now 9e2326e7...)" |
| `verdict_check.py --check` | exit 1, same message ("verdict check refused to run: CheckError") |
| `offset_confirmation_prereg.py --check --inputs` | exit 1, same message |
| `offset_confirmation_score.py --check` | exit 1, same message ("scoring stopped") |
| `zone_ground/offset_confirmation_inputs.py --check` | exit 0 ("ok"; it does not read the model) |
| `offset_confirmation_score.py --check-report` | exit 0 ("ok") |

So four frozen studies reproduce on BASE and refuse on the calibrated tree by design; two read no model and pass on both.
Afterwards `git worktree list` shows only the main checkout and the temporary directory is gone (the main data/ tree
was untouched: no file newer than the model, same 2,734 files). Every frozen file is byte-identical to BASE
(`git diff --quiet 50784cd --` over all of P-5, the three offset-confirmation scripts, `verdict_check.py`,
`verdict_prereg.py`, `verdict_bias_diagnostic.py`, `astr_zone.py`, `astr_zone_scale.dart`, `astr-zone.ts`, the zone
vectors, `cloudflare`, `data`, `docs/data/zones`: exit 0).

### Tests first (RED), then the code

- `scripts/test_calibration_before_after.py` (21 tests) written first and seen RED (`ModuleNotFoundError:
  calibration_before_after`). One of my own expectations (min/max of a three-pair limiting-magnitude change) was wrong and
  was fixed in the test before the script went in, not the script. Final: 21 of 21 pass.
- `scripts/test_calibration_guards.py` (7 tests): the research-note test was RED until the note was written; the others
  describe existing behaviour and pass at once. Final: 7 of 7 pass.
- `scripts/test_verdict_prereg.py`: `ModelHashTests.test_the_committed_model_files_still_match` removed and replaced by
  `FrozenModelOnTheCalibratedTreeTests` (3 tests): `astr_zone.py` and `natural-term-decisions.json` are still asserted
  against the preregistered hashes on the LIVE tree; `astr_sky.py` and the vectors against their blobs at BASE via
  `git show` into a temporary directory with the same unchanged `verify_model_unchanged`; the recorded hashes equal the
  decisions file's `uncalibratedModelFiles`. An unreachable BASE FAILS with a message naming the commit (never a skip). The
  three new tests pass immediately, so for this file the RED state was the old test failing on the live tree (Task 1).

### The guard tests and the research note

`test_calibration_guards.py` drives the pinned diagnostic without editing it. `fit_offsets`: switch off returns finite
offsets; switch on raises `ValueError` from `decompose` (the reported limiting magnitude carries the chart offset), and
the test asserts the disjunction "raises or returns a different sqm offset", never equality. `build_holdout`: driven offline
with one synthetic raw report (patched `load_flux`, `locate_factory`, `Release`, `sun_moon.altitudes`; no further patch was
needed): the predicted SQM differs between switch on and off by exactly `SQM_OFFSET_MAG` (1e-12), and the test fails if
they are equal. The pinned source still contains the `astr_sky.sqm_effective(resolved.r, natural=...)` call, the
`sqm_effective` grid differs by exactly the offset, the diagnostic hashes to `inputs.ruleSource.sha256`, and
`scripts/calibration_research_note.md` exists and names `constants({"CALIBRATION_ENABLED": False})`, BASE and the pinned
diagnostic. The note states the rule, why the diagnostic needs it, what reproduces where, and the worktree recipe.

### Post-hoc files

`scripts/calibration_before_after.py --run` wrote `docs/data/verdict/calibration-before-after.json`;
`verdict_check.py --run --post-hoc` wrote `docs/data/verdict/verdict-check-after.json` (`verdict-check.json` untouched).
`--check` of both exits 0 ("byte-identical to a fresh run"). `verdict_check.py` itself is unedited (OPEN DECISION C), so
the cause column of the post-hoc file is a hybrid and docs/calibration_before_after.md says it is NOT comparable to the
preregistered one.

### Night-state measurement (the measure is real: composition pinned equal to `model_hour` by a test; instant states, `r_art`,
`b_moon` and `r_eq` asserted identical with `CHART_OFFSET_MAG` patched to 0 and real, on every hour of every night, 82,752
hours for N1 and 1,440 for N2; the script raises on any difference)

| | N1 (estimate: constructed report nights) | N2 (probe: synthetic per-zone stress set) |
|---|---:|---:|
| Nights built | 3,448 | 144 |
| No astronomical night (counted, excluded) | 0 | 0 |
| Nights measured | 3,448 | 144 |
| Night state changes | 2 (0.06 percent), both fewStars to planetsVisible | 0 |
| Best window moves | 149 (4.3 percent) | 30 (20.8 percent) |
| The window that speaks for the night moves | 92 (2.7 percent) | 26 (18.1 percent) |
| Usable-hour count changes | 157 (4.6 percent) | 30 (20.8 percent) |
| Usable hours lost | 628 of 82,752 | 188 of 1,440 |
| Hours whose state, r_art, b_moon or r_eq differ | 0 | 0 |

The two N1 nights whose state changes improve (the offset cuts a 3.4 mag end hour out of the window; checked by hand on
both). N1 has no night without an astronomical night because every kept report is dark at its own hour by the Sun gate.
These figures are cited in docs/astr_sky_synthesis.md section 8 and website/content/sky-states.mdx, replacing the Task 1
pointer sentences.

### Docs and website text updated in Task 3

docs/calibration_before_after.md (new, `git add -f`), docs/astr_sky_synthesis.md section 8 (measured N1 and N2 figures
replace the pointer), docs/verdict_validation.md and docs/offset_confirmation.md (the headline calibrated figures beside
the pointer), website/content/sky-states.mdx (the Nights paragraph). No other website file.

### Test outcomes that changed in Task 3 versus the decided list

- `scripts/test_verdict_prereg.py` `ModelHashTests.test_the_committed_model_files_still_match`: the one decided test,
  re-expressed as above (1 test became 3). No difference from the decided list. Nothing else was loosened or pinned; no
  other frozen-guard refusal appeared.
- New tests: `test_calibration_before_after.py` 21, `test_calibration_guards.py` 7, `FrozenModelOnTheCalibratedTreeTests` 3.
- The Dart and website expectation changes are the Task 2 list; none changed in Task 3.

### Deviations (Task 3)

1. [Rule 3 - blocking, environment] Two of the six frozen commands (`offset_confirmation_prereg.py --check --inputs`,
   `offset_confirmation_score.py --check`) read the gitignored raw inputs (`data/zones/ground/raw/GaN2025.csv`), which a
   clean BASE worktree lacks, so they failed there at first with "input ... is missing". The worktree script now symlinks the
   main checkout's `data/` directory in (read only) and removes the symlink in its EXIT trap before `git worktree remove`;
   afterwards both exit 0 at BASE. The data directory is unchanged.
2. Order of Step 4 versus commit 7: `verdict_check.py --check --post-hoc` requires its result file to be committed
   (`require_committed`), so the file was committed first (commit 7) and `--check --post-hoc` run after it (exit 0). Same
   for the plan's wording "commit it, then run --check --post-hoc".
3. `calibration_before_after.py --check` compares bytes only and does not require the result to be committed (unlike
   `verdict_check.py`), so its tests are runnable before the commit. Its inputs and guards (`verdict_check.guards` with
   `post_hoc=True`, `script=None`) still require the preregistration, receipts and input hashes to be committed.
4. The three new `FrozenModelOnTheCalibratedTreeTests` and most guard tests describe existing state and were GREEN at once;
   only the research-note test and the before/after module tests were RED.
5. A mistaken `sed -i` on macOS created an empty stray file `t_repro.sh` in the repo root; it was removed before anything
   was staged. No other stray file, no scratchpad dependency.
6. `npm run check -- --http prod` was not run (no production server). Not looked at in a browser.

### Three open decisions, what was done

- A (frozen guards): done exactly as planned; four frozen studies reproduce on BASE and refuse on the calibrated tree by
  design, the live-tree guard test keeps `astr_zone.py` and `natural-term-decisions.json` on the live tree and checks the
  two calibrated files against BASE blobs, failing loudly when BASE is unreachable.
- B: `sky-verdict-5` to `sky-verdict-6` was done in Task 2 (Dart, with its tests).
- C: `verdict_check.py` is not edited; docs/calibration_before_after.md states the cause column is a hybrid and not
  comparable.

## Final results

### Calibrated before/after on the frozen reports (docs/data/verdict/calibration-before-after.json, labelled post hoc)

State agreement with the observed state on the five-state ladder (non-cloudy pairs), before to after:

| | exact | within one | n |
|---|---|---|---|
| Set A (in-sample for the offsets) | 0.434 to 0.574 | 0.924 to 0.948 | 1,893 |
| Set B (not used in the fit) | 0.170 to 0.217 | 0.602 to 0.684 | 792 |

Share of hours changing state: 573 of 3,448 (16.6 percent, about 17 percent): Set A 391 of 1,893 (20.7), Set B 182 of
1,555 (11.7); by stored zone band 1-3 208 of 914 (22.8), 4-6 132 of 1,360 (9.7), 7-9 233 of 1,174 (19.8). Transitions:
planetsVisible to fewStars 218, milkyWayVisible to starrySkies 192, starrySkies to planetsVisible 118, fewStars to
tooMuchLight 45. Usable flips 130 (all lost). Reported limiting magnitude change mean -0.425 (range -0.494 to -0.357). Set
A limiting-magnitude bias -0.490 to -0.072 and within 1.0 mag 0.827 to 0.867; Set B bias -2.028 to -1.594 and within 1.0
mag 0.235 to 0.292. Every acceptance number of the plan was reproduced exactly; none differed.

Post-hoc preregistered re-run on the calibrated model (verdict-check-after.json): Set A gates both met (within 1.0 mag
0.868, absolute bias 0.073) on the rows the offsets were fitted on, so this is expected, not independent evidence; the
paired comparison does not fail; no switch-off identified.

### Gates (real runs, final tree 660b295)

- `flutter test --no-pub` (full): 2,644 passed, 12 skipped (pre-existing), 0 failed, exit 0.
- `flutter analyze --no-pub` on the seven touched Dart paths: 3 infos, all `directives_ordering` in test files, all
  present at BASE (two in `sky_verdict_provider_test.dart` lines 26 and 28, one in `sky_verdict_test.dart` line 5, whose
  imports are unchanged since BASE). No new finding.
- Python: every `scripts/test_*.py` (30 files, including the two new ones) exit 0, including
  `test_verdict_prereg.py`, `test_verdict_check.py`, `test_astr_sky.py`, `test_zone_docs_consistency.py`. Nothing is red.
  `regenerate_sky_vectors.py --check`, `calibration_before_after.py --check` and `verdict_check.py --check --post-hoc` exit 0.
- `node website/scripts/sync-source.mjs --check`: ok, 118 copies match. In website/: `npx tsc --noEmit` clean, `npm run lint`
  clean, `npm run check` exit 0, `npm run build` exit 0, `npm run build:turbo` exit 0.
- Frozen artifacts, zone files, Worker and data byte-identical to BASE; no changed line in `astr_sky.py`, `astr_sky_model.dart`
  or `astr-sky.ts` touches a cloud threshold, `NELM_USABLE_MIN`/`nelmUsableMin`, the window share, a zone edge or a state
  constant (the only matches are doc comments saying they are unchanged).
- `git worktree list`: only the main checkout.

### Not done or not verified

`npm run check -- --http prod` (no production server). No browser screenshot of the website tables. `.planning/state.json`
was never staged; STATE.md, PLAN.md, TASK.md and this SUMMARY are for the orchestrator to commit; ROADMAP.md untouched.

## Self-Check (Task 3)

- FOUND commits 01cb1c6, 145fcb3, 660b295 (all ancestors of HEAD)
- FOUND scripts/calibration_before_after.py, scripts/test_calibration_before_after.py, scripts/test_calibration_guards.py,
  scripts/calibration_research_note.md, docs/data/verdict/calibration-before-after.json,
  docs/data/verdict/verdict-check-after.json, docs/calibration_before_after.md
- Self-check: PASSED
