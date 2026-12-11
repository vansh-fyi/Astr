---
phase: 14-rebuilt-and-validated-zone-release
plan: "19"
subsystem: docs
tags: [zone-release, documentation, r2, d1-retirement, attribution, consistency-test, vnl-2025, python]

requires:
  - phase: 14-15
    provides: zr-20261210-legacy-1 manifest, checks, verified-dark list, histogram
  - phase: 14-17
    provides: live activation, etag, rehearsal.json and the rollback runbook
  - phase: 14-18
    provides: R2-only Worker 78a145a1, d1-retirement.json, removed D1 tooling
  - phase: 14-25
    provides: fallback-nearfield-evaluation.json (measured limits, decomposition, F1 and F5 deviation)
provides:
  - "docs/astr_zone_scale.md and docs/skyglow_propagation.md describe the built, measured and live release"
  - "docs/runtime-contracts.md: release-keyed zones cache, schema-2 and legacy failure semantics, activation and rollback"
  - "docs/cloudflare_d1_setup.md rewritten as the R2 release setup and activation guide (file name kept)"
  - "NOTICE credits VNL 2025, Globe at Night, F10.7 and CAMS via Open-Meteo, and records the TESS-W decision"
  - "scripts/README.md zone pipeline section, commands in order with outputs"
  - "scripts/test_zone_docs_consistency.py (21 tests) ties the docs to wrangler.toml, the manifest, the contract, the Worker profile, the bundle and the licence registry"
affects: [14-20, website-zone-pages, zone-release-docs, phase-14.1]

actuals:
  tokens: 32500      # chars/4 over the realized diff 0047bce..95e04ee (130,136 chars)
  tasks: 2
  commits: 3         # MEASURED: git rev-list --count 0047bce..HEAD
plan_head_before: 0047bceabbdd448c607d449a0741450ce8e374fa
plan_head_after: 95e04ee2de9fe5a8d739348a427f9ef5c1bb2363

tech-stack:
  added: []
  patterns:
    - "Docs consistency test reads every expected value from the committed artifacts, so a doc fails when it drifts, not when the artifacts change with it"
    - "The removed 2024 input is checked for absence by reading its name from the legacy manifest, so no tracked doc or test names it"

key-files:
  created:
    - scripts/test_zone_docs_consistency.py
  modified:
    - docs/astr_zone_scale.md
    - docs/skyglow_propagation.md
    - docs/runtime-contracts.md
    - docs/cloudflare_d1_setup.md
    - NOTICE
    - scripts/README.md
    - README.md
    - cloudflare/README.md
    - docs/app_overview.md
    - docs/architecture_diagram.md
    - docs/catalogue-owner-gates.md

key-decisions:
  - "The F0 (shipped legacy-unversioned field) row stays in the published decomposition as the D-07 comparison with the shipped release; the F0-to-F2 change is labelled not attributable. No 2024 figure is set against a 2025 figure."
  - "The archived version 1 report is cited by path and SHA-256 as lineage only, never linked as a result."
  - "reference-atmosphere.json says matchesSkyModel false with sample support pending; the manifest says true. The docs explain both: the file predates the held-out reference sensitivity, which the calibration report records as supported for every slice."
  - "NOTICE credits the previous release's input only by pointing to its manifest, because legacy-unversioned is still the offline download and rollback target but the 2024 file name must not appear."

patterns-established:
  - "Current-system docs never name removed tooling; history lives in the evidence JSON and git"

requirements-completed: ["ZREL-01", "ZREL-02", "ZREL-03", "ZREL-04"]

