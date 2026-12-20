## Deferred Items

- Two existing comments call the weather elevation the grid cell's height
  status: open
  **What:** `ElevationSource.weatherGrid` (`observer_elevation.dart`) and `WeatherGrid.elevationM` (`weather_forecast.dart`) say the elevation belongs to the grid cell. Plan 17-03 found it is the 90 m DEM value at the requested coordinates, at all seven sites checked (at La Palma 2,147 m against 1,679 m at the grid point). Behaviour is not affected. Left unchanged as outside the plan.
