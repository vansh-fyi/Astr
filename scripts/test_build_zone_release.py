"""Tests for the tiled, restartable zone release builder (scripts/build_zone_release.py).

Synthetic rasters keep the production geometry rules (aligned stride blocks, H3 res-8 centres,
half-open tile cores) at a small scale. Reference values come from paths the builder does not use:
a full-grid direct correlation, the station path in zone_legacy_recipe.py, the station radial
profiles in zone_profiles.py, and a brute-force footprint reference (every raster pixel assigned to
the H3 cell holding its centre) written here from the rule's definition.

Footprint rule (direct term of the legacy release field, 14-15 revision): the area-weighted mean of
max(v, 0) over the native pixels whose centres lie in the cell, weight sin(north) - sin(south) of the
pixel row, float64 sums in ascending (row, column) order, float32 result; a cell holding no pixel
centre uses the pixel holding its H3 centre.
"""

from collections import defaultdict
import dataclasses
import hashlib
import inspect
import json
import math
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest import mock

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin
from scipy.ndimage import correlate

import astr_zone
import calibrate_zones
from zone_legacy_recipe import Grid, Recipe, coarse_means, ratio32, station_field, threshold_radiance
import zone_fallback_evaluation
import zone_legacy_recipe
import zone_profiles
from zone_profiles import radial_profile
from zone_release_format import HEADER, MAGIC, REC_V2, open_records, read_header, sha256_file

try:
    import build_zone_release as builder
except ModuleNotFoundError:
    builder = None

