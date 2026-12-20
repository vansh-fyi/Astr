---
phase: 17-iss-tracking-in-objects
plan: "03"
subsystem: science
tags: [iss, observer-height, egm2008, copernicus-dem, open-meteo, riverpod]

requires:
  - phase: 16-per-family-observing-support
    provides: SatelliteObserving, the typed verified-height slot and its 0.1 degree height budget
provides:
  - issObserverSiteProvider, a site-keyed ISS-only WGS84 observer height or a typed refusal
  - a bundled 0.5 degree EGM2008 grid and the elevation qualification with seven independent sites
  - offline reuse of the weather cache's retained elevation
affects: [17-08, 17-09, 17-10]

actuals:
  tokens: 17600
  tasks: 2
  commits: 5

tech-stack:
  added: []
  patterns:
    - a refused site carries no AstronomyObserverSite, so nothing can be computed from it
    - height rules and reference sites committed before any comparison

key-files:
  created:
    - lib/core/providers/iss_observer_site_provider.dart
    - test/core/providers/iss_observer_site_provider_test.dart
    - docs/iss-elevation-qualification.md
    - assets/data/egm2008_undulation_30min.bin
    - scripts/ephemeris/qualify_iss_elevation.py
    - test/fixtures/ephemeris/iss_elevation_reference.json
  modified:
    - pubspec.yaml
    - NOTICE
    - docs/runtime-contracts.md
    - docs/satellite-qualification.md
    - website/content/planets-sky.mdx

key-decisions:
  - "17-03: the ISS height is h = H + N (Open-Meteo forecast elevation plus bundled EGM2008), judged verified under a 100 m budget predeclared before comparison; seven independent sites are a check, not a bound, and the owner has not reviewed this judgment"
  - "17-03: no new store and no new request; the weather cache's retained elevation serves offline for the selected place and two recent ones"

requirements-completed: []

coverage:
  - id: D1
    description: "ISS-only WGS84 height from the forecast elevation and the bundled geoid grid, with typed refusals and no sea-level assumption"
    requirement: "ISS-02"
    verification:
      - kind: unit
        ref: "test/core/providers/iss_observer_site_provider_test.dart#reference sites and refusals"
        status: pass
    human_judgment: false
  - id: D2
    description: "The elevation outlives its weather hours offline, is dropped with its place, and a late or damaged value never becomes a height"
    requirement: "ISS-04"
    verification:
      - kind: integration
        ref: "test/core/providers/iss_observer_site_provider_test.dart#through the weather the app holds"
        status: pass
    human_judgment: false
  - id: D3
    description: "The judgment that this height counts as verified (D-05), including the limits the app cannot detect"
    requirement: "ISS-02"
    verification:
      - kind: other
        ref: "docs/iss-elevation-qualification.md sections 2 to 11"
        status: unknown
    human_judgment: true
    rationale: "Seven reference sites cannot bound the error at every place; the owner has not reviewed the claim"
  - id: D4
    description: "The Planets and the sky page explains the ISS height and its limits"
    verification:
      - kind: other
        ref: "tsc, lint, build, build:turbo, check, check --http prod, and screenshots at 1440 and 500 px"
        status: pass
    human_judgment: false

duration: 15min
completed: 2026-12-20
status: complete
---

# Phase 17 Plan 03: ISS observer height Summary

**The ISS now has a WGS84 observer height, `h = H + N`, from the elevation in the app's own weather forecast plus a bundled EGM2008 grid; seven independent sites agree within 30 m against a predeclared 100 m budget, and it survives offline with the cached weather.**

No ISS position or pass is computed yet: no orbit age limit is measured (17-01, 17-07), and nothing reads the new provider until 17-08.

## Performance

- **Duration:** about 15 minutes
- **Started:** 2026-12-20T17:22:11Z
- **Completed:** 2026-12-20T17:37Z
- **Tasks:** 2 of 2
- **Files:** 11

## Accomplishments

- `issObserverSiteProvider` returns `IssSiteQualified` with a site, or `IssSiteUnavailable` with a reason and no site.
- Traced the request: at all seven sites the forecast `elevation` equals the DEM value at the requested coordinates, not at the weather grid point (2,147 m against 1,679 m at La Palma).
- Datum: Copernicus states EGM2008. At Colombo the raw elevation is 89.5 m from the measured ellipsoidal height, and 8.2 m with the geoid added.
- Offline: the retained grid elevation is used after every weather hour has expired and after a restart.

## Task Commits

1. **Predeclared rules** (before any comparison): `9d2a21f` (docs)
2. **Results and declared asset** (before adding it): `e139fed` (docs)
3. **Task 1, qualify and convert:** `2c34819` (feat)
4. **Task 2, offline and selection changes:** `b1a0aea` (feat)
5. **Website:** `005356b` (docs)

