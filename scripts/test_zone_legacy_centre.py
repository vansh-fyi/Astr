"""Check the centre diagnostic against the full coarse-grid convolution."""

from pathlib import Path
import tempfile
import unittest

import h3
import numpy as np
import rasterio
from rasterio.transform import from_origin
from scipy.signal import fftconvolve

from zone_legacy_centre import STRIDE, legacy_kernel, sample_centre


class LegacyCentreTest(unittest.TestCase):
    def test_native_centre_and_clipped_halo_match_full_legacy_grid(self):
        kernel = legacy_kernel({"rmaxKm": 80, "L_km": 20, "d0_km": 10, "fraction": 0.06, "beta": 2.5})
        rng = np.random.default_rng(14)
        n = 40
        width = n * STRIDE
        data = rng.uniform(0, 10, (width + 1, width + 1)).astype(np.float32)
        transform = from_origin(-2, 2, 1 / 120, 1 / 120)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "vnl.tif"
            with rasterio.open(path, "w", driver="GTiff", width=width + 1, height=width + 1,
                               count=1, dtype=data.dtype, transform=transform, crs="EPSG:4326") as raster:
                raster.write(data, 1)
            source = data[:width, :width].reshape(n, STRIDE, n, STRIDE).mean(axis=(1, 3))
            convolved = fftconvolve(source, kernel, mode="same")
            with rasterio.open(path) as raster:
                for lat, lon in ((0, 0), (-1.95, 1.97), (1.95, -1.97)):
                    cell = h3.latlng_to_cell(lat, lon, 8)
                    lat, lon = h3.cell_to_latlng(cell)
                    row, col = raster.index(lon, lat)
                    expected = float(data[row, col] + convolved[min(row // STRIDE, n - 1), min(col // STRIDE, n - 1)])
                    self.assertAlmostEqual(sample_centre(raster, cell, kernel), expected, delta=2e-6)


if __name__ == "__main__":
    unittest.main()
