---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "13"
subsystem: catalogue-docs
tags: [documentation, runtime-contract, catalogue-spec, d0-report, gate-states, budget-lock, recents-cap]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plans 12-02 to 12-12 identity, lookup, redirect, record, capability and migration code; plan 12-11 owner gate records; plan 12-09 validators
provides:
  - "docs/runtime-contracts.md: scenario 5 fixed to Forty-one and the new section Catalogue identity and lookup contract (Phase 12), every documented name checked against lib"
  - "docs/catalogue-spec.md: inventory counts (section 3), delivered ID, ledger and redirect contract (4), lookup states (5), identity record (7), open budget lock and cost wording (10), ESA re-read (11), narrowed D0 and D1 rows (12)"
  - "docs/catalogue-d0-report.md: Phase 12 update section; generated gate table re-rendered"
  - "docs/data/catalogue-source-matrix.json: G5 narrowed, G4 and G6 open with updated text, none closed"
affects: [12-14, 12-15, phase-15, phase-18]

actuals:
  tokens: 8464
  tasks: 3
  commits: 3

plan_head_before: 71e94cf248b67e2bcf5bcf73a9649d8fb6c40cdd
plan_head_after: 2dfbd77d6216edb780f905785825ed13672f8168

tech-stack:
  added: []
  patterns:
    - "Owner-dirty files edited in place, then only my own hunks staged with git apply --cached --unidiff-zero from a diff against a pre-edit copy"
    - "Budget lock conditional on the capacity validator state; unmeasured figures stay proposals"

key-files:
  created: []
  modified:
    - docs/runtime-contracts.md
    - docs/catalogue-spec.md
    - docs/catalogue-d0-report.md
    - docs/catalogue-search-feasibility.md
    - docs/next-steps.md
    - docs/data/catalogue-source-matrix.json

key-decisions:
  - "Budget lock stays open: the device state is not-measured, so the 50 MB core, 250 MB pack and 100 ms page figures remain proposals and no number was locked"
  - "G5 narrowed because the bucket gate is partial; G4 and G6 stay open because the device state is not measured; no gate closed"
  - "The new runtime-contract section is a ### heading placed just before ## Cache ownership, not directly after the object-detail paragraph, so it does not swallow the unrelated object-events and Recovery and Retry paragraphs"

requirements-completed: [CAT-01, CAT-02]

coverage:
  - id: D1
    description: "Stale Recents scenario fixed; no stale 20-object statement remains in docs, ROADMAP.md, REQUIREMENTS.md or website content"
    requirement: CAT-01
    verification:
      - kind: other
        ref: "! grep -rn -i -E 'twenty-one|at most 20|20-object' docs .planning/ROADMAP.md .planning/REQUIREMENTS.md website/content --include='*.md' --include='*.mdx' (exit 0, no output)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Runtime contract documents the delivered lookup, identity, redirect, record, capability and migration behaviour with names verified against source"
    requirement: CAT-02
    verification:
      - kind: other
        ref: "name-existence loop over 15 class names against lib/features/catalog (ok), fixture-name loop against docs/data/catalogue-identity-vectors.json (ok)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_identity_check.py --check"
        status: pass
    human_judgment: false
  - id: D3
    description: "Specification, D0 report and matrix agree; gate states follow the validators; forbidden-claims scan clean"
    requirement: CAT-01
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --check"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_capacity_check.py --budget docs/data/catalogue-budget-model.json (overage_usd=28.80)"
        status: pass
    human_judgment: false
  - id: D4
    description: "Honest reading of the owner-gated states (device not measured, bucket partial, nothing sent, bright stars absent) in prose"
    verification: []
    human_judgment: true
    rationale: "Wording about rights, cost and measurements is read as fact by the owner and reviewers; a scan cannot judge adequacy of the wording"

metrics:
  duration: 7min
  completed: 2026-12-07
status: complete
---

# Phase 12 Plan 13: Specification, runtime contract and D0 report alignment Summary

**The runtime contract, specification and D0 report now describe the delivered Phase 12 identity and lookup contracts exactly as built, record the budget lock as open (device state not-measured), narrow gate G5 only, and carry the last Recents fix (scenario 5 reads Forty-one, cap 40).**