Planning metadata is not committed, as instructed.

## Documentation and visual surface

| Surface | Change |
| --- | --- |
| Specifications | `docs/iss-elevation-qualification.md` (new), `docs/runtime-contracts.md`, `docs/satellite-qualification.md` |
| Website | `website/content/planets-sky.mdx`: the height rule, symbol key, seven-site result and limits |
| Component/API pages | none; no component or screen changed |
| Source copies | none needed; `sync-source.mjs --check`: 128 copies match |

## Checks run

| Check | Result |
| --- | --- |
| `flutter analyze` on the provider and its test | no issues |
| `flutter analyze lib/core/providers` | 1 info, in `global_loading_provider.dart`, which this plan did not touch |
| Task 1: site test with `observer_layer_test.dart` | 56 passed |
| Task 2: site test with `observer_elevation_provider_test.dart` | 42 passed |
| Whole Flutter suite | 3047 passed, 12 skipped, 0 failed |
| `qualify_iss_elevation.py grid` and `compare` | 0.5 degree grid, worst 6.64 m; 7 of 7 sites pass |
| `tsc`, `lint`, `build`, `build:turbo`, `check`, `check -- --http prod` | all exit 0 |
| Screenshots at 1440 and 500 px | reviewed; no overflow |

Not run: any device or simulator check.

## Provenance

- Saved in the git-ignored `data/reference-cache/iss-elevation/20261220T172244Z/` with `fetch-log.tsv`. 15 requests, each address once, all 200, agent `Astr/1.0.0`: four documentation pages, the IGS station list (the first answer held 20 rows, so a second with a larger page length), one NGS survey query, seven forecasts and one elevation lookup. No Astr endpoint was called and no personal detail sent.
- Source grid: `us_nga_egm08_25.tif` already installed with PROJ, public domain, SHA-256 `4191d471...`. Bundled file 520,562 bytes, SHA-256 `f3400b7a...`.

## Decisions Made

- **The height was enabled.** All five predeclared rules held. This is the executor's judgment under those rules, not an owner approval. To reverse it, make `issObserverSiteProvider` refuse; nothing else reads it.
- **100 m budget**, set by the 0.1 km range threshold, although the product's direction budget alone would allow about 700 m.
- **No new store.** The weather cache already keeps the grid elevation for the places it keeps.
- **Forecast asked by coordinates**, not through the selected-forecast provider, so a late answer cannot be paired with another place.

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 2 - Missing critical] Attribution for the elevation and geoid**
- **Found during:** Task 1. Open-Meteo's elevation page requires Copernicus and Open-Meteo attribution.
- **Fix:** credits added to `NOTICE`. **Commit:** `2c34819`

### Other differences

- **Files beyond `files_modified`:** the grid asset, `pubspec.yaml`, `NOTICE`, the script, the fixture, two specifications and the website page. The plan asks for affected documentation in the same task and allows a declared asset.
- **No refusal for uncertain terrain.** Research asked for one. One elevation value cannot show terrain uncertainty and D-05 allows no further request, so it is a stated limit (WINDOWS entry 29).
- **Replacement site:** `DELF00NLD` is not in the IGS list; `DLF100NLD`, also Delft, was used.
- New files under `docs/` were added with `git add -f`, as earlier qualification documents were.

**Total deviations:** 1 auto-fixed. **Impact:** no change to other astronomy, extinction or `verifiedAstronomyHeightProvider`.

## Issues Encountered

- A test first assumed a place loses its elevation six days after its last visit. The cache drops it at the first pruning after that while another place is selected; the test now does that.

## Open gates

1. **ISS predictions stay off:** no element-age limit is measured.
2. **Owner review of the height claim (D-05).** Not covered and not detectable: an observer well above the ground, relief over 100 m such as a cliff, a wrong position. Seven sites are a check, not a bound.
3. **Offline reach (D-05).** A saved place the weather cache has dropped, or a GPS fix a few metres from the last one, needs one forecast online. Widening this needs a rule for how near counts as the same site.
4. **In-app attribution wording** for Copernicus and EGM2008 (SHIP-02).
5. **Device or simulator check** not run (WINDOWS entry 28).

## User Setup Required

None.

## Next Phase Readiness

- 17-08 takes `issObserverSiteProvider` and passes `IssSiteQualified.site` to `SatelliteObserving`. It must treat `IssSiteUnavailable` as `--:--` with "Verified elevation needed".

## Known Stubs

None.

---
*Phase: 17-iss-tracking-in-objects*
*Completed: 2026-12-20*

## Self-Check: PASSED

Six created files and commits 9d2a21f, e139fed, 2c34819, b1a0aea and 005356b found.
