"""Compare the proposed centre-sampled legacy field with shipped H3 MAX values."""

import argparse
from concurrent.futures import ProcessPoolExecutor
from hashlib import sha256
import json
import math
from statistics import fmean
from time import monotonic

import h3
import numpy as np
import rasterio
from rasterio.windows import Window
from scipy.signal import fftconvolve

import astr_zone
from calibrate_zones import EVIDENCE, REGIONS, checked_records, json_file, read_stations, require_committed_prereg
from zone_profiles import vnl_source
from zone_release_format import sha256_file
from zone_validation import evaluate_station, group_metrics, legacy_ratio

STRIDE = 12
PIXEL_KM = 5.55


def legacy_kernel(parameters):
    radius = int(parameters["rmaxKm"] / PIXEL_KM) + 1
    kernel = np.zeros((2 * radius + 1, 2 * radius + 1), dtype=np.float32)
    for y in range(-radius, radius + 1):
        for x in range(-radius, radius + 1):
            distance = math.sqrt((y * PIXEL_KM)**2 + (x * PIXEL_KM)**2)
            if 0.5 <= distance <= parameters["rmaxKm"]:
                kernel[y + radius, x + radius] = (
                    parameters["fraction"] * math.exp(-distance / parameters["L_km"])
                    / (1 + (distance / parameters["d0_km"])**parameters["beta"])
                )
    return kernel


def sample_centre(raster, cell, kernel):
    lat, lon = h3.cell_to_latlng(cell)
    row, column = raster.index(lon, lat)
    height, width = raster.height // STRIDE, raster.width // STRIDE
    coarse_row = min(row // STRIDE, height - 1)
    coarse_col = min(column // STRIDE, width - 1)
    halo = kernel.shape[0] // 2
    y0, x0 = max(0, coarse_row - halo), max(0, coarse_col - halo)
    y1, x1 = min(height, coarse_row + halo + 1), min(width, coarse_col + halo + 1)
    raw = raster.read(1, window=Window(x0 * STRIDE, y0 * STRIDE, (x1 - x0) * STRIDE, (y1 - y0) * STRIDE))
    source = np.maximum(raw, 0).reshape(y1 - y0, STRIDE, x1 - x0, STRIDE).mean(axis=(1, 3))
    scatter = fftconvolve(source, kernel, mode="same")[coarse_row - y0, coarse_col - x0]
    direct = raster.read(1, window=Window(column, row, 1, 1))[0, 0]
    return float(max(0, np.float32(max(0, direct) + max(0, scatter))))


def sample_group(work):
    """Centre values for (cells, parameters, raster path); the raster is the one named in the work item."""
    cells, parameters, raster_path = work
    kernel = legacy_kernel(parameters)
    with rasterio.Env(GDAL_CACHEMAX=32 * 1024**2), rasterio.open(raster_path) as raster:
        return [(cell, sample_centre(raster, cell, kernel)) for cell in cells]


def sample(cells, parameters, workers, raster_path):
    groups = [cells[i::workers] for i in range(workers)]
    if workers == 1:
        return dict(sample_group((groups[0], parameters, raster_path)))
    with ProcessPoolExecutor(max_workers=workers) as pool:
        work = [(cells, parameters, raster_path) for cells in groups]
        return dict(row for group in pool.map(sample_group, work) for row in group)


def selected_raster(report):
    """The tiled raster registered for the report's gz hash (zone_profiles.vnl_source), checked against the
    report's derivedRasterSha256. Owner decision 2026-12-10: no other raster is read."""
    tiled = vnl_source(report["inputHashes"]["vnlGzipSha256"])["tiled"]
    if sha256_file(tiled) != report["derivedRasterSha256"]:
        raise ValueError("The registry-selected tiled raster differs from the report's derivedRasterSha256")
    return tiled


def compare(report, workers, raster_path):
    cells = sorted(set(report["heldOut"]["overall"]["stations"]))
    expected = set(cells)
    stations = [s for s in read_stations(json_file(REGIONS), checked_records()) if s["h3"] in expected]
    parameters = report["adoption"]["parameters"]
    before = monotonic()
    centre = sample(cells, parameters, workers, raster_path)
    duration = monotonic() - before
    uncut = []
    sparse = []
    current = []
    changed_labels = 0
    changed_sparse = 0
    relative_errors = []
    for station in stations:
        ratio = astr_zone.legacy_ratio_from_radiance(centre[station["h3"]])
        old = legacy_ratio(station)
        stored = float(np.float32(ratio))
        threshold = report["scaleDecision"]["implicitUpperBound"]
        effective = stored if stored >= np.float32(threshold) else 0
        uncut.append((station, evaluate_station(station, ratio)))
        sparse.append((station, evaluate_station(station, effective)))
        current.append((station, evaluate_station(station, old)))
        changed_labels += astr_zone.zone_from_ratio(ratio) != astr_zone.zone_from_ratio(old)
        changed_sparse += (effective == 0) != (old < threshold)
        if old > 0:
            relative_errors.append(abs(ratio - old) / old)
    return {
        "method": "Local production-radius convolution with the aligned downsample grid, zero padding and the native pixel at each H3 centre.",
        "n": len(cells), "workers": workers, "seconds": duration,
        "centreValuesSha256": sha256(np.asarray([centre[cell] for cell in cells], dtype="<f4").tobytes()).hexdigest(),
        "centreField": group_metrics(uncut)[0], "centreWithSparsePolicy": group_metrics(sparse)[0],
        "shippedField": group_metrics(current)[0], "changedLadderLabels": changed_labels,
        "changedSparseStatus": changed_sparse, "meanRelativeChangeWhereShippedNonzero": fmean(relative_errors) if relative_errors else None,
        "sha256OfTiledRaster": report["derivedRasterSha256"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, choices=(1, 2, 3, 4), default=1)
    options = parser.parse_args()
    report = json_file(EVIDENCE / "calibration-report.json")
    if report["preregistrationCommit"] != require_committed_prereg():
        parser.error("The calibration report and the committed preregistration disagree")
    try:
        raster_path = selected_raster(report)
    except ValueError as error:
        parser.error(str(error))
    if report["adoption"]["chain"] != "legacy-ladder":
        parser.error("This diagnostic requires the legacy-ladder fallback")
    print(json.dumps(compare(report, options.workers, raster_path), indent=2))


if __name__ == "__main__":
    main()