coverage:
  - id: D1
    description: "Zone specification names the active release, VNL 2025 source, preregistration v2 (99b4385) and its changes, the not-adopted verdict, the release's measured limits and decomposition with F1 and F5 not run, the verified-dark holes, coverage versus implicit Zone 1, schema-2 names and the 25-place recheck without an accuracy figure"
    requirement: "ZREL-01"
    verification:
      - kind: other
        ref: "grep -c 'calibration-report.json\\|preregistration.json\\|recheck-25.json' docs/astr_zone_scale.md (4)"
        status: pass
      - kind: unit
        ref: "scripts/test_zone_docs_consistency.py#ManifestIdentityTest.test_zone_spec_names_the_source_model_and_preregistration, #test_zone_spec_lists_every_edge_of_the_active_scale"
        status: pass
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_astr_zone.py (14 OK)"
        status: pass
    human_judgment: true
    rationale: "Whether every unverified claim and proposal is marked, and that accuracy and parity are kept apart, is a reading judgment (plan prohibitions are verification: judgment)"
  - id: D2
    description: "Skyglow document lists each D-06 item with its result or untested status, records the near-field term and its measured step effect, and describes the 0.12 default as historical with a generic-path invocation"
    requirement: "ZREL-01"
    verification:
      - kind: other
        ref: "! grep -n 'VNL NPP 2024 Global Masked Data' docs/astr_zone_scale.md docs/skyglow_propagation.md && echo ok (ok)"
        status: pass
    human_judgment: true
    rationale: "Completeness of the D-06 table against the evidence is a reading judgment"
  - id: D3
    description: "Runtime contracts, R2 release guide, NOTICE and pipeline notes agree with the live system and are tied to the artifacts by a test"
    requirement: "ZREL-03"
    verification:
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_zone_docs_consistency.py (21 tests OK; RED before the docs: 79 failures, .planning/phases/14-rebuilt-and-validated-zone-release/.red/14-19-docs-consistency-red.txt)"
        status: pass
      - kind: other
        ref: "! grep -n 'VNL NPP 2024 Global Masked Data' docs/cloudflare_d1_setup.md scripts/README.md && echo ok (ok)"
        status: pass
      - kind: unit
        ref: "scripts/.venv/bin/python scripts/test_catalogue_matrix_check.py (OK) and catalogue_matrix_check.py --check (ok)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Other current-system docs (README, cloudflare/README, app overview, architecture diagram, catalogue owner gates) no longer describe D1 as the live backend or name removed D1 tooling"
    requirement: "ZREL-03"
    verification:
      - kind: other
        ref: "git ls-files '*.md' outside .planning, website and archive | xargs grep 'export_zones_to_sql|setup_d1|LEGACY_BACKEND|toSigned64|D1 Database|D1 (SQLite)|D1 via|Workers + D1' (no match)"
        status: pass
    human_judgment: false

duration: 13min
completed: 2026-12-11
status: complete
---

# Phase 14 Plan 19: Documentation agrees with the live zone release Summary

**The zone specification, skyglow model, runtime contracts, R2 release guide, pipeline notes and NOTICE now describe zr-20261210-legacy-1 as built, measured and live. That covers the VNL 2025 source, preregistration v2, the not-adopted verdict, the measured limits (bias +0.151, RMSE 1.015, exact 40.1%, within one 78.0%) with F1 and F5 not run, the 2,304 verified-dark holes, Worker 78a145a1 and the retired, unbound D1. A 21-test consistency check fails when any of these docs drifts from wrangler.toml, the manifest, the schema-2 contract, the Worker profile or the licence registry.**

## Performance

- **Duration:** about 13 min
- **Started:** 2026-12-11T04:04:34Z
- **Completed:** 2026-12-11T04:17:24Z
- **Tasks:** 2 of 2, plus one directed follow-up commit
- **Files:** 1 created, 11 modified

## Accomplishments

- **docs/astr_zone_scale.md**
  - Edge cases (§3): implicit Zone 1 applies only to an absent cell inside the manifest's coverage. A cell outside coverage is missing coverage, and a transport or server failure is unavailable; neither is ever Zone 1. Explains the holes check (2,304 flagged cells, all verified dark; 81 with a lit footprint, 2,223 with a dark one).
  - Names (§4): ASTR v1 and v2 records, schema-2 and legacy answer fields (the legacy `ratio` still holds radiance, D-11), and the app's `ZoneData` and `LightPollution` names.
  - Chains (§5):
    - the release field as built: footprint-mean direct term, production scatter at the centre's coarse cell, own-block near-field term, float32 `r`, sparse omission;
    - the VNL 2025 manifest source with its gz and derived hashes;
    - the release identity and every check;
    - the histogram against legacy-unversioned, labelled not accuracy;
    - the legacy-thresholds chain and the calibrated chain as history and as a measured result.
  - Protocol (§7), now the executed protocol:
    - ground data and filters;
    - preregistration v2 (`99b4385`, superseding `a9e20de`) with every forced and owner-decided change;
    - feasibility (band 7–9 not validated) and the legacy baseline;
    - the held-out verdict (not adopted, all three conditions failed);
    - the release's measured limits and the F0–F8 decomposition, with F1 and F5 not run and the preregistration text they deviate from;
    - the reference atmosphere (D-18) and the natural-sky constants (D-17), with the Phase 14.1 handoff;
    - the 25-place recheck (0 of 25 places have a station within 2 km, so there is no accuracy figure) and the failure tags;
    - parity reported separately from accuracy (D-09).
  - The reasons the nine-zone profile was selected.
  - A changelog entry.
