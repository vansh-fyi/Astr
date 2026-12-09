"""Exercise reference-location evidence on a small local fixture."""

import tempfile
import unittest
from pathlib import Path

import numpy as np
import rasterio
from rasterio.transform import from_origin

from zone_reference_locations import (
    alternatives,
    build_locations,
    cell,
    investigation,
    raster_window,
    stored,
)
from zone_release_format import RECORDS, open_records, write_release


class ReferenceLocationsTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        self.raster_path = root / "radiance.tif"
        self.release_path = root / "legacy.bin"
        with rasterio.open(
            self.raster_path, "w", driver="GTiff", width=20, height=20,
            count=1, dtype="float32", transform=from_origin(-10, 10, 1, 1),
            crs="EPSG:4326",
        ) as raster:
            raster.write(np.arange(400, dtype=np.float32).reshape(20, 20), 1)
        records = np.zeros(1, dtype=RECORDS[1])
        records["h3"] = int(cell(0, 0), 16)
        records["zone"] = 4
        records["radiance"] = 2
        records["sqm"] = 21
        write_release(self.release_path, records, 1)
        self.records = open_records(self.release_path)

    def test_window_and_absent_record(self):
        with rasterio.open(self.raster_path) as raster:
            self.assertEqual(raster_window(raster, 0, 0), {
                "min": 147, "median": 210, "max": 273, "centre": 210, "validPixels": 49,
            })
        self.assertEqual(stored(self.records, cell(0, 0))["zone"], 4)
        self.assertEqual(stored(self.records, cell(1, 1)), {"h3": cell(1, 1), "status": "absent"})

    def test_coordinate_transforms_and_investigation_order(self):
        expected = {"swapped": cell(2, 1), "latitudeSignFlip": cell(-1, 2), "longitudeSignFlip": cell(1, -2)}
        self.assertEqual({key: row["h3"] for key, row in alternatives(1, 2, self.records).items()}, expected)
        self.assertIsNone(alternatives(1, 120, self.records)["swapped"]["h3"])
        with rasterio.open(self.raster_path) as raster:
            rows = build_locations(self.records, raster)
        self.assertEqual(len(rows), 25)
        self.assertTrue(all(len(row["ring1"]) == 6 for row in rows))
        self.assertTrue(all(item["status"] == "absent" for row in rows for item in row["ring1"]))
        for entry in investigation(rows, self.records):
            self.assertEqual([step["step"] for step in entry["steps"]], [1, 2, 3])
            self.assertIsNone(entry["conclusion"]["viirsArtifact"])


if __name__ == "__main__":
    unittest.main()
