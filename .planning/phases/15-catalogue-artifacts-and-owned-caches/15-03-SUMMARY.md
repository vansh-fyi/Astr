---
phase: 15-catalogue-artifacts-and-owned-caches
plan: "03"
subsystem: catalogue
tags: [catalogue, build-pipeline, checkpoints, coverage-reconciliation, openngc, bright-stars, python]

requires:
  - phase: 15-catalogue-artifacts-and-owned-caches
    provides: "plan 01 builder, release format, manifest rules and shared vectors"
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: "core probe (Dup/NonEx rules and pins), genesis ID ledger, source rights matrix"
provides:
  - "scripts/catalogue_release_pipeline.py: six-stage restartable pipeline with hash-keyed checkpoints"
  - "OpenNGC and pinned bright-star (Hipparcos I/239 staged CSV) adapters; declared-only contract for uncleared families"
  - "Coverage reconciliation against an approved, fingerprinted declared coverage"
  - "CLI commands run, sources, declare and propose-ids on scripts/catalogue_release.py"
  - "docs/catalogue-build-reproduction.md"
affects: [15-04, 15-05, 15-07, phase-18-search, phase-20-release-qualification]

plan_head_before: cc05ea8df772a99bd50c0047de1f351475255c2d
plan_head_after: f9fee1960ca1663676087d571441e77abc09e123

actuals:
  tokens: 28000
  tasks: 2
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Stage checkpoint = sealed output directory plus a marker written last; key covers stage version, config, dependency output digests, pins, ledger and matrix hashes; outputs re-hashed before reuse"
    - "A rebuilt stage that writes identical bytes lets later stages be reused"
    - "The pipeline never mints IDs or approves coverage: both are separate proposal commands a person reviews"
    - "Quarantine id = <source key>@<file>:<line>; raw rows always equal accepted + redirects + exclusions + quarantined"

key-files:
  created:
    - scripts/catalogue_release_pipeline.py
    - docs/catalogue-build-reproduction.md
  modified:
    - scripts/catalogue_release.py
    - scripts/test_catalogue_release.py

key-decisions:
  - "Checkpoints are keyed per stage and verified by output hash before reuse; wall-clock time lives only in run-log.jsonl"
  - "A Dup row's designation becomes an alias of its target because release format v1 has no redirect table"
  - "A release holding any 1FXT fixture id is stamped fixture and never cleared, even from a real run"
  - "Row-level quarantine replaces the core probe's whole-file failure for row defects, and reconcile refuses any quarantine the declared coverage does not list; whole-file defects (header, empty, truncated) still fail"
  - "Real runs of uncleared families are refused; those families have only the SourceAdapter contract"

requirements-completed: ["CAT-05"]

coverage:
  - id: D1
    description: "A synthetic OpenNGC-shaped input runs fetch, validate, normalise, resolve, build and reconcile; an interrupted run resumes to the clean run's exact release bytes with only completed stages reused"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#SourcePipeline.test_an_interrupted_run_resumes_to_exactly_the_clean_outputs"
        status: pass
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#SourcePipeline.test_a_stage_that_dies_before_sealing_is_rebuilt_and_its_predecessors_reused"
        status: pass
    human_judgment: false
  - id: D2
    description: "Checkpoint reuse is refused for an edited output, a foreign marker key, a new stage version, a changed ledger, matrix row or block size, and a changed input row; failure at the start of every stage leaves no marker"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#CheckpointSeams"
        status: pass
    human_judgment: false
  - id: D3
    description: "Declared coverage is fingerprinted independently of observation; wrong counts, equal-count wrong membership, edits after approval, proposed status, self-inconsistent counts, a changed source release, unexplained deletions and an unverifiable inventory each stop acknowledgement"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#Reconciliation"
        status: pass
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#ReleaseGates"
        status: pass
    human_judgment: false
  - id: D4
    description: "Bright-star and OpenNGC rows that break source rules are quarantined with stable identifiers and reasons; duplicates, NonEx, shared designations and cascaded redirects reconcile against declared membership; aliases are counted apart"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#BrightStarAdapter"
        status: pass
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#RowValidation"
        status: pass
    human_judgment: false
  - id: D5
    description: "Real runs need a matrix-cleared source, pins and pins the adapter approves; uncleared families are declared-only; eligibility, local presence, terms and adoption are reported as four separate facts; fixture-id releases are never cleared"
    requirement: "CAT-05"
    verification:
      - kind: unit
        ref: "python3 -m unittest scripts/test_catalogue_release.py#SourceEligibility"
        status: pass
    human_judgment: false
  - id: D6
    description: "A real pinned OpenNGC build reconciles with the recorded core probe counts"
    requirement: "CAT-05"
    verification: []
    human_judgment: true
    rationale: "The owner has not staged the pinned inputs, so RealSourceEvidence skips; no real count is claimed. Recorded in .planning/WINDOWS.md as an unrun verification."

duration: 11min
completed: 2026-12-18
status: complete
---

# Phase 15 Plan 03: Restartable source pipeline and coverage reconciliation Summary