SMALL = {"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 6}
DARK_SCATTER = {**SMALL, "fraction": 0.0}
PIXEL = 1 / 120
FINE = 1 / 240
ROOT = Path(__file__).resolve().parents[1]
PREREGISTRATION = ROOT / "docs/data/zones/preregistration.json"
CALIBRATION_REPORT = ROOT / "docs/data/zones/calibration-report.json"
REFERENCE_ATMOSPHERE = ROOT / "docs/data/zones/reference-atmosphere.json"
# Source SHA-256 of check_release, _audit, _verify_dark and footprint_pixel_values. History of deliberate changes:
# - fead2b06... (commit 90c0ddd, owner decision 2026-12-09 #4): holes is a hard check.
# - aedfdfdc... then c816d60d... (plan 14-15 Task 2 ruling 2026-12-10, "Accept and build"): a flagged cell whose
#   whole footprint is zero-radiance pixels was measured dark; c816d60d only made the key search contiguous.
# - This pin: owner ruling at the 14-15 Task 3 checkpoint (2026-12-10, "Verify independently, then publish"),
#   which supersedes the zero-footprint rule. Every flagged cell is recomputed by the independent station path; it
#   passes as verified dark only if that r is below the sparse edge and float32-identical to the builder's tile
#   path (radiance and r, the 167-station parity standard). A disagreement or an r at or above the edge fails holes.
#   The footprint category (zero, lit, no pixel centre) is recorded only. Every other check is unchanged.
RELEASE_CHECKS_SHA256 = "1b42c915c8b12095a89aa7ec3f3b2c54c4eb03c43b8b85d5931445ccdb521efe"
RELEASE_CHECK_FUNCTIONS = ("check_release", "_audit", "_verify_dark", "footprint_pixel_values")
DIAGNOSIS_COLUMNS = ("h3", "lat", "lon", "centreDirect", "footprintDirect", "pixelsInCell", "maxPixelInCell", "scatter",
                     "nearField", "radiance", "r", "storedBySparseEdge", "storedNeighbours", "minNeighbourR",
                     "footprint", "tileRadiance", "tileR", "stationRadiance", "stationR", "pathsIdentical")
station_near_field = getattr(zone_legacy_recipe, "station_near_field", None)


def footprints(shape, left, top, pixel, cols=None):
    """Brute force: H3 res-8 cell -> [(row, col)] of every pixel whose centre lies in it."""
    members = defaultdict(list)
    columns = range(shape[1]) if cols is None else cols
    for row in range(shape[0]):
        lat = top + (row + 0.5) * -pixel
        for col in columns:
            lon = left + (col + 0.5) * pixel
            members[h3.str_to_int(h3.latlng_to_cell(lat, lon, 8))].append((row, col))
    return members


def centre_pixel(cell, left, top, pixel):
    lat, lon = h3.cell_to_latlng(h3.int_to_str(cell) if isinstance(cell, int) else cell)
    return math.floor((lat - top) / -pixel), math.floor((lon - left) / pixel)


def reference_direct(data, members, left, top, pixel, cell):
    """The footprint rule written out: area-weighted mean over member pixels, else the centre pixel."""
    pixels = members.get(cell, [])
    if not pixels:
        row, col = centre_pixel(cell, left, top, pixel)
        return np.float32(max(float(data[row, col]), 0.0))
    total = weight = 0.0
    for row, col in sorted(pixels):
        w = math.sin(math.radians(top + row * -pixel)) - math.sin(math.radians(top + (row + 1) * -pixel))
        total += max(float(data[row, col]), 0.0) * w
        weight += w
    return np.float32(total / weight)


def choose_cell(members, left, top, pixel, lat_range, lon_range, minimum=3, condition=None):
    """First cell in the box with enough member pixels that holds its own centre pixel."""
    for cell in sorted(map(h3.str_to_int, cells_in(lat_range[0], lat_range[1], lon_range[0], lon_range[1]))):
        pixels = members.get(cell, [])
        if len(pixels) >= minimum and centre_pixel(cell, left, top, pixel) in pixels and (condition is None or condition(cell, pixels)):
            return cell, pixels
    raise AssertionError("no suitable test cell")


def write_raster(directory, data, left, top, pixel=PIXEL, nodata=None):
    path = Path(directory) / f"vnl-{left}-{top}-{data.shape[0]}x{data.shape[1]}.tif"
    with rasterio.open(path, "w", driver="GTiff", width=data.shape[1], height=data.shape[0], count=1,
                       dtype="float32", transform=from_origin(left, top, pixel, pixel), crs="EPSG:4326",
                       nodata=nodata) as raster:
        raster.write(data.astype(np.float32), 1)
    return path


def make_config(path, *, chain="legacy-ladder", model="astr-zone-legacy-ladder-1", parameters=SMALL,
                lat=(-65.0, 75.0), tile=5, stride=2, pixel_km=1.85, near=None):
    """near=None takes BuildConfig's default (own-block, the preregistration version 2 release field).
    Tests that assert v2 values against a v2 reference pass near="none" explicitly."""
    extra = {} if near is None else {"near": near}
    return builder.BuildConfig(raster=path, raster_sha256=sha256_file(path), chain=chain, parameters=parameters,
                               model_version=model, lat_min=lat[0], lat_max=lat[1], tile=tile, stride=stride,
                               pixel_km=pixel_km, **extra)


def town(n=120, peak=60.0, centre=(60, 60), sigma=4.0):
    y, x = np.mgrid[0:n, 0:n]
    return (peak * np.exp(-((y - centre[0])**2 + (x - centre[1])**2) / (2 * sigma**2))).astype(np.float32)


def cells_in(lat0, lat1, lon0, lon1):
    poly = h3.LatLngPoly([(lat0, lon0), (lat0, lon1), (lat1, lon1), (lat1, lon0)])
    return h3.polygon_to_cells(poly, 8)


def keys_of(path):
    return {int(key) for key in open_records(path)["h3"]}


def raster_cells(left, top, pixel, shape, box=None):
    """(cell, lat, lon, row, col) of every H3 res-8 cell whose centre pixel lies in the raster (optionally
    only centres inside box = (lat0, lat1, lon0, lon1))."""
    if box is None:
        box = (top - shape[0] * pixel, top, left, left + shape[1] * pixel)
    found = []
    for cell in sorted(cells_in(*box)):
        lat, lon = h3.cell_to_latlng(cell)
        row, col = math.floor((lat - top) / -pixel), math.floor((lon - left) / pixel)
        if 0 <= row < shape[0] and 0 <= col < shape[1]:
            found.append((h3.str_to_int(cell), lat, lon, row, col))
    return found


class BuilderTest(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(builder, "scripts/build_zone_release.py is not implemented")
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.dir = Path(scratch.name)

    def build(self, config, name="run", workers=1):
        run = self.dir / name
        builder.build(config, run, workers=workers)
        out = self.dir / f"{name}.bin"
        builder.merge(config, run, out)
        return run, out

    # Field and chain physics -------------------------------------------------------------

    def test_legacy_chain_stores_ratio_of_footprint_mean_plus_scatter_with_ladder_zones(self):
        data = town(160, 30.0, (80, 80), 9.0)
        left, top = 10.0, 45.0
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        config = make_config(path, near="none")
        _, out = self.build(config)
        records = open_records(out)
        self.assertGreater(len(records), 50)
        members = footprints(data.shape, left, top, FINE)
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        scatter = correlate(coarse_means(data, 2), recipe.kernel64(), mode="constant", cval=0.0)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
        differs = 0
        for record in records:
            cell = int(record["h3"])
            row, col = grid.pixel_of(*h3.cell_to_latlng(h3.int_to_str(cell)))
            cy, cx = grid.coarse_of(row, col)
            direct = reference_direct(data, members, left, top, FINE, cell)
            differs += direct != np.float32(data[row, col])
            radiance = direct + np.float32(max(scatter[cy, cx], 0.0))
            self.assertEqual(record["radiance"], radiance, h3.int_to_str(cell))
            self.assertEqual(record["r"], np.float32(astr_zone.legacy_ratio_from_radiance(float(radiance))))
            self.assertEqual(int(record["zone"]), astr_zone.zone_from_ratio(float(record["r"])))
            self.assertGreaterEqual(record["r"], np.float32(0.32))
        self.assertGreater(differs, len(records) // 2, "the town must exercise footprints that differ from the centre pixel")

    # Footprint direct term ----------------------------------------------------------------

    def test_zero_centre_pixel_with_bright_pixels_in_its_footprint_is_not_dark(self):
        data = np.zeros((96, 96), dtype=np.float32)
        left, top = 10.0, 45.2
        members = footprints(data.shape, left, top, FINE)
        cell, pixels = choose_cell(members, left, top, FINE, (45.05, 45.15), (10.1, 10.3))
        for row, col in pixels:
            data[row, col] = 2.0
        data[centre_pixel(cell, left, top, FINE)] = 0.0
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        _, out = self.build(make_config(path, parameters=DARK_SCATTER))
        records = {int(r["h3"]): r for r in open_records(out)}
        self.assertIn(cell, records, "a cell whose footprint is lit must not be served as implicit Zone 1")
        expected = reference_direct(data, members, left, top, FINE, cell)
        self.assertGreater(expected, np.float32(threshold_radiance(0.32)))
        self.assertEqual(records[cell]["radiance"], expected)
        self.assertEqual(records[cell]["r"], ratio32(expected))

    def test_uniform_field_is_unchanged_by_the_footprint_mean(self):
        data = np.full((96, 96), 1.5, dtype=np.float32)
        left, top = 10.0, 45.2
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        config = make_config(path, near="none")
        _, out = self.build(config, name="footprint")
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        scatter = correlate(coarse_means(data, 2), recipe.kernel64(), mode="constant", cval=0.0)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
        records = open_records(out)
        self.assertGreater(len(records), 100)
        for record in records:
            row, col = grid.pixel_of(*h3.cell_to_latlng(h3.int_to_str(int(record["h3"]))))
            self.assertEqual(record["radiance"], np.float32(1.5) + np.float32(scatter[grid.coarse_of(row, col)]))
        self.assertTrue(hasattr(config, "direct"), "BuildConfig has no direct-term rule")
        _, centre = self.build(dataclasses.replace(config, direct="centre-pixel"), name="centre")
        self.assertEqual(out.read_bytes(), centre.read_bytes())

    def test_threshold_holds_after_footprint_mean_and_float32_serialization(self):
        data = np.zeros((96, 96), dtype=np.float32)
        left, top = 0.0, 10.5
        members = footprints(data.shape, left, top, FINE)
        threshold = np.float32(threshold_radiance(0.32))
        at, at_pixels = choose_cell(members, left, top, FINE, (10.3, 10.36), (0.05, 0.2))
        below, below_pixels = choose_cell(members, left, top, FINE, (10.3, 10.36), (0.25, 0.38))
        for pixels, value in ((at_pixels, threshold), (below_pixels, np.nextafter(threshold, np.float32(0)))):
            for row, col in pixels:
                data[row, col] = value
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        _, out = self.build(make_config(path, parameters=DARK_SCATTER))
        records = {int(r["h3"]): r for r in open_records(out)}
        self.assertIn(at, records)
        self.assertNotIn(below, records)
        self.assertEqual(records[at]["radiance"], threshold)
        self.assertEqual(records[at]["r"], ratio32(threshold))

    def test_cell_without_a_pixel_centre_uses_its_centre_pixel(self):
        rng = np.random.default_rng(140)
        data = rng.uniform(0.5, 6.0, (48, 48)).astype(np.float32)
        left, top = 20.0, 10.3
        path = write_raster(self.dir, data, left, top)
        _, out = self.build(make_config(path, parameters=DARK_SCATTER, lat=(9.95, 10.25)))
        members = footprints(data.shape, left, top, PIXEL)
        empty = multi = 0
        for record in open_records(out):
            cell = int(record["h3"])
            row, col = centre_pixel(cell, left, top, PIXEL)
            if not 2 <= row < 46 or not 2 <= col < 46:
                continue
            expected = reference_direct(data, members, left, top, PIXEL, cell)
            self.assertEqual(record["radiance"], expected, h3.int_to_str(cell))
            empty += not members.get(cell)
            multi += len(members.get(cell, [])) > 1 and expected != data[row, col]
        self.assertGreater(empty, 0, "no cell without a pixel centre was exercised")
        self.assertGreater(multi, 0, "no multi-pixel footprint was exercised")

    def test_footprint_reaches_across_block_and_tile_boundaries(self):
        data = np.zeros((96, 96), dtype=np.float32)
        left, top = 10.0, 45.2
        members = footprints(data.shape, left, top, FINE)

        def outside_centre_block(cell, pixels):
            row, col = centre_pixel(cell, left, top, FINE)
            return sum((r // 6, c // 6) != (row // 6, col // 6) for r, c in pixels) >= 2

        cell, pixels = choose_cell(members, left, top, FINE, (44.98, 45.15), (10.02, 10.35), condition=outside_centre_block)
        crow, ccol = centre_pixel(cell, left, top, FINE)
        for row, col in pixels:
            if (row // 6, col // 6) != (crow // 6, ccol // 6):
                data[row, col] = 9.0
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        _, small = self.build(make_config(path, parameters=DARK_SCATTER, tile=3), name="tile3")
        _, large = self.build(make_config(path, parameters=DARK_SCATTER, tile=50), name="tile50")
        records = {int(r["h3"]): r for r in open_records(small)}
        self.assertIn(cell, records, "a footprint lit only outside the centre's 6-pixel tile core must still count")
        self.assertEqual(records[cell]["radiance"], reference_direct(data, members, left, top, FINE, cell))
        self.assertEqual(small.read_bytes(), large.read_bytes())

    def test_raster_edge_footprint_uses_only_pixels_inside_the_raster(self):
        left, top = 10.0, 45.0
        y, x = np.mgrid[0:48, 0:96]
        data = (1.0 + 0.2 * x + 0.5 * y).astype(np.float32)
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        _, out = self.build(make_config(path, parameters=DARK_SCATTER, lat=(44.9, 45.0)))
        members = footprints(data.shape, left, top, FINE)
        edge = []
        for record in open_records(out):
            cell = int(record["h3"])
            if any(lat > top for lat, _ in h3.cell_to_boundary(h3.int_to_str(cell))) and members.get(cell):
                edge.append(cell)
                self.assertEqual(record["radiance"], reference_direct(data, members, left, top, FINE, cell))
        self.assertTrue(edge, "no cell straddles the raster's north edge")

    def test_antimeridian_footprint_wraps_and_ignores_the_duplicate_column(self):
        rng = np.random.default_rng(15)
        width = 86401
        data = np.zeros((24, width), dtype=np.float32)
        data[:, :60] = rng.lognormal(0, 1, (24, 60))
        data[:, 86340:86400] = rng.lognormal(0, 1, (24, 60))
        data[:, 86400] = 1000.0
        left, top = -180.0 - FINE / 2, 0.05
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        config = make_config(path, parameters=DARK_SCATTER, lat=(-0.03, 0.03), tile=600, stride=12, pixel_km=5.55)
        _, out = self.build(config)
        columns = list(range(0, 70)) + list(range(86330, 86400))
        members = footprints(data.shape, left, top, FINE, cols=columns)
        both = 0
        records = open_records(out)
        self.assertGreater(len(records), 20)
        for record in records:
            cell = int(record["h3"])
            self.assertEqual(record["radiance"], reference_direct(data, members, left, top, FINE, cell), h3.int_to_str(cell))
            cols = {c for _, c in members.get(cell, [])}
            both += bool(cols) and min(cols) < 60 and max(cols) >= 86340
        self.assertGreater(both, 0, "no footprint spans the antimeridian")

    def test_release_field_has_its_own_fingerprint(self):
        path = write_raster(self.dir, town(48), 10.0, 45.0)
        config = make_config(path, tile=6, near="none")
        self.assertEqual(config.describe()["field"]["id"], "legacy-scatter-footprint-v2")
        self.assertNotEqual(builder.ALGORITHM_VERSION, "astr-release-builder-1")
        self.assertTrue(hasattr(config, "direct"), "BuildConfig has no direct-term rule")
        centre = dataclasses.replace(config, direct="centre-pixel")
        self.assertNotEqual(config.fingerprint(), centre.fingerprint())
        builder.build(centre, self.dir / "run")
        with self.assertRaises(builder.BuildError):
            builder.build(config, self.dir / "run")

    def test_calibrated_field_matches_station_profile_within_one_percent(self):
        data = np.zeros((240, 240), dtype=np.float32)
        data += town(240, 40.0, (100, 130), 6.0)
        data += town(240, 15.0, (180, 60), 3.0)
        path = write_raster(self.dir, data, 20.0, 50.0)
        parameters = {"k": 0.05, "L_km": 100, "d0_km": 1, "beta": 2, "rmaxKm": 60}
        edges = [0, 0.25, 0.5, 1, 2, 4, 8, 15, 25, 40, 60]
        with rasterio.open(path) as raster:
            for lat, lon in ((49.2, 20.9), (48.6, 20.4), (49.0, 20.5)):
                cell = h3.latlng_to_cell(lat, lon, 8)
                clat, clon = h3.cell_to_latlng(cell)
                _, weighted, _, _ = radial_profile(raster, clat, clon, np.asarray(edges, dtype=float), parameters)
                expected = parameters["k"] * float(weighted.sum())
                actual = builder.calibrated_centre(raster, clat, clon, parameters)
                self.assertGreater(expected, 0)
                self.assertLess(abs(actual - expected) / expected, 0.01)

    def test_both_sparse_profiles_store_exactly_the_cells_at_or_above_their_edge(self):
        data = town(24, 3.0, (12, 12), 3.0)
        path = write_raster(self.dir, data, 5.0, 30.1)
        parameters = {"k": 0.05, "L_km": 100, "d0_km": 1, "beta": 2, "rmaxKm": 3}
        stored = {}
        for model, edge, top in (("astr-zone-calibrated-1", 0.32, 9), ("astr-zone-calibrated-10-1", 0.08, 10)):
            config = make_config(path, chain="calibrated", model=model, parameters=parameters, tile=4)
            _, out = self.build(config, name=model)
            records = open_records(out)
            self.assertTrue(np.all(records["r"] >= np.float32(edge)))
            self.assertLessEqual(int(records["zone"].max()), top)
            report = builder.check_release(out, config, audit=40)
            self.assertTrue(report["ok"], report)
            stored[edge] = keys_of(out)
        self.assertTrue(stored[0.32] < stored[0.08])

    # Near-field term (preregistration version 2 fallbackRecipe.nearField; owner decision 2026-12-09 #2) ----
    # Every raster here is synthetic (owner decision 2026-12-10: no test reads the 2024 VNL raster).

    def test_release_field_defaults_to_the_near_field_rule(self):
        self.assertEqual(builder.ALGORITHM_VERSION, "astr-release-builder-3")
        path = write_raster(self.dir, town(48), 10.0, 45.0)
        config = make_config(path, tile=6)
        self.assertEqual(config.near, "own-block")
        self.assertEqual(config.recipe.near, "own-block")
        field = config.describe()["field"]
        prereg = json.loads(PREREGISTRATION.read_text())["fallbackRecipe"]
        self.assertEqual(field["id"], prereg["id"])
        self.assertEqual(field["nearField"], prereg["nearField"]["rule"])
        self.assertNotRegex(json.dumps(config.describe()).lower(), "aerosol|aqi|aod|season")
        self.assertNotEqual(config.fingerprint(), make_config(path, tile=6, near="none").fingerprint())
        with self.assertRaises(builder.BuildError):
            make_config(path, near="whole-window")
        with self.assertRaises(builder.BuildError):
            dataclasses.replace(config, direct="centre-pixel")

    def test_tile_path_equals_station_path_with_the_near_field_everywhere(self):
        rng = np.random.default_rng(2410)
        wide = {"fraction": 0.5, "L_km": 1000, "d0_km": 1000, "beta": 2.5, "rmaxKm": 120}
        seam_block = (rng.lognormal(-1, 1.5, (61, 63)) + town(63, 20.0, (30, 30), 5.0)[:61, :]).astype(np.float32)
        production_block = rng.lognormal(-1, 2, (77, 79)).astype(np.float32)
        polar = rng.lognormal(-1, 2, (77, 79)).astype(np.float32)
        dateline = np.zeros((8, 721), dtype=np.float32)
        dateline[3:5, 718:720] = 4.0
        dateline[3:5, 0:2] = 3.0
        cases = {
            "seams-and-leftovers": (seam_block, 10.0, 45.0, PIXEL, {"tile": 7}, [None]),
            "stride-12-leftovers": (production_block, 30.0, 50.0, FINE, {"tile": 2, "stride": 12, "pixel_km": 5.55}, [None]),
            "latitude-70": (polar, 25.0, 70.3, FINE, {"tile": 2, "stride": 12, "pixel_km": 5.55}, [None]),
            "antimeridian": (dateline, -180.0, 2.0, 0.5, {"parameters": wide, "lat": (-2.0, 2.0), "tile": 60, "pixel_km": 111.0},
                             [(-0.15, 0.15, 179.8, 179.9999), (-0.15, 0.15, -180.0, -179.8)]),
        }
        for name, (data, left, top, pixel, options, boxes) in cases.items():
            path = write_raster(self.dir, data, left, top, pixel=pixel)
            config = make_config(path, **options)
            self.assertEqual(config.near, "own-block")
            cells = [c for box in boxes for c in raster_cells(left, top, pixel, data.shape, box)]
            self.assertGreater(len(cells), 100, name)
            tile_values = builder.evaluate_cells(config, [c[0] for c in cells])
            s, core = config.stride, config.tile * config.stride
            seen = defaultdict(int)
            v2 = dataclasses.replace(config.recipe, near="none")
            with rasterio.open(path) as raster:
                grid = Grid.from_raster(raster, s)
                for (cell, lat, lon, row, col), (radiance, r) in zip(cells, tile_values, strict=True):
                    _, _, want_radiance, want_r = station_field(raster, grid, config.recipe, lat, lon)
                    self.assertEqual((radiance.tobytes(), r.tobytes()), (want_radiance.tobytes(), want_r.tobytes()),
                                     f"{name} {h3.int_to_str(cell)}")
                    seen["seam"] += col % core in (0, core - 1) or row % core in (0, core - 1)
                    seen["blockEdge"] += col % s in (0, s - 1) or row % s in (0, s - 1)
                    seen["leftover"] += row >= grid.ch * s or col >= grid.cw * s
                    seen["near"] += station_near_field(raster, grid, config.recipe, lat, lon) > 0
                    seen["differsFromV2"] += station_field(raster, grid, v2, lat, lon)[2] != want_radiance
            self.assertGreater(seen["blockEdge"], 0, name)
            self.assertGreater(seen["near"], len(cells) // 2, name)
            self.assertGreater(seen["differsFromV2"], 0, name)
            if name in ("seams-and-leftovers", "stride-12-leftovers"):
                self.assertGreater(seen["seam"], 0, name)
                self.assertGreater(seen["leftover"], 0, name)
            if name == "antimeridian":
                self.assertTrue(any(c[2] > 179.8 for c in cells) and any(c[2] < -179.8 for c in cells))

    def test_exhaustive_small_area_stores_exactly_the_live_centres_including_one_lifted_by_n_alone(self):
        rng = np.random.default_rng(2411)
        left, top = 30.0, 50.0
        data = np.zeros((72, 72), dtype=np.float32)
        data[60:72, 0:12] = rng.lognormal(0, 2, (12, 12))
        cy, cx = 2, 3
        data[cy * 12:cy * 12 + 12, cx * 12:cx * 12 + 12] = 10.0
        members = footprints(data.shape, left, top, FINE)
        cells = raster_cells(left, top, FINE, data.shape)
        dark = next(c for c in cells if (c[3] // 12, c[4] // 12) == (cy, cx) and 3 <= c[3] % 12 <= 8 and 3 <= c[4] % 12 <= 8
                    and members[c[0]] and all((r // 12, k // 12) == (cy, cx) for r, k in members[c[0]]))
        for member in members[dark[0]]:
            data[member] = 0.0
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        config = make_config(path, tile=2, stride=12, pixel_km=5.55)
        _, out = self.build(config)
        records = {int(r["h3"]): (r["radiance"], r["r"]) for r in open_records(out)}
        edge = np.float32(config.profile["edges"][0])
        expected = {}
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 12)
            for cell, lat, lon, _, _ in cells:
                _, _, radiance, r = station_field(raster, grid, config.recipe, lat, lon)
                if r >= edge:
                    expected[cell] = (radiance, r)
            _, _, v2_radiance, v2_r = station_field(raster, grid, dataclasses.replace(config.recipe, near="none"), dark[1], dark[2])
        self.assertEqual(v2_radiance, np.float32(0), "the dark cell must have no direct term and no scatter")
        self.assertLess(v2_r, edge)
        self.assertTrue(dark[0] in expected, "the near field alone must lift the dark-footprint cell over the edge")
        self.assertEqual(records, expected)

    def test_live_bound_keeps_a_block_lit_only_through_the_near_field(self):
        left, top = 30.0, 50.0
        data = np.zeros((72, 72), dtype=np.float32)
        data[24:36, 24:36] = 0.1
        strong = {**SMALL, "fraction": 30.0}
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        threshold = np.float32(threshold_radiance(0.32))
        self.assertLess(np.float32(0.1), threshold)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 12)
            tile = builder.plan_tiles(grid, 6)[0]
            for near, alive in (("none", False), ("own-block", True)):
                config = make_config(path, parameters=strong, tile=6, stride=12, pixel_km=5.55, near=near)
                scatter = builder.legacy_tile_scatter(raster, grid, config, tile)
                self.assertEqual(scatter[2, 2], 0.0)
                live = builder.legacy_live_blocks(raster, grid, config, tile, scatter)
                self.assertIs(bool(live[2, 2]), alive, near)
        config = make_config(path, parameters=strong, tile=6, stride=12, pixel_km=5.55)
        _, out = self.build(config)
        records = {int(r["h3"]): (r["radiance"], r["r"]) for r in open_records(out)}
        cells = raster_cells(left, top, FINE, data.shape)
        expected = {}
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 12)
            for cell, lat, lon, _, _ in cells:
                _, _, radiance, r = station_field(raster, grid, config.recipe, lat, lon)
                if r >= np.float32(0.32):
                    expected[cell] = (radiance, r)
        inside = {c[0] for c in cells if (c[3] // 12, c[4] // 12) == (2, 2)}
        self.assertTrue(inside and inside <= set(expected))
        self.assertEqual(records, expected)

    def test_planning_estimate_adds_fraction_times_the_production_coarse_mean(self):
        data = np.zeros((77, 79), dtype=np.float32)
        data[24:36, 24:36] = 0.1
        data[72:, :] = 50.0
        path = write_raster(self.dir, data, 30.0, 50.0, pixel=FINE)
        strong = {**SMALL, "fraction": 30.0}
        configs = {near: make_config(path, parameters=strong, tile=6, stride=12, pixel_km=5.55, near=near) for near in ("none", "own-block")}
        grid, blockmax, coarse = builder.global_block_maximum(configs["own-block"])
        production = np.maximum(data, 0)[:72, :72].reshape(6, 12, 6, 12).mean(axis=(1, 3))
        np.testing.assert_array_equal(coarse, production)
        self.assertEqual(coarse.dtype, np.float32)
        scatter = np.zeros_like(blockmax)
        live = {near: builder.planning_live(config, grid, blockmax, coarse, scatter) for near, config in configs.items()}
        self.assertFalse(live["none"][2, 2])
        self.assertTrue(live["own-block"][2, 2])
        self.assertTrue(np.all(live["own-block"] >= live["none"]))

    def test_cell_components_report_the_near_field(self):
        left, top = 30.0, 50.0
        data = np.zeros((72, 72), dtype=np.float32)
        data[24:36, 36:48] = 4.0
        path = write_raster(self.dir, data, left, top, pixel=FINE)
        config = make_config(path, tile=2, stride=12, pixel_km=5.55)
        cell, lat, lon, _, _ = next(c for c in raster_cells(left, top, FINE, data.shape) if (c[3] // 12, c[4] // 12) == (2, 3))
        entry = builder.cell_components(config, [cell])[0]
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 12)
            near = station_near_field(raster, grid, config.recipe, lat, lon)
            _, _, radiance, r = station_field(raster, grid, config.recipe, lat, lon)
        self.assertGreater(near, 0.0)
        self.assertEqual(entry["nearField"], near)
        self.assertEqual((entry["radiance"], entry["r"]), (float(radiance), float(r)))
        for key in ("centreDirect", "footprintDirect", "pixelsInCell", "maxPixelInCell", "scatter", "storedBySparseEdge"):
            self.assertIn(key, entry)

    def test_tile_metadata_and_resource_budget_measure_the_near_field_cost(self):
        path = write_raster(self.dir, town(120, 50.0, (60, 60), 8.0), 10.0, 45.0)
        config = make_config(path, tile=6)
        run = self.dir / "run"
        result = builder.build(config, run)
        metas = result["metas"]
        self.assertTrue(metas)
        for meta in metas.values():
            self.assertIn("nearFieldCells", meta)
            self.assertIn("nearFieldSeconds", meta)
            self.assertGreaterEqual(meta["nearFieldSeconds"], 0.0)
            self.assertLessEqual(meta["nearFieldSeconds"], meta["seconds"])
        self.assertGreater(sum(m["nearFieldCells"] for m in metas.values()), 0)
        # Timing is not part of checkpoint validation: a changed nearFieldSeconds keeps the shard valid.
        tile = next(t for t in builder.plan_tiles_for(config) if metas[t.id]["nearFieldCells"])
        meta_path = builder.shard_paths(run, tile.id)[1]
        edited = json.loads(meta_path.read_text())
        edited["nearFieldSeconds"] += 1000.0
        meta_path.write_text(json.dumps(edited))
        self.assertEqual(builder.shard_state(config, run, tile)[0], "valid")
        self.assertNotRegex(json.dumps(config.describe()), "nearFieldSeconds|nearFieldCells")
        records = sum(m["records"] for m in metas.values())
        planning = {"liveBlocksPerTile": {t: m["liveBlocks"] for t, m in metas.items()}, "tiles": len(metas),
                    "tilesWithLiveBlocks": sum(1 for m in metas.values() if m["liveBlocks"]),
                    "liveBlocks": sum(m["liveBlocks"] for m in metas.values()), "seconds": 0.0}
        budget = builder.resource_budget(config, metas, None, 1.0, 1.0, 1, planning, {"serial": 0.01},
                                         {"serial": {"count": records}}, {}, 0.1)
        near = budget["nearField"]
        self.assertEqual(near["cells"], sum(m["nearFieldCells"] for m in metas.values()))
        self.assertAlmostEqual(near["seconds"], sum(m["nearFieldSeconds"] for m in metas.values()))
        self.assertGreater(near["cells"], 0)
        self.assertAlmostEqual(near["secondsPerCell"], near["seconds"] / near["cells"])
        self.assertGreater(near["shareOfTileSeconds"], 0.0)
        self.assertLessEqual(near["shareOfTileSeconds"], 1.0)
        none = builder.build(make_config(path, tile=6, near="none"), self.dir / "none")
        self.assertEqual(sum(m["nearFieldCells"] for m in none["metas"].values()), 0)

    # Enumeration and coverage --------------------------------------------------------------

    def test_town_has_no_holes_and_every_absent_neighbour_is_below_the_edge(self):
        path = write_raster(self.dir, town(), 10.0, 45.0)
        config = make_config(path, near="none")
        _, out = self.build(config)
        keys = keys_of(out)
        edge = np.float32(0.32)
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
            absent = set()
            for key in keys:
                for peer in h3.grid_disk(h3.int_to_str(key), 1):
                    if h3.str_to_int(peer) not in keys:
                        absent.add(peer)
            self.assertTrue(absent)
            for peer in absent:
                _, _, _, r = station_field(raster, grid, recipe, *h3.cell_to_latlng(peer))
                self.assertLess(r, edge, peer)
                surrounded = sum(h3.str_to_int(p) in keys for p in h3.grid_disk(peer, 1)) - 1
                self.assertLess(surrounded, 6, f"hole at {peer}")
        self.assertTrue(builder.check_release(out, config, audit=50)["ok"])

    def test_small_area_matches_exhaustive_centre_evaluation(self):
        data = town(120, 30.0, (50, 70), 5.0) + town(120, 4.0, (90, 20), 2.0)
        path = write_raster(self.dir, data, 10.0, 45.0)
        config = make_config(path, tile=3, near="none")
        _, out = self.build(config)
        records = {int(r["h3"]): (r["radiance"], r["r"]) for r in open_records(out)}
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        expected = {}
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
            for cell in cells_in(44.25, 44.85, 10.05, 10.95):
                _, _, radiance, r = station_field(raster, grid, recipe, *h3.cell_to_latlng(cell))
                if r >= np.float32(0.32):
                    expected[h3.str_to_int(cell)] = (radiance, r)
        inside = {key: value for key, value in records.items() if key in set(map(h3.str_to_int, cells_in(44.25, 44.85, 10.05, 10.95)))}
        self.assertEqual(inside, expected)

    def test_isolated_bright_cell_far_from_other_light_is_stored(self):
        data = town(120, 50.0, (20, 20), 3.0)
        cell = h3.latlng_to_cell(44.1, 10.9, 8)
        with rasterio.open(write_raster(self.dir, data, 10.0, 45.0)) as raster:
            row, col = Grid.from_raster(raster, 2).pixel_of(*h3.cell_to_latlng(cell))
        data[row, col] = 5.0
        for member in footprints(data.shape, 10.0, 45.0, PIXEL, cols=range(col - 3, col + 4)).get(h3.str_to_int(cell), []):
            data[member] = 5.0
        path = write_raster(self.dir, data, 10.0, 45.0)
        _, out = self.build(make_config(path, parameters={**SMALL, "fraction": 0.0}))
        self.assertIn(h3.str_to_int(cell), keys_of(out))

    def test_coverage_edge_excludes_lit_cells_north_of_lat_max(self):
        data = np.full((72, 24), 30.0, dtype=np.float32)
        path = write_raster(self.dir, data, 7.0, 50.3)
        config = make_config(path, lat=(49.8, 50.0), tile=4)
        _, out = self.build(config)
        lats = [h3.cell_to_latlng(h3.int_to_str(int(k)))[0] for k in open_records(out)["h3"]]
        self.assertTrue(lats)
        self.assertLessEqual(max(lats), 50.0)
        self.assertGreater(max(lats), 49.99)
        self.assertGreaterEqual(min(lats), 49.8)
        north = [c for c in cells_in(50.0, 50.02, 7.0, 7.2) if h3.cell_to_latlng(c)[0] > 50.0]
        self.assertTrue(north)
        self.assertFalse(set(map(h3.str_to_int, north)) & keys_of(out))
        self.assertTrue(builder.check_release(out, config, audit=30)["ok"])

    def test_high_latitude_matches_exhaustive_evaluation(self):
        data = town(120, 25.0, (60, 60), 4.0)
        path = write_raster(self.dir, data, 25.0, 74.5)
        config = make_config(path, lat=(-65.0, 75.0), tile=4, near="none")
        _, out = self.build(config)
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        expected = set()
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
            for cell in cells_in(73.6, 74.4, 25.1, 25.9):
                if station_field(raster, grid, recipe, *h3.cell_to_latlng(cell))[3] >= np.float32(0.32):
                    expected.add(h3.str_to_int(cell))
        region = set(map(h3.str_to_int, cells_in(73.6, 74.4, 25.1, 25.9)))
        self.assertTrue(expected)
        self.assertEqual(keys_of(out) & region, expected)

    def test_antimeridian_scatter_wraps_and_cells_on_both_sides_are_stored(self):
        data = np.zeros((8, 721), dtype=np.float32)
        data[3:5, 718:720] = 4.0
        path = write_raster(self.dir, data, -180.0, 2.0, pixel=0.5)
        wide = {"fraction": 0.5, "L_km": 1000, "d0_km": 1000, "beta": 2.5, "rmaxKm": 120}
        config = make_config(path, parameters=wide, lat=(-2.0, 2.0), tile=60, pixel_km=111.0, near="none")
        _, out = self.build(config)
        lons = [h3.cell_to_latlng(h3.int_to_str(int(k)))[1] for k in open_records(out)["h3"]]
        self.assertTrue(any(lon > 179 for lon in lons))
        self.assertTrue(any(lon < -179 for lon in lons), "no scatter across the antimeridian")
        recipe = Recipe.from_parameters(wide, 2, 111.0)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
            for record in open_records(out)[:200]:
                _, _, radiance, r = station_field(raster, grid, recipe, *h3.cell_to_latlng(h3.int_to_str(int(record["h3"]))))
                self.assertEqual((record["radiance"], record["r"]), (radiance, r))

    # Tiling, parallelism and restart ---------------------------------------------------------

    def test_tile_cores_partition_the_raster_and_seams_match_the_station_path(self):
        data = town(120, 40.0, (40, 40), 6.0)
        path = write_raster(self.dir, data, 10.0, 45.0)
        recipe = Recipe.from_parameters(SMALL, 2, 1.85)
        with rasterio.open(path) as raster:
            grid = Grid.from_raster(raster, 2)
            tiles = builder.plan_tiles(grid, 7)
            covered = np.zeros((grid.height, grid.width), dtype=int)
            for tile in tiles:
                covered[tile.row0:tile.row1, tile.col0:tile.col1] += 1
            self.assertTrue(np.all(covered == 1))
            seam = [h3.latlng_to_cell(45.0 - 14 * PIXEL - 0.0001 * i, 10.0 + 14 * PIXEL + 0.001 * i, 8) for i in range(-30, 30)]
            config = make_config(path, tile=7, near="none")
            tile_values = builder.evaluate_cells(config, [h3.str_to_int(c) for c in seam])
            for cell, (radiance, r) in zip(seam, tile_values, strict=True):
                expected = station_field(raster, grid, recipe, *h3.cell_to_latlng(cell))
                self.assertEqual((radiance, r), (expected[2], expected[3]))
        _, a = self.build(make_config(path, tile=4), name="four")
        _, b = self.build(make_config(path, tile=7), name="seven")
        self.assertEqual(a.read_bytes(), b.read_bytes())

    def test_parallel_equals_serial_and_resume_repeats_only_invalid_tiles(self):
        path = write_raster(self.dir, town(120, 50.0, (60, 60), 8.0), 10.0, 45.0)
        config = make_config(path, tile=6)
        self.assertEqual(config.near, "own-block", "parity must run on the release field")
        serial_run, serial = self.build(config, name="serial")
        _, parallel = self.build(config, name="parallel", workers=2)
        self.assertEqual(sha256_file(serial), sha256_file(parallel))
        shards = sorted(p for p in (serial_run / "shards").glob("*.rec") if p.stat().st_size)
        missing, corrupt = shards[0], shards[1]
        missing.unlink()
        raw = bytearray(corrupt.read_bytes())
        raw[5] ^= 0xFF
        corrupt.write_bytes(bytes(raw))
        result = builder.build(config, serial_run, workers=2)
        self.assertEqual(sorted(result["built"]), sorted({missing.stem, corrupt.stem}))
        self.assertEqual(len(result["reused"]), len(builder.plan_tiles_for(config)) - 2)
        resumed = self.dir / "resumed.bin"
        builder.merge(config, serial_run, resumed)
        self.assertEqual(resumed.read_bytes(), serial.read_bytes())

    def test_rejects_raster_hash_mismatch_and_changed_inputs_for_an_existing_run(self):
        path = write_raster(self.dir, town(48), 10.0, 45.0)
        good = make_config(path, tile=6)
        builder.build(good, self.dir / "run")
        with self.assertRaises(builder.BuildError):
            builder.build(builder.BuildConfig(**{**good.__dict__, "raster_sha256": "0" * 64}), self.dir / "other")
        with self.assertRaises(builder.BuildError):
            builder.build(make_config(path, tile=6, parameters={**SMALL, "fraction": 0.07}), self.dir / "run")

    def test_merge_rejects_missing_or_corrupt_shards(self):
        path = write_raster(self.dir, town(), 10.0, 45.0)
        config = make_config(path, tile=6)
        run = self.dir / "run"
        builder.build(config, run)
        shard = max((run / "shards").glob("*.rec"), key=lambda p: p.stat().st_size)
        raw = bytearray(shard.read_bytes())
        raw[0] ^= 0x01
        shard.write_bytes(bytes(raw))
        with self.assertRaises(builder.BuildError):
            builder.merge(config, run, self.dir / "out.bin")
        shard.unlink()
        with self.assertRaises(builder.BuildError):
            builder.merge(config, run, self.dir / "out.bin")
        self.assertFalse((self.dir / "out.bin").exists())

    def test_empty_core_gives_empty_release_and_nodata_fails_closed(self):
        path = write_raster(self.dir, np.zeros((48, 48), dtype=np.float32), 10.0, 45.0)
        _, out = self.build(make_config(path, tile=6), name="empty")
        self.assertEqual(read_header(out), (2, 0))
        data = town(48)
        data[30, 30] = -1
        path = write_raster(self.dir, data, 10.0, 45.0, nodata=-1)
        with self.assertRaises(builder.BuildError):
            builder.build(make_config(path, tile=6), self.dir / "nodata")

    # Release checks ---------------------------------------------------------------------------

    def test_release_checks_fail_on_hole_out_of_coverage_cell_and_unsorted_file(self):
        path = write_raster(self.dir, town(), 10.0, 45.0)
        config = make_config(path, lat=(44.0, 44.95))
        _, out = self.build(config)
        good = np.array(open_records(out))
        self.assertTrue(builder.check_release(out, config, audit=20)["ok"])

        def write(records, name):
            target = self.dir / name
            with target.open("wb") as stream:
                stream.write(HEADER.pack(MAGIC, 2, len(records)))
                records.tofile(stream)
            return target

        middle = int(np.argmax(good["r"]))
        hole = write(np.delete(good, middle), "hole.bin")
        report = builder.check_release(hole, config, audit=0)
        self.assertFalse(report["ok"])
        self.assertFalse(report["checks"]["perimeter"]["passed"])
        self.assertFalse(report["checks"]["holes"]["passed"])
        self.assertEqual(report["verifiedDarkCells"]["count"], 0, "a deleted lit cell never verifies as dark")

        outside = np.zeros(1, dtype=REC_V2)
        outside["h3"] = h3.str_to_int(h3.latlng_to_cell(44.99, 10.5, 8))
        outside["radiance"], outside["r"], outside["zone"] = 40.0, 20.0, 7
        merged = np.sort(np.concatenate([good, outside]), order="h3")
        report = builder.check_release(write(merged, "outside.bin"), config, audit=0)
        self.assertFalse(report["checks"]["coverage"]["passed"])

        unsorted = good.copy()
        unsorted[[0, 1]] = unsorted[[1, 0]]
        report = builder.check_release(write(unsorted, "unsorted.bin"), config, audit=0)
        self.assertFalse(report["ok"])
        self.assertFalse(report["checks"]["sorted"]["passed"])

    def test_no_code_path_opens_a_sqlite_accumulator(self):
        source = Path(builder.__file__).read_text()
        self.assertNotIn("sqlite3", source)
        self.assertNotIn("zones_accumulator", source)

    def test_fingerprint_covers_inputs_model_scale_and_algorithm(self):
        path = write_raster(self.dir, town(48), 10.0, 45.0)
        base = make_config(path, tile=6)
        variants = [make_config(path, tile=8), make_config(path, tile=6, lat=(-60.0, 75.0)),
                    make_config(path, tile=6, parameters={**SMALL, "beta": 2.4}),
                    builder.BuildConfig(**{**base.__dict__, "raster_sha256": hashlib.sha256(b"x").hexdigest()}),
                    make_config(path, tile=6, near="none")]
        prints = {base.fingerprint()} | {v.fingerprint() for v in variants}
        self.assertEqual(len(prints), 6)
        self.assertIn(builder.ALGORITHM_VERSION, str(base.describe()))

    # Verified dark cells (owner ruling at the 14-15 Task 3 checkpoint, 2026-12-10) ----------------------

    def dark_cell_raster(self, footprint_value=None):
        """Uniformly lit raster (FINE pixels) in which every footprint pixel of one cell is 0, except the first
        one when footprint_value is given."""
        data = np.full((96, 96), 20.0, dtype=np.float32)
        left, top = 10.0, 45.2
        members = footprints(data.shape, left, top, FINE)
        cell, pixels = choose_cell(members, left, top, FINE, (44.95, 45.05), (10.15, 10.25))
        for row, col in pixels:
            data[row, col] = 0.0
        if footprint_value is not None:
            data[sorted(pixels)[0]] = footprint_value
        return write_raster(self.dir, data, left, top, pixel=FINE), cell, pixels

    def built_dark_cell(self, footprint_value=None):
        path, cell, pixels = self.dark_cell_raster(footprint_value)
        config = make_config(path, parameters=DARK_SCATTER)
        _, out = self.build(config)
        self.assertNotIn(cell, keys_of(out))
        return config, out, cell, pixels

    def test_honest_below_edge_hole_with_a_zero_footprint_passes_as_verified_dark(self):
        config, out, cell, pixels = self.built_dark_cell()
        report = builder.check_release(out, config, audit=40)
        self.assertTrue(report["ok"], report["checks"])
        holes = report["checks"]["holes"]
        self.assertTrue(holes["passed"])
        self.assertEqual((holes["count"], holes["flagged"], holes["verifiedDark"]), (0, 1, 1))
        dark = report["verifiedDarkCells"]
        self.assertEqual((dark["count"], dark["cells"]), (1, [f"{cell:x}"]))
        self.assertEqual((dark["zeroFootprint"], dark["litFootprint"], dark["noPixelCentre"]), (1, 0, 0))
        self.assertIn("rule", dark)
        [row] = dark["diagnosis"]
        for column in DIAGNOSIS_COLUMNS:
            self.assertIn(column, row)
        self.assertEqual((row["h3"], row["footprint"], row["pathsIdentical"]), (f"{cell:x}", "zero", True))
        self.assertEqual(row["tileR"], row["stationR"])
        self.assertLess(row["stationR"], 0.32)
        self.assertEqual((row["pixelsInCell"], row["maxPixelInCell"]), (len(pixels), 0.0))
        self.assertGreaterEqual(row["storedNeighbours"], 5)
        for name in ("header", "sorted", "records", "coverage", "perimeter", "audit"):
            self.assertTrue(report["checks"][name]["passed"], name)

    def test_honest_below_edge_hole_with_a_lit_footprint_passes_and_is_counted_lit(self):
        config, out, cell, _ = self.built_dark_cell(footprint_value=0.01)
        report = builder.check_release(out, config, audit=0)
        self.assertTrue(report["checks"]["holes"]["passed"], report["checks"]["holes"])
        dark = report["verifiedDarkCells"]
        self.assertEqual((dark["count"], dark["litFootprint"], dark["zeroFootprint"]), (1, 1, 0))
        self.assertEqual(dark["diagnosis"][0]["footprint"], "lit")

    def test_hole_whose_station_path_disagrees_with_the_tile_path_fails(self):
        config, out, cell, _ = self.built_dark_cell()
        station_value = builder.station_value

        def drifted(config, raster, grid, h3_cell):
            radiance, r = station_value(config, raster, grid, h3_cell)
            return radiance, np.nextafter(np.float32(r), np.float32(1))

        with mock.patch.object(builder, "station_value", drifted):
            report = builder.check_release(out, config, evaluate=False, audit=0, hole_cells=True)
        self.assertFalse(report["ok"])
        holes = report["checks"]["holes"]
        self.assertFalse(holes["passed"])
        self.assertEqual((holes["count"], holes["flagged"], holes["verifiedDark"]), (1, 1, 0))
        self.assertEqual(report["verifiedDarkCells"]["count"], 0)
        self.assertEqual(report["holeCells"], [f"{cell:x}"])
        [failed] = holes["failures"]
        self.assertEqual((failed["h3"], failed["reason"]), (f"{cell:x}", "paths differ"))

    def test_hole_whose_station_r_reaches_the_edge_fails_even_when_the_paths_agree(self):
        config, out, cell, _ = self.built_dark_cell()
        edge = config.edges32[0]

        def at_edge_station(config, raster, grid, h3_cell):
            return np.float32(1.0), edge

        def at_edge_tile(config, cells):
            n = len(cells)
            return np.full(n, 1.0, dtype=np.float32), np.full(n, edge, dtype=np.float32)

        with mock.patch.object(builder, "station_value", at_edge_station), \
                mock.patch.object(builder, "_evaluate_absent", at_edge_tile):
            report = builder.check_release(out, config, evaluate=False, audit=0)
        holes = report["checks"]["holes"]
        self.assertFalse(holes["passed"])
        self.assertEqual((holes["count"], holes["verifiedDark"]), (1, 0))
        self.assertEqual(holes["failures"][0]["reason"], "station r at or above the sparse edge")

    def test_hole_that_falls_back_to_the_centre_pixel_is_verified_by_both_paths(self):
        data = np.full((48, 48), 20.0, dtype=np.float32)
        left, top = 20.0, 10.3
        members = footprints(data.shape, left, top, PIXEL)
        owner = {pixel: c for c, pixels in members.items() for pixel in pixels}
        for cell in sorted(map(h3.str_to_int, cells_in(9.95, 10.15, 20.1, 20.3))):
            centre = centre_pixel(cell, left, top, PIXEL)
            if not members.get(cell) and 4 <= centre[0] < 44 and 4 <= centre[1] < 44 and len(members[owner[centre]]) >= 2:
                break
        else:
            self.fail("no cell without a pixel centre")
        data[centre] = 0.0
        path = write_raster(self.dir, data, left, top)
        config = make_config(path, parameters=DARK_SCATTER)
        _, out = self.build(config)
        self.assertNotIn(cell, keys_of(out))
        report = builder.check_release(out, config, audit=0)
        self.assertTrue(report["checks"]["holes"]["passed"], report["checks"]["holes"])
        dark = report["verifiedDarkCells"]
        self.assertIn(f"{cell:x}", dark["cells"])
        self.assertGreaterEqual(dark["noPixelCentre"], 1)
        row = next(r for r in dark["diagnosis"] if r["h3"] == f"{cell:x}")
        self.assertEqual((row["footprint"], row["pathsIdentical"]), ("no-pixel-centre", True))

    def test_without_the_raster_every_flagged_hole_fails(self):
        config, out, _, _ = self.built_dark_cell()
        bare = dataclasses.replace(config, raster=None, raster_sha256=None)
        report = builder.check_release(out, bare, evaluate=False, audit=0)
        self.assertFalse(report["checks"]["holes"]["passed"])
        self.assertEqual(report["verifiedDarkCells"]["count"], 0)

    def test_hole_scan_searches_a_contiguous_key_array(self):
        """A strided haystack makes numpy copy the whole key column on every searchsorted call: the global
        holes scan (millions of absent cells over 37.6M keys) then never finishes."""
        config, out, cell, _ = self.built_dark_cell()
        searchsorted = np.searchsorted
        strided = []

        def checked_searchsorted(a, v, *args, **kwargs):
            if isinstance(a, np.ndarray) and not a.flags.c_contiguous:
                strided.append(len(a))
            return searchsorted(a, v, *args, **kwargs)

        with mock.patch.object(builder.np, "searchsorted", checked_searchsorted):
            report = builder.check_release(out, config, evaluate=False, audit=0)
        self.assertEqual(report["verifiedDarkCells"]["cells"], [f"{cell:x}"])
        self.assertEqual(strided, [], "check_release searched a strided key array")

    def test_injected_hole_check_fails_holes_on_a_lit_footprint(self):
        path = write_raster(self.dir, town(), 10.0, 45.0)
        config = make_config(path)
        _, out = self.build(config)
        result = builder.injected_hole_check(config, out, self.dir / "injected.bin")
        self.assertFalse(result["holesPassed"])
        self.assertTrue(result["flagged"])
        self.assertFalse(result["verifiedDark"])
        self.assertEqual(result["reason"], "station r at or above the sparse edge")
        self.assertGreater(result["maxPixelInCell"], 0)
        self.assertFalse((self.dir / "injected.bin").exists())

    def test_release_checks_changed_only_by_the_independent_verification_ruling(self):
        source = "".join(inspect.getsource(getattr(builder, name)) for name in RELEASE_CHECK_FUNCTIONS)
        self.assertEqual(hashlib.sha256(source.encode()).hexdigest(), RELEASE_CHECKS_SHA256)
        self.assertEqual(builder.release_checks_sha256(), RELEASE_CHECKS_SHA256)


class ReleaseInputsTest(unittest.TestCase):
    """config_from_report, publish and the pilot record on pinned synthetic inputs.

    Every pin (report hash, evaluation path, preregistration guard and file, registry) is patched to a
    fixture in a temporary directory; no VNL raster on disk is read (owner decision 2026-12-10)."""

    V3 = "legacy-scatter-footprint-nearfield-v3"

    def setUp(self):
        self.assertIsNotNone(builder, "scripts/build_zone_release.py is not implemented")
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.dir = Path(scratch.name)
        self.evidence = self.dir / "evidence"
        (self.evidence / "releases").mkdir(parents=True)
        real = json.loads(CALIBRATION_REPORT.read_text())
        self.parameters = real["adoption"]["parameters"]
        self.raster = write_raster(self.dir, town(48), 10.0, 45.0)
        self.raster_sha = sha256_file(self.raster)
        self.gz = self.dir / "synthetic-vnl-2025.tif.gz"
        self.gz.write_bytes(b"synthetic 2025 composite")
        self.gz_sha = sha256_file(self.gz)
        self.receipt = self.raster.with_suffix(".json")
        self.receipt.write_text(json.dumps({"sourceSha256": self.gz_sha, "derivedSha256": self.raster_sha}))
        self.registry = {self.gz_sha: {"name": self.gz.name, "bytes": self.gz.stat().st_size, "year": 2025,
                                       "gz": str(self.gz), "tiled": str(self.raster)}}
        self.commit = "c" * 40
        # The archived report is a lineage pointer only: its path does not exist here, so opening it would fail.
        self.superseded = {"path": "docs/data/zones/archived-report-not-on-disk.json", "sha256": "a" * 64}
        self.report = {
            "preregistrationCommit": self.commit, "preregistrationVersion": 2,
            "inputHashes": {"vnlGzipSha256": self.gz_sha,
                            "vnlSource": {"name": self.gz.name, "bytes": self.gz.stat().st_size, "year": 2025}},
            "derivedRasterSha256": self.raster_sha,
            "adoption": {**real["adoption"], "recipe": self.V3}, "scaleDecision": real["scaleDecision"],
            "supersedes": {"preregistration": real["supersedes"]["preregistration"], "report": self.superseded},
        }
        self.prereg = {"version": 2, "inputs": {"vnlGzipSha256": self.gz_sha, "vnlDerivedSha256": self.raster_sha}}
        (self.evidence / "releases/legacy-unversioned.json").write_text(json.dumps({"coverage": {"latMin": -65.0, "latMax": 75.0}}))
        (self.evidence / "ground-snapshot.json").write_text("{}\n")
        shutil.copy(REFERENCE_ATMOSPHERE, self.evidence / "reference-atmosphere.json")
        self.evaluation_path = self.evidence / "fallback-nearfield-evaluation.json"

    def recipe_description(self, recipe_id=V3):
        direct, near = {"legacy-scatter-centre-v1": ("centre-pixel", "none"),
                        "legacy-scatter-footprint-v2": ("footprint-mean", "none"),
                        self.V3: ("footprint-mean", "own-block")}[recipe_id]
        return Recipe.from_parameters(self.parameters, 12, 5.55, direct, near=near).describe()

    def pinned(self, report=None, evaluation=None, prereg=None):
        """Write the fixture documents and patch every pin to them for the rest of the test."""
        report = self.report if report is None else report
        path = self.evidence / "calibration-report.json"
        path.write_text(json.dumps(report, indent=2) + "\n")
        report_sha = sha256_file(path)
        if evaluation is None:
            evaluation = {"inputs": {"calibrationReportSha256": report_sha},
                          "recipe": self.recipe_description(report["adoption"]["recipe"])}
        self.evaluation_path.write_text(json.dumps(evaluation) + "\n")
        prereg_path = self.evidence / "preregistration.json"
        prereg_path.write_text(json.dumps(self.prereg if prereg is None else prereg) + "\n")
        for patcher in (mock.patch.object(builder, "EVIDENCE", self.evidence),
                        mock.patch.object(builder, "RELEASE_ROOT", self.dir / "releases"),
                        mock.patch.object(builder, "BUNDLE_ROOT", self.dir / "bundles"),
                        mock.patch.object(zone_fallback_evaluation, "CALIBRATION_REPORT_SHA256", report_sha),
                        mock.patch.object(zone_fallback_evaluation, "OUTPUT", self.evaluation_path),
                        mock.patch.object(calibrate_zones, "require_committed_prereg", lambda *a, **k: self.commit),
                        mock.patch.object(calibrate_zones, "PREREG", prereg_path),
                        mock.patch.dict(zone_profiles.VNL_SOURCES, self.registry, clear=True)):
            patcher.start()
            self.addCleanup(patcher.stop)
        return report_sha

    # config_from_report ------------------------------------------------------------------------

    def test_config_from_report_selects_the_registry_raster_and_accepts_the_default_field(self):
        report_sha = self.pinned()
        config = builder.config_from_report(tile=6)
        self.assertEqual((config.raster, config.raster_sha256), (self.raster, self.raster_sha))
        self.assertEqual((config.chain, config.direct, config.near), ("legacy-ladder", "footprint-mean", "own-block"))
        self.assertEqual(config.recipe.describe()["id"], self.V3)
        default = make_config(self.raster)
        self.assertEqual((config.direct, config.near), (default.direct, default.near))
        provenance = config.provenance
        self.assertEqual(provenance["vnlGzipSha256"], self.gz_sha)
        self.assertEqual(provenance["calibrationReportSha256"], report_sha)
        self.assertEqual((provenance["vnlYear"], provenance["vnlName"], provenance["preregistrationVersion"]),
                         (2025, self.gz.name, 2))
        self.assertEqual(provenance["fallbackEvaluationSha256"], sha256_file(self.evaluation_path))

    def test_config_from_report_maps_each_recipe_id(self):
        for recipe_id, rules in (("legacy-scatter-footprint-v2", ("footprint-mean", "none")),
                                 ("legacy-scatter-centre-v1", ("centre-pixel", "none")), (self.V3, ("footprint-mean", "own-block"))):
            with self.subTest(recipe_id):
                self.pinned(report={**self.report, "adoption": {**self.report["adoption"], "recipe": recipe_id}})
                config = builder.config_from_report(tile=6)
                self.assertEqual((config.direct, config.near), rules)

    def test_config_from_report_refuses_another_report(self):
        self.pinned()
        with mock.patch.object(zone_fallback_evaluation, "CALIBRATION_REPORT_SHA256", "0" * 64):
            with self.assertRaisesRegex(builder.BuildError, "CALIBRATION_REPORT_SHA256"):
                builder.config_from_report(tile=6)

    def test_config_from_report_refuses_a_tiled_raster_or_receipt_that_differs(self):
        self.pinned(report={**self.report, "derivedRasterSha256": "d" * 64})
        with self.assertRaisesRegex(builder.BuildError, "derivedRasterSha256"):
            builder.config_from_report(tile=6)
        self.pinned()
        self.receipt.write_text(json.dumps({"sourceSha256": self.gz_sha, "derivedSha256": "d" * 64}))
        with self.assertRaisesRegex(builder.BuildError, "receipt"):
            builder.config_from_report(tile=6)

    def test_config_from_report_refuses_an_unregistered_or_altered_input(self):
        self.pinned(report={**self.report, "inputHashes": {**self.report["inputHashes"], "vnlGzipSha256": "e" * 64}},
                    prereg={**self.prereg, "inputs": {**self.prereg["inputs"], "vnlGzipSha256": "e" * 64}})
        with self.assertRaisesRegex(builder.BuildError, "registry"):
            builder.config_from_report(tile=6)
        self.pinned()
        self.gz.write_bytes(b"synthetic 2025 compositf")
        with self.assertRaisesRegex(builder.BuildError, "registry"):
            builder.config_from_report(tile=6)

    def test_config_from_report_refuses_an_unknown_recipe(self):
        report = {**self.report, "adoption": {**self.report["adoption"], "recipe": "legacy-scatter-unknown-v9"}}
        self.pinned(report=report, evaluation={"inputs": {}, "recipe": {}})
        with self.assertRaisesRegex(builder.BuildError, "legacy-scatter-unknown-v9"):
            builder.config_from_report(tile=6)

    def test_config_from_report_refuses_another_preregistration_version(self):
        self.pinned(report={**self.report, "preregistrationVersion": 1})
        with self.assertRaisesRegex(builder.BuildError, "version"):
            builder.config_from_report(tile=6)
        self.pinned(prereg={**self.prereg, "version": 1})
        with self.assertRaisesRegex(builder.BuildError, "version"):
            builder.config_from_report(tile=6)

    def test_config_from_report_refuses_an_evaluation_of_another_report_or_field(self):
        report_sha = self.pinned()
        self.evaluation_path.write_text(json.dumps({"inputs": {"calibrationReportSha256": "b" * 64},
                                                    "recipe": self.recipe_description()}))
        with self.assertRaisesRegex(builder.BuildError, "calibration report"):
            builder.config_from_report(tile=6)
        self.evaluation_path.write_text(json.dumps({"inputs": {"calibrationReportSha256": report_sha},
                                                    "recipe": self.recipe_description("legacy-scatter-footprint-v2")}))
        with self.assertRaisesRegex(builder.BuildError, "another field"):
            builder.config_from_report(tile=6)

    # publish -------------------------------------------------------------------------------------

    def built_run(self, provenance):
        config = dataclasses.replace(make_config(self.raster, tile=6), provenance=provenance)
        run = self.dir / "run"
        builder.build(config, run)
        builder.merge(config, run, run / "merged.bin")
        return config, run

    def test_publish_names_the_source_from_the_registry_and_points_to_the_superseded_report(self):
        report_sha = self.pinned()
        provenance = {"vnlGzipSha256": self.gz_sha, "calibrationReportSha256": report_sha, "preregistrationVersion": 2,
                      "preregistrationCommit": self.commit, "fallbackEvaluationSha256": sha256_file(self.evaluation_path),
                      "groundSnapshotSha256": "9" * 64}
        config, run = self.built_run(provenance)
        manifest = builder.publish(config, run, "zr-20261210-legacy-1", {"ok": True, "checks": {}}, "p" * 64)
        self.assertEqual(manifest["sources"]["vnl"], {"name": self.gz.name, "year": 2025,
                                                      "bytes": self.gz.stat().st_size, "sha256": self.gz_sha})
        self.assertEqual(manifest["sources"]["derivedRasterSha256"], self.raster_sha)
        calibration = manifest["calibration"]
        self.assertEqual(calibration["preregistrationVersion"], 2)
        self.assertEqual(calibration["supersededReport"], self.superseded)
        self.assertEqual(calibration["fallbackEvaluationSha256"], sha256_file(self.evaluation_path))
        self.assertTrue((self.dir / "releases/zr-20261210-legacy-1/zones.bin").exists())
        written = json.loads((self.evidence / "releases/zr-20261210-legacy-1.json").read_text())
        self.assertEqual(written["sources"]["vnl"]["sha256"], self.gz_sha)

    def test_publish_records_verified_dark_cells_under_checks_by_a_list_file(self):
        report_sha = self.pinned()
        provenance = {"vnlGzipSha256": self.gz_sha, "calibrationReportSha256": report_sha, "preregistrationVersion": 2}
        rows = [{"h3": f"{i:015x}", "stationR": 0.25, "footprint": "lit" if i % 3 == 0 else "zero"} for i in range(4)]
        report = {"ok": True, "checks": {"holes": {"passed": True, "count": 0, "verifiedDark": len(rows)}},
                  "verifiedDarkCells": {"count": len(rows), "rule": "rule", "zeroFootprint": 2, "litFootprint": 2,
                                        "noPixelCentre": 0, "cells": [r["h3"] for r in rows], "diagnosis": rows}}
        config, run = self.built_run(provenance)
        manifest = builder.publish(config, run, "zr-20261210-legacy-1", report, "p" * 64)
        dark = manifest["checks"]["verifiedDarkCells"]
        self.assertEqual((dark["count"], dark["litFootprint"], dark["zeroFootprint"], dark["noPixelCentre"]), (4, 2, 2, 0))
        self.assertNotIn("cells", dark)
        self.assertNotIn("diagnosis", dark)
        listing = self.evidence / "releases/verified-dark/zr-20261210-legacy-1.json"
        self.assertEqual(dark["listSha256"], sha256_file(listing))
        self.assertTrue(dark["listPath"].endswith("releases/verified-dark/zr-20261210-legacy-1.json"))
        written = json.loads(listing.read_text())
        self.assertEqual((written["releaseId"], written["count"], written["cells"]), ("zr-20261210-legacy-1", 4, report["verifiedDarkCells"]["cells"]))
        self.assertEqual(written["diagnosis"], rows)
        self.assertEqual(manifest["build"]["checkSourceSha256"], RELEASE_CHECKS_SHA256)
        self.assertEqual(json.loads((self.evidence / "releases/zr-20261210-legacy-1.json").read_text())["checks"]["verifiedDarkCells"], dark)
        self.assertEqual(report["verifiedDarkCells"]["cells"], [r["h3"] for r in rows], "publish must not mutate the check report")

    def test_publish_refuses_an_unregistered_source_before_moving_the_release(self):
        report_sha = self.pinned()
        provenance = {"vnlGzipSha256": "0" * 64, "calibrationReportSha256": report_sha, "preregistrationVersion": 2}
        config, run = self.built_run(provenance)
        with self.assertRaisesRegex(builder.BuildError, "registry"):
            builder.publish(config, run, "zr-20261210-legacy-1", {"ok": True, "checks": {}}, "p" * 64)
        self.assertTrue((run / "merged.bin").exists())
        self.assertFalse((self.dir / "releases").exists())

    # single-use release ids (D-14, CR-02) --------------------------------------------------------

    RELEASE = "zr-20261210-legacy-1"

    def tree(self):
        """Sorted (path, SHA-256) of every file under the temporary roots; directories are listed with None."""
        return sorted((str(p.relative_to(self.dir)), sha256_file(p) if p.is_file() else None)
                      for p in self.dir.rglob("*"))

    def existing_paths(self):
        return {"release directory": self.dir / "releases" / self.RELEASE,
                "bundle directory": self.dir / "bundles" / self.RELEASE,
                "manifest": self.evidence / "releases" / f"{self.RELEASE}.json",
                "verified-dark list": self.evidence / "releases" / "verified-dark" / f"{self.RELEASE}.json"}

    def make_existing(self, name, path):
        if name.endswith("directory"):
            path.mkdir(parents=True)
            (path / ("zones.bin" if name.startswith("release") else "release.json")).write_bytes(b"live release bytes")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('{"r2Etag": "live"}\n')

    def test_publish_refuses_an_existing_release_id_before_writing_anything(self):
        report_sha = self.pinned()
        provenance = {"vnlGzipSha256": self.gz_sha, "calibrationReportSha256": report_sha, "preregistrationVersion": 2}
        config, run = self.built_run(provenance)
        for name, path in self.existing_paths().items():
            with self.subTest(name):
                self.make_existing(name, path)
                before = self.tree()
                with self.assertRaises(builder.BuildError) as raised:
                    builder.publish(config, run, self.RELEASE, {"ok": True, "checks": {}}, "p" * 64)
                message = str(raised.exception)
                self.assertIn(str(path), message)
                self.assertIn("single-use", message)
                self.assertTrue((run / "merged.bin").exists())
                self.assertEqual(self.tree(), before)
                if path.is_dir():
                    shutil.rmtree(path)
                else:
                    path.unlink()

    def test_publish_refuses_the_reserved_rollback_id_before_the_pattern_is_consulted(self):
        report_sha = self.pinned()
        provenance = {"vnlGzipSha256": self.gz_sha, "calibrationReportSha256": report_sha, "preregistrationVersion": 2}
        config, run = self.built_run(provenance)
        before = self.tree()
        pattern = mock.Mock()
        pattern.match.side_effect = AssertionError("the id pattern was consulted before the reserved-id refusal")
        with mock.patch.object(builder, "RELEASE_ID", pattern):
            with self.assertRaisesRegex(builder.BuildError, "legacy-unversioned is reserved.*single-use"):
                builder.publish(config, run, "legacy-unversioned", {"ok": True, "checks": {}}, "p" * 64)
        pattern.match.assert_not_called()
        self.assertTrue((run / "merged.bin").exists())
        self.assertEqual(self.tree(), before)

    def test_build_and_resume_refuse_an_existing_id_before_configuration_or_tiles(self):
        self.pinned()
        self.make_existing("release directory", self.dir / "releases" / self.RELEASE)

        def never(*_args, **_kwargs):
            raise AssertionError("config_from_report or build ran for an existing release id")

        for mode in ("build", "resume"):
            with self.subTest(mode), mock.patch.object(builder, "config_from_report", never), \
                    mock.patch.object(builder, "build", never), mock.patch("sys.stderr") as stderr:
                before = self.tree()
                with self.assertRaises(SystemExit) as raised:
                    builder.main([mode, "--release-id", self.RELEASE])
                self.assertEqual(raised.exception.code, 3)
                written = "".join(call.args[0] for call in stderr.write.call_args_list)
                self.assertIn("single-use", written)
                self.assertEqual(self.tree(), before)

    # pilot record ----------------------------------------------------------------------------------

    def test_station_parity_method_names_the_v3_evaluation(self):
        method = builder.station_parity_method(zone_fallback_evaluation.OUTPUT)
        self.assertIn("fallback-nearfield-evaluation.json", method)
        self.assertNotIn("fallback-centre-evaluation", method)
        self.assertNotIn("fallback-footprint-evaluation", method)

    def test_pilot_identity_stores_recipe_and_vnl_year(self):
        report_sha = self.pinned()
        config = builder.config_from_report(tile=6)
        evaluation = json.loads(self.evaluation_path.read_text())
        evaluation["stationValues"] = {"sha256": "5" * 64}
        identity = builder.pilot_identity(config, self.evaluation_path, evaluation)
        self.assertEqual(identity["recipe"], self.V3)
        self.assertEqual(identity["vnlYear"], 2025)
        self.assertEqual(identity["vnlGzipSha256"], self.gz_sha)
        self.assertEqual(identity["rasterSha256"], self.raster_sha)
        self.assertEqual(identity["calibrationReportSha256"], report_sha)
        self.assertEqual(identity["algorithm"], builder.ALGORITHM_VERSION)
        self.assertEqual(identity["fallbackEvaluation"]["stationValuesSha256"], "5" * 64)

    def test_previous_pilot_record_cites_the_replaced_pilot_and_revisits_its_holes_on_the_new_field(self):
        config, run = self.built_run({})
        records = open_records(run / "merged.bin")
        cell = h3.str_to_int(h3.latlng_to_cell(44.8, 10.2, 8))
        previous = {"status": "pilot-failed", "fingerprint": "ab" * 32, "algorithm": "astr-release-builder-2", "recipe": None,
                    "rasterSha256": "f" * 64, "vnlGzipSha256": "e" * 64, "checks": {"holes": {"count": 1}},
                    "histogram": {"2": 5}, "parity": {"outputs": {"serial": {"count": 10}}},
                    "resources": {"global": {"estimatedRecords": 1000}},
                    "holesDiagnosis": {"cells": [{"h3": f"{cell:x}", "r": 0.5, "scatter": 0.1}]}}
        record = builder.previous_pilot_record(config, previous, "7" * 64, "9" * 40, {"serial": {"count": len(records)}},
                                               records, [])
        self.assertEqual((record["sha256"], record["commit"], record["status"], record["fingerprint"], record["algorithm"]),
                         ("7" * 64, "9" * 40, "pilot-failed", "ab" * 32, "astr-release-builder-2"))
        self.assertEqual(record["field"], "legacy-scatter-footprint-v2")
        self.assertNotIn("f" * 64, json.dumps(record))
        self.assertNotIn("e" * 64, json.dumps(record))
        revisited = record["revisitedHoles"]["cells"]
        self.assertEqual([c["h3"] for c in revisited], [f"{cell:x}"])
        self.assertIsNotNone(revisited[0]["nearField"])
        self.assertEqual(revisited[0]["previousR"], 0.5)
        self.assertFalse(revisited[0]["verifiedDark"])
        dark = builder.previous_pilot_record(config, previous, "7" * 64, None, {"serial": {"count": len(records)}},
                                             records, [], verified_dark=[f"{cell:x}"])
        self.assertTrue(dark["revisitedHoles"]["cells"][0]["verifiedDark"])
        self.assertEqual(dark["revisitedHoles"]["verifiedDark"], 1)
        centre =builder.previous_pilot_record(config, {**previous, "algorithm": "astr-release-builder-1", "holesDiagnosis": {}},
                                               "7" * 64, None, {"serial": {"count": 1}}, records, [])
        self.assertEqual(centre["field"], "legacy-scatter-centre-v1")
        named = builder.previous_pilot_record(config, {**previous, "recipe": self.V3, "holesDiagnosis": {}},
                                              "7" * 64, None, {"serial": {"count": 1}}, records, [])
        self.assertEqual(named["field"], self.V3)


if __name__ == "__main__":
    unittest.main(verbosity=2)
