---
phase: 12-catalogue-source-feasibility-and-repository-contracts
plan: "14"
subsystem: website-docs
tags: [website, catalogue, rights-matrix, source-mirror, mdx, validators]

requires:
  - phase: 12-catalogue-source-feasibility-and-repository-contracts
    provides: plan 12-13 specification text, plans 12-02 to 12-12 contract code and vectors, plan 12-09 validators and the matrix, plan 12-11 owner gate records
provides:
  - "website/content/catalogue-paths.mdx: new sections Identity contract (Phase 12) and Coverage and rights matrix, updated Limits and Implementation"
  - "Three source mirrors (matrix JSON, identity vectors JSON, catalog_lookup.dart) through the manifest and sync tool"
  - "scripts/catalogue_matrix_check.py --emit-mdx, --write-mdx and --check-mdx: page tables generated from the matrix and mechanically checked, with verbatim checks of three quoted residual risks"
affects: [phase-12 plan 12-15 handoff, phase 13+ catalogue work, any change to the source matrix]

actuals:
  tokens: 5200
  tasks: 3
  commits: 4
plan_head_before: 2dfbd77d6216edb780f905785825ed13672f8168
plan_head_after: 9245e5b32f5d1d56266882c91900ff233a1d78d1

tech-stack:
  added: []
  patterns:
    - "Page tables generated from a JSON matrix between marker comments and checked byte for byte, so the public page cannot drift"
    - "Matrix text is quoted unchanged; markup characters are refused instead of escaped"

key-files:
  created:
    - website/content/source/docs/data/catalogue-source-matrix.json
    - website/content/source/docs/data/catalogue-identity-vectors.json
    - website/content/source/lib/features/catalog/domain/identity/catalog_lookup.dart
  modified:
    - website/content/source/manifest.json
    - website/content/catalogue-paths.mdx
    - scripts/catalogue_matrix_check.py

key-decisions:
  - "The lookup excerpt lists the four state classes and not CatalogLookup: the site's symbol cutter has no rule for a sealed class and cut only the one-line constructor, so the sealed base is described in prose (website source tooling left unchanged)"
  - "The rights table carries an Obligations column in addition to the planned columns, so the SA and NC obligations are shown as the matrix states them (D-02)"
  - "Each generated table carries a DocTable caption (an existing prop) instead of a separate heading"
  - "TypeScript port of the normaliser or identity vectors: not added; recorded default with the owner decision pending, stated on the page"

requirements-completed: [CAT-01, CAT-02]

coverage:
  - id: D1
    description: "Page section Identity contract (Phase 12): four lookup states and an excerpt read from the mirrored catalog_lookup.dart by symbol, one CodeTabs kept"
    requirement: CAT-01
    verification:
      - kind: integration
        ref: "cd website && npm run check; npm run build; npm run build:turbo; npm run check -- --http prod"
        status: pass
    human_judgment: false
  - id: D2
    description: "Rights register (17 rows) and coverage matrix (8 rows) on the page, generated from the matrix and checked by --check-mdx"
    requirement: CAT-02
    verification:
      - kind: unit
        ref: "python3 scripts/catalogue_matrix_check.py --check-mdx"
        status: pass
    human_judgment: false
  - id: D3
    description: "Limits and Implementation text states the evidence and gate states honestly (device not-measured, bucket partial, G1 open with no request sent) and the pending TypeScript-port decision"
    requirement: CAT-02
    verification:
      - kind: other
        ref: "python3 scripts/catalogue_matrix_check.py --check (forbidden-claims scan includes the page)"
        status: pass
    human_judgment: true
    rationale: "Honesty and wording of public claims, and the visual layout at desktop and narrow widths, need a human read; the 200 percent root text view was not run"

duration: 36min
completed: 2026-12-07
status: complete
---

# Phase 12 Plan 14: Publish the contract and rights matrix on the site Summary

**The Catalogue lookup page now documents the delivered identity contract with an excerpt read from a mirrored Dart file, and its 17-row rights register and 8-row coverage matrix are generated from the source matrix and checked against it, with gate states stated in validator words.**

## Performance

- **Duration:** 36 min
- **Started:** 2026-12-07T05:25Z (approx.)
- **Completed:** 2026-12-07T06:01Z
- **Tasks:** 3 (task 1 is the tracer)
- **Files modified:** 6 (3 new mirrors, manifest, page, script)

## Accomplishments

- Tracer: three manifest entries and byte-equal mirrors; a new Identity contract section with a lookup-state table and a `SourceExcerpt` of four state classes, outside the single `CodeTabs`. The static check, both builds and the HTTP check pass on it.
- `--emit-mdx`, `--write-mdx` and `--check-mdx` added to the matrix script. The page block between `{/* catalogue-matrix:mdx:begin */}` and `{/* catalogue-matrix:mdx:end */}` is generated; the check also requires the ESA, AT-HYG and constellation residual-risk quotes to appear verbatim.
- Limits section: ESA quotes (A12), unread constellation licence (A11), AT-HYG chain (A8), the 3I/ATLAS observation, the OpenNGC counts (14,033 rows, 652 Dup, 10 NonEx, 13,371 objects, 65,089 alias strings and 65,100 alias and object pairs, desktop-not-phone timings), device not-measured, bucket partial, G1 open with no request sent, bright stars not included, and cost as design-bounded exposure with an unrehearsed kill switch.
- Implementation section: contract files by path, the two shared vector files, the three offline commands, and the React and TypeScript applicability with the owner decision pending.