**A six-stage Python pipeline turns pinned local OpenNGC and staged bright-star files into a release only after every stage is hash-checkpointed and the observed rows, membership and counts match an approved, fingerprinted declared coverage, and an interrupted run resumes to the clean run's exact bytes.**

## Performance

- **Duration:** 11 min
- **Started:** 2026-12-18T17:16Z
- **Completed:** 2026-12-18T17:29Z
- **Tasks:** 2 (one tracer, one TDD)
- **Files:** 2 created, 2 modified

## Accomplishments

- `Pipeline` runs `fetch`, `validate`, `normalise`, `resolve`, `build` and `reconcile`. Each stage writes into a partial directory, replaces its `out` directory, and writes `marker.json` last. The key hashes the pipeline and stage versions, the stage's own configuration, the output digests of its dependencies and the pins, ledger, assignments and matrix rows it reads. Outputs are re-hashed before every reuse.
- Resume was observed for an interruption after each persisted stage and for a crash between building and sealing: only completed stages are reused, later stages rebuild, and the release tree plus `reconciliation.json` are byte-identical to a clean run. An edited checkpoint output rebuilds that stage alone, and unchanged rebuilt bytes spare the stages after it.
- OpenNGC reuses the core probe (`resolve_dups`, `sexagesimal`, `normalise`, pins) and the ID ledger (ledger ids first, then an explicit assignments file, then test-only `1FXT` ids). Dup rows become redirects and aliases of their target; NonEx rows are excluded; every other rejected row is quarantined with `<key>@<file>:<line>` and a reason.
- The `hipparcos-i239` adapter reads the staged `hip,ra_deg,dec_deg,vmag` CSV and gives known stars (Polaris, Sirius, Vega) their ledger ids and names.
- Reconcile compares counts and membership per set against a hand-approved declared coverage whose fingerprint is the SHA-256 of that document alone. It also refuses a proposed, self-contradicting or edited declaration, a source release the matrix no longer names, unexplained deletions above a threshold, and a release inventory that does not verify.
- `catalogue_release.py` gained `run`, `sources`, `declare` and `propose-ids`. `build_release` gained `sources`, `scope`, `known_gaps` and `rows_per_block` with defaults that keep the fixture bytes unchanged (the Dart suite still passes against the Python fixture).

## Task Commits

1. **Task 1 (tracer): resume a reconciled release after a failed stage** - `9c0fbc4` (feat)
2. **Task 2 (TDD) RED: failing tests for eligible sources and coverage drift** - `249e0bd` (test)
3. **Task 2 (TDD) GREEN: ingest eligible fixed-sky sources and reject coverage drift** - `f9fee19` (feat)

No REFACTOR commit: nothing needed cleaning after GREEN.

## Task reporting: specification, implementation, mirrors, tests, evidence

| Category | Task 1 | Task 2 |
| --- | --- | --- |
| Specification / API | `docs/catalogue-spec.md` sections 7 and 8; `docs/catalogue-pack-format.md`; `docs/catalogue-build-reproduction.md` (new) | Same sections; `docs/data/catalogue-source-matrix.json` (rights source of record) |
| Implementation | `scripts/catalogue_release_pipeline.py` (stages, checkpoints, OpenNGC adapter, reconcile), `scripts/catalogue_release.py` (`run`, extended `build_release`) | Same module (bright-star adapter, validation, collisions, gates, eligibility, proposals); `catalogue_release.py` (`sources`, `declare`, `propose-ids`) |
| Reference | `scripts/catalogue_core_probe.py` (Dup/NonEx, pins), `scripts/catalogue_id_ledger.py` (ledger lines, `mint_id`, `outside_repository`), `scripts/catalogue_identity_check.py` (alias limits) | Plus `scripts/catalogue_matrix_check.py` rule (`cleared*` status prefix) |
| Source mirrors | Not applicable: no website component or Flutter design-system file changed, so there is nothing to mirror | Not applicable, same reason |
| Tests | `scripts/test_catalogue_release.py`: SourcePipeline, Reconciliation, PipelineCommandLine (21 tests added) | BrightStarAdapter, RowValidation, ReleaseGates, CheckpointSeams, SourceEligibility, ProposedFiles, ProposalCommands, TwoSources, RealSourceEvidence (33 tests added) |
| Handoff evidence | Commands and results under Verification | Same |

Inapplicable categories: website docs and screenshots (no UI or website change); `docs/session-handoff.md` is not edited because the plan commits exclude `.planning` and handoff wording is owned by the orchestrator at phase close.

## TDD gate (Task 2)

- **RED:** `249e0bd`. Command `NO_COLOR=1 python3 -m unittest scripts.test_catalogue_release` ran 77 tests: 55 passed, 21 failed counted by the classifier (23 failures including subtests), 0 errors, 1 skipped. Target `BrightStarAdapter.test_hipparcos_rows_become_star_objects_and_known_stars_keep_their_ledger_ids` failed on `assertIsNone(reason)` with `'unknown_source' is not None`. `gsd_run check tdd-red-evidence` returned `RED_EVIDENCE_OK` / `target_test_failed`. Semantic assessment: the target executed and failed on the planned assertion because no bright-star adapter existed; there was no syntax, import or fixture fault, and the failures that mattered were assertions on refusal reasons, not crashes. Some RED tests are guards that already passed (checkpoint seam, stale-hash, version and dependency properties came from the tracer).
- **GREEN:** `f9fee19`. 80 tests pass, 1 skipped (the real-source evidence test).
- **REFACTOR:** none.

