---
phase: 13-air-quality-in-sky-state-and-atmospherics
plan: "05"
subsystem: website sky science (TypeScript port and documentation)
tags: [aerosol, aod550, typescript, vectors, docs, sky-model]
requires:
  - phase: 13-01
    provides: Python reference, Dart model and shared vectors with the aerosol keys
provides:
  - TypeScript aerosol port (AOD_REFERENCE, AOD_TESTED_MAX, aerosolLossMag, sqmFromNelm, aerosolInTestedRange, aerosol-aware hourQuality and why with a haze cause)
  - Build-time assertions in sky-vectors.ts for all nine new vector keys
  - Public derivation, baseline, citations and limits on the sky-science pages
affects: [13-11 website source sync commit]
tech-stack:
  added: []
  patterns: [computed tables read the TypeScript port and the shared vectors, never typed]
key-files:
  created: []
  modified:
    - website/src/lib/astr-sky.ts
    - website/src/lib/sky-vectors.ts
    - website/src/components/app/science.tsx
    - website/src/components/docs/demos/sky-calculators.tsx
    - website/src/components/docs/demos/sky-tables.tsx
    - website/src/mdx-components.tsx
    - website/content/sky-brightness.mdx
    - website/content/sky-science.mdx
    - website/content/sky-states.mdx
key-decisions:
  - "Computed tables (baseline shift, haze response, IAC check) are components in sky-tables.tsx registered in mdx-components.tsx, because MDX pages cannot import the port and numbers must never be typed."
  - "A new declared section 'aerosols' (Haze and the baseline) on sky-brightness holds the two paths, baseline, limits and AQI statement; the derivation of AOD as extinction stays in the extinction section."
requirements-completed: [AIR-03]
status: complete
duration: ~50 min
completed: 2026-12-08
commits: 2
plan_head_before: 7cc891b6a049db4593b415d8a7ef8216e686e9fc
plan_head_after: 2a8c88c9dd0744371266bb375a7ef2fee0694465
actuals:
  tokens: 60000
  tasks: 2
  commits: 2
---

# Phase 13 Plan 05: TypeScript aerosol port and sky-science documentation Summary

TypeScript port of the AOD550 aerosol model held to the same vectors file as Python and Dart at page render, with the derivation, baseline shift, citations and limits published on the sky-science pages and every proposal or unverified item marked in the visible text.

## Accomplishments

- **Port (D-09).** `astr-sky.ts` gains `AOD_REFERENCE`, `AOD_TESTED_MAX`, `aerosolLossMag`, `sqmFromNelm`, `aerosolInTestedRange`; `SkyHour` gains `aerosolLoss` and `rEq`; `hourQuality` takes an optional fifth `aerosolLoss`; `nightState` and `instantState` use `rEq`; `why` takes optional `aerosolLoss` and `rEq`, returns `hazeLoss`, and the `SkyCause` union has `"haze"` ordered cloud, haze, moon, light, none. With the new arguments absent, behaviour is unchanged.
- **Vector assertions.** `sky-vectors.ts` asserts aerosol_constants, aerosol_loss_mag, sqm_from_nelm (with round trip), extinction_k_v_aerosol, iac_check (including the "clear sky only" and "0.130" description text), aerosol_hours (including the same-as-no-aerosol cases), aerosol_moon_sensitivity (rows, plus an explicit rises-then-falls assertion), aerosol_why and aerosol_night_state. No vector, hash or check was edited.
- **Callers.** CAUSE maps carry "Haze (aerosols)"; the one-hour calculator passes `aerosolLossMag(aod)` into `hourQuality` and shows a Haze cost row; the night strip uses `rEq`.
- **Pages (D-10).** sky-brightness: AOD as extinction derivation with IAC citation, the two paths, excess over the reference (no double counting), sky brightness never dimmed, transparency-equivalent ratio as bookkeeping, baseline shift table (computed), non-monotone moon response, 0.5 tested range as proposal, IAC check clear sky only, elevated-site limit, AQI not used in the sky calculation, symbol key, limits, validation plan item, extended excerpts. sky-science: Open-Meteo Air Quality (CAMS) row now in use, AQI display only, link to the derivation. sky-states: AOD input row ("clear air", default 0.05 proposal), NELM_eff includes the haze loss, haze row in the cause table with its loss formula, symbol key rows, limits and proposals bullets.