- **docs/skyglow_propagation.md**
  - The production kernel is the release kernel. The calibrated kernel is a measured, not-adopted result.
  - The release implementation.
  - A D-06 table: rmax tested; self-scatter fixed with the near-field step's measured effect; true distances partly accounted for; elevation and blue blindness untested; the MAX accumulator retired; aerosol excluded by design.
  - The legacy pipeline and the 0.12 default, described as history. The historical invocation uses a generic path.
- **docs/runtime-contracts.md**
  - The Zones cache row: `zone_<release>_<hex>`, the `zone_explicit_v1_<hex>` read-only legacy key, and `zone_active_release` and `zone_previous_release` in prefs. Covers discovery cadence, adoption after a valid answer, the bounded prune of 500 keys and the stale fallback with its own provenance.
  - Failure semantics for both routes, with every contract field and reason code and Error 1027.
  - Both downloads and their identity headers.
  - The release activation and rollback sequence.
  - Test paths for acceptance scenarios 4 and 6.
- **docs/cloudflare_d1_setup.md** is rewritten as the R2 release setup and activation guide. It covers:
  - the live release identity and every provenance hash;
  - the cost rules;
  - build, check, verified upload, bundle and register, deploy and verify, and rollback;
  - the rehearsal's Worker versions;
  - the D1 retirement record.
- **NOTICE** credits:
  - the VNL 2025 composite by file name and hash;
  - Globe at Night (CC BY 4.0), with its registered attribution and the changes Astr made;
  - Penticton F10.7 (Open Government Licence – Canada);
  - CAMS via Open-Meteo for the clean-air screen.

  It records TESS-W as comparison only (not included) and Falchi and Lorenz as comparison references only.
- **scripts/README.md** lists the 21 pipeline commands in order with their outputs, and how the raster is selected by its registered hash. Old ETL content moved to a short historical note.
- **scripts/test_zone_docs_consistency.py** checks:
  - the active release id in the docs;
  - the manifest identity, provenance hashes and edges;
  - that the scale profile agrees across the manifest, Worker profile, calibration report and bundle;
  - every contract field, error code and download header;
  - NOTICE credits for each licence-registered source;
  - that no doc names the removed input file;
  - that no current doc names the removed D1 tooling, and the D1 retirement record;
  - the rehearsal versions;
  - the pipeline commands.

## Task Commits

1. **Task 1: zone specification and skyglow document.** `b8b129b` (docs)
2. **Task 2: runtime contracts, R2 guide, NOTICE, pipeline notes and the consistency test.** `af34b0a` (docs, test included)
3. **Directed follow-up: other current-system docs stop describing D1 as live.** `95e04ee` (docs)

**Plan metadata:** not committed (`commit_docs: false`).

## TDD Gate Compliance

Task 2 is `tdd="true"` in an `execute` plan. As in 14-15 and 14-24 to 14-26, the test and the docs it checks are in one commit.

- **RED:** the test was written before the Task 2 docs. It ran 21 tests with 79 failing subtests, covering:
  - the active release missing from the runtime contracts and the guide;
  - the cache keys;
  - all 21 contract names;
  - the manifest identity and provenance hashes;
  - the NOTICE credits;
  - the pipeline commands;
  - the retired tooling and the removed input file still named in the old guide.

  The tests for the zone spec and scale agreement already passed after Task 1. Record: `.planning/phases/14-rebuilt-and-validated-zone-release/.red/14-19-docs-consistency-red.txt`.
- **GREEN:** 21 tests OK.

## Files Created/Modified

- `scripts/test_zone_docs_consistency.py`: the docs-versus-artifacts test (created)
- `docs/astr_zone_scale.md`, `docs/skyglow_propagation.md`: Task 1
- `docs/runtime-contracts.md`, `docs/cloudflare_d1_setup.md`, `NOTICE`, `scripts/README.md`: Task 2
- `README.md`, `cloudflare/README.md`, `docs/app_overview.md`, `docs/architecture_diagram.md`, `docs/catalogue-owner-gates.md`: the follow-up

## Decisions Made

