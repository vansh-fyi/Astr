---
phase: 14-rebuilt-and-validated-zone-release
plan: "32"
subsystem: docs
tags: [zone-scale, skyglow, runtime-contracts, g-14-2, content-contract, docs-consistency-test]
status: complete

requires:
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-30 /zone-scale and 14-31 /light-pollution rewritten as reference pages (the authority for wording and order); 14-29 single-use release id text in the guides"
provides:
  - "docs/astr_zone_scale.md as the reference specification of the live release zr-20261210-legacy-1, in eight sections"
  - "docs/skyglow_propagation.md in the present tense, with a '## Known limits' table"
  - "docs/runtime-contracts.md zone paragraphs without past Worker versions or run dates"
  - "scripts/test_zone_docs_consistency.py content contract: measured accuracy from the evidence (tied to the manifest hash), no journey marker and no rollback release id in the two reference documents, single-use release ids in the release guide"
affects: [14-verification, zone-docs]

actuals:
  tokens: 11170
  tasks: 2
  commits: 2
plan_head_before: 5da22b141fdeb8f20d7be965aa23a2476d468a38
plan_head_after: a26c0c4bf82a03f3e66eb945337496360788ad78

tech-stack:
  added: []
  patterns:
    - "Docs content contract in Python mirrors the website's JOURNEY_MARKERS scan; the rollback release id is read from its manifest, not hard-coded"
    - "Accuracy figures in prose are asserted against the evidence file, whose SHA-256 must equal the manifest's calibration.fallbackEvaluationSha256"

key-files:
  created: []
  modified:
    - docs/astr_zone_scale.md
    - docs/skyglow_propagation.md
    - docs/runtime-contracts.md
    - docs/cloudflare_d1_setup.md
    - scripts/README.md
    - scripts/test_zone_docs_consistency.py

key-decisions:
  - "The accuracy test also asserts the five 95% intervals as the evaluation file records them (bias with sign, MAE and RMSE to three decimals, exact and within one as percentages to one decimal), in addition to the values the plan listed"
  - "The specification no longer quotes the manifest's referenceAtmosphere name, which contains a planning phase label; it states the values (aerosol optical depth 0.05 at 550 nm, kV 0.175985, matchesSkyModel true)"
  - "Line 419 of runtime-contracts.md (implicit Zone 1 'by owner decision of 2026-11-07', D-13) is a decision citation, not run history, and was left unchanged; only the lead paragraph and rollback step 4 changed"

requirements-completed: [ZREL-01, ZREL-02, ZREL-03, ZREL-04]

coverage:
  - id: D1
    description: "docs/astr_zone_scale.md describes the live release only, in eight sections, with the measured accuracy exactly as fallback-nearfield-evaluation.json records it and zones 7 to 9 not validated"
    requirement: ZREL-04
    verification:
      - kind: unit
        ref: "scripts/test_zone_docs_consistency.py#ManifestIdentityTest.test_zone_spec_states_the_measured_accuracy, JourneyMarkerTest (25 tests OK)"
        status: pass
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_astr_zone.py (14 tests OK)"
        status: pass
    human_judgment: true
    rationale: "Whether the copy is plain and short enough is the owner's judgement (G-14-2: 'plain and simple')"
  - id: D2
    description: "docs/skyglow_propagation.md in the present tense with the Known limits table; no calibrated-kernel, not-run or history section"
    requirement: ZREL-04
    verification:
      - kind: unit
        ref: "scripts/test_zone_docs_consistency.py#JourneyMarkerTest (SKYGLOW in DOCUMENTS_WITHOUT_JOURNEY)"
        status: pass
    human_judgment: true
    rationale: "Wording quality of the rewritten paragraphs needs an owner read"
  - id: D3
    description: "runtime-contracts.md keeps every contract name; links into removed headings fixed; release guide states single-use ids"
    requirement: ZREL-03
    verification:
      - kind: unit
        ref: "scripts/test_zone_docs_consistency.py#ContractNamesTest, ActiveReleaseNamedTest, RetiredBackendTest.test_release_guide_states_release_ids_are_single_use"
        status: pass
      - kind: other
        ref: "git grep for the five removed anchors in docs, scripts, website/content (exit 1, empty: ok); anchor resolver over every link into the three documents (0 bad)"
        status: pass
    human_judgment: false

duration: 4min
completed: 2026-12-11
---

# Phase 14 Plan 32: Docs mirrors of the zone pages describe the live release only Summary

