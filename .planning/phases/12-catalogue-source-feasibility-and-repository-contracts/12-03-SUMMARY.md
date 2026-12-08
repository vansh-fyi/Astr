---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "03"
subsystem: catalogue-data-tooling
tags: [openngc, sqlite, python, prototype-core, alias-index, hipparcos]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: "normalise() designation grammar in scripts/astr_catalogue_paths.py; D0 report figures to reconcile"
provides:
  - "scripts/catalogue_core_probe.py: prototype core builder and reproducibility check (reads owner-staged files only, no network)"
  - "docs/data/catalogue-core-probe.json: pins, reconciled OpenNGC counts, Dup targets, alias statistics, core sizes and content hash, desktop timings, honest bright-star status"
  - "Prototype SQLite core (objects, aliases, redirects, bright_stars) written outside the repository for plan 12-06's device harness"
affects: [12-06 device harness, 12-09 owner runbook, 12-13 budget lock and D0 report update, 12-14 mirror]

actuals:
  tokens: 8584
  tasks: 3
  commits: 3

tech-stack:
  added: []
  patterns:
    - "Deterministic record fields (pins, counts, alias stats, row counts, content hash) are re-derived by --check; byte sizes, timings and retrieval dates are measurements and never compared"
    - "Optional owner-supplied input: present and valid, present and invalid (hard failure, none used), or absent (recorded as not included, nothing substituted)"

key-files:
  created:
    - scripts/catalogue_core_probe.py
    - docs/data/catalogue-core-probe.json
  modified: []

key-decisions:
  - "Dup rows that carry both an NGC and an IC value resolve to the one candidate that is a real object; a candidate that is itself a Dup is ignored, never followed (3 source rows, listed in dup_targets.ignored_candidates)"
  - "Bright-star and OpenNGC alias statistics stay separate: HIP aliases are excluded from aliases.* so those figures do not change between the included and absent states"
  - "core.openngc_content_sha256 added beside content_sha256 so --check can still verify the OpenNGC part when the record includes bright stars but the file is absent"

patterns-established:
  - "Prototype core uses provisional keys openngc:<Name> and hip:<n>; no ObjectId is minted in Phase 12"
  - "Owner-run staging commands exist only as docstring and --help text, never executed"

requirements-completed: ["CAT-01"]

coverage:
  - id: D1
    description: "OpenNGC v20260501 reconciled from pinned inputs: 14,033 rows, 652 Dup, 10 NonEx, 13,371 objects, every Dup target resolved"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_core_probe.py --check --inputs /tmp/astr-d0 (ok   prototype core record reproduces)"
        status: pass
    human_judgment: false
  - id: D2
    description: "Prototype SQLite core (13,371 objects, 65,100 alias-object pairs, 662 redirects) with sizes, alias statistics and desktop-not-phone timings, never under assets/"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_core_probe.py --inputs /tmp/astr-d0 --core-out assets/db/should-refuse.db --record /dev/null (exit 2, file absent)"
        status: pass
      - kind: other
        ref: "python3 scripts/catalogue_core_probe.py --check --inputs /tmp/astr-d0"
        status: pass
    human_judgment: false
  - id: D3
    description: "Hipparcos bright-star path: strict validation, included/absent/invalid states, and the recorded outcome (not included: owner has not supplied the file)"
    requirement: "CAT-01"
    verification:
      - kind: other
        ref: "synthetic fixtures in a scratch directory: included, verified, not verified, tampered, not-included-but-present, seven invalid files and a 2000-row file all behaved as specified"
        status: pass
    human_judgment: true
    rationale: "The measured bright-star count needs the owner-supplied file; until then the record states not included. Only the owner can supply it."
  - id: D4
    description: "--help prints the owner-run input-staging commands as text that is never executed; the script has no network or process-starting imports"
    verification:
      - kind: other
        ref: "help grep for bright-stars.csv, I/239/hip_main, NGC.csv, addendum.csv and the not-executed statement; comment-filtered no-network count is 0"
        status: pass
    human_judgment: false

duration: 8min
completed: 2026-12-06
status: complete
plan_head_before: 34499f641d1dbe5cc9b870d7efac8a075439cf50
plan_head_after: 6b6668130d417fb1ebcf80c24b4c44ce72bd1203
commits: 3
---

# Phase 12 Plan 03: Prototype core probe Summary

**OpenNGC v20260501 reconciled to 13,371 objects (652 Dup merges, 10 NonEx retirements) and built into a 3.5 MB prototype SQLite core with a reproducible record; bright stars honestly recorded as not included.**

