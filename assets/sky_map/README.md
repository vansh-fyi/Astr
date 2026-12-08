# Sky map assets

The location and pose of each illustration are defined in `constellations.json`. Each record binds three image pixel coordinates to three Hipparcos stars. The artwork uses a top-left pixel origin. To replace a texture, keep the filename, dimensions and the position of the three landmarks in the image. The bear's body and face will stay in the same place if they are drawn in the same positions relative to those landmarks. Replacement art drawn on a different canvas must use three newly measured pixel positions in the manifest.

For Ursa Major, the 512 × 512 image uses (26, 75) for HIP 67301, (452, 272) for HIP 41704 and (258, 394) for HIP 50372. The line pattern and sky boundary do not depend on the image file.

- Illustrations © Johan Meuris, [Free Art License 1.3](https://artlibre.org/licence/lal/en/). The originals are in [Stellarium Sky Cultures, Western](https://github.com/Stellarium/stellarium-skycultures/tree/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western/illustrations). The files here are unmodified. Their SHA-256 hashes were checked against Stellarium Mobile 1.16.10.
- Constellation names, line patterns and artwork placement by the Stellarium team, [CC BY-SA as stated by the upstream project](https://github.com/Stellarium/stellarium-skycultures/blob/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western/description.md#license). Astr's manifest keeps a subset of fields and changes their formatting.
- Stars from the Hipparcos Main Catalogue I/239. Credit: ESA. [CDS catalogue record and license](https://cdsarc.cds.unistra.fr/viz-bin/Cat?cat=I%2F239&target=readme). Catalogue data retain CC BY-NC 3.0 IGO. Astr's packed representation selects fields and groups rows by magnitude and sky position.
- Constellation lookup table by Nancy G. Roman, 1987, [CDS VI/42](https://cdsarc.cds.unistra.fr/viz-bin/cat/VI/42). The machine-readable B1875 lookup table is distributed with [Astropy 7.2](https://github.com/astropy/astropy/blob/v7.2.0/astropy/coordinates/data/constellation_data_roman87.dat). Astr generates the dashed outlines from the same lookup table. No second boundary dataset is needed.

Build the star tiles from locally downloaded I/239 TSV files using `python3 scripts/build_sky_map_catalogue.py INPUT.tsv ...`. The columns and units are documented in the builder. The desktop fixture verifies that none of the 711 necessary line or art stars are missing.

- Star names and their Hipparcos cross-references are derived from the [IAU Working Group on Star Names cross-match by Cora Schneck](https://github.com/cyschneck/iau-star-names/tree/8bb9c7414e045675ab89490287f5785cdafc8372). The included MIT notice is in `Star-Names-MIT.txt`.
- Deep zoom requests a bounded set of order-6 Gaia DR3 tiles in the G 11.5–15.5 range from the [ESA Gaia Archive](https://gea.esac.esa.int/archive/). Credit: ESA/Gaia/DPAC. The archive distributes Gaia data under [CC BY-NC 3.0 IGO](https://www.cosmos.esa.int/web/gaia-users/license). Each request keeps up to 430 of the brightest matching rows per tile. The original Hipparcos map stays available offline and Gaia responses are cached on the device.

## Sky and horizon

- `milky_way.jpg` is the 1024 × 512 celestial-coordinate Milky Way background from [NASA’s Scientific Visualization Studio / Ernie Wright, Deep Star Maps 2020](https://svs.gsfc.nasa.gov/4851/). Astr adjusts the black point, softens the layer with its deep-space tint and projects it using the same J2000 sky coordinates as its stars. The NASA release is in the public domain.
- `moon_disc.webp` is the Earth-facing color disk reprojected from the order-zero lunar survey shipped in Stellarium Mobile 1.16.10. Lunar surface © Stellarium Labs S.R.L. / Ruslan Kabatsayev, based on [NASA’s CGI Moon Kit](https://svs.gsfc.nasa.gov/4720/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Astr applies current illumination at render time.
- The horizon is the calculated zero-altitude line for the observing location. Astr draws it and the surrounding sky gradient in Flutter, so there is no horizon image to replace.