**The zone specification and the skyglow document now describe only `zr-20261210-legacy-1`: what a zone is, how the release field is calculated, its input, its checks, the reference atmosphere and its measured accuracy (bias +0.151, MAE 0.508, RMSE 1.015, exact 40.1%, within one 78.0% at 130 stations in 84 groups; zones 7 to 9 not validated). The consistency test reads those figures from the evidence file and fails if either document regains the history or names the rollback release.**

## Performance

- **Duration:** about 4 min (started 2026-12-11T18:28:37Z)
- **Tasks:** 2 of 2
- **Files modified:** 6 (`git diff --stat 5da22b1..HEAD`: 250 insertions, 425 deletions)

## Accomplishments

- `docs/astr_zone_scale.md` has eight sections. They follow the order and wording of the rewritten `website/content/zone-scale.mdx`:
  1. What a zone is: definition, ladder, edge table, why this ladder (citations and the Astr-choice table) and the scale source record.
  2. Conversions.
  3. Edge cases: the table, coverage, and the `holes` and `perimeter` checks stated as the release's checks, with the verified-dark rule and list link.
  4. Data and API names. ASTR v2 is the live release; ASTR v1 is described as the offline `/download` file kept for installed apps.
  5. The live release:
     - the manifest table, without the calibration fields
     - the field formulas and the D, S and N bullets
     - the no-fitted-parameter sentence
     - the VNL 2025 table and raster selection
     - the release identity
     - a one-column histogram
     - the reference atmosphere
  6. Skyglow in the radiance, with links to the skyglow document and its `#known-limits`.
  7. Accuracy:
     - ground data and filters
     - the natural-sky term with its proposal and unverified labels
     - the accuracy table with 95% group bootstrap intervals
     - band coverage
     - the 25 reference places, stated as not an accuracy figure
     - parity, kept apart from accuracy
     - the untested items
  8. Source data: one line.
- Removed from the specification:
  - the ten-zone proposal
  - the previous-release section and its threshold and impact tables
  - the calibrated chain
  - the preregistration, held-out verdict and step-decomposition subsections
  - the Phase 14.1 handoff
  - the changelog
  - the "Supersedes" clause
  - the planning decision ids
- `docs/skyglow_propagation.md`:
  - The header is one sentence.
  - The parameters are stated as set by hand. `apply_skyglow.py` defaults to 0.12, and `zone_legacy_recipe.py` uses 0.06.
  - "The release field" keeps its steps.
  - A new `## Known limits` table has six rows.
  - The calibrated-kernel section, the not-run paragraph and the three history sections are gone.
- `docs/runtime-contracts.md`: there are exactly two diff hunks, at lines 417 and 453.
  - The lead paragraph no longer names Worker 78a145a1 or the 2026-12-10 and 2026-12-11 dates. It now says `legacy-unversioned` is bundled and stored as the rollback target and the version 1 download.
  - In step 4, `rehearsal.json` is named as the rollback evidence. The D1 constraint is stated in the present tense, naming `astr-zones-db`.
  - The single-use text from 14-29 is unchanged.
- Link fixes:
  - `docs/cloudflare_d1_setup.md` line 41 now says the release uses the nine-zone profile `astr-nine` and links to `astr_zone_scale.md#1-what-a-zone-is`.
  - The historical-scripts link in `scripts/README.md` now points at `skyglow_propagation.md` with no anchor.
- `scripts/test_zone_docs_consistency.py`:
  - `test_zone_spec_names_the_source_model_and_preregistration` is renamed `..._and_scale`. Its only change is dropping the preregistration-commit check; the release guide test still requires the commit.
  - New: `test_zone_spec_states_the_measured_accuracy`.
  - New: `JourneyMarkerTest`, which checks for markers and for the rollback release id over `DOCUMENTS_WITHOUT_JOURNEY = (ZONE_SPEC, SKYGLOW)`.
  - New: `test_release_guide_states_release_ids_are_single_use`.
  - No other test changed. The only removed lines in the diff are the old test name and its preregistration line.

## Task Commits

1. **Task 1 (tracer): new docs contract in the test; zone specification rewritten:** `3976010` (docs)
2. **Task 2: skyglow document and runtime contract in the present tense; links fixed; single-use rule tested:** `a26c0c4` (docs)

Both are repository-root commits that stage explicit paths only.

## Files Created/Modified

- `docs/astr_zone_scale.md`: rewritten as the reference specification of the live release.
- `docs/skyglow_propagation.md`: present tense, with Known limits.
- `docs/runtime-contracts.md`: two sentences in the zone paragraphs.
- `docs/cloudflare_d1_setup.md`: one sentence, with its link retargeted.
- `scripts/README.md`: one link.
- `scripts/test_zone_docs_consistency.py`: content contract.

