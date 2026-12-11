#!/usr/bin/env python3
"""Read, write and bundle versioned ASTR zone releases."""

import argparse
import hashlib
import json
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import zlib

import numpy as np

import astr_zone

MAGIC = b"ASTR"
HEADER = struct.Struct("<4sB3xQ")
HEADER_BYTES = HEADER.size
RECORD_BYTES = 20
BLOCK_RECORDS = 1024
REC_V1 = np.dtype([("h3", "<u8"), ("zone", "u1"), ("radiance", "<f4"), ("sqm", "<f4"), ("pad", "V3")])
REC_V2 = np.dtype([("h3", "<u8"), ("zone", "u1"), ("radiance", "<f4"), ("r", "<f4"), ("pad", "V3")])
assert REC_V1.itemsize == REC_V2.itemsize == RECORD_BYTES
RECORDS = {1: REC_V1, 2: REC_V2}
CONTRACT = Path(__file__).resolve().parents[1] / "docs/data/zones/schema-2-contract.json"


class ReleaseFormatError(Exception):
    """The release bytes or metadata do not satisfy the ASTR contract."""

    def __init__(self, message, exit_code=1):
        super().__init__(message)
        self.exit_code = exit_code


def load_profile(model_version):
    try:
        return json.loads(CONTRACT.read_text(encoding="utf-8"))["models"][model_version]
    except KeyError as error:
        raise ReleaseFormatError(f"Unknown model version {model_version!r}") from error


def read_header(path):
    with Path(path).open("rb") as stream:
        data = stream.read(HEADER_BYTES)
        size = stream.seek(0, 2)
    if len(data) != HEADER_BYTES:
        raise ReleaseFormatError("Truncated ASTR header")
    magic, version, count = HEADER.unpack(data)
    if magic != MAGIC or data[5:8] != b"\0\0\0":
        raise ReleaseFormatError("Invalid ASTR header")
    if version not in RECORDS:
        raise ReleaseFormatError(f"Unsupported ASTR version {version}")
    if size != HEADER_BYTES + count * RECORD_BYTES:
        raise ReleaseFormatError("ASTR record count does not match byte length")
    return version, count


def open_records(path):
    version, count = read_header(path)
    return np.memmap(path, dtype=RECORDS[version], mode="r", offset=HEADER_BYTES, shape=(count,))


def write_release(path, recs, version, *, model_version=None):
    if version not in RECORDS:
        raise ReleaseFormatError(f"Unsupported ASTR version {version}")
    dtype = RECORDS[version]
    records = np.asarray(recs, dtype=dtype)
    if records.ndim != 1:
        raise ReleaseFormatError("ASTR records must be one-dimensional")
    if model_version is None:
        model_version = "astr-zone-calibrated-1" if version == 2 else "astr-zone-legacy-thresholds-2"
    profile = load_profile(model_version)
    if profile["encodingVersion"] != version:
        raise ReleaseFormatError("Model and ASTR encoding disagree")
    keys = records["h3"]
    if np.any(keys[1:] <= keys[:-1]):
        raise ReleaseFormatError("H3 keys must be strictly increasing")
    zones = records["zone"]
    if np.any(zones < 1) or np.any(zones > profile["maxZone"]):
        raise ReleaseFormatError("Zone is outside its release profile")
    for field in ("radiance", "r" if version == 2 else "sqm"):
        values = records[field]
        if np.any(~np.isfinite(values)) or np.any(values < 0):
            raise ReleaseFormatError(f"Invalid {field} values")
    if version == 2:
        expected = np.searchsorted(np.asarray(profile["edges"], dtype="<f4"), records["r"], side="right") + 1
        if np.any(zones != expected):
            raise ReleaseFormatError("Zone disagrees with its serialized ratio")
    if np.any(records.view(np.uint8).reshape(-1, RECORD_BYTES)[:, 17:]):
        raise ReleaseFormatError("ASTR record padding must be zero")
    with Path(path).open("wb") as stream:
        stream.write(HEADER.pack(MAGIC, version, len(records)))
        records.tofile(stream)


def build_index(recs):
    return recs["h3"][::BLOCK_RECORDS].astype("<u8", copy=False).tobytes()


