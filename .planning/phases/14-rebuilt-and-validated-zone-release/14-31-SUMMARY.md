---
phase: 14-rebuilt-and-validated-zone-release
plan: "31"
subsystem: website-docs
tags: [light-pollution, website-first, g-14-2, content-contract, check-docs, mdx]
status: complete

requires:
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-30 /zone-scale anchors #accuracy and #release, zone-accuracy.json, ZoneAccuracyTable, the JOURNEY_SCAN list"
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-29 single-use release id sentence on /light-pollution (kept unchanged)"
provides:
  - "/light-pollution as reference documentation of the live release zr-20261210-legacy-1: pipeline, source, skyglow, cells, ladder, format, serving, places, limits, regenerate, implementation"
  - "website/content/data/zone-places-25.json: the live release's zone at the 25 reference places, reduced from docs/data/zones/recheck-25.json with path and SHA-256 provenance"
  - "ZonePlacesTable, which throws at build time when the data does not add up; ZoneAccuracyTable and ZonePlacesTable are the only zone tables"
  - "check-docs.mjs: zone-places-25.json assertions replace the two retired data blocks; the journey-marker scan covers light-pollution.mdx"
affects: [14-32]

actuals:
  tokens: 20435
  tasks: 2
  commits: 2
plan_head_before: 341ba033296fec567073fcfd7b5d4aaaf8cf3106
plan_head_after: 4b3a465f52f555a287d356915d1f1c0427a16996

tech-stack:
  added: []
  patterns:
    - "A reduced data file is compared row by row with its original whenever the original exists, not only by hash"

key-files:
  created:
    - website/content/data/zone-places-25.json
  modified:
    - website/content/light-pollution.mdx
    - website/content/zone-scale.mdx
    - website/src/components/docs/demos/sky-tables.tsx
    - website/src/mdx-components.tsx
    - website/scripts/check-docs.mjs
  deleted:
    - website/content/data/zone-calibration.json
    - website/content/data/zone-recheck-25.json

key-decisions:
  - "ZonePlacesTable is a hand-written docs-table, not a DocTable. The unchanged /light-pollution HTTP assertion requires at least 40 plain <tr> rows, and DocTable renders <tr role=\"row\">. Once the hand-written ValidationTable was removed, the page had 16 such rows. Following rule 10 (fix the change, not the check), the table takes the hand-written form its predecessor had (42 rows now)."
  - "The places caption sits outside the scrolling box in figure.docs-table-figure / figcaption.docs-table-caption, the structure DocTable uses, so the 64-character hashes never widen the table at 500 px."
  - "The nearest-station distance is copied unrounded and rounded to 0.1 km only for display. The component also throws if any place has a station within matchRadiusKm, because the caption would then be false."
  - "The measured-error limit reads 'exact at about four in ten stations and within one zone at about eight in ten', the same wording as /zone-scale, instead of the plan's 'about one zone', which is less precise."

requirements-completed: [ZREL-01, ZREL-02, ZREL-03, ZREL-04]

coverage:
  - id: D1
    description: "/light-pollution declares the eleven sections, renders ZonePlacesTable, keeps the single-use sentence and has no journey marker"
    requirement: ZREL-04
    verification:
      - kind: automated_ui
        ref: "cd website && npm run check (content/*.mdx sections; journey markers: none in zone-scale.mdx, offline.mdx, light-pollution.mdx)"
        status: pass
      - kind: automated_ui
        ref: "cd website && npm run check -- --http prod (local build, /light-pollution 200, at least 40 table rows, console clean)"
        status: pass
    human_judgment: true
    rationale: "Whether the copy is plain enough is the owner's call (G-14-2)"
  - id: D2
    description: "zone-places-25.json: 25 rows of the live release, provenance hash equal to recheck-25.json, each zone equal to the original's ladder zone"
    requirement: ZREL-03
    verification:
      - kind: other
        ref: "cd website && npm run check (content/data: zone places are 25 rows of zr-20261210-legacy-1, zone null only outside the coverage, provenance hash matches)"
        status: pass
      - kind: other
        ref: "negative test: New York zone set to 8, check FAILs 'differs from the zr-20261210-legacy-1 ladder zone'; file restored, cmp identical"
        status: pass
    human_judgment: false
  - id: D3
    description: "The five history tables and the two old data files are gone; no link points at a removed section; validation-25.json and zone-impact.json unchanged"
    requirement: ZREL-01
    verification:
      - kind: other
        ref: "git grep for the five table names and for zone-scale#(legacy|impact|calibration)|light-pollution#validation, file absence, git diff --quiet on the two kept files"
        status: pass
    human_judgment: false

duration: 8min
completed: 2026-12-11
---

# Phase 14 Plan 31: /light-pollution as reference documentation of the live release Summary

**/light-pollution now covers only `zr-20261210-legacy-1`: how a zone is calculated, the release file and its checks, serving and lookup, the zones at the 25 reference places, the limits and how to regenerate. The places come from a new hash-checked data file. The five history tables and two old data files are gone, and `npm run check` now fails if this page narrates history.**