## Verification

| Command | Result |
| --- | --- |
| `python3 -m unittest scripts/test_catalogue_release.py` | 80 tests, OK, 1 skipped (`RealSourceEvidence`: pinned OpenNGC not staged) |
| `python3 -m unittest discover -s scripts -p 'test_catalogue*.py'` | 118 tests, OK, 1 skipped |
| `flutter test --no-pub test/features/catalog/data/artifacts` | 26 tests, all passed (Dart reads the Python-built fixture unchanged) |
| `python3 scripts/catalogue_identity_check.py --check` | ok |
| `python3 scripts/catalogue_matrix_check.py --check` | ok |
| Tracer re-verification before expansion | 47 tests OK before Task 2 began |

Not run, with reasons: Flutter analysis (no Dart or `lib/` file changed); website type check, lint, builds, consistency and screenshots (no website change); any real OpenNGC or bright-star build (the owner has not staged `/tmp/astr-d0`; the skipped test is the placeholder); reading a pipeline-built release (more than one row per block) with the Dart reader (not covered by any test yet); any call to the production Worker, R2 or D1 (forbidden this phase).

## Decisions Made

See `key-decisions`. Two worth stating: row-level quarantine departs from the core probe's whole-file failure, and is only safe because reconcile refuses any quarantine the declaration does not list; and the manifest's `publishable` stays `false` because the publish rights guard is plan 04's.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Gitignored deliverable force-staged by explicit path**
- **Found during:** Task 1
- **Issue:** `docs/*` is gitignored with an allowlist and `docs/catalogue-build-reproduction.md` is a plan deliverable.
- **Fix:** `git add -f` on exactly that path, following the repo precedent from plan 01.
- **Commit:** `9c0fbc4`, `f9fee19`

**2. [Rule 2 - Missing critical] A release with fixture ids can never be marked cleared**
- **Found during:** Task 2
- **Issue:** a real run with `id_policy: ledger-or-fixture` would have stamped `cleared: true` on a release whose ids are `1FXT` test ids.
- **Fix:** a source is `cleared` only for a real run under policy `ledger`; otherwise it is `fixture: true`. Two tests cover both directions.
- **Commit:** `f9fee19`

**3. [Rule 1 - Bug] Four RED test expectations corrected**
- **Found during:** Task 2 (three before the RED commit, three while turning GREEN)
- **Issue:** my hand-computed expectations were wrong: an alias count of 6 where the design gives 4, a Dup's `NGC` column needing the zero-padded `0200` the probe expects, a quarantine count of 4 where the cascaded Dup makes 5, and a real-run test that assumed fixture ids could be cleared.
- **Fix:** corrected the tests to the specified behaviour; no implementation was bent to a wrong test. The real-run test was replaced by two tests (see deviation 2).
- **Commit:** `249e0bd`, `f9fee19`

**Total deviations:** 3 (1 blocking, 1 missing-critical, 1 bug). **Impact:** none on scope.

### Plan-vs-instruction conflict (not a code deviation)

The plan's `<output>` and `AGENTS.md` say to keep the SUMMARY unstaged and never stage `.planning`; the dispatch instructions require the SUMMARY to be committed. As in plans 01 and 02, only the SUMMARY is committed. `STATE.md`, `ROADMAP.md` and `WINDOWS.md` carry unrelated uncommitted owner edits, so they were updated in the working tree through the SDK and not staged.

## Known Stubs

None. `RealSourceEvidence` is a skipped test, not a stub; it is recorded in `.planning/WINDOWS.md` as an unrun verification.

## Threat Flags

None. The pipeline reads only local files the owner stages, writes only under its work directory, and makes no network request. T-15-05 and T-15-06 are mitigated by output-hash checkpoint verification, pin checks and membership reconciliation.

## Issues Encountered

None blocking. The bright-star final source is still the owner's decision (gate G3), so that adapter has no approved pin of its own.

## Next Phase Readiness

Ready for plan 15-04 (fake-bucket publication, rollback and the rights guard): it can require `reconciliation.json` with `acknowledged: true` and a matching `manifest_sha256`, and the manifest's source stamps already carry `cleared`, `fixture` and `dry_run`. Still open for the owner: stage the pinned OpenNGC files to turn the skipped real-evidence test into a measurement, supply the bright-star file, and approve a declared coverage for them.

## Self-Check: PASSED

Created files `scripts/catalogue_release_pipeline.py` and `docs/catalogue-build-reproduction.md` exist; commits `9c0fbc4`, `249e0bd` and `f9fee19` are ancestors of HEAD; `check evaluation-scope --plan 15-03 --commits-only` resolved the plan's commits.
