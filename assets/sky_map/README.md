# Sky map assets

The location and pose of each illustration are defined in `constellations.json`. Each record binds three image pixel coordinates to three Hipparcos stars. The artwork uses a top-left pixel origin. To replace a texture, keep the filename, dimensions and the position of the three landmarks in the image. The bear's body and face will stay in the same place if they are drawn in the same positions relative to those landmarks. Replacement art drawn on a different canvas must use three newly measured pixel positions in the manifest.

For Ursa Major, the 512 × 512 image uses (26, 75) for HIP 67301, (452, 272) for HIP 41704 and (258, 394) for HIP 50372. The line pattern and sky boundary do not depend on the image file.

- Illustrations © Johan Meuris, [Free Art License 1.3](https://artlibre.org/licence/lal/en/). The originals are in [Stellarium Sky Cultures, Western](https://github.com/Stellarium/stellarium-skycultures/tree/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western/illustrations). The files here are unmodified. Their SHA-256 hashes were checked against Stellarium Mobile 1.16.10.
- Constellation names, line patterns and artwork placement by the Stellarium team, [CC BY-SA as stated by the upstream project](https://github.com/Stellarium/stellarium-skycultures/blob/2d80ce70984c14bba7da2d31a0f9b27e292861c9/western/description.md#license). Astr's manifest keeps a subset of fields and changes their formatting.
- Stars from the Hipparcos Main Catalogue I/239. Credit: ESA. [ESA catalogue terms and acknowledgement](https://www.cosmos.esa.int/web/hipparcos/catalogues). Catalogue data retain CC BY-NC 3.0 IGO. Astr's packed representation selects fields and groups rows by magnitude and sky position.
- Constellation lookup table by Nancy G. Roman, 1987, [CDS VI/42](https://cdsarc.cds.unistra.fr/viz-bin/cat/VI/42). The machine-readable B1875 lookup table is distributed with [Astropy 7.2](https://github.com/astropy/astropy/blob/v7.2.0/astropy/coordinates/data/constellation_data_roman87.dat). Astr generates the dashed outlines from the same lookup table. No second boundary dataset is needed.

Build the star tiles from locally downloaded I/239 TSV files using `python3 scripts/build_sky_map_catalogue.py INPUT.tsv ...`. The columns and units are documented in the builder. The desktop fixture verifies that none of the 711 necessary line or art stars are missing.