## Performance

- **Duration:** about 8 min (2026-12-11T18:19Z to 18:27Z)
- **Tasks:** 2 of 2
- **Files:** 8 (1 created, 5 modified, 2 deleted)

## Accomplishments

- **Page sections:** pipeline, source, skyglow, cells, ladder, format, serving, places ("Reference places"), limits, regenerate, implementation.
- **Kept as they were:** the pipeline, the cells, the regenerate commands, the single-use sentence from 14-29 and the implementation excerpts.
- **Removed from the page:**
  - the three-failures narrative and the atlas comparison table
  - the accuracy and parity subsection with the calibration table
  - the 2026-06-14 run and its table
  - the previous-release sentences in source, ladder and format
  - the retired D1 database sentence
  - the "calibrated chain" sentence and the near-field "step F6" sentence (the stale reference 14-30 handed over)
  - the old-pipeline sentence
- **Skyglow:** reads "F = 0.06, which is not fitted". The parameter table reads `scripts/apply_skyglow.py`, whose default is 0.12, and the release builder uses 0.06.
- **Ladder:** gives the model id, says the relation has no parameter fitted to ground data, and links to `/zone-scale#accuracy`.
- **Download bullet:** "an ASTR version 1 file kept for installed apps", linking to `/offline#missing`, where the download is described.
- **Limits:**
  - the measured error, linked to Zone scale
  - blue light (untested)
  - coverage
  - the natural sky, treated with provisional constants
  - high latitudes: Reykjavik reads one zone brighter (8 against 7) and Ushuaia two zones darker (5 against 7) than the Lorenz atlas, which is a model, not a measurement; the cause is not confirmed
  - clouds and snow
  - kernel geometry
  - radius: 80 km, against the 195 km Falchi integrates to
  - terrain (untested)
  - staleness
- **`zone-places-25.json`:** the exact keys provenance, source, release, matchRadiusKm and rows. It holds 25 rows of {name, landmark, coverage, zone, implicit, nearestKeptStationKm}. McMurdo is the only row with a null zone (outside coverage). Four places are implicit zone 1: Atacama, Mauna Kea, Namib and Outback.
- **check-docs.mjs:** 21 lines removed (the zone-calibration and zone-recheck blocks and their ok line) and 24 added:
  - the places block: key set, provenance and source hash, a hard failure when the original is missing in a full checkout, 25 rows, zone null exactly outside the coverage, and each row's name and zone compared with recheck-25.json
  - one `JOURNEY_SCAN` line for light-pollution, with the base and release markers

  The impact and validation-25 block, the zone-accuracy block, the marker list, the vectors, the hashes and the HTTP assertions are unchanged.

## Task Commits

1. **Task 1 (tracer): /light-pollution reference page, places data, ZonePlacesTable, check:** `7d72aa8` (docs)
2. **Task 2: old data files deleted, 25-places link retargeted, ZonePlacesTable form fixed for the HTTP check and the narrow caption:** `4b3a465` (docs)

Both are website commits that stage explicit paths only.

## Files Created/Modified

- `website/content/data/zone-places-25.json`: new.
- `website/content/light-pollution.mdx`: rewritten as a reference page.
- `website/content/zone-scale.mdx`: one link target, `#validation` changed to `#places`.
- `website/src/components/docs/demos/sky-tables.tsx`:
  - `ZonePlacesTable` added.
  - `LegacyBridgeTable`, `ZoneImpactTable`, `ValidationTable`, `ZoneCalibrationTable` and `ZoneRecheckTable` removed, with their JSON imports and with `fmt`, `Scores`, `scoreCells` and `RecheckRelease`, which nothing else used.
- `website/src/mdx-components.tsx`: registrations updated.
- `website/scripts/check-docs.mjs`: as described above.
- `website/content/data/zone-calibration.json` and `zone-recheck-25.json`: deleted (intentional). The originals stay in `docs/data/zones/`, and nothing else in the repository reads them (git grep).

## Checks run (2026-12-11, real results)

