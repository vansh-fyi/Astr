"""Build the bundled EGM2008 grid and the ISS observer height reference (Phase 17).

Rules: docs/iss-elevation-qualification.md. No network. The source grid is the
public domain NGA 2.5 minute grid as distributed with PROJ
(us_nga_egm08_25.tif); the reference responses are the ones already saved in the
git-ignored cache.

  python3 scripts/ephemeris/qualify_iss_elevation.py grid <us_nga_egm08_25.tif>
  python3 scripts/ephemeris/qualify_iss_elevation.py compare <us_nga_egm08_25.tif> <cache dir>

Needs numpy and Pillow (grid) and pyproj (compare).
"""

import argparse
import hashlib
import json
import pathlib
import sys

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
ASSET = ROOT / "assets/data/egm2008_undulation_30min.bin"
FIXTURE = ROOT / "test/fixtures/ephemeris/iss_elevation_reference.json"

SOURCE_SHA256 = "4191d471eefebf24091b56dbc604353cb3b8cf8cc70e448bb9ae56a272bef17a"
# Predeclared (sections 2 to 4 of the document).
BUDGET_METRES = 100.0
GRID_LIMIT_METRES = 10.0
SIGN_CHECK_ABOVE_METRES = 20.0
CANDIDATE_STEPS = (("1 degree", 24), ("0.5 degree", 12), ("0.25 degree", 6))

IGS_SITES = (
    ("flat", "DLF100NLD"),
    ("high", "LHAZ00CHN"),
    ("urban", "BRUX00BEL"),
    ("steep", "LPAL00ESP"),
    ("coastal", "MAS100ESP"),
    ("negative ellipsoidal height", "SGOC00LKA"),
)
NGS_MARK = "GS0250"


def digest(path):
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest()


def pinned(path):
    if digest(path) != SOURCE_SHA256:
        sys.exit(f"{path}: not the recorded source grid")
    return path


def source_grid(path):
    """Rows from latitude 90 south, columns from longitude -180 east, metres,
    with the first column repeated at 180 degrees."""
    Image.MAX_IMAGE_PIXELS = None
    values = np.array(Image.open(pinned(path))).astype(np.float64)
    if values.shape != (4321, 8640):
        sys.exit(f"unexpected source shape {values.shape}")
    return np.concatenate([values, values[:, :1]], axis=1)


