# ISS observer height qualification (Phase 17, ISS-02, D-05, D-06)

Status: 2026-12-20. **The height passes the predeclared rules of section 5** for the scope of section 1 and with the limits of section 6. Sections 1 to 6 were written before any comparison (commit `9d2a21f`) and are not loosened to make a result pass. This does not turn ISS predictions on: no orbit age limit is measured ([orbit qualification](iss-orbit-qualification.md)).

## 1. Scope

This qualifies one height for one use: the ISS position and pass calculation. The height is the WGS84 ellipsoidal height `h = H + N`:

- `H` is the `elevation` of the Open-Meteo forecast response the app already requests (D-05). No new request is made for it.
- `N` is the EGM2008 geoid undulation at the same coordinates, from a grid bundled with the app.

Home, extinction, the other astronomy calculations and `verifiedAstronomyHeightProvider` keep their current height rules.

## 2. Predeclared error budget

The height error may be at most **100 m**.

| Effect of a 100 m height error | Limit | Where the limit comes from |
| --- | --- | --- |
| Range | 0.1 km | the Phase 16 range threshold |
| Direction, at 360 km (a height below the station's orbit) | 0.02 degrees | the product's own height budget is 0.1 degrees |
| Rise, peak and set of a pass peaking at 10 degrees or higher | 1 s | the Phase 16 pass threshold |

Range is the tightest, so it sets the 100 m. Of the 100 m, the bundled grid may use at most 10 m. The rest is for the elevation model and for where the observer stands.

## 3. Geoid grid rule

- The model is EGM2008, because the elevation model behind Open-Meteo states its heights on it. Its provenance is checked, not assumed.
- The source is the public domain NGA 2.5 minute grid. Its file digest is recorded.
- The bundled grid is the coarsest of 1, 0.5 and 0.25 degree spacing whose bilinear interpolation differs from the source by at most 10 m at **every** source node.
- `N` is positive where the geoid is above the ellipsoid.

## 4. Reference sites and criterion

The sites were chosen by category before any of their heights were read. Each needs an ellipsoidal height measured by GNSS, independent of any elevation model.

| Category | Site | Height source |
| --- | --- | --- |
| Flat | IGS `DELF00NLD`, Delft | IGS station coordinates |
| High | IGS `LHAZ00CHN`, Lhasa | IGS station coordinates |
| Urban | IGS `BRUX00BEL`, Brussels | IGS station coordinates |
| Steep | IGS `LPAL00ESP`, La Palma | IGS station coordinates |
| Coastal | IGS `MAS100ESP`, Gran Canaria | IGS station coordinates |
| Negative ellipsoidal height | IGS `SGOC00LKA`, Colombo | IGS station coordinates |
| Below sea level | an NGS survey mark on the floor of Death Valley | NGS datasheet |

A site that no longer exists is replaced by one of the same category, and the replacement is recorded.

A site passes when `|H + N - h_reference| <= 100 m`. Where `|N|` is over 20 m, `H + N` must also be closer to the reference than `H` alone, which checks the sign. The antenna's height above the ground is not removed.

## 5. When the height may be used

All of these must hold. Any failure keeps every ISS request refused (D-06).

1. The response's `elevation` belongs to the requested coordinates, not to the weather grid cell.
2. The source states the vertical datum of the elevation model.
3. The bundled grid is within 10 m of the source at every node.
4. Every reference site passes.
5. At run time the value comes from a response or a retained copy that names its provider and schema, for exactly the selected coordinates.

## 6. Limits stated in advance

One elevation value cannot show these, so the app cannot refuse them and the claim does not cover them:

- an observer well above the ground: a tower, a high floor, an aircraft;
- relief of more than 100 m between the observer and the point the 90 m elevation model sampled, such as at a cliff;
- a wrong position for the observer.

## 7. Evidence

Saved in the git-ignored `data/reference-cache/iss-elevation/20261220T172244Z/`, with each address, time, status and SHA-256 in `fetch-log.tsv`. Every request was made once, with the agent string `Astr/1.0.0`, and answered 200.

**The elevation belongs to the requested coordinates.** The app's own forecast query was sent once for each of the seven sites. At all seven the response `elevation` equals the Open-Meteo Elevation API value at the requested coordinates, and differs from the value at the grid coordinates the same response reports (at La Palma 2,147 m against 1,679 m). The Elevation API states that its data is the Copernicus DEM GLO-90, 2021 release.

**Datum.** The [Copernicus DEM collection page](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) states horizontal WGS84 (EPSG 4326), vertical EGM2008 (EPSG 3855), absolute vertical accuracy under 4 m and horizontal under 6 m, both at 90 percent. These are statistics over many points, not a bound at one place. The [Open-Meteo documentation](https://open-meteo.com/en/docs) does not name a datum itself; the Colombo comparison below shows that its values are not ellipsoidal, and that adding EGM2008 closes the 90 m difference.

## 8. Geoid grid

| Item | Value |
| --- | --- |
| Source | `us_nga_egm08_25.tif`, EGM2008 2.5 minute undulations, public domain (NGA), as distributed with PROJ, SHA-256 `4191d471eefebf24091b56dbc604353cb3b8cf8cc70e448bb9ae56a272bef17a` |
| Bundled file | `assets/data/egm2008_undulation_30min.bin`, 520,562 bytes, SHA-256 `f3400b7a21f86b109dcb57b497644f5a4f8a5bd5026204ba5e1aa44962fe2faa` |
| Layout | little-endian signed 16-bit centimetres, 361 rows from latitude 90 south, 721 columns from longitude -180 east, 180 repeating -180 |
| 1 degree spacing | worst difference 15.17 m over every source node, rejected |
| 0.5 degree spacing | worst difference 6.64 m, chosen |
| Credit | `NOTICE`: EGM2008 (NGA), Copernicus DEM, Open-Meteo |

## 9. Reference comparison

Metres. `N` is the bundled grid; the PROJ column is the same model evaluated by PROJ on the 2.5 minute source.

| Site | Category | H | N | N (PROJ) | Reference h | H + N - reference | H - reference |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `DLF100NLD` | flat | 2 | 43.76 | 43.74 | 75.80 | -30.04 | -73.80 |
| `LHAZ00CHN` | high | 3,651 | -34.61 | -34.69 | 3,624.71 | -8.32 | 26.29 |
| `BRUX00BEL` | urban | 103 | 45.48 | 45.46 | 158.30 | -9.82 | -55.30 |
| `LPAL00ESP` | steep | 2,147 | 39.99 | 43.83 | 2,199.20 | -12.21 | -52.20 |
| `MAS100ESP` | coastal | 154 | 41.32 | 43.53 | 197.20 | -1.88 | -43.20 |
| `SGOC00LKA` | negative ellipsoidal height | 11 | -97.67 | -97.18 | -78.50 | -8.17 | 89.50 |
| NGS `GS0250` | below sea level | -54 | -28.97 | -29.47 | -83.38 | 0.41 | 29.38 |

All seven are within 100 m, the largest at 30.04 m. The sign check holds at every site with `|N|` over 20 m. `DELF00NLD` in section 4 is not in the IGS station list; `DLF100NLD`, also in Delft, replaced it. The Death Valley mark is NGS PID `GS0250` (NAVD 88 -53.914 m, GEOID18 -29.466 m, NAD 83), chosen as the lowest mark within 5 miles of Furnace Creek that is in good condition with an adjusted height.

The app test `test/core/providers/iss_observer_site_provider_test.dart` also computes passes of a synthetic orbit like the station's at each site, once with the reference height and once with the converted height, and holds them to the limits of section 2.

Reproduce with numpy, Pillow and pyproj:

```
python3 scripts/ephemeris/qualify_iss_elevation.py grid <us_nga_egm08_25.tif>
python3 scripts/ephemeris/qualify_iss_elevation.py compare <us_nga_egm08_25.tif> data/reference-cache/iss-elevation/20261220T172244Z
```

## 10. What the app holds, and for how long

`issObserverSiteProvider` (`lib/core/providers/iss_observer_site_provider.dart`) gives the selected place either a WGS84 height or a typed refusal with no site.

No new store is added and no converted height is saved. The height is computed each time from the elevation in the weather cache and the bundled grid.

| Field | In the `weatherCache` box |
| --- | --- |
| Key | `weather_v3_hours_<latitude>:<longitude>`, the exact selected coordinates |
| Elevation | `grid.elevation`, metres above EGM2008, or absent |
| Qualification | `provider` `open-meteo` and `schema` 1; `grid.lat` and `grid.lon` within 0.5 degrees of the place |
| Fetch time | `fetchedAt`, UTC |

- **Lifetime.** The cache keeps a place's entry after all its weather hours have expired: the selected place, and two others visited in the last six days. A dropped place loses its elevation too. Within that lifetime there is no age limit on the elevation. A newer response replaces it, including one without an elevation.
- **Offline.** The retained elevation is used before any request.
- **Old rows.** A row without an elevation stays readable for weather and gives no height.
- **Same site.** Coordinates must match exactly. A GPS fix a few metres away is another place and needs one forecast of its own.
- **Saved places.** A saved place that the cache has dropped needs one forecast online before the ISS works there offline.

| Refusal | When |
| --- | --- |
| `elevationUnavailable` | no elevation is held or could be fetched, or the entry is damaged |
| `elevationUnqualified` | another provider or schema, or a weather cell far from the place |
| `elevationOutOfRange` | elevation outside -500 to 9,000 m, or height outside -600 to 10,000 m |
| `conversionUnavailable` | the bundled grid is missing or not the qualified file |

## 11. Decision and open items

The five rules of section 5 hold, so the ISS path may use `H + N`.

- **Seven sites are a check, not a bound.** No single response says how far its elevation is from the ground at that place. Section 6 lists what this cannot catch. There is no refusal for uncertain terrain, because one value cannot show it and no further request is made (D-05).
- **Source changes go unseen.** If Open-Meteo changed its elevation model or datum, the response would not say so.
- **Attribution in the app.** `NOTICE` carries the credits. The wording shown inside the app is still to be settled before release.
