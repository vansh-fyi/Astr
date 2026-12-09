"""Tiled VNL preparation and geodesic station profiles."""

import json
import math
from pathlib import Path
import shutil

import numpy as np
import rasterio
from rasterio.windows import Window

from zone_release_format import sha256_file

EARTH_RADIUS_KM = 6371.0071809
ROOT = Path(__file__).resolve().parents[1]
# 2024 aliases. Other modules still import these names; plan 14-26 removes them once every
# importer selects its input through VNL_SOURCES.
VNL = ROOT / "VNL NPP 2024 Global Masked Data.tif.gz"
TILED = ROOT / "data/zones/vnl/vnl-2024.tif"
PROFILES = ROOT / "data/zones/calibration/profiles.npz"
TILING_FREE_BYTES = 8 * 1024**3

# D-02: the VNL input is selected by the SHA-256 of its compressed file. Paths are relative to
# ROOT. An unknown hash, a wrong byte size or a wrong SHA-256 fails closed.
VNL_SOURCES = {
    "3ca90702b5fef27c7ece4e64c72537a08cebb251e31402157fa65d51bdf84971": {
        "name": VNL.name, "bytes": 328_397_352, "year": 2024,
        "gz": VNL.name, "tiled": "data/zones/vnl/vnl-2024.tif",
    },
    "55cdc85dab51a26b2806071c2efee49314d1d8bb235581df2b0a03574c95e3ab": {
        "name": "VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz",
        "bytes": 340_942_192, "year": 2025,
        "gz": "VNL_npp_2025_global_vcmslcfg_v2_c202604011200.average_masked.dat.tif.gz",
        "tiled": "data/zones/vnl/vnl-2025.tif",
    },
}


def vnl_source(sha256):
    """The registered VNL input for a gz SHA-256, with absolute gz and tiled paths."""
    entry = VNL_SOURCES.get(sha256)
    if entry is None:
        raise ValueError(f"Unregistered VNL input hash {sha256!r}")
    return {"sha256": sha256, "name": entry["name"], "bytes": int(entry["bytes"]), "year": int(entry["year"]),
            "gz": ROOT / entry["gz"], "tiled": ROOT / entry["tiled"]}


def verify_source(record):
    """Check the gz against its registry record: byte size first, then SHA-256."""
    size = record["gz"].stat().st_size
    if size != record["bytes"]:
        raise ValueError(f"VNL input {record['name']} has {size} bytes, registry says {record['bytes']}")
    if sha256_file(record["gz"]) != record["sha256"]:
        raise ValueError(f"VNL input {record['name']} SHA-256 mismatch")
    return record


def tile_raster(source, temporary):
    """Convert the gzipped VNL GeoTIFF to a tiled DEFLATE GeoTIFF; return the output's SHA-256."""
    with rasterio.Env(GDAL_CACHEMAX=128 * 1024**2), rasterio.open(f"/vsigzip/{source}") as raster:
        options = dict(raster.profile, tiled=True, blockxsize=256, blockysize=256,
                       compress="deflate", predictor=3, BIGTIFF="IF_SAFER")
        with rasterio.open(temporary, "w", **options) as output:
            for row in range(0, raster.height, 256):
                window = Window(0, row, raster.width, min(256, raster.height - row))
                output.write(raster.read(1, window=window), 1, window=window)
    return sha256_file(temporary)


def require_free_space(directory):
    if shutil.disk_usage(directory).free < TILING_FREE_BYTES:
        raise ValueError("Tiling the VNL raster requires 8 GiB free")


def prepare_tiled(source, destination, expected_hash):
    if sha256_file(source) != expected_hash:
        raise ValueError("Compressed VNL raster hash mismatch")
    receipt = destination.with_suffix(".json")
    if destination.exists() and receipt.exists():
        proof = json.loads(receipt.read_text())
        if proof["sourceSha256"] == expected_hash and proof["derivedSha256"] == sha256_file(destination):
            return proof
    destination.parent.mkdir(parents=True, exist_ok=True)
    require_free_space(destination.parent)
    temporary = destination.with_suffix(".partial.tif")
    try:
        proof = {"sourceSha256": expected_hash, "derivedSha256": tile_raster(source, temporary)}
        temporary.replace(destination)
        receipt.write_text(json.dumps(proof, indent=2) + "\n")
        return proof
    finally:
        temporary.unlink(missing_ok=True)


def geodesic_km(lat, lon, target_lat, target_lon):
    """Authalic-sphere great-circle distance with periodic longitude."""
    phi = np.radians(target_lat)
    centre = math.radians(lat)
    a = np.sin((phi - centre) / 2)**2 + math.cos(centre) * np.cos(phi) * np.sin(
        np.radians(target_lon - lon) / 2,
    )**2
    return 2 * EARTH_RADIUS_KM * np.arcsin(np.sqrt(np.clip(a, 0, 1)))


