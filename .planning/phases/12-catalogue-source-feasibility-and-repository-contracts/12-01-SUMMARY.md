---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "01"
subsystem: catalogue-data-rights
tags: [catalogue, licensing, rights-register, coverage-matrix, python-stdlib, docs-generation]

requires:
  - phase: 11-astronomy-contract-completion
    provides: none needed; this plan is documentation and offline tooling only
provides:
  - docs/data/catalogue-source-matrix.json, the machine-readable rights register (17 sources), family by mode coverage matrix (8 families, 40 cells) and gate states (G1-G6)
  - scripts/catalogue_matrix_check.py, an offline vocabulary and invariant checker, renderer and doc-equality check
  - generated rights, coverage and gate tables in docs/catalogue-d0-report.md section 8 and a generated request status table in docs/catalogue-source-questions.md
affects: [12-03, 12-11, 12-13, 12-14, 12-15]

actuals:
  tokens: 20675
  tasks: 3
  commits: 3
plan_head_before: b16e365417c15f9347a404118660c30152c11af2
plan_head_after: 61d9c8b2c26a82d13da15a71367785f6ac0d8a33
commits: 3

tech-stack:
  added: []
  patterns:
    - "Single JSON source of truth rendered into marker-delimited blocks in docs, with --check failing on any difference"
    - "Controlled vocabularies and invariants enforced in code (D-01 route/rights coupling, D-02 evidence for cleared rows, candidate cannot be adopted)"
    - "Forbidden-claims tripwire with seeded violation and negated-clean samples so a silent scan fails the check"

key-files:
  created:
    - docs/data/catalogue-source-matrix.json
    - scripts/catalogue_matrix_check.py
  modified:
    - docs/catalogue-d0-report.md
    - docs/catalogue-source-questions.md

key-decisions:
  - "A live-only cell backed by a lookup service that is not a registered source (SIMBAD) carries rights_status live-only-uncleared with empty source_refs; a cleared cell must cite at least one source and every cited source must be cleared"
  - "Sources whose obligations are not yet determined use the vocabulary value not-established rather than an invented obligation"
  - "AT-HYG carries licence_chain_unresolved, which the checker ties to candidate-not-adopted so it cannot be relabelled as cleared"
  - "Constellations use route not-used with coverage no-source-selected; the CDS VI/49 candidate is recorded but not adopted"

patterns-established:
  - "Generated blocks: <!-- catalogue-matrix:NAME:begin/end --> markers; only text between them is rewritten by --write-docs"
  - "Gate states are open or narrowed only; closed is rejected by the checker"

requirements-completed: ["CAT-01"]

coverage:
  - id: D1
    description: "Machine-readable rights register (17 sources), 8 family by 5 mode coverage matrix and G1-G6 gate states with controlled vocabularies"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --check"
        status: pass
    human_judgment: false
  - id: D2
    description: "Checker enforcing D-01, D-02, candidate-not-adopted, request status and gate invariants, with a forbidden-claims scan over six docs"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --check (seeded violations flagged, negated samples pass); scratch-copy tamper and mutation runs"
        status: pass
    human_judgment: false
  - id: D3
    description: "Generated rights, coverage, gate and request-status tables in the D0 report and the source questions doc equal the JSON"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --write-docs && python3 scripts/catalogue_matrix_check.py --check"
        status: pass
    human_judgment: false
  - id: D4
    description: "Accuracy of the recorded licence wording, ESA quotes and the classification of probe evidence into family and mode cells"
    requirement: "CAT-01"
    verification: []
    human_judgment: true
    rationale: "Licence quotes come from a summarising fetch tool (assumption A12) and which provider probe counts for which family cell is a judgement the checker cannot test; the owner should spot-check the three ESA URLs and the stars-bright-core and sdss rows"

duration: 4min
completed: 2026-12-06
status: complete
---

# Phase 12 Plan 01: Catalogue source matrix Summary

**One JSON matrix of 17 sources, 8 families by 5 search modes and 6 gates, enforced by an offline stdlib checker whose rendered tables in the D0 report and the request drafts are compared to the JSON on every run.**

## Performance

- **Duration:** 4 min
- **Started:** 2026-12-06T17:20:10Z
- **Completed:** 2026-12-06T17:24:37Z
- **Tasks:** 3
- **Files modified:** 4 (2 created, 2 modified)

## Accomplishments

- Tracer: one OpenNGC rights row and one deep-sky-core coverage row travelled from JSON through the checker into section 8 of the D0 report; tampering with a rendered cell in a scratch copy made `--check` exit non-zero.
- Rights register for all 17 sources with release-specific evidence for cleared rows (OpenNGC CC BY-SA 4.0 with pinned SHA-256 values; Hipparcos I/239 and Gaia DR3 under the ESA CC BY-NC position with the 2026-12-06 re-read, quotes and a residual-risk note). Every uncleared source is live-only with its request drafted and unsent; AT-HYG and COBS are candidate-not-adopted; the Legacy Surveys image licence and acknowledgement pages clear nothing.
- Family by mode matrix: all 40 cells carry a coverage status, route, rights status and evidence reference; deep-sky-deep is not-measured with "live route coverage not demonstrated", constellations are no-source-selected, and SIMBAD literal misspelling is recorded as unsupported-by-provider for stars typo.
- Gates G1-G6 recorded as open (G1, G4, G5, G6) or narrowed (G2, G3) with owner-pending work; the checker rejects any other state, so none can be recorded as closed.

