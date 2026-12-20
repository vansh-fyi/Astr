# ISS observer height qualification (Phase 17, ISS-02, D-05, D-06)

Status: 2026-12-20. **Rules predeclared. No reference height has been read or compared yet.** Sections 1 to 6 were written before any comparison and are not loosened to make a result pass.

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