| Check | Result |
|---|---|
| Task 1 verify: `npx tsc --noEmit`, `npm run lint`, `npm run build`, `npm run check` | each exit 0; "zone places are 25 rows of zr-20261210-legacy-1 … provenance hash matches"; "journey markers: none in zone-scale.mdx, offline.mdx, light-pollution.mdx" |
| Task 1 verify: git grep for the five removed table names | exit 1, empty: ok |
| Negative test: New York zone changed to 8 in zone-places-25.json | check FAIL "New York, USA zone 8 differs from the zr-20261210-legacy-1 ladder zone in docs/data/zones/recheck-25.json"; file restored, `cmp` identical |
| Full sequence, first run (ZonePlacesTable as DocTable): sync, tsc, lint, build, build:turbo, check | all exit 0 |
| `npm run check -- --http prod`, first run | **FAIL** "/light-pollution: tables look empty" (16 plain `<tr>`, at least 40 required). Fixed in the change, not the check: see Deviations. The failed run left its `next start` on port 3107 (PID 39820, started by this run); I stopped it |
| Full sequence, final run: `node scripts/sync-source.mjs` | exit 0, 104 files copied, no source copy changed |
| `npx tsc --noEmit` | exit 0 |
| `npm run lint` | exit 0 |
| `npm run build` | exit 0 |
| `npm run build:turbo` | exit 0; one Turbopack warning, "Dynamic filesystem access causes tracing of the whole project", from `src/lib/source` (not touched, as in 14-30) |
| `npm run check` | exit 0 |
| `npm run check -- --http prod` (local production build on port 3107 only) | exit 0; all pages 200, headless Chrome console clean, server log clean; port 3107 free afterwards |
| Task 2 verify: no `zone-scale#(legacy\|impact\|calibration)` or `light-pollution#validation` link, both old files absent, validation-25.json and zone-impact.json identical to HEAD | ok |
| Screenshots (headless Chrome, my own `next start` on port 3123, stopped afterwards) | /light-pollution, /zone-scale and /offline at 1440 and 500 wide. Reviewed /light-pollution at both widths. At 1440 the places table and its caption render under the one-line pointer to Zone scale. At 500 the first form clipped the caption (it sat inside the scrolling box), which was fixed, and the re-shot page wraps the four columns within the column with the caption below. /zone-scale and /offline were captured; this plan changes only one link target there, so they were not reviewed further |

No production call, deploy or upload was made.

## Decisions Made

See key-decisions in the frontmatter.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] ZonePlacesTable form: the HTTP check's row count**
- **Found during:** Task 2 (`npm run check -- --http prod`)
- **Issue:** The unchanged assertion `count(html, "<tr>") >= 40` for /light-pollution counts plain `<tr>` tags. DocTable writes `<tr role="row">`, and removing the hand-written `ValidationTable` (26 rows) left 16.
- **Fix:** `ZonePlacesTable` renders the hand-written `docs-table`, the form of its sibling tables (KernelParameters, KernelTable, ZoneLadderTable) and of the table it replaces. The page now has 42 plain rows. The check was not edited.
- **Consequence for the human check:** this table wraps at 500 px instead of stacking into DocTable cards (the shared CSS stacks only `[data-stack]` tables). If the owner wants it to stack, the check's row heuristic would need an owner-approved change to count `<tr role="row">` as well.
- **Commit:** 4b3a465

**2. [Rule 1 - Bug] Places caption clipped at 500 px**
- **Found during:** Task 2 (screenshots)
- **Issue:** The table's own `<caption>` sat inside the scrolling `.docs-table-wrap`. The provenance hashes widened the table, and the caption was cut off at the right edge.
- **Fix:** Moved the caption into `figure.docs-table-figure` / `figcaption.docs-table-caption`, the existing classes DocTable uses for the same purpose. Re-shot: the caption wraps inside the column.
- **Commit:** 4b3a465

**3. [Copy] Measured-error wording**
- Used the measured shares ("exact at about four in ten stations, within one zone at about eight in ten"), which match /zone-scale, instead of "about one zone".
- **Commit:** 7d72aa8

**4. [Rule 2 - Check] One extra build-time guard**
- `ZonePlacesTable` also throws if any place has a station within `matchRadiusKm`, so the caption cannot become false.
- **Commit:** 7d72aa8

---

**Total deviations:** 4 (2 bugs fixed in the change, 1 copy, 1 guard). **Impact:** none on scope. No check, hash, vector or stop was edited beyond the planned check-docs contract change.

## Issues Encountered

- Servers already running that belong to someone else were left untouched: `next-server` PID 32180 on port 3119 (from the 14-30 handoff) and a node process, PID 39357, on port 3000.
- The production builds rewrote `.next` while PID 32180 ran, as in 14-29 and 14-30. It is not a dev server.

## Out-of-scope owner changes

The tree was clean at the start, and nothing outside this plan's files appeared modified. The root CLAUDE.md and 14-UAT.md were not staged.

## Known Stubs

None.

## User Setup Required

None.

## Next Phase Readiness

The website side of G-14-2 is done: /zone-scale, /offline and /light-pollution describe the live release only, and the marker scan enforces this on all three. Plan 14-32 can mirror the docs (`docs/astr_zone_scale.md`, `docs/skyglow_propagation.md`, `docs/execution-readiness.md`, `docs/next-steps.md`) from these pages. Owner check pending at end of phase: read /zone-scale, /light-pollution and /offline at desktop width and at 500 px.

## Self-Check: PASSED

- FOUND: website/content/data/zone-places-25.json
- FOUND: website/content/light-pollution.mdx (11 sections, `<ZonePlacesTable provenance />`, single-use sentence)
- ABSENT as intended: website/content/data/zone-calibration.json, website/content/data/zone-recheck-25.json
- FOUND commits: 7d72aa8, 4b3a465 (`git rev-list --count 341ba03..HEAD` = 2)