## Performance

- **Duration:** about 8 min
- **Started:** 2026-12-06T17:36Z (approximate; commit ledger written 17:37:51Z)
- **Completed:** 2026-12-06T17:42Z
- **Tasks:** 3
- **Files modified:** 2 (both new)

## Accomplishments

- The pinned inputs reproduce exactly: 14,033 rows (13,969 NGC.csv plus 64 addendum.csv), 652 Dup, 10 NonEx, 13,371 objects. Every Dup target resolves: 649 by NGC or IC number, 2 with a component suffix (IC0573 to NGC3058 NED02, IC5195 to NGC7242 NED02), 1 by the M column (M102 to NGC5457), 0 unresolved.
- Prototype core written to `/tmp/astr-d0/astr-core-prototype.db` (outside the repository): 13,371 objects, 65,100 alias-object pairs, 662 redirects (652 merged, 10 retired). Size 3,518,464 bytes, 1,003,934 bytes gzip level 9. content_sha256 `6e310dc339782e8f77a4e5c1f385a4387bb97acfc31f8506ebc17d1776f5aa3f`.
- Alias statistics keep two separate fields: 65,089 distinct alias strings and 65,100 alias-object pairs (max fan-out 3, p99 fan-out 1, longest alias 39 bytes, at most 11 aliases on one object). The D0 report's 65,764 is reproduced exactly only when Dup and NonEx rows are indexed as if they were objects (`alias_object_pairs_if_dup_and_nonex_rows_were_indexed`), so it is not comparable with the 13,371-object pair count.
- Desktop timings (labelled desktop-not-phone, seed 20261206, 2,000 queries each): exact lookup p50 0.0039 ms, p95 0.0047 ms; prefix lookup (limit 50) p50 0.0164 ms, p95 0.0176 ms. These are laptop figures, not phone measurements.
- Bright stars: **not included**. The owner has not staged `bright-stars.csv`, so the record states `included: false` with the reason "no owner-supplied bright-star file; bright stars not included; nothing substituted". The owner can add the file later and re-run the first command of Task 3 (the build with `--bright-stars`, then `--check`); the exact owner-run commands are printed by `python3 scripts/catalogue_core_probe.py --help`.

## Task Commits

1. **Task 1: Tracer - pinned OpenNGC inputs to reconciled object counts** - `8b6bf55` (feat)
2. **Task 2: Prototype SQLite core with sizes, alias statistics and desktop timings** - `0f1e671` (feat)
3. **Task 3: Optional owner-supplied Hipparcos bright stars, or recorded as not included** - `6b66681` (feat)