## Checks run (real results)

| Check | Result |
|---|---|
| Baseline `scripts/.venv/bin/python scripts/test_zone_docs_consistency.py` before any edit | exit 0, 21 tests OK |
| **Red run** (new tests, old specification) | exit 1, 24 tests, FAILED (failures=15). The 15 subtests: JourneyMarkerTest markers D-04, adoption, calibrated candidate, calibrated chain, held-out, historical, not adopted, phase 14, preregistration, previous release, supersede, ten-zone; the rollback release id; and test_zone_spec_states_the_measured_accuracy for `n` ("130 stations") and `band 7-9` ("zones 7 to 9") |
| Task 1 first green attempt | 1 failure: "zones 7 to 9" was written with a capital Z. Fixed the sentence, not the test |
| Task 1 verify: `test_zone_docs_consistency.py` | exit 0, 24 tests OK; 0 matches for FAILED, ERROR or Traceback |
| Task 1 verify: `scripts/.venv/bin/python scripts/test_astr_zone.py` | exit 0, 14 tests OK |
| Tracer gate (end-of-phase mode, automated-only verify) | re-run passed, so expansion continued |
| Task 2 verify: `test_zone_docs_consistency.py` | exit 0, 25 tests OK; 0 matches for FAILED, ERROR or Traceback |
| Task 2 verify: `git grep` for the five removed anchors in docs, scripts and website/content, excluding website/content/source | exit 1, empty: `ok` |
| Extra: anchor resolver over every `astr_zone_scale.md#`, `skyglow_propagation.md#` and `runtime-contracts.md#` link in docs, scripts, website/content, lib and README.md | 17 links, 0 bad |
| Extra: `test_astr_zone.py` after Task 2 | exit 0, OK |
| Extra: plain `§` references to the two documents | one, in `docs/astr_sky_synthesis.md` ("zone spec §7"). §7 is still Accuracy, so it was left as is |
| `git diff -U0 docs/runtime-contracts.md` hunks | 2 (lines 417 and 453) |

No production call, deploy or upload was made. No server was started. The website was not built, because this plan changes no website file, and none of the changed docs is mirrored under `website/content/source`.

## Decisions Made

See key-decisions in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Check] The accuracy test also asserts the 95% intervals**
- **Found during:** Task 1 (test first)
- **Issue:** The plan's behaviour list covers the values, n, nGroups and the not-validated band, but the specification must also carry the intervals "as in the evaluation file" (T-14-72).
- **Fix:** Five interval assertions were added, formatted the same way as the values. This is an addition only.
- **Commit:** 3976010

**2. [Copy] The reference atmosphere is stated by value, not by its manifest name**
- The manifest's `referenceAtmosphere.name` contains a planning phase label. The specification gives the values instead.
- **Commit:** 3976010

**3. [Copy] Plain wording in the skyglow document**
- "Production value" became "Value", "production scatter" became "scatter" and "production kernel" became "kernel". These words implied an earlier, non-production state.
- **Commit:** a26c0c4

---

**Total deviations:** 3 (1 check addition, 2 copy). **Impact:** none on scope. Every pre-existing assertion except the planned preregistration-commit line is unchanged.

## Issues Encountered

None.

## Out-of-scope owner changes

The tree was clean at the start and at the end. Nothing outside this plan's files appeared modified. The root CLAUDE.md and 14-UAT.md were not staged.

## Known Stubs

None.

## User Setup Required

None.

## Next Phase Readiness

On the docs side, G-14-2 is closed for the zone specification, the skyglow document and the runtime contract. The test now enforces the new content contract. `scripts/README.md` still describes `apply_skyglow.py` under "Historical scripts". That file is not scanned for journey markers and was in scope only for its link. Owner check pending at end of phase: read `docs/astr_zone_scale.md` and `docs/skyglow_propagation.md` for plainness.

## Self-Check: PASSED

- FOUND: docs/astr_zone_scale.md (8 numbered sections; accuracy table; "zones 7 to 9")
- FOUND: docs/skyglow_propagation.md ("## Known limits")
- FOUND: scripts/test_zone_docs_consistency.py (JourneyMarkerTest, test_zone_spec_states_the_measured_accuracy, test_release_guide_states_release_ids_are_single_use)
- FOUND commits: 3976010, a26c0c4 (`git rev-list --count 5da22b1..HEAD` = 2)
