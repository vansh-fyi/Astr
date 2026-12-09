"""Tests for the pinned legacy-ladder field (scripts/zone_legacy_recipe.py)."""

from pathlib import Path
import tempfile
import unittest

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

PRODUCTION = Recipe.from_parameters({"fraction": 0.06, "L_km": 20, "d0_km": 10, "beta": 2.5, "rmaxKm": 80})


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
                    row, col, radiance, r = station_field(raster, grid, PRODUCTION, lat, lon)
                    cy, cx = grid.coarse_of(row, col)
                    expected = np.float32(max(data[row, col], 0)) + np.float32(direct[cy, cx])
                    self.assertEqual(radiance, expected)
                    self.assertEqual(r, ratio32(expected))
                    self.assertAlmostEqual(float(direct[cy, cx]), float(fft[cy, cx]), delta=1e-9 + 1e-6 * abs(fft[cy, cx]))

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
