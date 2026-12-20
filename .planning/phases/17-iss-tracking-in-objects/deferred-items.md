## Deferred Items

- Two existing comments call the weather elevation the grid cell's height
  status: open
  **What:** `ElevationSource.weatherGrid` (`observer_elevation.dart`) and `WeatherGrid.elevationM` (`weather_forecast.dart`) say the elevation belongs to the grid cell. Plan 17-03 found it is the 90 m DEM value at the requested coordinates, at all seven sites checked (at La Palma 2,147 m against 1,679 m at the grid point). Behaviour is not affected. Left unchanged as outside the plan.

- Starting `issTrackingProvider` makes the one GP request for NORAD 25544 while no age limit exists
  status: resolved in 17-09 (5bee3cc): while no age limit exists the projection asks for nothing and starts no clock
  **What:** 17-08 built the projection behind the 17-07 hold. The app as shipped computes nothing for the station (`orbitUnqualified`), yet activating the provider asks CelesTrak for the element set under the existing clearance, cadence and stop rules (automatic retry stays off). A screen may prefer to start the projection only once a limit is qualified. `npm run check -- --http prod` was not run in 17-08 (no production request this run).

- `flutter analyze lib/features/catalog` exits 1 on 39 pre-existing infos
  status: open
  **What:** 17-09's Task 2 command fails on infos in files it did not change (`data/artifacts/catalogue_*`, `data/owned_cache/*`, `domain/entities/*`, and three in `lib/core/design`). `flutter analyze lib/features/catalog/presentation` is clean. Left unchanged as outside the plan.

- The station's route keeps the generic type pill, fallback icon and `Details` grid with `Distance N/A`
  status: open
  **What:** these are the existing identity facts of the shared detail screen and predate Phase 17. A satellite-specific identity block is a design decision for the owner.

- No run on a device, with a screen reader or in the app's Red Mode
  status: open (17-10 re-checked 2026-12-21: still not run; test-engine renders and a semantics dump only)
  **What:** 17-09 was reviewed through Flutter test-engine renders (icon glyphs draw as boxes there) and headless Chrome renders of the website pages only.

- `flutter analyze lib` exits 1 on 516 pre-existing findings (0 errors, 21 warnings)
  status: open
  **What:** 17-10's Task 3 command cannot pass. The findings are across `lib/core/engine`, `lib/features/catalog/data` and others, none on a line Phase 17 wrote.

- The ISS route title breaks inside words at 320 wide with 200 percent text
  status: open
  **What:** "International Space Station" shows as "Inter / natio / nal / Spac / e / Statio / n" (17-10 test-engine render). Readable but poor; a design decision for the owner (title size under large text).

- The station's route shows the Sun picture as its artwork
  status: open
  **What:** the shared detail screen's fallback art for a satellite is the Sun image beside a generic `Satellite` pill. Pre-existing, see the generic-identity item above.

- Pass-row spoken label repeats its date
  status: open
  **What:** "Show pass details for Sat 19 Dec, 04:34 / Sat 19 Dec, 04:34 / Maximum altitude ..." in the semantics dump. Minor; confirm with a real screen reader before changing.

- `docs/twilight-and-iss.md` is untracked and git-ignored
  status: open
  **What:** 17-10 edited it on disk (delivery status) but did not force-add it. Owner to decide whether it should be tracked.