## Performance

- **Duration:** 7 min
- **Started:** 2026-12-07T05:46:28Z
- **Completed:** 2026-12-07T05:53:33Z
- **Tasks:** 3
- **Files modified:** 6 (all under docs/)

## Accomplishments

- docs/runtime-contracts.md: scenario 5 now reads "Forty-one distinct object opens ... (cap 40, the 41st open evicts the oldest owned payloads)". New section "Catalogue identity and lookup contract (Phase 12)" covers the four lookup states, the seven-value Availability mapping from `LegacyCatalogLookupAdapter`, the 13-character `ObjectId` with the two-scope model from `docs/data/catalogue-id-decisions.json`, the hash-chained ledger (49 lines: 34 mint, 15 bind), redirects with the 8-hop cap, the identity record bounds, the five capabilities with seven absence reasons, provenance, the legacy boundary and migrator, the fixture table (cleared OpenNGC rows versus recorded versus synthetic), and the "Not built in Phase 12" list.
- docs/catalogue-spec.md and docs/catalogue-d0-report.md updated as the plan lists. Section 10 states "Budget lock: open. Not measured on named physical devices; the figures above remain proposals." with the headroom rule for later.
- Matrix gates: G5 narrowed (bucket gate partial), G4 and G6 open with updated text, G1 open, G2 and G3 unchanged (narrowed). None closed. `--write-docs` re-rendered the D0 report's gate table only.

## Task Commits

1. **Task 1 (tracer): fix the stale cap and document the lookup contract** - `88076d1` (docs)
2. **Task 2: specification and D0 report updates, conditional budget lock, gate states** - `c2c20ca` (docs)
3. **Task 3: feasibility note and next-steps** - `2dfbd77` (docs)

Tracer verified end-to-end before expanding (names loop, fixtures loop, matrix check all passed).

**Plan metadata:** not committed. `commit_docs` is false and nothing under `.planning/` is committed by this plan.

## Validator states (actually run, 2026-12-07)

| Command | Result |
| --- | --- |
| `capacity_check --measurements docs/data/catalogue-device-measurements.json --allow-missing` | `{"state": "not-measured", "problems": ["docs/data/catalogue-device-measurements.json does not exist"]}` exit 0 |
| `capacity_check --bucket-gate docs/data/catalogue-bucket-gate.json` | `{"state": "partial", "problems": []}` exit 0 |
| `capacity_check --budget docs/data/catalogue-budget-model.json` | assumed-inputs model, `overage_usd=28.80` at 50,000 installs, exit 0 |
| `catalogue_matrix_check.py --write-docs` then `--check` | `ok   catalogue source matrix and rendered docs agree` |
| `catalogue_identity_check.py --check` | `ok   identity vectors (...)` |
| `git diff --check -- docs` and `git diff --cached --check` | clean |

Rules applied: device not measured, so budget lock open and G4 and G6 open; bucket gate partial, so G5 narrowed.

## Gate states reported honestly

- D-05 device measurements: OPEN, not measured (no measurements file, no emulator or desktop figure substituted).
- D-06 bucket gate: PARTIAL (O1, O2, O5 recorded; O3 and O4 deferred).
- G1: OPEN, no provider request sent (nine sources stay drafted-unsent).
- Bright-star file not supplied: `bright_stars.included` is false and the D0 report says the prototype core holds OpenNGC only.
- D0 release gate remains open. No document claims it complete.

## Inventory counts (spec section 3), searches run 2026-12-07

- `grep -rln "interfaces/i_astro_engine.dart" lib` -> 1 file (`lib/core/engine/astro_engine.dart`, the only implementer, `AstroEngine`); no `test/` file imports it.
- `grep -rln "repositories/i_astro_engine.dart" lib` -> 12 files (1 implementer `JplAstroEngine`, 11 callers); in `test/` 9 files import it and 7 define a fake implementing it.
- `grep -rln "engine/database/\|DatabaseService\|DsoRepository\|StarRepository" lib | grep -v "^lib/core/engine/database/"` -> 2 files, both doc-comment mentions in the separate location database; 0 production consumers. 5 test files under `test/core/engine/database/` use the path.

## Cap search (task 3)