## Task Commits

1. Task 1: `32d6a04` feat(13-05): port aerosol model to TypeScript under the shared vectors
2. Task 2: `2a8c88c` docs(13-05): publish the AOD derivation, baseline, citations and limits

## TDD Notes

Plan is `type: execute` and `workflow.tdd_mode` is false, so no RED commit was made (the plan also mandates website-only commits that must build). RED was observed in the working tree: the nine vector assertions were added to `sky-vectors.ts` first and `npx tsc --noEmit` failed on the missing aerosol API; GREEN followed, and a transpiled run of `assertAstrVectors()` printed VECTORS_OK. Semantic assessment: the failure was a compile-level absence of the planned API, not a fixture fault.

## Deviations from Plan

**1. [Rule 3 - Blocking] Computed tables need components outside the plan's file list**
- **Found during:** Task 2
- **Issue:** The plan requires table numbers (baseline shift size, haze response) to come from the port, but MDX pages here cannot import it and only registered components can compute.
- **Fix:** Added `AerosolMoonTable`, `AerosolLossTable` and `IacCheck` to `sky-tables.tsx` and registered them in `mdx-components.tsx`.
- **Files modified:** website/src/components/docs/demos/sky-tables.tsx, website/src/mdx-components.tsx
- **Commit:** 2a8c88c

**2. [Rule 2 - Missing critical] Existing ExtinctionTable called the 0.05 default "typical" and typed 0.127/0.130 in its caption**
- **Fix:** Row relabelled "1000 m, clean-air reference"; caption now computed from the port and vectors and states the check is clear sky only (prohibition on calling 0.05 typical).
- **Commit:** 2a8c88c

**3. [Process] Two website commits instead of one**
- The plan text says one website commit; the executor protocol says one commit per task. Both are website-only and build clean, so the intent (no app files, no synced copies mixed in) holds.

**Total deviations:** 3 (1 blocking, 1 missing-critical, 1 process). **Impact:** none on scope or results.

## Verification Results

- `python3 scripts/test_astr_sky.py`: 28 tests OK.
- `node scripts/sync-source.mjs`: 97 files copied, no diff (copies already current; none staged).
- `npx tsc --noEmit`: pass. `npm run lint`: pass. `npm run build` (webpack): pass. `npm run build:turbo`: pass. `npm run check`: pass (exit 0). `npm run check -- --http prod`: pass (all pages 200, Chrome console clean, server log clean).
- Visual: /sky-brightness screenshotted at 1440 px and 500 px wide with headless Chrome. New section, formulas and tables render; the baseline table scrolls inside its wrapper at narrow width. /sky-science and /sky-states were not screenshotted (not run); their HTTP check passed.
- Table values cross-checked by eye against the vectors (zone 1 AOD 0.30 NELM 6.31; AOD 0.60 NELM 5.98; full moon 40 deg AOD 0.60 NELM 3.37 unusable).

## Known Stubs

None.

## Flagged for owner review

- Page wording of limits (elevated-site column AOD, non-monotone moon response, 0.5 tested range, validation item 4) is recalled from RESEARCH, not owner-reviewed (the plan flagged this).
- The Open-Meteo/CAMS attribution wording on sky-science is marked unverified and to be confirmed.
- `website/content/weather-clouds.mdx` was not touched (not in this plan); the stale status row "Not wired into the app yet" on sky-science was left as is.

## Threat Flags

None.

## Self-Check: PASSED

Commits 32d6a04 and 2a8c88c exist on the branch; all modified files exist; acceptance greps for both tasks pass.
