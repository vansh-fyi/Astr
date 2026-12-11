#!/usr/bin/env python3
"""Verify the ASTR release format.

Run the format tests: scripts/.venv/bin/python scripts/test_zone_release.py
Check a built release: scripts/.venv/bin/python scripts/test_zone_release.py --release PATH
  (optional: --no-field, --audit N, --model-version V, --lat-min X, --lat-max Y; exit 0 only when
  every check in build_zone_release.check_release passes)
"""

import argparse
import json
from pathlib import Path
import struct
import sys
from tempfile import TemporaryDirectory
import unittest
import zlib

import numpy as np

import zone_release_format as fmt


def release_main(argv):
    """Run build_zone_release.check_release on a built file and print the check report."""
    parser = argparse.ArgumentParser(description="Check a built ASTR v2 release")
    parser.add_argument("--release", type=Path, required=True)
    parser.add_argument("--model-version")
    parser.add_argument("--lat-min", type=float)
    parser.add_argument("--lat-max", type=float)
    parser.add_argument("--audit", type=int, default=200)
    parser.add_argument("--no-field", action="store_true", help="structural and data-only checks (no raster)")
    args = parser.parse_args(argv)
    import build_zone_release as builder

    config = builder.config_for_release(args.release, model_version=args.model_version, lat_min=args.lat_min,
                                        lat_max=args.lat_max, need_raster=not args.no_field)
    report = builder.check_release(args.release, config, evaluate=not args.no_field,
                                   audit=0 if args.no_field else args.audit)
    print(json.dumps({"ok": report["ok"], "count": report["count"],
                      "checks": {name: check["passed"] for name, check in report["checks"].items()},
                      "verifiedDarkCells": report.get("verifiedDarkCells", {}).get("count"),
                      "histogram": report["histogram"]}, indent=2))
    return 0 if report["ok"] else 1


class ZoneReleaseFormatTest(unittest.TestCase):
    def setUp(self):
        scratch = TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.path = Path(scratch.name) / "zones.bin"

    def test_v2_lookup_block_index_and_crc(self):
        records = np.zeros(1025, dtype=fmt.REC_V2)
        records["h3"] = np.arange(1, 2051, 2)
        records["zone"] = 2
        records["radiance"] = 0.7
        records["r"] = 0.5
        fmt.write_release(self.path, records, 2)
        self.assertEqual(fmt.read_header(self.path), (2, len(records)))
        self.assertFalse(fmt.open_records(self.path).flags.writeable)
        self.assertEqual(int(fmt.lookup(self.path, 2049)["h3"]), 2049)
        self.assertIsNone(fmt.lookup(self.path, 2))
        self.assertEqual(fmt.build_index(records), struct.pack("<QQ", 1, 2049))
        raw = self.path.read_bytes()[fmt.HEADER_BYTES:]
        cut = fmt.RECORD_BYTES * fmt.BLOCK_RECORDS
        self.assertEqual(fmt.build_crc(self.path), struct.pack("<II", zlib.crc32(raw[:cut]), zlib.crc32(raw[cut:])))

    def test_independent_v1_fixture(self):
        self.path.write_bytes(struct.pack("<4sB3xQQBff3x", b"ASTR", 1, 1, 8, 3, 0.8, 21.4))
        self.assertEqual(fmt.read_header(self.path), (1, 1))
        self.assertAlmostEqual(float(fmt.lookup(self.path, 8)["sqm"]), 21.4, places=5)

    def test_invalid_header_and_nonmonotonic_records(self):
        for magic, n in ((b"JUNK", 0), (b"ASTR", 1)):
            self.path.write_bytes(struct.pack("<4sB3xQ", magic, 2, n))
            with self.assertRaises(fmt.ReleaseFormatError):
                fmt.open_records(self.path)
        records = np.zeros(2, dtype=fmt.REC_V2)
        records["h3"] = [2, 1]
        records["zone"] = 1
        with self.assertRaisesRegex(fmt.ReleaseFormatError, "strictly increasing"):
            fmt.write_release(self.path, records, 2)

    def test_ten_zone_serialized_edge_and_zone_ten(self):
        model = "astr-zone-calibrated-10-1"
        edge = np.float32(.08)
        records = np.zeros(3, dtype=fmt.REC_V2)
        records["h3"] = [1, 2, 3]
        records["r"] = [np.nextafter(edge, np.float32(0)), edge, np.float32(40.96)]
        records["zone"] = [1, 2, 10]
        fmt.write_release(self.path, records, 2, model_version=model)
        np.testing.assert_array_equal(fmt.open_records(self.path)["zone"], [1, 2, 10])
        records["zone"][0] = 2
        with self.assertRaisesRegex(fmt.ReleaseFormatError, "serialized ratio"):
            fmt.write_release(self.path, records, 2, model_version=model)

    def test_committed_fixture_reproducible(self):
        fixture = Path(__file__).resolve().parents[1] / "cloudflare/test/fixtures/zr-test-1"
        self.assertEqual(fmt.main(["--check-fixture", str(fixture)]), 0)
        manifest = json.loads((fixture / "release.json").read_text())
        self.assertEqual((manifest["count"], manifest["byteSize"]), (2611, 52236))