## Task Commits

1. **Task 1 (tracer): mirrors and Identity contract section** - `b617199` (docs, website)
2. **Task 2: generate and check the page tables** - `8bf0c93` (feat, app: scripts/catalogue_matrix_check.py) and `3886f10` (docs, website: the page)
3. **Task 3: limits, implementation, applicability** - `9245e5b` (docs, website)

No plan metadata commit: `commit_docs` is false, nothing under `.planning/` was committed.

## Commands actually run

| Command | Result |
| --- | --- |
| `node website/scripts/sync-source.mjs` then `--check` | exit 0, "ok   97 source copies match the repository" (only the three new mirrors were added) |
| `python3 scripts/catalogue_matrix_check.py --write-mdx`, `--check-mdx`, `--check` | exit 0, both "ok   catalogue page tables match the matrix" and "ok   catalogue source matrix and rendered docs agree" |
| `(cd website && npm run check)` (after tasks 1, 2 and 3) | exit 0, no FAIL line |
| `npx tsc --noEmit` | exit 0 |
| `npm run lint` | exit 0 |
| `npm run build` (webpack) | exit 0, /catalogue-paths prerendered |
| `npm run build:turbo` | exit 0 |
| `npm run check -- --http prod` | exit 0, pages 200, headless Chrome console clean, server log clean |
| `npm --prefix website run check:catalogue` | exit 0, "ok   Python catalogue contracts and corruption checks" and "ok   dart passes the shared vectors (27 reads)" |
| `python3 scripts/catalogue_identity_check.py --check`, `catalogue_capacity_check.py --check` | exit 0 |
| `git diff --check` on the script and page | exit 0 |
| Hand-edit demonstration (scratch copy under the session scratchpad) | one changed cell: `--check-mdx` exit 1 with "the generated tables differ from the matrix"; `--write-mdx` then restored exit 0 |
| Row counts of the generated block | 17 rights rows, 8 coverage rows |

The owner's dev server was not running at the time (checked with `ps` before each build), so builds ran in website/.next in place; no scratch copy of the website was needed. A temporary `next start` I launched on port 3457 for screenshots was stopped. No network request and no call to any Worker, D1 or R2 endpoint were made.

## Visual review

Headless Chrome screenshots were taken against a local production server at 1440 px and 500 px width and viewed by the executor: the two new sections read in order, the generated tables wrap without clipping at 1440 px and stack as label and value rows at 500 px, the Dart excerpts are legible, and no sentence says a path is built or a source adopted. The 200 percent root text view was **not run** (headless Chrome with no setting for root text size). Screenshots are in the session scratchpad and not committed.

## Deviations from Plan

**1. [Rule 1 - Bug] Dropped `CatalogLookup` from the excerpt symbols**
- **Found during:** Task 1
- **Issue:** the site's `extractSymbol` has no rule for `sealed class`, so `CatalogLookup` cut only the one-line `const CatalogLookup();` constructor, a misleading excerpt.
- **Fix:** symbols are the four state classes; the sealed base is described in one prose sentence. No website source tooling was changed (outside the plan and the owner's design system).
- **Files modified:** website/content/catalogue-paths.mdx
- **Committed in:** b617199

**2. [Rule 2 - Missing critical] Added an Obligations column to the rights table and verbatim-quote checks**
- **Found during:** Task 2
- **Issue:** the planned columns omitted the SA and NC obligations that must-have D-02 requires to be shown; the hand-quoted residual risks could drift from the matrix.
- **Fix:** Obligations column; `--check-mdx` also requires the three quoted notes to appear verbatim.
- **Files modified:** scripts/catalogue_matrix_check.py, website/content/catalogue-paths.mdx
- **Committed in:** 8bf0c93, 3886f10

**Total deviations:** 2 auto-fixed (1 bug, 1 missing critical). **Impact:** none on scope.

## Issues Encountered

None blocking. The owner-dirty baseline diff differs from the current `git diff` only in index hashes and hunk line offsets (HEAD moved since the baseline); the added and removed lines are identical. No owner-dirty file was staged or changed.

## Known Stubs

None.

## Threat Flags

None. No new endpoint, auth path or file access; the script reads local files only.

## Open items for the owner (human verification and decisions)

- Open the page at 1440 px and 500 px, and at 500 px with 200 percent root text (not run here), and confirm the docs header does not cover the title (a pre-existing chrome issue may appear).
- **Owner decision pending:** whether a TypeScript port of the normaliser or the identity vectors is wanted. The page records the default (none added).
- Gates remain as recorded: device measurements not-measured, bucket gate partial (O3, O4 deferred), G1 open with no request sent, G2, G3 and G5 narrowed, G4 and G6 open, bright stars not included.

## Next Phase Readiness

Ready for plan 12-15 (handoff evidence). The page, mirrors and checks are consistent as of `9245e5b`.

## Self-Check: PASSED

- Files exist: the three new mirrors under website/content/source, the page, the script, this SUMMARY.
- Commits are ancestors of HEAD: b617199, 8bf0c93, 3886f10, 9245e5b.
- `git rev-list --count 2dfbd77..HEAD` = 4, equal to `commits: 4`.
