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
  status: open (17-10)
  **What:** 17-09 was reviewed through Flutter test-engine renders (icon glyphs draw as boxes there) and headless Chrome renders of the website pages only.