See `key-decisions` in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 / orchestrator directive] Five more current-system docs still described D1 as the live backend**
- **Found during:** the post-Task 2 sweep the orchestrator asked for ("Any repo doc naming export_zones_to_sql.py, setup_d1.sh, D1 serving … as current must be updated").
- **Issue:** these files are outside the plan's `files_modified`:
  - `README.md`, `docs/app_overview.md` and `docs/architecture_diagram.md` showed D1 as the zone backend;
  - `cloudflare/README.md` told readers to run the removed `setup_d1.sh` and described D1 queries;
  - `docs/catalogue-owner-gates.md` said "the current handlers read one row each".
- **Fix:** narrow edits to the D1 statements only. The architecture diagram's H3 resolution (7) was also corrected to 8, the release resolution. `cloudflare/README.md` was rewritten for the R2-only Worker. Historical records were left as they are (`archive/`, `docs/astronomy-replacement.md`, `docs/next-steps.md`, `docs/catalogue-*.md` D1 phase names). `CLAUDE.md` still says "R2/D1"; it was not edited or staged, as instructed.
- **Verification:** the grep over tracked docs, outside `.planning/`, `website/` and `archive/`, finds no removed tool name and no D1-as-backend phrase. `catalogue_matrix_check.py --check` and its tests pass, and the forbidden-claims scan of `catalogue-owner-gates.md` is empty.
- **Committed in:** `95e04ee`

**2. [Rule 2 - Accuracy] scripts/README.md notes the zone pipeline's unpinned dependencies**
- `scripts/requirements.txt` lists only the old ETL's packages. The zone pipeline also needs `rasterio`, `scipy` and `boto3`; they are present in `scripts/.venv` (checked by import) but not pinned. The README marks this as unverified instead of claiming the requirements file is complete. The requirements file itself was not changed: no install was done.

---

**Total deviations:** 2 (1 directed scope extension, 1 accuracy note).
**Impact:** no change to code or evidence. Plan 14-20's website pages can now quote these sources.

## Issues Encountered

- `reference-atmosphere.json` (`matchesSkyModel: false`, "Pending held-out sensitivity") disagrees on its face with the manifest (`matchesSkyModel: true`). The calibration report's `heldOut.referenceSensitivity` (all slices "supported") explains the difference, and §7.6 of the spec says so. The evidence file was not edited, because the constraints forbid it.

## Known Stubs

None. Items marked **(unverified)** or **(proposal)** in the docs are deliberate D-16 markings, not stubs.

## Threat Flags

None. The change is documentation and a local test, with no endpoint, credential or trust-boundary change.
- **T-14-41:** NOTICE credits every registered source, and the test fails on a missing credit.
- **T-14-SC:** nothing was installed.

## Constraints honoured

- No production call. Only local files and the existing venv were used.
- No release artifact, preregistration or evidence JSON was modified.
- `website/` was not touched; `website/content/zone-scale.mdx` keeps the owner's uncommitted edits. No `.planning` plan file was edited, and nothing under `.planning/` was staged.
- No doc or test names the removed 2024 gz file. The test reads that name from the legacy manifest to assert its absence.
- No 2024 figure is set against a 2025 figure. The archived version 1 report appears only as lineage, by path and SHA-256.
- Commits are on main, through normal hooks. No permission was denied.

## User Setup Required

None.

## Next Phase Readiness

- **14-20 (website):** can quote these sources. Items still open there:
  - `website/content/light-pollution.mdx` still excerpts `handleZoneLookup` and `toSigned64`;
  - `website/content/source/cloudflare/worker.js` is the old copy;
  - the apply_skyglow mirror re-sync (14-26 carry-over) is still pending.
- **Open:**
  - `CLAUDE.md` still says "Cloudflare Workers + R2/D1"; the owner may update it.
  - `scripts/requirements.txt` does not pin the zone pipeline's packages.

---
*Phase: 14-rebuilt-and-validated-zone-release*
*Completed: 2026-12-11*

## Self-Check: PASSED

- FOUND: all seven planned files, the SUMMARY and the RED record
- FOUND on HEAD: b8b129b, af34b0a, 95e04ee (`git rev-list --count 0047bce..HEAD` = 3)
- Re-run: `scripts/test_zone_docs_consistency.py` OK (21), `scripts/test_astr_zone.py` OK (14), both 2024-name greps print ok, the report-link grep counts 4
- Acceptance greps: runtime-contracts.md contains `zone_active_release`, `release_unavailable`, `outside` and `zr-20261210-legacy-1`; NOTICE contains "Globe at Night" and "CC BY 4.0"; the setup guide describes the R2 workflow and states that D1 is retired