def worst_error(full, coarse, step):
    """The largest difference between bilinear interpolation of the coarse grid
    and the source, over every source node."""
    rows = np.arange(full.shape[0])
    columns = np.arange(full.shape[1])
    i = np.minimum(rows // step, coarse.shape[0] - 2)
    j = np.minimum(columns // step, coarse.shape[1] - 2)
    fy = (rows - i * step) / step
    fx = (columns - j * step) / step
    worst = 0.0
    for start in range(0, len(rows), 256):
        ii = i[start : start + 256]
        y = fy[start : start + 256][:, None]
        top = coarse[ii][:, j] * (1 - fx) + coarse[ii][:, j + 1] * fx
        bottom = coarse[ii + 1][:, j] * (1 - fx) + coarse[ii + 1][:, j + 1] * fx
        difference = np.abs(top * (1 - y) + bottom * y - full[start : start + 256])
        worst = max(worst, float(difference.max()))
    return worst


def build_grid(source):
    full = source_grid(source)
    for name, step in CANDIDATE_STEPS:
        centimetres = np.round(full[::step, ::step] * 100).astype("<i2")
        worst = worst_error(full, centimetres / 100.0, step)
        verdict = "passes" if worst <= GRID_LIMIT_METRES else "fails"
        print(f"{name}: {centimetres.shape}, {centimetres.nbytes} bytes, worst {worst:.3f} m, {verdict}")
        if worst <= GRID_LIMIT_METRES:
            ASSET.parent.mkdir(parents=True, exist_ok=True)
            ASSET.write_bytes(centimetres.tobytes())
            print(f"wrote {ASSET.relative_to(ROOT)} sha256 {digest(ASSET)}")
            return
    sys.exit("no candidate spacing is within the limit")


def bundled(latitude, longitude):
    """Bilinear value of the written asset, as the app reads it."""
    grid = np.frombuffer(ASSET.read_bytes(), dtype="<i2").reshape(361, 721) / 100.0
    row = (90 - latitude) * 2
    column = (longitude + 180) * 2
    i = min(int(row), 359)
    j = min(int(column), 719)
    y, x = row - i, column - j
    top = grid[i, j] * (1 - x) + grid[i, j + 1] * x
    bottom = grid[i + 1, j] * (1 - x) + grid[i + 1, j + 1] * x
    return float(top * (1 - y) + bottom * y)


def compare(source, cache):
    from pyproj import Transformer

    proj = Transformer.from_pipeline(
        f"+proj=pipeline +step +proj=unitconvert +xy_in=deg +xy_out=rad "
        f"+step +proj=vgridshift +grids={pinned(source)} +multiplier=1 "
        f"+step +proj=unitconvert +xy_in=rad +xy_out=deg"
    )
    cache = pathlib.Path(cache)

    def undulation(latitude, longitude):
        return proj.transform(longitude, latitude, 0.0)[2]

    def load(name):
        return json.loads((cache / name).read_text())

    stations = {r["name"]: r for r in load("igs-stations-all.json")["data"]}
    marks = {r["pid"]: r for r in load("ngs-death-valley.json")}
    references = []
    for category, code in IGS_SITES:
        latitude, longitude, height = stations[code]["llh"]
        references.append((category, code, latitude, longitude, height, "IGS station coordinates, ellipsoidal"))
    mark = marks[NGS_MARK]
    references.append((
        "below sea level", f"NGS-{NGS_MARK}", float(mark["lat"]), float(mark["lon"]),
        float(mark["orthoHt"]) + float(mark["geoidHt"]),
        f"NGS datasheet: NAVD 88 {mark['orthoHt']} m + GEOID18 {mark['geoidHt']} m (NAD 83)",
    ))

    sites, failed = [], []
    for category, code, latitude, longitude, reference, basis in references:
        response = load(f"om-forecast-{code}.json")
        orthometric = response["elevation"]
        n_bundled = bundled(latitude, longitude)
        n_proj = undulation(latitude, longitude)
        error = orthometric + n_bundled - reference
        ok = abs(error) <= BUDGET_METRES
        if abs(n_proj) > SIGN_CHECK_ABOVE_METRES:
            ok = ok and abs(error) < abs(orthometric - reference)
        ok = ok and abs(n_bundled - n_proj) <= GRID_LIMIT_METRES
        if not ok:
            failed.append(code)
        print(f"{code:11s} {category:28s} H {orthometric:8.1f}  N {n_bundled:8.2f} (PROJ {n_proj:8.2f})  "
              f"h_ref {reference:8.2f}  H+N-ref {error:7.2f}  H-ref {orthometric - reference:8.2f}  "
              f"{'pass' if ok else 'FAIL'}")
        sites.append({
            "site": code,
            "category": category,
            "latitude": latitude,
            "longitude": longitude,
            "gridLatitude": response["latitude"],
            "gridLongitude": response["longitude"],
            "openMeteoElevationMetres": orthometric,
            "referenceEllipsoidalMetres": round(reference, 3),
            "referenceBasis": basis,
            "projUndulationMetres": round(n_proj, 3),
        })

    FIXTURE.write_text(json.dumps({
        "rules": "docs/iss-elevation-qualification.md",
        "attribution": (
            "Station coordinates: International GNSS Service (IGS) and its contributing agencies. "
            "Survey mark: NOAA National Geodetic Survey. Elevations: Open-Meteo.com, from Copernicus DEM "
            "GLO-90 (ESA). Undulations: EGM2008 (NGA), evaluated with PROJ on the 2.5 minute grid."
        ),
        "sourceGridSha256": SOURCE_SHA256,
        "budgetMetres": BUDGET_METRES,
        "gridLimitMetres": GRID_LIMIT_METRES,
        "sites": sites,
    }, indent=1) + "\n")
    print(f"wrote {FIXTURE.relative_to(ROOT)}")
    if failed:
        sys.exit(f"failed sites: {', '.join(failed)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("grid").add_argument("source")
    both = commands.add_parser("compare")
    both.add_argument("source")
    both.add_argument("cache")
    args = parser.parse_args()
    if args.command == "grid":
        build_grid(args.source)
    else:
        compare(args.source, args.cache)


if __name__ == "__main__":
    main()