def radial_profile(raster, lat, lon, edges, shape):
    angular = float(edges[-1]) / EARTH_RADIUS_KM
    dy = math.degrees(angular)
    dx = 180 if abs(lat) + dy >= 90 else math.degrees(math.asin(min(1, math.sin(angular) / math.cos(math.radians(lat)))))
    if raster.crs.to_epsg() != 4326 or not raster.transform.is_rectilinear:
        raise ValueError("VNL profiles require a rectilinear WGS84 raster")
    step = raster.transform.a
    height = abs(raster.transform.e)
    lo = max(0, math.floor((raster.bounds.top - lat - dy) / height))
    hi = min(raster.height, math.ceil((raster.bounds.top - lat + dy) / height))
    periodic = abs(raster.width * step - 360) < step * 1.1
    width = min(raster.width, round(360 / step)) if periodic else raster.width
    left_edge = raster.bounds.left
    from_col = math.floor((lon - dx - left_edge) / step)
    to_col = math.ceil((lon + dx - left_edge) / step)
    coverage = lat + dy <= raster.bounds.top and lat - dy >= raster.bounds.bottom
    if not periodic:
        coverage &= from_col >= 0 and to_col <= width
    columns = np.arange(from_col, to_col, dtype=np.int64)
    if periodic:
        columns = columns[:width] % width
    else:
        columns = columns[(columns >= 0) & (columns < width)]
    lengths = len(edges) - 1
    sums = np.zeros(lengths)
    weighted = np.zeros(lengths)
    area = np.zeros(lengths)
    if lo >= hi or len(columns) == 0:
        return sums, weighted, area, False
    # The VNL grid includes duplicate dateline columns. Use one longitude cycle.
    splits = np.split(columns, np.flatnonzero(np.diff(columns) != 1) + 1)
    for selected in splits:
        for row in range(lo, hi, 128):
            rows = np.arange(row, min(row + 128, hi), dtype=np.float64)
            lats = (raster.bounds.top - (rows + 0.5) * height)[:, None]
            lons = (left_edge + (selected + 0.5) * step)[None, :]
            distance = geodesic_km(lat, lon, lats, lons)
            radiance = raster.read(1, window=Window(int(selected[0]), row, len(selected), len(rows)), masked=True)
            bins = np.searchsorted(edges, distance, side="right") - 1
            inside = (bins >= 0) & (bins < lengths)
            usable = np.isfinite(radiance.data) & ~np.ma.getmaskarray(radiance)
            coverage &= not np.any(inside & ~usable)
            keep = inside & usable
            annuli = bins[keep]
            pixel_area = EARTH_RADIUS_KM**2 * math.radians(step) * (
                np.sin(np.radians(lats + height / 2)) - np.sin(np.radians(lats - height / 2))
            )
            weights = np.broadcast_to(pixel_area, bins.shape)[keep]
            values = np.maximum(radiance.data[keep], 0) * weights
            distances = distance[keep]
            kernel = np.exp(-distances / shape["L_km"]) / (1 + (distances / shape["d0_km"])**shape["beta"])
            # Reduce to coarse radial bins after accounting for native pixel area
            # and kernel weight, so coarse binning preserves flux and radius edges.
            sums += np.bincount(annuli, weights=values, minlength=lengths)
            weighted += np.bincount(annuli, weights=values * kernel, minlength=lengths)
            area += np.bincount(annuli, weights=weights, minlength=lengths)
    return sums, weighted, area, bool(coverage)


def collect_profiles(raster_path, stations, edges, shape, destination):
    """Write deterministic annulus totals in canonical H3 order."""
    import h3

    cells = sorted(set(stations))
    sums, weighted, area, covered = [], [], [], []
    with rasterio.Env(GDAL_CACHEMAX=128 * 1024**2), rasterio.open(raster_path) as raster:
        for cell in cells:
            latitude, longitude = h3.cell_to_latlng(cell)
            total, kernel_weighted, observed_area, complete = radial_profile(
                raster, latitude, longitude, edges, shape,
            )
            sums.append(total)
            weighted.append(kernel_weighted)
            area.append(observed_area)
            covered.append(complete)
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(".partial.npz")
    np.savez_compressed(
        temporary, cells=np.asarray(cells, dtype="U15"), edges=np.asarray(edges),
        sums=np.asarray(sums), weighted=np.asarray(weighted), area=np.asarray(area),
        covered=np.asarray(covered),
    )
    temporary.replace(destination)
    return sha256_file(destination)
