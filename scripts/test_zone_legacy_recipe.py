"""Tests for the pinned legacy-ladder field (scripts/zone_legacy_recipe.py)."""

from collections import defaultdict
import dataclasses
import json
import math
from pathlib import Path
import tempfile
import unittest

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin
from scipy.ndimage import correlate
from scipy.signal import fftconvolve

import astr_zone
import zone_legacy_recipe as recipe_module
from zone_legacy_recipe import (
    Grid, NodataError, Recipe, coarse_means, ratio32, ratio64, read_coarse, station_field, threshold_radiance,
)

from zone_profiles import EARTH_RADIUS_KM

PRODUCTION = Recipe.from_parameters({"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80})
# The v1 (centre-pixel) recipe, kept so fallback-centre-evaluation.json stays reproducible.
CENTRE = dataclasses.replace(PRODUCTION, direct="centre-pixel") if hasattr(PRODUCTION, "direct") else PRODUCTION
DOCS = Path(__file__).resolve().parents[1] / "docs/data/zones"
V1_EVALUATION = DOCS / "fallback-centre-evaluation.json"
V2_EVALUATION = DOCS / "fallback-footprint-evaluation.json"
PREREGISTRATION = DOCS / "preregistration.json"
# The release field of preregistration version 2 (owner decision 2026-12-09 #2, D-06): v2 plus the
# near-field term N over the centre's own coarse block. None until the recipe has a near-field rule.
NEAR = (dataclasses.replace(PRODUCTION, near="own-block")
        if "near" in getattr(Recipe, "__dataclass_fields__", {}) else None)
FINE = 1 / 240


def reference_kernel(distance, parameters):
    """K(d) of the preregistered rule written out (no 0.5 km exclusion, no truncation)."""
    return parameters.fraction * math.exp(-distance / parameters.L_km) / (1.0 + (distance / parameters.d0_km)**parameters.beta)


def reference_distance(lat, lon, target_lat, target_lon):
    """Authalic-sphere great-circle (haversine) distance, written independently of zone_profiles."""
    phi, centre = math.radians(target_lat), math.radians(lat)
    a = math.sin((phi - centre) / 2)**2 + math.cos(centre) * math.cos(phi) * math.sin(math.radians(target_lon - lon) / 2)**2
    return 2 * EARTH_RADIUS_KM * math.asin(math.sqrt(min(1.0, max(0.0, a))))


def reference_near(data, left, top, pixel, stride, lat, lon, parameters, distance=reference_distance):
    """Brute-force N from the rule: the clamped s x s block of the centre's native pixel, K at each pixel
    centre's distance times max(v, 0), summed in ascending (row, column) order, divided by s^2."""
    row, col = math.floor((lat - top) / -pixel), math.floor((lon - left) / pixel)
    cy = min(row // stride, data.shape[0] // stride - 1)
    cx = min(col // stride, data.shape[1] // stride - 1)
    total = 0.0
    for r in range(cy * stride, cy * stride + stride):
        for c in range(cx * stride, cx * stride + stride):
            d = distance(lat, lon, top + (r + 0.5) * -pixel, left + (c + 0.5) * pixel)
            total += reference_kernel(d, parameters) * max(float(data[r, c]), 0.0)
    return total / float(stride * stride), (cy, cx)


def cells_with_centre_pixel(left, top, pixel, shape, select):
    """H3 res-8 cells whose centre lies in the raster and whose centre pixel satisfies select(row, col)."""
    bottom, right = top - shape[0] * pixel, left + shape[1] * pixel
    poly = h3.LatLngPoly([(top, left), (top, right), (bottom, right), (bottom, left)])
    found = []
    for cell in sorted(h3.polygon_to_cells(poly, 8)):
        lat, lon = h3.cell_to_latlng(cell)
        row, col = math.floor((lat - top) / -pixel), math.floor((lon - left) / pixel)
        if 0 <= row < shape[0] and 0 <= col < shape[1] and select(row, col):
            found.append((h3.str_to_int(cell), lat, lon, row, col))
    return found


def members_of(shape, left, top, pixel, cell):
    """(row, col) of every pixel whose centre lies in the cell."""
    return [(row, col) for row in range(shape[0]) for col in range(shape[1])
            if h3.str_to_int(h3.latlng_to_cell(top + (row + 0.5) * -pixel, left + (col + 0.5) * pixel, 8)) == cell]


def footprint_reference(data, left, top, pixel, cell):
    """Brute force over every pixel: area-weighted mean of max(v, 0) over pixel centres in the cell."""
    total = weight = 0.0
    found = 0
    for row in range(data.shape[0]):
        lat = top + (row + 0.5) * -pixel
        w = math.sin(math.radians(top + row * -pixel)) - math.sin(math.radians(top + (row + 1) * -pixel))
        for col in range(data.shape[1]):
            if h3.str_to_int(h3.latlng_to_cell(lat, left + (col + 0.5) * pixel, 8)) == cell:
                total += max(float(data[row, col]), 0.0) * w
                weight += w
                found += 1
    return np.float32(total / weight) if found else None, found


def write_raster(directory, data, left, top, pixel, nodata=None):
    path = Path(directory) / "vnl.tif"
    with rasterio.open(path, "w", driver="GTiff", width=data.shape[1], height=data.shape[0], count=1,
                       dtype="float32", transform=from_origin(left, top, pixel, pixel), crs="EPSG:4326",
                       nodata=nodata) as raster:
        raster.write(data.astype(np.float32), 1)
    return path


class LegacyRecipeTest(unittest.TestCase):
    def test_kernel_matches_production_formula(self):
        kernel = PRODUCTION.kernel32()
        self.assertEqual(kernel.shape, (31, 31))
        self.assertEqual(kernel[15, 15], 0)
        self.assertAlmostEqual(float(kernel[15, 16]), 0.06 * np.exp(-5.55 / 20) / (1 + (5.55 / 10)**2.5), places=7)

    def test_ratio_matches_reference_and_threshold_is_minimal(self):
        rng = np.random.default_rng(3)
        for value in rng.uniform(0, 200, 500).astype(np.float32):
            self.assertEqual(float(ratio64(value)), astr_zone.legacy_ratio_from_radiance(float(value)))
        threshold = np.float32(threshold_radiance(0.32))
        self.assertGreaterEqual(ratio32(threshold), np.float32(0.32))
        self.assertLess(ratio32(np.nextafter(threshold, np.float32(0))), np.float32(0.32))

    def test_coarse_means_do_not_depend_on_window(self):
        data = np.random.default_rng(1).lognormal(0, 3, (48, 72)).astype(np.float32)
        whole = coarse_means(data, 12)
        np.testing.assert_array_equal(coarse_means(data[12:36, 24:60], 12), whole[1:3, 2:5])

    def test_station_path_equals_full_grid_direct_and_fft_closely(self):
        rng = np.random.default_rng(14)
        n = 40
        data = rng.lognormal(-1, 2, (n * 12 + 1, n * 12 + 1)).astype(np.float32)
        with tempfile.TemporaryDirectory() as directory:
            path = write_raster(directory, data, -2, 2, 1 / 120)
            with rasterio.open(path) as raster:
                grid = Grid.from_raster(raster)
                self.assertFalse(grid.periodic)
                coarse = coarse_means(data[:n * 12, :n * 12], 12)
                direct = correlate(coarse, PRODUCTION.kernel64(), mode="constant", cval=0.0)
                fft = fftconvolve(coarse, PRODUCTION.kernel64(), mode="same")
                for lat, lon in ((0.01, 0.02), (-1.99, 1.99), (1.99, -1.99), (-1.999, 1.999)):
                    row, col, radiance, r = station_field(raster, grid, CENTRE, lat, lon)
                    cy, cx = grid.coarse_of(row, col)
                    expected = np.float32(max(data[row, col], 0)) + np.float32(direct[cy, cx])
                    self.assertEqual(radiance, expected)
                    self.assertEqual(r, ratio32(expected))
                    self.assertAlmostEqual(float(direct[cy, cx]), float(fft[cy, cx]), delta=1e-9 + 1e-6 * abs(fft[cy, cx]))

    def test_station_path_uses_the_area_weighted_footprint_mean(self):
        rng = np.random.default_rng(141)
        n = 6
        pixel = 1 / 240
        data = rng.lognormal(-1, 2, (n * 12, n * 12)).astype(np.float32)
        left, top = 30.0, 50.0
        with tempfile.TemporaryDirectory() as directory:
            path = write_raster(directory, data, left, top, pixel)
            with rasterio.open(path) as raster:
                grid = Grid.from_raster(raster)
                scatter = correlate(coarse_means(data, 12), PRODUCTION.kernel64(), mode="constant", cval=0.0)
                differs = 0
                for lat, lon in ((49.9, 30.05), (49.85, 30.17), (49.78, 30.2), (49.95, 30.26)):
                    cell = h3.str_to_int(h3.latlng_to_cell(lat, lon, 8))
                    clat, clon = h3.cell_to_latlng(h3.int_to_str(cell))
                    row, col, radiance, r = station_field(raster, grid, PRODUCTION, clat, clon)
                    direct, found = footprint_reference(data, left, top, pixel, cell)
                    self.assertGreater(found, 1)
                    differs += direct != np.float32(data[row, col])
                    expected = direct + np.float32(max(scatter[grid.coarse_of(row, col)], 0.0))
                    self.assertEqual(radiance, expected)
                    self.assertEqual(r, ratio32(expected))
                self.assertGreater(differs, 0)

    def test_recipe_describes_its_direct_rule_and_keeps_v1_exactly(self):
        description = PRODUCTION.describe()
        self.assertEqual(description["id"], "legacy-scatter-footprint-v2")
        self.assertIn("area-weighted mean", description["direct"])
        self.assertIn("no pixel centre", description["direct"])
        self.assertTrue(hasattr(PRODUCTION, "direct"), "Recipe has no direct-term rule")
        self.assertEqual(CENTRE.describe(), json.loads(V1_EVALUATION.read_text())["recipe"])

    def test_longitude_wraps_on_a_global_grid_only(self):
        small = Recipe(0.06, 20, 10, 2.5, 20, stride=2, pixelKm=5.55)
        for width, periodic in ((721, True), (701, False)):
            data = np.zeros((40, width), dtype=np.float32)
            data[20:22, 718:720] = 50.0 if periodic else 0.0
            data[20:22, 698:700] = 0.0 if periodic else 50.0
            with tempfile.TemporaryDirectory() as directory:
                path = write_raster(directory, data, -180.0, 10.0, 0.5)
                with rasterio.open(path) as raster:
                    grid = Grid.from_raster(raster, 2)
                    self.assertIs(grid.periodic, periodic)
                    window = read_coarse(raster, grid, 9, 12, -2, 2)
                    if periodic:
                        self.assertGreater(window[1:3, 1].sum(), 0)
                        _, _, radiance, _ = station_field(raster, grid, small, -0.6, -179.7)
                        self.assertGreater(float(radiance), 0)
                    else:
                        self.assertEqual(window[:, :2].sum(), 0)

    def test_nodata_and_non_finite_fail_closed(self):
        data = np.ones((48, 48), dtype=np.float32)
        data[5, 5] = -9999
        with tempfile.TemporaryDirectory() as directory:
            path = write_raster(directory, data, 0, 1, 1 / 48, nodata=-9999)
            with rasterio.open(path) as raster:
                with self.assertRaises(NodataError):
                    read_coarse(raster, Grid.from_raster(raster), 0, 4, 0, 4)
        data[5, 5] = np.nan
        with tempfile.TemporaryDirectory() as directory:
            path = write_raster(directory, data, 0, 1, 1 / 48)
            with rasterio.open(path) as raster:
                with self.assertRaises(NodataError):
                    read_coarse(raster, Grid.from_raster(raster), 0, 4, 0, 4)

    def test_recipe_module_does_not_open_sqlite(self):
        self.assertNotIn("sqlite3", Path(recipe_module.__file__).read_text())


class NearFieldDescriptionTest(unittest.TestCase):
    """Recipe identity: v1 and v2 unchanged, v3 equal to the committed preregistration (T-14-53)."""

    def test_v3_description_matches_the_committed_preregistration(self):
        prereg = json.loads(PREREGISTRATION.read_text())["fallbackRecipe"]
        self.assertEqual(getattr(recipe_module, "NEAR_FIELD_RULE", None), prereg["nearField"]["rule"])
        self.assertEqual(getattr(recipe_module, "NEAR_RULES", None), ("none", "own-block"))
        recipe = Recipe.from_parameters(prereg["parameters"], direct="footprint-mean", near="own-block")
        description = recipe.describe()
        self.assertEqual(description["id"], prereg["id"])
        self.assertEqual(description["id"], "legacy-scatter-footprint-nearfield-v3")
        self.assertEqual(description["nearField"], prereg["nearField"]["rule"])
        self.assertEqual(description["combine"], "float32(footprint mean) + float32(max(S + N, 0)), S and N at the coarse "
                                                 "cell of the native pixel holding the H3 centre")
        v2 = json.loads(V2_EVALUATION.read_text())["recipe"]
        self.assertEqual({k: v for k, v in description.items() if k not in ("id", "combine", "nearField")},
                         {k: v for k, v in v2.items() if k not in ("id", "combine")})

    def test_v1_and_v2_descriptions_are_byte_identical_with_near_none(self):
        self.assertEqual(PRODUCTION.near, "none")
        self.assertEqual(json.dumps(CENTRE.describe(), indent=2), json.dumps(json.loads(V1_EVALUATION.read_text())["recipe"], indent=2))
        self.assertEqual(json.dumps(PRODUCTION.describe(), indent=2), json.dumps(json.loads(V2_EVALUATION.read_text())["recipe"], indent=2))
        self.assertNotIn("nearField", PRODUCTION.describe())

    def test_own_block_requires_the_footprint_mean_and_unknown_rules_fail(self):
        with self.assertRaises(ValueError):
            dataclasses.replace(PRODUCTION, direct="centre-pixel", near="own-block")
        with self.assertRaises(ValueError):
            dataclasses.replace(PRODUCTION, near="whole-window")


class NearFieldTest(unittest.TestCase):
    """The near-field term of preregistration version 2 (fallbackRecipe.nearField), station path.

    All rasters are synthetic (owner decision 2026-12-10: no test reads the 2024 VNL raster)."""

    def setUp(self):
        self.assertIsNotNone(NEAR, "Recipe has no near-field rule")
        self.near = getattr(recipe_module, "station_near_field", None)
        self.assertIsNotNone(self.near, "zone_legacy_recipe has no station_near_field")
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.dir = scratch.name

    def open(self, data, left, top, pixel=FINE, name="vnl"):
        directory = Path(self.dir) / name
        directory.mkdir()
        raster = rasterio.open(write_raster(directory, data, left, top, pixel))
        self.addCleanup(raster.close)
        return raster

    def test_kernel_at_is_the_production_formula_at_true_distance(self):
        for distance in (0.0, 0.1, 0.5, 2.7, 5.55, 81.0):
            self.assertEqual(float(NEAR.kernel_at(np.asarray([distance]))[0]), reference_kernel(distance, NEAR))
        self.assertEqual(float(NEAR.kernel_at(np.asarray([0.0]))[0]), NEAR.fraction)

    def test_own_block_light_matches_the_brute_force_rule_and_combines_with_scatter(self):
        rng = np.random.default_rng(2401)
        left, top = 30.0, 50.0
        data = np.zeros((72, 72), dtype=np.float32)
        anchor = h3.cell_to_latlng(h3.latlng_to_cell(49.87, 30.16, 8))
        row, col = math.floor((anchor[0] - top) / -FINE), math.floor((anchor[1] - left) / FINE)
        cy, cx = row // 12, col // 12
        data[cy * 12:cy * 12 + 12, cx * 12:cx * 12 + 12] = rng.lognormal(0, 2, (12, 12))
        raster = self.open(data, left, top)
        grid = Grid.from_raster(raster)
        scatter = correlate(coarse_means(data, 12), PRODUCTION.kernel64(), mode="constant", cval=0.0)
        centres = cells_with_centre_pixel(left, top, FINE, data.shape, lambda r, c: (r // 12, c // 12) == (cy, cx))
        self.assertGreater(len(centres), 10)
        for cell, lat, lon, _, _ in centres:
            expected, block = reference_near(data, left, top, FINE, 12, lat, lon, NEAR)
            self.assertEqual(block, (cy, cx))
            n = self.near(raster, grid, NEAR, lat, lon)
            self.assertGreater(expected, 0)
            self.assertLessEqual(abs(n - expected), 1e-12 * expected, h3.int_to_str(cell))
            _, _, radiance, r = station_field(raster, grid, NEAR, lat, lon)
            direct, _ = footprint_reference(data, left, top, FINE, cell)
            if direct is None:
                direct = np.float32(max(float(data[grid.pixel_of(lat, lon)]), 0.0))
            want = direct + np.float32(max(scatter[cy, cx] + n, 0.0))
            self.assertEqual(radiance, want, h3.int_to_str(cell))
            self.assertEqual(r, ratio32(want))

    def test_no_own_block_light_gives_exactly_the_v2_field(self):
        rng = np.random.default_rng(2402)
        left, top = 30.0, 50.0
        data = rng.lognormal(0, 2, (72, 72)).astype(np.float32)
        cy, cx = 2, 3
        data[cy * 12:cy * 12 + 12, cx * 12:cx * 12 + 12] = 0.0
        raster = self.open(data, left, top)
        grid = Grid.from_raster(raster)
        centres = cells_with_centre_pixel(left, top, FINE, data.shape, lambda r, c: (r // 12, c // 12) == (cy, cx))
        self.assertGreater(len(centres), 10)
        for _, lat, lon, _, _ in centres:
            self.assertEqual(self.near(raster, grid, NEAR, lat, lon), 0.0)
            v3, v2 = station_field(raster, grid, NEAR, lat, lon), station_field(raster, grid, PRODUCTION, lat, lon)
            self.assertEqual(v3[:2], v2[:2])
            self.assertEqual(v3[2].tobytes(), v2[2].tobytes())
            self.assertEqual(v3[3].tobytes(), v2[3].tobytes())

    def test_dark_footprint_inside_a_lit_block_gets_the_blocks_skyglow(self):
        left, top = 30.0, 50.0
        data = np.zeros((72, 72), dtype=np.float32)
        cell, lat, lon, row, col = next(c for c in cells_with_centre_pixel(left, top, FINE, data.shape,
                                                                           lambda r, c: 2 <= r % 12 <= 9 and 2 <= c % 12 <= 9))
        cy, cx = row // 12, col // 12
        data[cy * 12:cy * 12 + 12, cx * 12:cx * 12 + 12] = 5.0
        footprint = members_of(data.shape, left, top, FINE, cell)
        self.assertIn((row, col), footprint)
        for member in footprint:
            data[member] = 0.0
        raster = self.open(data, left, top)
        grid = Grid.from_raster(raster)
        _, _, v2_radiance, v2_r = station_field(raster, grid, PRODUCTION, lat, lon)
        _, _, v3_radiance, v3_r = station_field(raster, grid, NEAR, lat, lon)
        n = self.near(raster, grid, NEAR, lat, lon)
        self.assertEqual(v2_radiance, np.float32(0))
        self.assertGreater(n, 0.0)
        self.assertEqual(v3_radiance, np.float32(n))
        self.assertGreater(v3_r, v2_r)

    def test_uniform_raster_gives_value_times_mean_kernel_and_n_never_exceeds_fraction_times_c(self):
        left, top = 30.0, 50.0
        value = 3.0
        raster = self.open(np.full((72, 72), value, dtype=np.float32), left, top, name="uniform")
        grid = Grid.from_raster(raster)
        for _, lat, lon, row, col in cells_with_centre_pixel(left, top, FINE, (72, 72), lambda r, c: True)[::7]:
            cy, cx = row // 12, col // 12
            kernel = [reference_kernel(reference_distance(lat, lon, top + (r + 0.5) * -FINE, left + (c + 0.5) * FINE), NEAR)
                      for r in range(cy * 12, cy * 12 + 12) for c in range(cx * 12, cx * 12 + 12)]
            expected = value * sum(kernel) / 144.0
            self.assertLessEqual(abs(self.near(raster, grid, NEAR, lat, lon) - expected), 1e-12 * expected)
        rng = np.random.default_rng(2403)
        for trial in range(3):
            data = rng.lognormal(-1, 3, (72, 72)).astype(np.float32)
            data[rng.random((72, 72)) < 0.3] = -1.0
            raster = self.open(data, left, top, name=f"random{trial}")
            grid = Grid.from_raster(raster)
            coarse = coarse_means(data, 12)
            for _, lat, lon, row, col in cells_with_centre_pixel(left, top, FINE, data.shape, lambda r, c: True)[trial::5]:
                self.assertLessEqual(self.near(raster, grid, NEAR, lat, lon), NEAR.fraction * coarse[row // 12, col // 12])

    def test_leftover_row_and_column_use_the_clamped_block_only(self):
        rng = np.random.default_rng(2404)
        left, top = 30.0, 50.0
        data = rng.lognormal(0, 2, (77, 79)).astype(np.float32)
        raster = self.open(data, left, top, name="a")
        grid = Grid.from_raster(raster)
        changed = data.copy()
        changed[72:, :] = changed[72:, :] * 10 + 1
        changed[:, 72:] = changed[:, 72:] * 10 + 1
        other = self.open(changed, left, top, name="b")
        leftover = cells_with_centre_pixel(left, top, FINE, data.shape, lambda r, c: r >= 72 or c >= 72)
        self.assertTrue(any(r >= 72 for *_, r, _ in leftover) and any(c >= 72 for *_, c in leftover))
        for _, lat, lon, row, col in leftover:
            expected, block = reference_near(data, left, top, FINE, 12, lat, lon, NEAR)
            self.assertEqual(block, (min(row // 12, 5), min(col // 12, 5)))
            n = self.near(raster, grid, NEAR, lat, lon)
            self.assertLessEqual(abs(n - expected), 1e-12 * expected)
            self.assertEqual(n, self.near(other, grid, NEAR, lat, lon))

    def test_block_never_wraps_longitude_on_a_periodic_grid(self):
        small = Recipe(0.06, 20, 10, 2.5, 20, stride=2, pixelKm=5.55, near="own-block")
        east = h3.cell_to_latlng(h3.latlng_to_cell(-0.6, 179.8, 8))
        west = h3.cell_to_latlng(h3.latlng_to_cell(-0.6, -179.8, 8))
        values = {}
        for name, columns in (("across", slice(0, 2)), ("own", slice(718, 720))):
            data = np.zeros((40, 721), dtype=np.float32)
            data[20:22, columns] = 50.0
            raster = self.open(data, -180.0, 10.0, pixel=0.5, name=name)
            grid = Grid.from_raster(raster, 2)
            self.assertTrue(grid.periodic)
            self.assertEqual(grid.pixel_of(*east), (21, 719))
            self.assertEqual(grid.pixel_of(*west), (21, 0))
            values[name] = (self.near(raster, grid, small, *east), self.near(raster, grid, small, *west))
        self.assertEqual(values["across"][0], 0.0)
        self.assertGreater(values["across"][1], 0.0)
        self.assertGreater(values["own"][0], 0.0)
        self.assertEqual(values["own"][1], 0.0)

    def test_high_latitude_distances_are_true_geodesic_distances(self):
        rng = np.random.default_rng(2405)
        left, top = 25.0, 70.2
        data = rng.lognormal(0, 2, (72, 72)).astype(np.float32)
        raster = self.open(data, left, top)
        grid = Grid.from_raster(raster)

        def planar(lat, lon, target_lat, target_lon):
            return math.hypot((target_lat - lat) * math.pi * EARTH_RADIUS_KM / 180, (target_lon - lon) * math.pi * EARTH_RADIUS_KM / 180)

        centres = cells_with_centre_pixel(left, top, FINE, data.shape, lambda r, c: True)[::9]
        self.assertTrue(centres)
        for _, lat, lon, _, _ in centres:
            self.assertGreater(lat, 69.8)
            expected, _ = reference_near(data, left, top, FINE, 12, lat, lon, NEAR)
            n = self.near(raster, grid, NEAR, lat, lon)
            self.assertLessEqual(abs(n - expected), 1e-12 * expected)
            uncorrected, _ = reference_near(data, left, top, FINE, 12, lat, lon, NEAR, distance=planar)
            self.assertGreater(abs(n - uncorrected), 0.01 * n, "longitude spacing must shrink with cos(latitude)")


if __name__ == "__main__":
    unittest.main(verbosity=2)