`! grep -rn -i -E "twenty-one|at most 20|20-object" docs .planning/ROADMAP.md .planning/REQUIREMENTS.md website/content --include='*.md' --include='*.mdx'` printed nothing and exited 0. This holds partly because of the owner's uncommitted edits (see below); at HEAD the owner-covered files still carry the old wording until the owner commits.

## Owner's uncommitted hunks versus this plan's hunks

Baseline diff of the owner's cap edit (20 to 40, dated 2026-12-06) was saved before editing and each owner-dirty file was copied. After the plan, `git diff --stat -- docs` shows exactly the owner's baseline sizes and nothing of mine:

| File | Owner hunks left unstaged and unmodified | My hunks (committed) |
| --- | --- | --- |
| docs/runtime-contracts.md | 1 line (cache ownership table row, "At most 40 distinct opened objects", line 376 now) | scenario 5 line; the new section |
| docs/catalogue-spec.md | 10 changed lines (the 40-object wording in sections 2, 5, 7 and 9, and the D4 row of section 12) | inventory paragraph, section 4 and 5 and 7 additions, budget lock, cost wording, ESA re-read, pointer paragraph, D0 and D1 rows |
| docs/catalogue-search-feasibility.md | 3 changed lines (evidence header, finding, Recents paragraph) | one status-authority paragraph |
| docs/next-steps.md | 5 changed lines (the 40-object wording) | D0 row and D1 row |
| docs/session-handoff.md | 2 lines | none (untouched; byte-identical to its pre-plan copy; left for plan 12-15) |

Lines the plan wanted changed that the owner had already changed (satisfied by the owner's uncommitted edit, not touched by me): the "20-object" statements in the spec, feasibility note, next-steps and the runtime-contract cache-ownership row. The committed HEAD text for those lines stays stale until the owner commits. Not-owner files edited normally: docs/catalogue-d0-report.md, docs/data/catalogue-source-matrix.json. Staging used `git apply --cached --unidiff-zero` on a `diff -U0` between the pre-edit copy and the edited file, so line numbers matched HEAD (the owner's edits keep line counts). `git diff --cached` showed no owner hunk before each commit. No `git add` of a whole owner-dirty file, no stash, restore or checkout was used.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Placement of the new runtime-contracts section**
- **Found during:** Task 1
- **Issue:** The plan asks for the section "directly after the existing Catalogue object detail (10-11) paragraph block". That block is followed by the Object events and Recovery and Retry paragraphs under the "Guidance eligibility" heading, so a new heading there would have captured those unrelated paragraphs.
- **Fix:** Added it as `### Catalogue identity and lookup contract (Phase 12)` immediately before `## Cache ownership`, still inside the same part of the document.
- **Files modified:** docs/runtime-contracts.md
- **Committed in:** 88076d1

**Total deviations:** 1 (placement adjustment). **Impact:** none on content.

## Authentication Gates

None.

## Issues Encountered

- zsh expands an unquoted `--include=*.md`; the commands were re-run with quoted globs. The plan's own cap-search command needs the quotes under zsh.
- `catalogue_matrix_check.py --write-docs` also targets docs/catalogue-source-questions.md; its blocks did not change, so the file stayed untouched and nothing outside the plan was staged.
- The Dart tests were not run: this plan changes documentation only, and the new section's "Tests:" line says so.

## Known Stubs

None. No UI, placeholder text or empty data source was added.

## Threat Flags

None. Only documentation and gate text changed.

## Next Phase Readiness

- Plan 12-14 (website mirrors) can mirror the section "Catalogue identity and lookup contract (Phase 12)" and the D0 report's "Phase 12 update".
- Plan 12-15 owns docs/session-handoff.md (the owner's cap hunk is still unstaged there).
- Still open and owner-gated: G1 requests, device runs (D-05), O3 and O4 (D-06), the bright-star file, the constellation source, and the owner's commit of the cap edits.

## Self-Check: PASSED

- Commits 88076d1, c2c20ca and 2dfbd77 are ancestors of HEAD (`git merge-base --is-ancestor`, all FOUND).
- Modified files exist; `git rev-list --count 71e94cf..HEAD` is 3 and matches `commits: 3`.
- Verification commands for all three tasks re-run after the last commit.

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-07*
