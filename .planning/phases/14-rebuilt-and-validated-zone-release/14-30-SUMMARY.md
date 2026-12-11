---
phase: 14-rebuilt-and-validated-zone-release
plan: "30"
subsystem: website-docs
tags: [zone-scale, website-first, g-14-2, content-contract, check-docs, mdx]
status: complete

requires:
  - phase: 14-rebuilt-and-validated-zone-release
    provides: "14-29 single-use release id sentence on /light-pollution (kept, untouched)"
provides:
  - "/zone-scale as reference documentation of the live release zr-20261210-legacy-1: definition, ladder, why, conversions, try, edge-cases, release, naming, accuracy, implementation"
  - "website/content/data/zone-accuracy.json: measured accuracy and band coverage, copied at full precision from committed evidence with path and SHA-256 provenance"
  - "ZoneAccuracyTable (parts accuracy and bands), which throws at build time when the data does not add up"
  - "check-docs.mjs: zone-accuracy.json assertions and a JOURNEY_MARKERS scan of zone-scale.mdx and offline.mdx (additions only)"
  - "/offline, the overview status cells and the sky-states input cell in the present tense"
affects: [14-31, 14-32]

actuals:
  tokens: 9790
  tasks: 2
  commits: 2
plan_head_before: f2b1c93d3b5e643564734b59203952406d1ff7d5
plan_head_after: fda71e4145fc51f0a24c47cc05a67a33c4ec6fc6

tech-stack:
  added: []
  patterns:
    - "Content contract enforced by a marker scan: a page that narrates history fails npm run check"
    - "Data file provenance verified against the originals whenever docs/data/zones exists, so a moved original fails instead of passing silently"

key-files:
  created:
    - website/content/data/zone-accuracy.json
  modified:
    - website/content/zone-scale.mdx
    - website/src/components/docs/demos/sky-tables.tsx
    - website/src/mdx-components.tsx
    - website/scripts/check-docs.mjs
    - website/content/offline.mdx
    - website/content/sky-science.mdx
    - website/content/sky-states.mdx
    - website/content/light-pollution.mdx

key-decisions:
  - "zone-accuracy.json names a third source, the release manifest docs/data/zones/releases/zr-20261210-legacy-1.json, because the reference atmosphere (aod550 0.05, kV 0.175985) is recorded there and in neither the evaluation nor the feasibility report"
  - "Accuracy values are copied at full precision from fallback-nearfield-evaluation.json measuredLimits; the table rounds only for display (bias +0.151, MAE 0.508, RMSE 1.015, exact 40.1%, within one 78.0%)"
  - "A feasibility band recorded as validatable is shown as measured; the provenance sentence says so"
  - "The bias sign convention is not stated in plain text in the evidence, so the page gives the value without interpreting its sign"

patterns-established:
  - "JOURNEY_SCAN list in check-docs.mjs: one line per page, base markers plus release markers where a page must not name earlier releases"

requirements-completed: [ZREL-01, ZREL-02, ZREL-03, ZREL-04]

coverage:
  - id: D1
    description: "/zone-scale states the live release and its measured accuracy only, with the ten declared sections and no journey marker"
    requirement: ZREL-04
    verification:
      - kind: automated_ui
        ref: "cd website && npm run check (content/*.mdx sections; journey markers: none in zone-scale.mdx, offline.mdx)"
        status: pass
      - kind: automated_ui
        ref: "cd website && npm run check -- --http prod (local production build, /zone-scale 200, console clean)"
        status: pass
    human_judgment: true
    rationale: "Whether the copy is plain and short enough is the owner's judgement (G-14-2 asked for 'plain and simple')"
  - id: D2
    description: "zone-accuracy.json with provenance hashes equal to the originals, and ZoneAccuracyTable failing the build when the data does not add up"
    requirement: ZREL-03
    verification:
      - kind: other
        ref: "cd website && npm run check (content/data: zone accuracy adds up (130 stations in measured bands), provenance hashes match)"
        status: pass
      - kind: other
        ref: "cd website && npm run build"
        status: pass
    human_judgment: false
  - id: D3
    description: "/offline keeps every key, route and rule; the overview and sky-states cells no longer call the zone data uncalibrated or planned; no link points at a removed /zone-scale section"
    requirement: ZREL-01
    verification:
      - kind: other
        ref: "git grep -n -E 'zone-scale#(legacy|impact|calibration)' -- website/content website/src (exit 1, empty: ok)"
        status: pass
    human_judgment: true
    rationale: "Wording quality of the three /offline passages and the overview cells needs an owner read"

duration: 35min
completed: 2026-12-11
---

# Phase 14 Plan 30: /zone-scale as reference documentation of the live release Summary