class WriteBundleTest(unittest.TestCase):
    """A bundle is never overwritten (D-14, CR-02); only the fixture emitter passes replace=True."""

    BUNDLE_FILES = ("index.bin", "crc.bin", "release.json")

    def setUp(self):
        scratch = TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.dir = Path(scratch.name)
        records = np.zeros(3, dtype=fmt.REC_V2)
        records["h3"] = [1, 2, 3]
        records["zone"] = 2
        records["radiance"] = 0.7
        records["r"] = 0.5
        self.release = self.dir / "zones.bin"
        fmt.write_release(self.release, records, 2)

    def write(self, out, **keywords):
        return fmt.write_bundle(self.release, "zr-20261211-legacy-9", "releases/zr-20261211-legacy-9/zones.bin",
                                out, {"schemaVersion": 2}, **keywords)

    def snapshot(self, out):
        return {path.name: path.read_bytes() for path in sorted(out.iterdir())}

    def test_write_bundle_refuses_a_directory_that_already_holds_a_bundle_file(self):
        for name in self.BUNDLE_FILES:
            with self.subTest(name):
                out = self.dir / f"existing-{name}"
                out.mkdir()
                (out / name).write_bytes(b"live bundle bytes")
                before = self.snapshot(out)
                with self.assertRaisesRegex(fmt.ReleaseFormatError, "never overwritten"):
                    self.write(out)
                self.assertEqual(self.snapshot(out), before)

    def test_write_bundle_replaces_an_existing_bundle_only_with_replace_true(self):
        fresh = self.dir / "fresh"
        expected_meta = self.write(fresh)
        expected = self.snapshot(fresh)
        out = self.dir / "replaced"
        out.mkdir()
        for name in self.BUNDLE_FILES:
            (out / name).write_bytes(b"old fixture bytes")
        self.assertEqual(self.write(out, replace=True), expected_meta)
        self.assertEqual(self.snapshot(out), expected)

    def test_write_bundle_writes_beside_a_lone_zones_bin(self):
        meta = self.write(self.dir)
        self.assertEqual(meta["etag"], None)
        self.assertEqual(sorted(p.name for p in self.dir.iterdir()), ["crc.bin", "index.bin", "release.json", "zones.bin"])


class ReleaseModeTest(unittest.TestCase):
    def test_release_mode_passes_a_valid_file_and_fails_an_unsorted_one(self):
        try:
            import build_zone_release  # noqa: F401
        except ModuleNotFoundError:
            self.fail("build_zone_release.check_release is not implemented")
        import h3

        with TemporaryDirectory() as scratch:
            cells = sorted(h3.str_to_int(c) for c in h3.grid_disk(h3.latlng_to_cell(10.0, 20.0, 8), 1))
            records = np.zeros(len(cells), dtype=fmt.REC_V2)
            records["h3"] = cells
            records["r"] = 3.0
            records["radiance"] = 5.0
            records["zone"] = 5
            good = Path(scratch) / "good.bin"
            fmt.write_release(good, records, 2, model_version="astr-zone-legacy-ladder-1")
            arguments = ["--no-field", "--model-version", "astr-zone-legacy-ladder-1", "--lat-min", "-65", "--lat-max", "75"]
            self.assertEqual(release_main(["--release", str(good), *arguments]), 0)
            bad = Path(scratch) / "bad.bin"
            records[[0, 1]] = records[[1, 0]]
            with bad.open("wb") as stream:
                stream.write(fmt.HEADER.pack(fmt.MAGIC, 2, len(records)))
                records.tofile(stream)
            self.assertEqual(release_main(["--release", str(bad), *arguments]), 1)


if __name__ == "__main__":
    if "--release" in sys.argv[1:]:
        raise SystemExit(release_main(sys.argv[1:]))
    unittest.main(verbosity=2)