def build_crc(path):
    _, count = read_header(path)
    checksums = bytearray()
    with Path(path).open("rb") as stream:
        stream.seek(HEADER_BYTES)
        for first in range(0, count, BLOCK_RECORDS):
            length = min(BLOCK_RECORDS, count - first) * RECORD_BYTES
            block = stream.read(length)
            if len(block) != length:
                raise ReleaseFormatError("Truncated ASTR block")
            checksums.extend(struct.pack("<I", zlib.crc32(block)))
    return bytes(checksums)


def sha256_file(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def lookup(path, h3):
    records = open_records(path)
    if not 0 <= h3 < 2**64:
        return None
    keys = records["h3"]
    index = int(np.searchsorted(keys, np.uint64(h3)))
    if index < len(records) and int(keys[index]) == h3:
        return records[index].copy()
    return None


BUNDLE_FILES = ("index.bin", "crc.bin", "release.json")


def write_bundle(release_path, release_id, r2_key, out_dir, extra, *, replace=False):
    """Write index.bin, crc.bin and release.json into out_dir.

    A bundle is never overwritten (D-14, CR-02): unless replace is True, a directory that already holds any bundle
    file is refused before anything is written. Only emit_fixture, which regenerates a test fixture, passes it."""
    version, count = read_header(release_path)
    out = Path(out_dir)
    if not replace:
        existing = [name for name in BUNDLE_FILES if (out / name).exists()]
        if existing:
            raise ReleaseFormatError(f"{out} already holds {', '.join(existing)}; a bundle is never overwritten "
                                     "and a release id is single-use")
    out.mkdir(parents=True, exist_ok=True)
    (out / "index.bin").write_bytes(build_index(open_records(release_path)))
    (out / "crc.bin").write_bytes(build_crc(release_path))
    meta = {
        "id": release_id,
        "key": r2_key,
        "version": version,
        "count": count,
        "byteSize": HEADER_BYTES + count * RECORD_BYTES,
        "sha256": sha256_file(release_path),
        "blockRecords": BLOCK_RECORDS,
        "indexSha256": sha256_file(out / "index.bin"),
        "crcSha256": sha256_file(out / "crc.bin"),
        "etag": None,
    }
    for key, value in extra.items():
        if key in meta and key != "etag":
            raise ReleaseFormatError(f"Cannot override bundle field {key}")
        meta[key] = value
    (out / "release.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    return meta


def emit_fixture(out_dir):
    import h3

    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    cells = sorted(int(cell, 16) for cell in h3.grid_disk(h3.latlng_to_cell(51.4779, -0.0015, 8), 29))
    records = np.zeros(len(cells), dtype=REC_V2)
    records["h3"] = cells
    profile = load_profile("astr-zone-calibrated-1")
    for i, row in enumerate(records):
        radiance = np.float32((i % 997) / 7.0)
        ratio = np.float32(astr_zone.legacy_ratio_from_radiance(float(radiance)))
        row["radiance"] = radiance
        row["r"] = ratio
    records["zone"] = np.searchsorted(np.asarray(profile["edges"], dtype="<f4"), records["r"], side="right") + 1
    path = out / "zones.bin"
    write_release(path, records, 2)
    write_bundle(path, "zr-test-1", "releases/zr-test-1/zones.bin", out, {
        "etag": "fixture-etag-zr-test-1",
        "schemaVersion": 2,
        "modelVersion": "astr-zone-calibrated-1",
        "coverage": {"rule": "H3 cell centre latitude", "latMin": -65, "latMax": 75},
    }, replace=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    command = parser.add_mutually_exclusive_group(required=True)
    command.add_argument("--emit-fixture", type=Path)
    command.add_argument("--check-fixture", type=Path)
    args = parser.parse_args(argv)
    try:
        if args.emit_fixture:
            emit_fixture(args.emit_fixture)
        else:
            with TemporaryDirectory() as scratch:
                emit_fixture(scratch)
                for name in ("zones.bin", "index.bin", "crc.bin", "release.json"):
                    if (args.check_fixture / name).read_bytes() != (Path(scratch) / name).read_bytes():
                        raise ReleaseFormatError(f"Fixture differs: {name}")
    except (OSError, ReleaseFormatError) as error:
        parser.exit(1, f"{error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