**/zone-scale now describes only `zr-20261210-legacy-1`: the scale, its sources, the conversion from R to r, the edge cases, the API names and the measured accuracy, which is read from a new hash-checked data file. /offline and the overview cells are written in the present tense, and `npm run check` fails if either zone page narrates history.**

## Performance

- **Duration:** about 35 min
- **Completed:** 2026-12-11T18:16:47Z
- **Tasks:** 2 of 2
- **Files modified:** 9 (1 created, 8 modified)

## Accomplishments

- `/zone-scale` declares the sections definition, ladder, why, conversions, try, edge-cases, release ("The live release"), naming, accuracy ("Accuracy") and implementation.
- The ten-zone proposal, the 1.0 specification note and the legacy, impact and calibration sections are removed.
- The edge-case table is kept, including D-13: an absent cell inside coverage is implicit zone 1, and outside coverage, offline, timeouts and errors are never zone 1. The paragraph under it now reads in the present tense (holes 2,304: 81 lit and 2,223 not; perimeter none).
- The accuracy section covers:
  - the ground data and filters (277 readings at 167 stations)
  - the natural-sky term, keeping its proposal and unverified labels
  - the accuracy table with full provenance (130 stations in 84 groups, zones 1 to 6, each measure with its 95% interval)
  - one plain reading sentence
  - the bands table: zones 7 to 9 are not validated, and only North America, Europe and Oceania are measured
  - parity, kept apart from accuracy
  - the 25 reference places as "not an accuracy figure"
  - the untested items, with a link to the limits
- `ZoneAccuracyTable` throws at build time when the band stations do not sum to the total, or when `accuracy.n` differs from the stations in measured bands.
- check-docs.mjs gains 40 lines and loses none:
  - the exact key set
  - each named source by path and SHA-256, hashed against the original when `docs/data/zones` exists, so a missing original fails
  - band sums, `accuracy.n` against the measured bands, and the five measures once each
  - the release equal to `ACTIVE_RELEASE` in `cloudflare/wrangler.toml`
  - the JOURNEY_MARKERS scan of zone-scale.mdx (base plus release markers) and offline.mdx (base markers)
- /offline:
  - The stale order reads: active release, then previous release, then the unversioned entry written by older app versions.
  - `zone_explicit_v1_<hex>` is described as the key older app versions wrote.
  - The `/download` bullet names the 716 MB ASTR version 1 file of release `legacy-unversioned`.
- The sky-science status cells and the Globe at Night row describe the live release and its published accuracy. The sky-states artificial light input is "the release's ratio r".
- In light-pollution.mdx, only three link targets changed: `#calibration` became `#accuracy` twice, and `#legacy` became `#release`. The single-use sentence from 14-29 is untouched.

## Task Commits

1. **Task 1 (tracer): /zone-scale reference page, data file, component, check:** `f80ad82` (docs)
2. **Task 2: /offline and the overview cells in the present tense; links retargeted; full sequence:** `fda71e4` (docs)

Both are website commits that stage explicit paths only.

## Files Created/Modified

- `website/content/data/zone-accuracy.json`: new. Accuracy, bands, stations and reference atmosphere of the live release, with provenance.
- `website/content/zone-scale.mdx`: rewritten as a reference page.
- `website/src/components/docs/demos/sky-tables.tsx`: `ZoneAccuracyTable` added. The existing components are left in place for 14-31.
- `website/src/mdx-components.tsx`: `ZoneAccuracyTable` registered.
- `website/scripts/check-docs.mjs`: zone-accuracy assertions and the journey-marker scan (additions only).
- `website/content/offline.mdx`: three passages reworded.
- `website/content/sky-science.mdx`: two status cells and one data row.
- `website/content/sky-states.mdx`: one input cell.
- `website/content/light-pollution.mdx`: three link targets.

## Checks run (2026-12-11, real results)