## Task Commits

1. **Task 1: Tracer, one rights row and one coverage row through the checker into the D0 report** - `8cec97f` (feat)
2. **Task 2: Complete the rights register and the request status table** - `79d1b56` (feat)
3. **Task 3: Complete the family by mode coverage matrix and gate states** - `61d9c8b` (feat)

**Plan metadata:** not committed (`commit_docs` is false; SUMMARY, STATE and ROADMAP stay local).

Tracer gate: end-of-phase mode with an automated-only verify, so the verify was re-run after the Task 1 commit and passed ("Tracer verified end-to-end - expanding").

## Files Created/Modified

- `docs/data/catalogue-source-matrix.json` - rights register, coverage matrix, gate states and vocabularies (force-added: `docs/data/*` is ignored)
- `scripts/catalogue_matrix_check.py` - validation, rendering, `--write-docs`, `--check`, forbidden-claims scan (standard library only, no network module)
- `docs/catalogue-d0-report.md` - new section 8 with generated rights, coverage and gate blocks (no existing text changed)
- `docs/catalogue-source-questions.md` - first sentence now links the generated status table; new "Request status (generated)" section; no request wording changed

## Decisions Made

- Live-only cells served by a lookup service that is not a registered source (SIMBAD) use rights_status live-only-uncleared and an empty source_refs list; the checker still forbids a cleared cell without at least one cited source and forbids any cleared cell over an uncleared source.
- Added the `not-established` obligations value for rows whose obligations are unknown, instead of inventing a credit obligation.
- Added `licence_chain_unresolved` on AT-HYG, tied by the checker to candidate-not-adopted, so Gaia/Hipparcos-derived terms are never relabelled share-alike.
- Constellations use route not-used with no-source-selected (checker couples the two).

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Checker crashed on an invalid matrix instead of reporting it**
- **Found during:** Task 3 (negative mutation test removing a mode cell)
- **Issue:** `--check` still tried to render docs after validation failed and raised KeyError.
- **Fix:** doc comparison runs only when the matrix is valid; the forbidden-claims scan still runs.
- **Files modified:** scripts/catalogue_matrix_check.py
- **Verification:** the mutation now prints `FAIL family stars-deep: cells must be exactly ...` and exits 1.
- **Committed in:** 61d9c8b

### Additive schema choices (not bugs)

Optional fields beyond the plan's list: `request_ref`, `request_destination`, `request_note`, `request_date`, `residual_risk`, `licence_chain_unresolved` on sources; `recorded` on gates; vocab keys `obligations` and `gate_states`; a Note column in the rights table and a Phase 12 recorded column in the gates table. The top-level keys are exactly those the plan names.

---

**Total deviations:** 1 auto-fixed (1 bug)
**Impact on plan:** none on scope; the additive fields make residual risk and request notes visible in the rendered tables.

## Issues Encountered

- The SDSS row is `drafted-unsent` as the plan and its acceptance criterion require, but the "Deep-source rights / exports" draft does not name SDSS (it names PGC2003, 2MASS XSC, Legacy Surveys and Pan-STARRS1). The row's request note says it is covered only through the draft's generic deep-source wording and that no primary SDSS licence was read. The owner should add a dedicated draft if SDSS hosting is wanted.
- The scan files `docs/catalogue-spec.md`, `docs/catalogue-search-feasibility.md` and `docs/next-steps.md` carry the owner's uncommitted edits; they were read by the claims scan only and not edited or staged. The scan passes against the working tree as it stands.

## User Setup Required

None - no external service configuration required. No request draft was sent and no network call was made.

## Next Phase Readiness

- Plans 12-03, 12-11, 12-13 and 12-14 can read and update gate states through the JSON; 12-14 mirrors the JSON to the website.
- Owner actions that remain open: send or decline the drafted requests and record the status in the matrix; spot-check the three ESA URLs (assumption A12); optional `.gitignore` allowlist entries so `docs/data/catalogue-source-matrix.json` need not be force-added (handoff in plan 12-15).
- Gate G1 stays open and the D0 release gate remains open.

## Self-Check: PASSED

- Files found: docs/data/catalogue-source-matrix.json, scripts/catalogue_matrix_check.py, docs/catalogue-d0-report.md, docs/catalogue-source-questions.md
- Commits found on HEAD: 8cec97f, 79d1b56, 61d9c8b
- `python3 scripts/catalogue_matrix_check.py --check` prints the ok line; matrix has 17 sources, 8 families, 40 cells, gate states ['narrowed', 'open']; no network module import; `git diff --check` clean.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-06*