**Plan metadata:** not committed (`commit_docs` is false; skipped by the owner's configuration).

Tracer feedback gate: the Task 1 verify (build plus `--check`) was re-run before the expansion tasks and passed, so expansion proceeded.

## Files Created/Modified

- `scripts/catalogue_core_probe.py` - prototype core builder and `--check`; flags `--inputs`, `--check`, `--core-out`, `--record`, `--bright-stars`, `--bright-stars-retrieved`; `--help` epilog carries the owner-run commands as text
- `docs/data/catalogue-core-probe.json` - committed record (label, pins, counts, dup_targets, aliases, core, desktop_timing, bright_stars)

Both files sit under `.gitignore`d `docs/data/*` and `scripts` additions were staged with `git add -f` by explicit path, as the plan directs; `.gitignore` itself was not touched.

## Decisions Made

- Three Dup rows (IC0843, IC4088, NGC5620) carry both an NGC and an IC value and the plan's rule names no tie-break. Each has exactly one candidate that is a real object (the other is itself a Dup), so the real one is the target and the Dup candidate is ignored and listed in `dup_targets.ignored_candidates` as a source fact. A row with zero or more than one real candidate would stop the build with the details (none occurred).
- `objects.family` is the constant `deep_sky` for every OpenNGC object and `type` keeps the OpenNGC code, because the plan does not define a family mapping and the spec's families are coarser than OpenNGC types.
- `bright_stars` table exists in every core (empty when not included); the whole-core content hash covers it only when included. `core.openngc_content_sha256` is always recorded so the OpenNGC part stays verifiable in every state.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Tie-break for Dup rows with both NGC and IC values**
- **Found during:** Task 1
- **Issue:** The plan reads the target "from whichever of the NGC, IC or M columns is populated", which is ambiguous for the three rows with two populated columns, and following a Dup candidate would chain through a Dup.
- **Fix:** Pick the single real-object candidate, ignore Dup/NonEx candidates when a real one exists, and record each ignored candidate. Unresolved or ambiguous still stops the build.
- **Files modified:** scripts/catalogue_core_probe.py, docs/data/catalogue-core-probe.json
- **Verification:** `dup_targets.unresolved` is 0; `--check` reproduces it.
- **Committed in:** 8b6bf55

**2. [Rule 2 - Missing critical] Extra record fields for honest reconciliation**
- **Found during:** Tasks 2 and 3
- **Issue:** The record needed to say which of the D0 report's alias figures it can be compared with, and `--check` needed to keep verifying the OpenNGC part when the bright-star file is absent but the record includes it.
- **Fix:** Added `aliases.alias_object_pairs_if_dup_and_nonex_rows_were_indexed`, `aliases.max_aliases_per_object` and `core.openngc_content_sha256`.
- **Files modified:** scripts/catalogue_core_probe.py, docs/data/catalogue-core-probe.json
- **Committed in:** 0f1e671, 6b66681

---

**Total deviations:** 2 auto-fixed (2 missing critical). **Impact on plan:** Both additive; no scope change and no required plan field was dropped.

## Issues Encountered

- The module imports `normalise` from `scripts/astr_catalogue_paths.py`, as the plan directs. That module imports stdlib `urllib`, `http` and `socket` at its top level, so those modules are loaded transitively, but no request is ever made and the probe file itself contains no network, process-starting or shell-out import or call (comment-filtered count 0). A plan author tightening "imports no network module" literally would want `normalise` copied instead.
- The 12-03 plan's owner-gates page (`docs/catalogue-owner-gates.md`) does not exist yet (plan 12-09); the probe's help therefore does not refer to it.

## Checks Actually Run

- `python3 scripts/catalogue_core_probe.py --inputs /tmp/astr-d0 --core-out /tmp/astr-d0/astr-core-prototype.db --record docs/data/catalogue-core-probe.json` then `--check --inputs /tmp/astr-d0`: build succeeded; `ok   prototype core record reproduces` plus `bright stars: not included (record); input absent`.
- Counts print `14033 652 10 13371`; `dup_targets.unresolved` is 0; `core.row_counts.redirects` 662 and `objects` 13371.
- Builder refusal: `--core-out assets/db/should-refuse.db --record /dev/null` exits 2 and creates no file.
- Bright-star record consistency one-liner prints `ok   bright_stars record is consistent`; help grep prints `ok   help prints the owner-run commands`.
- Comment-filtered no-network count is 0; `git diff --check` clean; no `.csv` or `.db` file under the repository.
- Tamper test: a record with a wrong content hash makes `--check` fail with exit 1; `--check` without `--inputs` validates only the arithmetic.
- Bright-star states exercised with synthetic fixtures kept only in the session scratch directory (never in the repository, never in the committed record): included then verified, included with the file absent (not verified, exit 0), tampered file (FAIL), record not included with file present (note, exit 0), seven invalid files (bad header, no rows, ra 360, dec 91, vmag 6.6, duplicate hip, hip 0) and a 2,000-row file, each failing non-zero with the problem named and no record written. The committed record was byte-identical before and after.

## Network and Provider Contact

Both OpenNGC files were read from the owner-staged directory `/tmp/astr-d0` after their SHA-256 values matched the pins. The executor made no network request, contacted no data provider and called no production Worker, D1 or R2 endpoint.

## Known Stubs

None.

## User Setup Required

Optional only: stage `bright-stars.csv` (Hipparcos I/239, V at most 6.5) with the commands printed by `python3 scripts/catalogue_core_probe.py --help`, then re-run the build with `--bright-stars` and `--check`. Without it the record keeps saying bright stars were not included.

## Next Phase Readiness

- The prototype core is ready for plan 12-06's device harness; figures here are desktop-only and the 50 MB core remains a proposal until plan 12-13 locks numbers from owner device runs.
- Spec pages to update in plan 12-13: `docs/catalogue-d0-report.md` (sections 1 and 4) and `docs/catalogue-spec.md` section 10. The probe is prototype tooling and is not mirrored unless plan 12-14 quotes it.

## Self-Check: PASSED

- FOUND: scripts/catalogue_core_probe.py
- FOUND: docs/data/catalogue-core-probe.json
- FOUND commits: 8b6bf55, 0f1e671, 6b66681 (all ancestors of HEAD)

---
*Phase: 12-catalogue-source-feasibility-and-repository-contracts*
*Completed: 2026-12-06*