| Check | Result |
|---|---|
| Task 1 verify: `npx tsc --noEmit` | exit 0 |
| Task 1 verify: `npm run build` | exit 0 |
| Task 1 verify: `npm run check` | exit 0; "zone accuracy adds up (130 stations in measured bands), provenance hashes match"; "journey markers: none in zone-scale.mdx" |
| Negative test: appended "previous release ... held-out" to zone-scale.mdx, ran check, restored with cmp | FAIL "zone-scale.mdx narrates history (held-out, previous release)", as intended; file restored byte for byte |
| Task 1 acceptance: meta section ids | the 10 listed, in order |
| Task 1 acceptance: `<ZoneAccuracyTable` count / old tables | 2 / 0 |
| Task 1 acceptance: check-docs.mjs removed lines | 0 (39 added in Task 1, 1 in Task 2) |
| `node scripts/sync-source.mjs` | exit 0, 104 files; no source copy changed |
| `npx tsc --noEmit` | exit 0 |
| `npm run lint` | exit 0 |
| `npm run build` | exit 0 |
| `npm run build:turbo` | exit 0; one Turbopack warning, "Dynamic filesystem access causes tracing of the whole project", from `src/lib/source` (not touched by this plan) |
| `npm run check` | exit 0; "journey markers: none in zone-scale.mdx, offline.mdx" |
| `npm run check -- --http prod` (local production build on port 3107 only) | exit 0; all pages 200, headless Chrome console clean, server log clean |
| `git grep -n -E 'zone-scale#(legacy\|impact\|calibration)' -- website/content website/src` | exit 1, empty: ok |
| Visual: headless Chrome screenshots of /zone-scale at 1440 and 500 wide (own server on port 3121, stopped afterwards) | tables and captions render. At 500 wide the tables stack into the standard DocTable cards, and the release display equation wraps onto two lines, as the other display equations on this page do |
| Plan-wide `git diff --stat f2b1c93..HEAD` | 9 files, the 9 in files_modified |

No production call, deploy or upload was made.

## Decisions Made

See key-decisions in the frontmatter. In short:
- The release manifest is named as a third source for the reference atmosphere.
- Values are copied at full precision and rounded only for display.
- "validatable" is shown as "measured".
- The bias sign is not interpreted.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Provenance] Third source in zone-accuracy.json**
- **Found during:** Task 1 (data file)
- **Issue:** The plan lists sources {evaluation, feasibility}, but the required `referenceAtmosphere` {name, aod550, kV} appears in neither file. It is recorded in the release manifest (and in reference-atmosphere.json). Without a named source those values would have no provenance (T-14-69).
- **Fix:** `sources.release` = `docs/data/zones/releases/zr-20261210-legacy-1.json` with its SHA-256 (84d3e2f2…), named in the provenance sentence. check-docs requires evaluation and feasibility, and hash-verifies every listed source.
- **Files modified:** website/content/data/zone-accuracy.json, website/scripts/check-docs.mjs
- **Commit:** f80ad82

**2. [Rule 2 - Check] One extra assertion beyond the plan's list**
- check-docs also asserts that `stations.total` equals `bands.stations` and that each band status is "measured" or "not validated". This is an addition only; no existing assertion changed.
- **Commit:** f80ad82

**3. [Copy] Small wording changes beyond the listed edits**
- In "why", "The current Zone 1 combines…" became "Zone 1 combines…" ("current" implied an earlier scale).
- The 20-byte storage sentence moved from Names to The live release, where the stored cells are described.
- The release equation keeps the SQM form beside the r form, so the conversion's origin stays visible. It says the conversion has no parameter fitted to ground stations, as fallback-nearfield-evaluation.json records.

---

**Total deviations:** 3 (2 provenance or check additions, 1 copy). **Impact:** none on scope. Every existing assertion, hash, stop and vector is unchanged.

## Issues Encountered

- A `next-server` (PID 32180, port 3119, started 10:23 and orphaned) was already running from `website/`. `.next/dev` has not changed since 4 December, so it is not a dev server, and earlier builds tonight had already rewritten `.next` while it ran. It is not mine, so I left it running. The builds went ahead, as in 14-29.
- Left for 14-31: light-pollution.mdx line 95 still says "step F6 on Zone scale", and that step table no longer exists on /zone-scale. The plan limits this page to its three link targets; plan 14-31 rewrites the page.

## Out-of-scope owner changes

The tree was clean at the start (`git status` showed nothing), and nothing outside this plan's files appeared modified during execution. The root CLAUDE.md and 14-UAT.md were not staged.

## Known Stubs

None.

## User Setup Required

None.

## Next Phase Readiness

/zone-scale has the sections `#accuracy` and `#release` that 14-31 can link to when it rewrites /light-pollution. To extend the marker scan to /light-pollution, 14-31 adds one line to `JOURNEY_SCAN`. The old `ZoneCalibrationTable`, `LegacyBridgeTable` and `ZoneImpactTable` and their data files are still registered, for 14-31 to remove.

## Self-Check: PASSED

- FOUND: website/content/data/zone-accuracy.json
- FOUND: website/content/zone-scale.mdx, sky-tables.tsx (ZoneAccuracyTable), mdx-components.tsx, check-docs.mjs (JOURNEY_MARKERS, JOURNEY_SCAN with zone-scale and offline)
- FOUND commits: f80ad82, fda71e4 (both ancestors of HEAD; `git rev-list --count f2b1c93..HEAD` = 2)
