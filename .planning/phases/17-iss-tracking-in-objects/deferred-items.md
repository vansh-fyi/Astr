## Deferred Items

- Two existing comments call the weather elevation the grid cell's height
  status: open
  **What:** `ElevationSource.weatherGrid` (`observer_elevation.dart`) and `WeatherGrid.elevationM` (`weather_forecast.dart`) say the elevation belongs to the grid cell. Plan 17-03 found it is the 90 m DEM value at the requested coordinates, at all seven sites checked (at La Palma 2,147 m against 1,679 m at the grid point). Behaviour is not affected. Left unchanged as outside the plan.

- Starting `issTrackingProvider` makes the one GP request for NORAD 25544 while no age limit exists
  status: open (decision for 17-09 and the owner)
  **What:** 17-08 built the projection behind the 17-07 hold. The app as shipped computes nothing for the station (`orbitUnqualified`), yet activating the provider asks CelesTrak for the element set under the existing clearance, cadence and stop rules (automatic retry stays off). A screen may prefer to start the projection only once a limit is qualified. `npm run check -- --http prod` was not run in 17-08 (no production request this run).
