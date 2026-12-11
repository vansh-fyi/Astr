#!/usr/bin/env python3
"""Build a versioned ASTR v2 zone release from the pinned VNL raster.

The brightness field of the adopted chain is evaluated per H3 resolution-8 cell (never with a MAX
accumulator). For the legacy-ladder chain the direct term is the area-weighted footprint mean of the
pixels whose centres lie in the cell (zone_legacy_recipe.FOOTPRINT_RULE) and the scatter is the
production recipe at the coarse cell of the centre's native pixel. With the near-field rule own-block (the
release field of preregistration version 2, zone_legacy_recipe.NEAR_FIELD_RULE) the near-field term N over
that coarse cell's own block is added to the scatter, by the same per-cell helper as the station path.
Work is split into deterministic
tiles of the stride-aligned coarse grid; a tile owns exactly the H3 centres whose native pixel lies
in its half-open core. Each tile reads a halo wide enough for the scatter kernel, writes one sorted
record shard and a checkpoint, and a streaming k-way merge writes one temporary ASTR v2 file that is
validated before publication.

Modes:
  plan    tile layout and a global live-block estimate (no shards written)
  pilot   serial, parallel and interrupted/resumed runs of representative tiles -> build-pilot.json
  build   all tiles (resuming valid shards), merge, check_release, then publish the release
  resume  same as build; refuses a run directory created for other inputs
  check   check_release on an existing file

Run: scripts/.venv/bin/python scripts/build_zone_release.py {plan|pilot|build|resume|check} [options]
"""

import argparse
from collections import Counter
from concurrent.futures import ProcessPoolExecutor, as_completed
import dataclasses
from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from hashlib import sha256
import json
import math
import multiprocessing
import os
from pathlib import Path
import re
import resource
import shutil
import signal
import subprocess
import sys
import time

import h3
from h3.api import basic_int as h3i
import numpy as np
import rasterio
from scipy.ndimage import correlate, maximum_filter

from zone_legacy_recipe import (
    DIRECT_RULES, NEAR_RULES, Grid, NodataError, Recipe, block_of, block_pixel_centres, cell_pixel_box, cells_of_pixels,
    centre_direct, checked, coarse_means, combine, near_field, pixel_centres, ratio32, read_coarse, read_native,
    read_unwrapped, row_weight, station_field, threshold_radiance, unwrap_columns,
)
from zone_profiles import EARTH_RADIUS_KM, geodesic_km
from zone_release_format import (
    BLOCK_RECORDS, HEADER, HEADER_BYTES, MAGIC, REC_V2, RECORD_BYTES, ReleaseFormatError, build_crc, build_index,
    load_profile, open_records, read_header, sha256_file, write_bundle,
)

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "docs/data/zones"
BUILD_ROOT = ROOT / "data/zones/build"
RELEASE_ROOT = ROOT / "data/zones/releases"
BUNDLE_ROOT = ROOT / "cloudflare/releases"
ALGORITHM_VERSION = "astr-release-builder-3"
PREREG_VERSION = 2
# calibration-report adoption.recipe -> (direct-term rule, near-field rule) of the legacy-ladder field.
RECIPE_RULES = {
    "legacy-scatter-centre-v1": ("centre-pixel", "none"),
    "legacy-scatter-footprint-v2": ("footprint-mean", "none"),
    "legacy-scatter-footprint-nearfield-v3": ("footprint-mean", "own-block"),
}
# Field of a replaced pilot record that predates the top-level recipe id, derived from its algorithm alone.
PREVIOUS_PILOT_FIELDS = {
    "astr-release-builder-1": "legacy-scatter-centre-v1",
    "astr-release-builder-2": "legacy-scatter-footprint-v2",
}
CHAINS = ("legacy-ladder", "calibrated")
DEFAULT_TILE = 100
LIVE_MARGIN = 1e-4
DENSIFY_DEG = 0.05
GDAL_CACHE = 64 * 1024**2
COVERAGE_RULE = "H3 cell centre latitude"
# Upper bound on the distance from an H3 res-8 centre to any point of its cell (the largest res-8 edge,
# hence circumradius, is about 0.51 km). The live-block bound and the footprint box check rely on it.
FOOTPRINT_RADIUS_KM = 1.0
# Owner ruling at the plan 14-15 Task 3 checkpoint (2026-12-10, "Verify independently, then publish"), which
# supersedes the zero-footprint rule of Task 2: holes stays a hard check except for a verified dark cell.
VERIFIED_DARK_RULE = ("every cell the holes rule flags is recomputed by the independent station path "
                      "(zone_legacy_recipe.station_field); it passes as verified dark only if that r is below the sparse "
                      "edge and the station radiance and r are float32-identical to the builder's tile path (the 167-station "
                      "parity standard); a disagreement between the paths or a station r at or above the edge fails holes; "
                      "the footprint category (zero, lit, no pixel centre) is recorded, not decisive")


class BuildError(RuntimeError):
    """The build cannot proceed or produced an invalid artifact."""


# Configuration ---------------------------------------------------------------------------------

@dataclass(frozen=True)
class BuildConfig:
    raster: Path | None
    raster_sha256: str | None
    chain: str
    parameters: dict
    model_version: str
    lat_min: float = -65.0
    lat_max: float = 75.0
    tile: int = DEFAULT_TILE
    stride: int = 12
    pixel_km: float = 5.55
    provenance: dict = field(default_factory=dict)
    direct: str = "footprint-mean"
    # Owner decision 2026-12-09 #2: the release field is preregistration version 2's (near field own-block).
    near: str = "own-block"

    def __post_init__(self):
        if self.chain not in CHAINS:
            raise BuildError(f"Unknown chain {self.chain!r}")
        if self.direct not in DIRECT_RULES:
            raise BuildError(f"Unknown direct-term rule {self.direct!r}")
        if self.near not in NEAR_RULES:
            raise BuildError(f"Unknown near-field rule {self.near!r}")
        if self.near == "own-block" and self.direct != "footprint-mean":
            raise BuildError("The own-block near-field term requires the footprint-mean direct term")
        if not self.lat_min < self.lat_max or self.tile < 1 or self.stride < 1:
            raise BuildError("Invalid coverage band, tile size or stride")
        try:
            load_profile(self.model_version)
        except ReleaseFormatError as error:
            raise BuildError(str(error)) from error

    @property
    def profile(self):
        return load_profile(self.model_version)

    @property
    def edges32(self):
        return np.asarray(self.profile["edges"], dtype="<f4")

    @property
    def recipe(self):
        return Recipe.from_parameters(self.parameters, self.stride, self.pixel_km, self.direct, near=self.near)

    def describe(self):
        profile = self.profile
        if self.chain == "legacy-ladder":
            field_description = self.recipe.describe()
        else:
            field_description = {
                "id": "calibrated-geodesic-centre-v1",
                "equation": "r = k * sum(max(v, 0) * pixelArea * exp(-d/L) / (1 + (d/d0)^beta)) over native pixels with d < rmax",
                "distance": "authalic-sphere great-circle distance from the H3 centre to each pixel centre",
                "parameters": dict(sorted(self.parameters.items())),
            }
        return {
            "algorithm": ALGORITHM_VERSION, "rasterSha256": self.raster_sha256, "chain": self.chain,
            "parameters": dict(sorted(self.parameters.items())), "modelVersion": self.model_version,
            "profile": {"id": profile["id"], "edges": profile["edges"], "maxZone": profile["maxZone"],
                        "implicitUpperBound": profile["implicitUpperBound"]},
            "coverage": {"rule": COVERAGE_RULE, "latMin": self.lat_min, "latMax": self.lat_max},
            "tileCoarseCells": self.tile, "stride": self.stride, "field": field_description,
            "ownership": "the tile whose half-open native core holds the H3 centre's pixel",
            "provenance": dict(sorted(self.provenance.items())),
        }

    def fingerprint(self):
        return sha256(json.dumps(self.describe(), sort_keys=True).encode()).hexdigest()


def registered_source(gz_sha256):
    """The registry record of a VNL gz hash (zone_profiles.vnl_source), with its file checked; BuildError
    when the hash is unregistered or the file fails its record."""
    import zone_profiles

    try:
        return zone_profiles.verify_source(zone_profiles.vnl_source(gz_sha256))
    except (ValueError, OSError) as error:
        raise BuildError(f"VNL input {gz_sha256} is unregistered or fails its registry record: {error}") from error


def config_from_report(tile=DEFAULT_TILE):
    """Configuration for the real release, after verifying every pinned input.

    Everything comes from the pinned calibration report: the raster through the VNL registry by the report's
    gz hash (tiled file and receipt equal to derivedRasterSha256), the field from adoption.recipe, and, for
    the legacy-ladder chain, the fallback evaluation of that report and that field."""
    import calibrate_zones
    import zone_fallback_evaluation as fallback

    report_path = EVIDENCE / "calibration-report.json"
    if sha256_file(report_path) != fallback.CALIBRATION_REPORT_SHA256:
        raise BuildError("calibration-report.json differs from the pinned report (CALIBRATION_REPORT_SHA256)")
    report = json.loads(report_path.read_text())
    commit = calibrate_zones.require_committed_prereg()
    if report["preregistrationCommit"] != commit:
        raise BuildError("Calibration report and committed preregistration disagree")
    prereg = json.loads(Path(calibrate_zones.PREREG).read_text())
    if report.get("preregistrationVersion") != PREREG_VERSION or prereg.get("version") != PREREG_VERSION:
        raise BuildError(f"The release needs preregistration version {PREREG_VERSION} (report "
                         f"{report.get('preregistrationVersion')!r}, preregistration {prereg.get('version')!r})")
    gz_sha = report["inputHashes"]["vnlGzipSha256"]
    if prereg["inputs"]["vnlGzipSha256"] != gz_sha:
        raise BuildError("Report inputHashes.vnlGzipSha256 differs from preregistration inputs.vnlGzipSha256")
    source = registered_source(gz_sha)
    tiled = source["tiled"]
    tiled_sha = sha256_file(tiled)
    receipt = json.loads(tiled.with_suffix(".json").read_text())
    if receipt.get("sourceSha256") != gz_sha or receipt.get("derivedSha256") != tiled_sha:
        raise BuildError("The tiled raster's receipt differs from the registry gz or the tiled file")
    if tiled_sha != report["derivedRasterSha256"]:
        raise BuildError("Tiled VNL raster differs from the report's derivedRasterSha256")
    if tiled_sha != prereg["inputs"]["vnlDerivedSha256"]:
        raise BuildError("Tiled VNL raster differs from preregistration inputs.vnlDerivedSha256")
    adoption, scale = report["adoption"], report["scaleDecision"]
    chain = "calibrated" if adoption["adopted"] else "legacy-ladder"
    if adoption["chain"] != chain or adoption["modelVersion"] != scale["modelVersion"]:
        raise BuildError("Adoption and scale decision disagree")
    profile = load_profile(adoption["modelVersion"])
    if profile["id"] != scale["profile"] or profile["edges"] != scale["edges"]:
        raise BuildError("Selected scale profile differs from the contract profile")
    rules = {}
    if chain == "legacy-ladder":
        if adoption.get("recipe") not in RECIPE_RULES:
            raise BuildError(f"Unknown adoption.recipe {adoption.get('recipe')!r}")
        rules = dict(zip(("direct", "near"), RECIPE_RULES[adoption["recipe"]], strict=True))
    evaluation = json.loads(fallback.OUTPUT.read_text()) if chain == "legacy-ladder" else None
    if evaluation is not None and evaluation["inputs"].get("calibrationReportSha256") != fallback.CALIBRATION_REPORT_SHA256:
        raise BuildError("The fallback evaluation belongs to another calibration report")
    legacy = json.loads((EVIDENCE / "releases/legacy-unversioned.json").read_text())["coverage"]
    provenance = {"calibrationReportSha256": fallback.CALIBRATION_REPORT_SHA256, "preregistrationCommit": commit,
                  "preregistrationVersion": PREREG_VERSION, "vnlGzipSha256": gz_sha, "vnlName": source["name"],
                  "vnlYear": source["year"], "groundSnapshotSha256": sha256_file(EVIDENCE / "ground-snapshot.json")}
    if evaluation is not None:
        provenance["fallbackEvaluationSha256"] = sha256_file(fallback.OUTPUT)
    config = BuildConfig(raster=tiled, raster_sha256=tiled_sha, chain=chain, parameters=adoption["parameters"],
                         model_version=adoption["modelVersion"], lat_min=float(legacy["latMin"]),
                         lat_max=float(legacy["latMax"]), tile=tile, provenance=provenance, **rules)
    if evaluation is not None and (evaluation["recipe"] != config.recipe.describe()
                                   or config.recipe.describe()["id"] != adoption["recipe"]):
        raise BuildError("The fallback evaluation measured another field than the release builds")
    return config


def config_for_release(path, *, model_version=None, lat_min=None, lat_max=None, need_raster=True):
    """Configuration to check an existing file: its manifest if published, else the calibration report."""
    manifest = EVIDENCE / "releases" / f"{Path(path).parent.name}.json"
    if manifest.exists():
        data = json.loads(manifest.read_text())
        model_version = model_version or data["modelVersion"]
        lat_min = data["coverage"]["latMin"] if lat_min is None else lat_min
        lat_max = data["coverage"]["latMax"] if lat_max is None else lat_max
    if need_raster:
        base = config_from_report()
        if model_version not in (None, base.model_version):
            raise BuildError("The release model differs from the adopted chain")
        return BuildConfig(**{**base.__dict__, "lat_min": base.lat_min if lat_min is None else lat_min,
                              "lat_max": base.lat_max if lat_max is None else lat_max})
    if model_version is None:
        raise BuildError("--model-version is required without a manifest")
    chain = "legacy-ladder" if "legacy" in model_version else "calibrated"
    return BuildConfig(raster=None, raster_sha256=None, chain=chain, parameters={}, model_version=model_version,
                       lat_min=-65.0 if lat_min is None else lat_min, lat_max=75.0 if lat_max is None else lat_max)


def open_raster(config):
    if config.raster is None:
        raise BuildError("This operation needs the raster")
    return rasterio.open(config.raster)


def raster_env():
    return rasterio.Env(GDAL_CACHEMAX=GDAL_CACHE, GDAL_NUM_THREADS=1)


# Tiles and ownership ---------------------------------------------------------------------------

@dataclass(frozen=True)
class Tile:
    id: str
    ty: int
    tx: int
    cy0: int
    cy1: int
    cx0: int
    cx1: int
    row0: int
    row1: int
    col0: int
    col1: int

    def bounds(self):
        return {"coarseRows": [self.cy0, self.cy1], "coarseCols": [self.cx0, self.cx1],
                "rows": [self.row0, self.row1], "cols": [self.col0, self.col1]}


def plan_tiles(grid, size):
    """Disjoint half-open cores covering every native pixel; leftovers join the last row/column."""
    s = grid.stride
    tiles = []
    for ty in range(math.ceil(grid.ch / size)):
        cy0, cy1 = ty * size, min(grid.ch, (ty + 1) * size)
        row1 = grid.height if cy1 == grid.ch else cy1 * s
        for tx in range(math.ceil(grid.cw / size)):
            cx0, cx1 = tx * size, min(grid.cw, (tx + 1) * size)
            col1 = grid.width if cx1 == grid.cw else cx1 * s
            tiles.append(Tile(f"t{ty:03d}-{tx:03d}", ty, tx, cy0, cy1, cx0, cx1, cy0 * s, row1, cx0 * s, col1))
    return tiles


def plan_tiles_for(config):
    with raster_env(), open_raster(config) as raster:
        return plan_tiles(Grid.from_raster(raster, config.stride), config.tile)


def tile_index(grid, size, rows, cols):
    """(ty, tx) of the tile owning each native pixel."""
    return grid.coarse_rows(rows) // size, grid.coarse_cols(cols) // size


def unique_keys(values):
    """Sorted unique uint64 keys. np.unique's hash path is pathologically slow on H3 indexes."""
    keys = np.sort(np.asarray(values, dtype=np.uint64))
    if len(keys) < 2:
        return keys
    return keys[np.concatenate(([True], keys[1:] != keys[:-1]))]


def centres(cells):
    lats = np.empty(len(cells), dtype=np.float64)
    lons = np.empty(len(cells), dtype=np.float64)
    for i, cell in enumerate(cells):
        lats[i], lons[i] = h3i.cell_to_latlng(int(cell))
    return lats, lons


# Field evaluation ------------------------------------------------------------------------------

def legacy_tile_scatter(raster, grid, config, tile, kernel64=None):
    """float64 scatter S over the tile's core coarse cells (the tile path of the production recipe)."""
    kernel = config.recipe.kernel64() if kernel64 is None else kernel64
    radius = kernel.shape[0] // 2
    ny, nx = tile.cy1 - tile.cy0, tile.cx1 - tile.cx0
    coarse = read_coarse(raster, grid, tile.cy0 - radius, tile.cy1 + radius, tile.cx0 - radius, tile.cx1 + radius)
    return correlate(coarse, kernel, mode="constant", cval=0.0)[radius:radius + ny, radius:radius + nx]


def footprint_radius_pixels(grid, lat_extreme):
    """(rows, columns) of native pixels that FOOTPRINT_RADIUS_KM can span at |lat| <= lat_extreme, plus the
    one-pixel box margin and one pixel of rounding."""
    km_per_degree = math.pi * EARTH_RADIUS_KM / 180.0
    rows = math.ceil(FOOTPRINT_RADIUS_KM / (abs(grid.e) * km_per_degree)) + 2
    cosine = math.cos(math.radians(min(89.0, lat_extreme)))
    cols = math.ceil(FOOTPRINT_RADIUS_KM / (grid.a * km_per_degree * cosine)) + 2
    return rows, cols


def tile_footprint_radius(grid, tile):
    north = grid.top + tile.row0 * grid.e
    south = grid.top + tile.row1 * grid.e
    return footprint_radius_pixels(grid, max(abs(north), abs(south)))


def footprint_means(raster, grid, cells, centre_rows=None, centre_cols=None):
    """Footprint direct term of many cells by one batched pass (the tile path).

    Pixels are those of each cell's box (cell_pixel_box) whose centre maps to the cell; sums run per
    cell in ascending (row, column) order, one position at a time, so each cell's float64 sequence is the
    station path's. Cells with no pixel centre take the pixel holding their centre.
    Returns (float32 direct, pixel counts, boxes as an n x 4 array)."""
    cells = np.asarray(cells, dtype=np.uint64)
    distinct = unique_keys(cells)
    if len(distinct) != len(cells):
        index = np.searchsorted(distinct, cells)
        rows_of = cols_of = None
        if centre_rows is not None:
            rows_of = np.zeros(len(distinct), dtype=np.int64)
            cols_of = np.zeros(len(distinct), dtype=np.int64)
            rows_of[index], cols_of[index] = np.asarray(centre_rows), np.asarray(centre_cols)
        direct, counts, boxes = footprint_means(raster, grid, distinct, rows_of, cols_of)
        return direct[index], counts[index], boxes[index]
    n = len(cells)
    direct = np.zeros(n, dtype=np.float32)
    counts = np.zeros(n, dtype=np.int64)
    if not n:
        return direct, counts, np.zeros((0, 4), dtype=np.int64)
    boxes = np.asarray([cell_pixel_box(grid, int(c)) for c in cells.tolist()], dtype=np.int64)
    row0, row1 = max(0, int(boxes[:, 0].min())), min(grid.height, int(boxes[:, 1].max()))
    col0, col1 = int(boxes[:, 2].min()), int(boxes[:, 3].max())
    if row1 > row0:
        mask = np.zeros((row1 - row0, col1 - col0), dtype=bool)
        for b0, b1, c0, c1 in boxes.tolist():
            mask[max(b0, row0) - row0:min(b1, row1) - row0, c0 - col0:c1 - col0] = True
        values, valid = read_unwrapped(raster, grid, row0, row1, col0, col1)
        ii, jj = np.nonzero(mask & valid)
        rows = row0 + ii
        cols = unwrap_columns(grid, col0 + jj)
        lats, lons = pixel_centres(grid, rows, cols)
        owners = cells_of_pixels(lats, lons)
        order = np.argsort(cells, kind="stable")
        ordered = cells[order]
        slot = np.minimum(np.searchsorted(ordered, owners), n - 1)
        hit = ordered[slot] == owners
        owners, rows, cols, pixel_values, slot = owners[hit], rows[hit], cols[hit], values[ii[hit], jj[hit]], slot[hit]
        if len(owners):
            sequence = np.lexsort((cols, rows, owners))
            rows, pixel_values, slot = rows[sequence], pixel_values[sequence], slot[sequence]
            weights_by_row = {row: row_weight(grid, row) for row in np.unique(rows).tolist()}
            weights = np.asarray([weights_by_row[row] for row in rows.tolist()], dtype=np.float64)
            products = pixel_values.astype(np.float64) * weights
            starts = np.flatnonzero(np.concatenate(([True], slot[1:] != slot[:-1])))
            lengths = np.diff(np.concatenate((starts, [len(slot)])))
            position = np.arange(len(slot)) - np.repeat(starts, lengths)
            total = np.zeros(n, dtype=np.float64)
            weight = np.zeros(n, dtype=np.float64)
            for k in range(int(position.max()) + 1):
                at = position == k
                total[slot[at]] += products[at]
                weight[slot[at]] += weights[at]
            found = np.bincount(slot, minlength=n)
            has = found > 0
            means = np.zeros(n, dtype=np.float32)
            means[has] = (total[has] / weight[has]).astype(np.float32)
            direct[order] = means
            counts[order] = found
    empty = np.flatnonzero(counts == 0)
    if len(empty):
        if centre_rows is None:
            lats, lons = centres(cells[empty])
            fallback_rows, fallback_cols = grid.pixels_of(lats, lons)
        else:
            fallback_rows, fallback_cols = np.asarray(centre_rows)[empty], np.asarray(centre_cols)[empty]
        for i, row, col in zip(empty.tolist(), fallback_rows.tolist(), fallback_cols.tolist(), strict=True):
            direct[i] = centre_direct(raster, grid, row, col)
    return direct, counts, boxes


def legacy_near_fields(raster, grid, recipe, cells, rows, cols):
    """float64 near-field term N of each cell (centre pixel (rows, cols)) by the shared per-cell helper.

    Each block's native values and pixel centres are read once and reused by the cells in it, but
    near_field runs once per cell on (s*s,) arrays exactly as in the station path, so N is identical."""
    near = np.zeros(len(cells), dtype=np.float64)
    if not len(cells):
        return near
    lats, lons = centres(cells)
    blocks = {}
    for i, (row, col) in enumerate(zip(np.asarray(rows).tolist(), np.asarray(cols).tolist(), strict=True)):
        _, _, row0, row1, col0, col1 = block_of(grid, row, col)
        block = blocks.get((row0, col0))
        if block is None:
            values = read_native(raster, grid, row0, row1, col0, col1).reshape(-1)
            block = blocks[(row0, col0)] = (values, *block_pixel_centres(grid, row0, row1, col0, col1))
        near[i] = near_field(block[0], block[1], block[2], float(lats[i]), float(lons[i]), recipe)
    return near


def legacy_cell_values(raster, grid, config, tile, cells, rows, cols, scatter=None, kernel64=None, cost=None):
    """(float32 E, float32 r, footprint pixel counts, boxes) for cells whose centre pixel (rows, cols)
    lies in the tile core. With a cost dict, the near-field cell count and seconds are added to its
    "nearFieldCells" and "nearFieldSeconds" (measurement only; never part of a record or fingerprint)."""
    if scatter is None:
        scatter = legacy_tile_scatter(raster, grid, config, tile, kernel64)
    if config.direct == "footprint-mean":
        direct, counts, boxes = footprint_means(raster, grid, cells, rows, cols)
    else:
        direct = np.asarray([centre_direct(raster, grid, row, col) for row, col in zip(rows.tolist(), cols.tolist(), strict=True)],
                            dtype=np.float32)
        counts, boxes = np.zeros(len(cells), dtype=np.int64), np.zeros((len(cells), 4), dtype=np.int64)
    s = scatter[grid.coarse_rows(rows) - tile.cy0, grid.coarse_cols(cols) - tile.cx0]
    recipe = config.recipe
    if recipe.near == "own-block":
        started = time.perf_counter()
        near = legacy_near_fields(raster, grid, recipe, cells, rows, cols)
        if cost is not None:
            cost["nearFieldSeconds"] = cost.get("nearFieldSeconds", 0.0) + (time.perf_counter() - started)
            cost["nearFieldCells"] = cost.get("nearFieldCells", 0) + int(len(cells))
        s = s + near
    radiance = combine(direct, s)
    return radiance, ratio32(radiance), counts, boxes


def legacy_live_blocks(raster, grid, config, tile, scatter):
    """Conservative live mask over the tile's coarse blocks: the float32 sum of the largest direct value
    any centre in the block can see (every pixel within the footprint radius, and the centre pixel
    itself) and the block's scatter, against the sparse edge's radiance threshold.

    With the own-block near field the scatter bound adds fraction * C, C the block's coarse mean of
    max(v, 0): N averages K * max(v, 0) over the block and K never exceeds fraction (D-13)."""
    core = np.maximum(read_native(raster, grid, tile.row0, tile.row1, tile.col0, tile.col1), np.float32(0))
    bound = core
    if config.direct == "footprint-mean":
        rows, cols = tile_footprint_radius(grid, tile)
        window, _ = read_unwrapped(raster, grid, tile.row0 - rows, tile.row1 + rows, tile.col0 - cols, tile.col1 + cols)
        reach = maximum_filter(window, size=(2 * rows + 1, 2 * cols + 1), mode="constant", cval=0.0)
        bound = np.maximum(core, reach[rows:rows + core.shape[0], cols:cols + core.shape[1]])
    recipe = config.recipe
    if recipe.near == "own-block":
        near = recipe.fraction * coarse_means(core, grid.stride)
        if near.shape != scatter.shape:
            raise BuildError(f"{tile.id}: near-field bound and scatter cover different blocks")
        scatter = scatter + near
    threshold = np.float32(threshold_radiance(config.profile["edges"][0]) * (1 - LIVE_MARGIN))
    return combine(block_maximum(bound, grid, tile), scatter) >= threshold


def calibrated_centre(raster, lat, lon, parameters):
    """Calibrated artificial ratio at one centre: direct geodesic sum over native pixels within rmax."""
    rmax = float(parameters["rmaxKm"])
    angular = rmax / EARTH_RADIUS_KM
    dy = math.degrees(angular)
    dx = 180.0 if abs(lat) + dy >= 90 else math.degrees(math.asin(min(1.0, math.sin(angular) / math.cos(math.radians(lat)))))
    t = raster.transform
    step, height = t.a, abs(t.e)
    top, left = t.f, t.c
    lo = max(0, math.floor((top - lat - dy) / height))
    hi = min(raster.height, math.ceil((top - lat + dy) / height))
    periodic = abs(raster.width * step - 360) < step * 1.1
    width = min(raster.width, round(360 / step)) if periodic else raster.width
    columns = np.arange(math.floor((lon - dx - left) / step), math.ceil((lon + dx - left) / step), dtype=np.int64)
    columns = columns[:width] % width if periodic else columns[(columns >= 0) & (columns < width)]
    if lo >= hi or not len(columns):
        return 0.0
    grid = Grid.from_raster(raster, 1)
    total = 0.0
    rows = np.arange(lo, hi, dtype=np.float64)
    lats = (top - (rows + 0.5) * height)[:, None]
    area = EARTH_RADIUS_KM**2 * math.radians(step) * (np.sin(np.radians(lats + height / 2)) - np.sin(np.radians(lats - height / 2)))
    for segment in np.split(columns, np.flatnonzero(np.diff(columns) != 1) + 1):
        values = read_native(raster, grid, lo, hi, int(segment[0]), int(segment[-1]) + 1)
        lons = (left + (segment + 0.5) * step)[None, :]
        distance = geodesic_km(lat, lon, lats, lons)
        kernel = np.exp(-distance / parameters["L_km"]) / (1 + (distance / parameters["d0_km"])**parameters["beta"])
        inside = distance < rmax
        total += float(np.sum((np.maximum(values, 0) * area * kernel)[inside]))
    return float(parameters["k"]) * total


def block_maximum(values, grid, tile):
    rows = grid.coarse_rows(np.arange(tile.row0, tile.row1)) - tile.cy0
    cols = grid.coarse_cols(np.arange(tile.col0, tile.col1)) - tile.cx0
    row_starts = np.flatnonzero(np.diff(rows, prepend=-1))
    col_starts = np.flatnonzero(np.diff(cols, prepend=-1))
    return np.maximum.reduceat(np.maximum.reduceat(values, row_starts, axis=0), col_starts, axis=1)


def rectangle(lat_top, lat_bottom, lon_left, lon_right):
    """Densified lat/lon rectangle so edge interpretation cannot drop centres near an edge."""
    def edge(a, b):
        steps = max(1, math.ceil(abs(b - a) / DENSIFY_DEG))
        return [a + (b - a) * i / steps for i in range(steps)]
    ring = ([(lat_top, lon) for lon in edge(lon_left, lon_right)] + [(lat, lon_right) for lat in edge(lat_top, lat_bottom)]
            + [(lat_bottom, lon) for lon in edge(lon_right, lon_left)] + [(lat, lon_left) for lat in edge(lat_bottom, lat_top)])
    return h3.LatLngPoly(ring)


def candidate_cells(grid, tile, live):
    """Every H3 cell whose centre may lie in a live coarse block of this tile (a superset)."""
    s = grid.stride
    found = []

    def emit(i0, i1, j0, j1):
        cy0, cy1, cx0, cx1 = tile.cy0 + i0, tile.cy0 + i1, tile.cx0 + j0, tile.cx0 + j1
        row0, row1 = cy0 * s, grid.height if cy1 == grid.ch else cy1 * s
        col0, col1 = cx0 * s, grid.width if cx1 == grid.cw else cx1 * s
        pad_lat, pad_lon = abs(grid.e), grid.a
        north = min(90.0, grid.top + row0 * grid.e + pad_lat)
        south = max(-90.0, grid.top + row1 * grid.e - pad_lat)
        west = max(-180.0, grid.left + col0 * grid.a - pad_lon)
        east = min(180.0, grid.left + col1 * grid.a + pad_lon)
        if east > west and north > south:
            found.extend(h3i.h3shape_to_cells(rectangle(north, south, west, east), 8))

    active = {}
    for i in range(live.shape[0] + 1):
        runs = set()
        if i < live.shape[0]:
            padded = np.concatenate(([False], live[i], [False]))
            changes = np.flatnonzero(padded[1:] != padded[:-1])
            runs = set(zip(changes[0::2].tolist(), changes[1::2].tolist()))
        for run in list(active):
            if run not in runs:
                emit(active.pop(run), i, *run)
        for run in runs:
            active.setdefault(run, i)
    return unique_keys(found)


def zones_for(r, edges32):
    return (np.searchsorted(edges32, r, side="right") + 1).astype(np.uint8)


def compute_tile(config, raster, grid, tile, kernel64=None):
    """Sorted ASTR v2 records owned by the tile and their statistics."""
    edges32 = config.edges32
    started = time.perf_counter()
    if config.chain == "legacy-ladder":
        scatter = legacy_tile_scatter(raster, grid, config, tile, kernel64)
        live = legacy_live_blocks(raster, grid, config, tile, scatter)
    else:
        native = read_native(raster, grid, tile.row0, tile.row1, tile.col0, tile.col1)
        live = np.ones((tile.cy1 - tile.cy0, tile.cx1 - tile.cx0), dtype=bool)
    field_seconds = time.perf_counter() - started
    cells = candidate_cells(grid, tile, live) if live.any() else np.zeros(0, dtype=np.uint64)
    lats, lons = centres(cells)
    rows, cols = grid.pixels_of(lats, lons)
    owned = (rows >= tile.row0) & (rows < tile.row1) & (cols >= tile.col0) & (cols < tile.col1)
    owned &= (lats >= config.lat_min) & (lats <= config.lat_max)
    cells, lats, lons, rows, cols = cells[owned], lats[owned], lons[owned], rows[owned], cols[owned]
    local_rows, local_cols = rows - tile.row0, cols - tile.col0
    in_live = live[grid.coarse_rows(rows) - tile.cy0, grid.coarse_cols(cols) - tile.cx0]
    cells, lats, lons, local_rows, local_cols = (a[in_live] for a in (cells, lats, lons, local_rows, local_cols))
    footprint = {}
    near_cost = {"nearFieldCells": 0, "nearFieldSeconds": 0.0}
    if config.chain == "legacy-ladder":
        rows, cols = local_rows + tile.row0, local_cols + tile.col0
        values, r, counts, boxes = legacy_cell_values(raster, grid, config, tile, cells, rows, cols, scatter, cost=near_cost)
        if config.direct == "footprint-mean" and len(cells):
            reach_rows, reach_cols = tile_footprint_radius(grid, tile)
            inside = ((boxes[:, 0] >= rows - reach_rows) & (boxes[:, 1] <= rows + reach_rows + 1)
                      & (boxes[:, 2] >= cols - reach_cols) & (boxes[:, 3] <= cols + reach_cols + 1))
            if not inside.all():
                raise BuildError(f"{tile.id}: a footprint box exceeds the live-bound radius")
            footprint = {"footprintPixels": int(counts.sum()), "footprintFallback": int((counts == 0).sum())}
    else:
        values = np.maximum(native[local_rows, local_cols], 0).astype(np.float32)
        r = np.asarray([calibrated_centre(raster, lat, lon, config.parameters) for lat, lon in zip(lats, lons, strict=True)],
                       dtype=np.float64).astype(np.float32)
    keep = r >= edges32[0]
    records = np.zeros(int(keep.sum()), dtype=REC_V2)
    records["h3"], records["radiance"], records["r"] = cells[keep], values[keep], r[keep]
    records["zone"] = zones_for(records["r"], edges32)
    records.sort(order="h3")
    stats = {"liveBlocks": int(live.sum()), "candidates": int(len(cells)), "records": int(len(records)),
             "fieldSeconds": field_seconds, **near_cost, **footprint}
    return records, stats


class TileFields:
    """Tile-path evaluation of arbitrary cells (used by checks and parity)."""

    def __init__(self, config):
        self.config = config
        self.env = raster_env()
        self.env.__enter__()
        self.raster = open_raster(config)
        self.grid = Grid.from_raster(self.raster, config.stride)
        self.size = config.tile
        self.kernel = config.recipe.kernel64() if config.chain == "legacy-ladder" else None
        self.tiles = {(t.ty, t.tx): t for t in plan_tiles(self.grid, self.size)}

    def close(self):
        self.raster.close()
        self.env.__exit__(None, None, None)

    def evaluate(self, cells):
        cells = np.asarray(cells, dtype=np.uint64)
        lats, lons = centres(cells)
        rows, cols = self.grid.pixels_of(lats, lons)
        if np.any((rows < 0) | (rows >= self.grid.height) | (cols < 0) | (cols >= self.grid.width)):
            raise BuildError("Cell centre outside the raster")
        radiance = np.zeros(len(cells), dtype=np.float32)
        r = np.zeros(len(cells), dtype=np.float32)
        ty, tx = tile_index(self.grid, self.size, rows, cols)
        for key in sorted(set(zip(ty.tolist(), tx.tolist()))):
            tile = self.tiles[key]
            mask = (ty == key[0]) & (tx == key[1])
            if self.config.chain == "legacy-ladder":
                radiance[mask], r[mask], _, _ = legacy_cell_values(self.raster, self.grid, self.config, tile, cells[mask],
                                                                   rows[mask], cols[mask], kernel64=self.kernel)
            else:
                for i in np.flatnonzero(mask):
                    r[i] = np.float32(calibrated_centre(self.raster, lats[i], lons[i], self.config.parameters))
                    radiance[i] = np.maximum(read_native(self.raster, self.grid, rows[i], rows[i] + 1, cols[i], cols[i] + 1)[0, 0], 0)
        return radiance, r


def evaluate_cells(config, cells):
    """[(float32 radiance, float32 r)] for each cell, by the tile path."""
    fields = TileFields(config)
    try:
        radiance, r = fields.evaluate(cells)
    finally:
        fields.close()
    return [(np.float32(a), np.float32(b)) for a, b in zip(radiance, r, strict=True)]


def station_value(config, raster, grid, cell):
    """Independent station-path evaluation of one cell: (float32 radiance, float32 r)."""
    lat, lon = h3i.cell_to_latlng(int(cell))
    if config.chain == "legacy-ladder":
        _, _, radiance, r = station_field(raster, grid, config.recipe, lat, lon)
        return radiance, r
    row, col = grid.pixel_of(lat, lon)
    direct = np.maximum(read_native(raster, grid, row, row + 1, col, col + 1)[0, 0], 0)
    return np.float32(direct), np.float32(calibrated_centre(raster, lat, lon, config.parameters))


# Shards, checkpoints and the run directory ---------------------------------------------------

def shard_paths(run, tile_id):
    return Path(run) / "shards" / f"{tile_id}.rec", Path(run) / "shards" / f"{tile_id}.json"


def shard_state(config, run, tile, fingerprint=None):
    """('valid', meta) or (reason, None). Valid means matching fingerprint, bounds, size and hash."""
    rec, meta_path = shard_paths(run, tile.id)
    if not meta_path.exists():
        return "missing", None
    try:
        meta = json.loads(meta_path.read_text())
    except (OSError, ValueError):
        return "corrupt-checkpoint", None
    if meta.get("fingerprint") != (fingerprint or config.fingerprint()) or meta.get("core") != tile.bounds():
        return "incompatible", None
    if not rec.exists() or rec.stat().st_size != meta["records"] * RECORD_BYTES:
        return "size-mismatch", None
    if sha256_file(rec) != meta["sha256"]:
        return "hash-mismatch", None
    return "valid", meta


def fsync_write(path, data):
    with open(path, "wb") as stream:
        stream.write(data)
        stream.flush()
        os.fsync(stream.fileno())


def peak_rss_bytes():
    peak = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return int(peak if sys.platform == "darwin" else peak * 1024)


def build_tile_job(job):
    """Compute one tile, then atomically publish its shard and checkpoint."""
    config, run, tile, fingerprint = job
    started = time.perf_counter()
    scratch = Path(run) / "scratch" / f"w{os.getpid()}"
    scratch.mkdir(parents=True, exist_ok=True)
    try:
        with raster_env(), open_raster(config) as raster:
            grid = Grid.from_raster(raster, config.stride)
            records, stats = compute_tile(config, raster, grid, tile)
    except NodataError as error:
        raise BuildError(f"{tile.id}: {error}") from error
    data = records.tobytes()
    rec, meta_path = shard_paths(run, tile.id)
    temporary = scratch / f"{tile.id}.rec"
    fsync_write(temporary, data)
    os.replace(temporary, rec)
    meta = {
        "tile": tile.id, "fingerprint": fingerprint, "core": tile.bounds(), "records": len(records),
        "firstKey": f"{int(records['h3'][0]):x}" if len(records) else None,
        "lastKey": f"{int(records['h3'][-1]):x}" if len(records) else None,
        "sha256": sha256(data).hexdigest(), "bytes": len(data), **stats,
        "seconds": time.perf_counter() - started, "peakRssBytes": peak_rss_bytes(), "pid": os.getpid(),
    }
    temporary = scratch / f"{tile.id}.json"
    fsync_write(temporary, (json.dumps(meta, indent=2) + "\n").encode())
    os.replace(temporary, meta_path)
    return meta


def worker_init():
    for name in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS", "VECLIB_MAXIMUM_THREADS"):
        os.environ[name] = "1"
    signal.signal(signal.SIGINT, signal.SIG_IGN)


def prepare_run(config, run):
    if config.raster is None or sha256_file(config.raster) != config.raster_sha256:
        raise BuildError("Raster SHA-256 does not match the configuration")
    run = Path(run)
    fingerprint = config.fingerprint()
    marker = run / "run.json"
    if marker.exists():
        existing = json.loads(marker.read_text())
        if existing.get("fingerprint") != fingerprint:
            raise BuildError(f"{run} holds checkpoints for other inputs ({existing.get('fingerprint', '?')[:12]}); "
                             "use a new run directory")
    else:
        run.mkdir(parents=True, exist_ok=True)
        fsync_write(run / "run.json.partial", (json.dumps({"fingerprint": fingerprint, "config": config.describe(),
                                                            "created": datetime.now(timezone.utc).isoformat()},
                                                           indent=2, default=str) + "\n").encode())
        os.replace(run / "run.json.partial", marker)
    (run / "shards").mkdir(exist_ok=True)
    (run / "scratch").mkdir(exist_ok=True)
    return fingerprint


def build(config, run, workers=1, tiles=None, isolate=False):
    """Build every missing or invalid shard; valid matching shards are reused, never recomputed."""
    fingerprint = prepare_run(config, run)
    all_tiles = plan_tiles_for(config)
    selected = all_tiles if tiles is None else [t for t in all_tiles if t.id in set(tiles)]
    if tiles is not None and len(selected) != len(set(tiles)):
        raise BuildError("Unknown tile id requested")
    todo, reused, states = [], [], {}
    for tile in selected:
        state, _ = shard_state(config, run, tile, fingerprint)
        states[tile.id] = state
        if state == "valid":
            reused.append(tile.id)
        else:
            todo.append(tile)
            for path in shard_paths(run, tile.id):
                path.unlink(missing_ok=True)
    metas = []
    jobs = [(config, Path(run), tile, fingerprint) for tile in todo]
    if workers == 1 and not isolate:
        metas = [build_tile_job(job) for job in jobs]
    elif jobs:
        context = multiprocessing.get_context("spawn")
        options = {"max_tasks_per_child": 1} if isolate else {}
        with ProcessPoolExecutor(max_workers=workers, mp_context=context, initializer=worker_init, **options) as pool:
            futures = [pool.submit(build_tile_job, job) for job in jobs]
            try:
                for future in as_completed(futures):
                    metas.append(future.result())
            except Exception as error:
                for future in futures:
                    future.cancel()
                raise BuildError(f"Tile build failed: {error}") from error
    shutil.rmtree(Path(run) / "scratch", ignore_errors=True)
    (Path(run) / "scratch").mkdir(exist_ok=True)
    return {"built": sorted(meta["tile"] for meta in metas), "reused": sorted(reused),
            "states": states, "metas": {meta["tile"]: meta for meta in metas}}


# Streaming merge -------------------------------------------------------------------------------

class ShardReader:
    """Reads a sorted shard in chunks, opening the file only while refilling."""

    def __init__(self, path, count, chunk, name):
        self.path, self.count, self.chunk, self.name = path, count, chunk, name
        self.offset = 0
        self.last = None
        self.buffer = np.zeros(0, dtype=REC_V2)
        self.refill()

    def refill(self):
        n = min(self.chunk, self.count - self.offset)
        if n <= 0:
            self.buffer = np.zeros(0, dtype=REC_V2)
            return
        with open(self.path, "rb") as stream:
            stream.seek(self.offset * RECORD_BYTES)
            data = stream.read(n * RECORD_BYTES)
        if len(data) != n * RECORD_BYTES:
            raise BuildError(f"Shard {self.name} is truncated")
        buffer = np.frombuffer(data, dtype=REC_V2).copy()
        keys = buffer["h3"]
        if np.any(keys[1:] <= keys[:-1]) or (self.last is not None and keys[0] <= self.last):
            raise BuildError(f"Shard {self.name} is not strictly sorted")
        self.offset += n
        self.last = keys[-1]
        self.buffer = buffer

    def exhausted(self):
        return not len(self.buffer) and self.offset >= self.count

    def take_upto(self, key):
        index = int(np.searchsorted(self.buffer["h3"], key, side="right"))
        taken = self.buffer[:index]
        self.buffer = self.buffer[index:]
        if not len(self.buffer):
            self.refill()
        return taken


def merge(config, run, out, tiles=None, memory=256 * 1024**2):
    """Deterministic unsigned-H3 k-way merge of verified shards into one ASTR v2 file."""
    out = Path(out)
    fingerprint = config.fingerprint()
    marker = Path(run) / "run.json"
    if not marker.exists() or json.loads(marker.read_text()).get("fingerprint") != fingerprint:
        raise BuildError("Run directory does not match the configuration")
    selected = plan_tiles_for(config)
    if tiles is not None:
        selected = [t for t in selected if t.id in set(tiles)]
    readers = []
    for tile in selected:
        state, meta = shard_state(config, run, tile, fingerprint)
        if state != "valid":
            raise BuildError(f"Shard {tile.id} is {state}; resume the build first")
        if meta["records"]:
            readers.append((tile.id, meta))
    chunk = max(256, memory // (max(1, len(readers)) * RECORD_BYTES))
    readers = [ShardReader(shard_paths(run, name)[0], meta["records"], chunk, name) for name, meta in readers]
    temporary = out.with_name(out.name + ".partial")
    out.parent.mkdir(parents=True, exist_ok=True)
    total, last = 0, None
    try:
        with open(temporary, "wb") as stream:
            stream.write(HEADER.pack(MAGIC, 2, 0))
            readers = [reader for reader in readers if not reader.exhausted()]
            while readers:
                frontier = min(reader.buffer["h3"][-1] for reader in readers)
                batch = np.concatenate([reader.take_upto(frontier) for reader in readers])
                batch = batch[np.argsort(batch["h3"], kind="stable")]
                keys = batch["h3"]
                if np.any(keys[1:] <= keys[:-1]) or (last is not None and keys[0] <= last):
                    raise BuildError("Duplicate H3 key across shards (ownership violated)")
                batch.tofile(stream)
                total += len(batch)
                last = keys[-1]
                readers = [reader for reader in readers if not reader.exhausted()]
            stream.seek(0)
            stream.write(HEADER.pack(MAGIC, 2, total))
            stream.flush()
            os.fsync(stream.fileno())
        if read_header(temporary) != (2, total):
            raise BuildError("Merged header does not match its records")
        os.replace(temporary, out)
    finally:
        temporary.unlink(missing_ok=True)
    return total


# Release checks --------------------------------------------------------------------------------

def check_release(path, config, *, tiles=None, evaluate=True, audit=200, seed=14015, chunk=1 << 20, hole_cells=False):
    """Validate a built release. Returns {"ok", "count", "byteSize", "histogram", "checks"} and, with
    hole_cells, the full list of flagged hole cells under "holeCells"."""
    checks = {}

    def note(name, passed, **detail):
        checks[name] = {"passed": bool(passed), **detail}

    report = {"ok": False, "count": None, "byteSize": Path(path).stat().st_size, "histogram": {}, "checks": checks}
    try:
        version, count = read_header(path)
    except ReleaseFormatError as error:
        note("header", False, error=str(error))
        return report
    note("header", version == 2, version=version, count=count, byteSize=report["byteSize"])
    report["count"] = count
    records = open_records(path)
    edges32, profile = config.edges32, config.profile
    sorted_ok, bad, padding, last = True, 0, 0, None
    histogram = np.zeros(profile["maxZone"] + 2, dtype=np.int64)
    for start in range(0, count, chunk):
        block = records[start:start + chunk]
        keys = block["h3"]
        if np.any(keys[1:] <= keys[:-1]) or (last is not None and keys[0] <= last):
            sorted_ok = False
        last = keys[-1]
        zone, r, radiance = block["zone"], block["r"], block["radiance"]
        invalid = (~np.isfinite(r)) | (~np.isfinite(radiance)) | (r < 0) | (radiance < 0)
        invalid |= (zone != zones_for(r, edges32)) | (r < edges32[0]) | (zone > profile["maxZone"])
        bad += int(invalid.sum())
        padding += int(np.any(block.view(np.uint8).reshape(-1, RECORD_BYTES)[:, 17:], axis=1).sum())
        histogram += np.bincount(np.minimum(zone, profile["maxZone"] + 1), minlength=len(histogram))
    note("sorted", sorted_ok)
    note("records", bad == 0 and padding == 0, invalid=bad, nonzeroPadding=padding,
         rule="zone = float32 ladder of r; every stored r reaches the sparse edge; finite, non-negative")
    report["histogram"] = {str(z): int(histogram[z]) for z in range(1, profile["maxZone"] + 1)}
    # Contiguous: a strided memmap column makes every searchsorted copy all keys (plan 14-15 global build).
    keys = np.ascontiguousarray(records["h3"]) if sorted_ok else np.sort(np.asarray(records["h3"]))

    grid = None
    owner_tiles = None
    if config.raster is not None:
        with raster_env(), open_raster(config) as raster:
            grid = Grid.from_raster(raster, config.stride)
        owner_tiles = {(t.ty, t.tx): t.id for t in plan_tiles(grid, config.tile)}
    allowed = None if tiles is None else set(tiles)

    def in_domain(lats, lons):
        inside = (lats >= config.lat_min) & (lats <= config.lat_max)
        if grid is not None:
            rows, cols = grid.pixels_of(lats, lons)
            inside &= (rows >= 0) & (rows < grid.height) & (cols >= 0) & (cols < grid.width)
        if allowed is not None:
            rows, cols = grid.pixels_of(lats, lons)
            ty, tx = tile_index(grid, config.tile, rows, cols)
            inside &= np.asarray([owner_tiles.get((a, b)) in allowed for a, b in zip(ty.tolist(), tx.tolist(), strict=True)], dtype=bool)
        return inside

    outside = 0
    first_outside = None
    for start in range(0, count, chunk):
        lats, lons = centres(records["h3"][start:start + chunk])
        inside = in_domain(lats, lons)
        outside += int((~inside).sum())
        if first_outside is None and not inside.all():
            first_outside = f"{int(records['h3'][start + int(np.argmin(inside))]):x}"
    note("coverage", outside == 0, outsideCount=outside, firstOutside=first_outside,
         rule=f"{COVERAGE_RULE} in [{config.lat_min}, {config.lat_max}]" + ("" if allowed is None else " and owned by a built tile"))

    def stored(cells):
        cells = np.asarray(cells, dtype=np.uint64)
        index = np.minimum(np.searchsorted(keys, cells), max(0, len(keys) - 1))
        return (len(keys) > 0) & (keys[index] == cells) if len(keys) else np.zeros(len(cells), dtype=bool)

    absent = set()
    for start in range(0, count, chunk):
        peers = []
        for cell in records["h3"][start:start + chunk].tolist():
            peers.extend(h3i.grid_disk(cell, 1))
        peers = unique_keys(peers)
        absent.update(peers[~stored(peers)].tolist())
    absent = np.asarray(sorted(absent), dtype=np.uint64)
    if len(absent):
        lats, lons = centres(absent)
        absent = absent[in_domain(lats, lons)]

    next_edge = edges32[1] if len(edges32) > 1 else np.float32(np.inf)
    flagged = []
    for cell in absent.tolist():
        peers = np.asarray([p for p in h3i.grid_disk(cell, 1) if p != cell], dtype=np.uint64)
        index = np.searchsorted(keys, peers)
        present = (index < len(keys)) & (keys[np.minimum(index, len(keys) - 1)] == peers)
        if present.sum() >= 5 and np.min(records["r"][index[present]]) >= next_edge:
            flagged.append(f"{cell:x}")
    # Owner ruling at the 14-15 Task 3 checkpoint (2026-12-10): a flagged cell passes only when the independent
    # station path puts it below the sparse edge and agrees float32-exactly with the tile path.
    dark, failures, diagnosis = _verify_dark(config, flagged, records)
    holes = [failure["h3"] for failure in failures]
    footprints = Counter(row["footprint"] for row in diagnosis)
    note("holes", not holes, count=len(holes), examples=holes[:10], failures=failures, flagged=len(flagged),
         verifiedDark=len(dark), absentNeighbours=int(len(absent)),
         rule=("no absent in-coverage cell with >= 5 stored neighbours whose minimum r reaches the next edge, "
               "other than a verified dark cell (" + VERIFIED_DARK_RULE + ")"))
    report["verifiedDarkCells"] = {"count": len(dark), "rule": VERIFIED_DARK_RULE,
                                   "zeroFootprint": footprints["zero"], "litFootprint": footprints["lit"],
                                   "noPixelCentre": footprints["no-pixel-centre"], "cells": dark, "diagnosis": diagnosis}
    if hole_cells:
        report["holeCells"] = holes

    if evaluate and len(absent):
        _, values = _evaluate_absent(config, absent)
        violations = absent[values >= edges32[0]]
        note("perimeter", not len(violations), evaluated=int(len(absent)), violations=int(len(violations)),
             examples=[f"{int(c):x}" for c in violations[:10]], maxAbsentR=float(values.max()),
             rule="every absent ring-1 neighbour of a stored cell evaluates below the sparse edge")
    elif evaluate:
        note("perimeter", True, evaluated=0)
    else:
        note("perimeter", True, skipped=True)

    if audit:
        passed, detail = _audit(config, keys, records, audit, seed, in_domain)
        note("audit", passed, **detail)
    report["ok"] = all(check["passed"] for check in checks.values())
    return report


def footprint_pixel_values(raster, grid, cell):
    """float32 max(v, 0) of the footprint rule's pixel set of one cell: the in-raster native pixels of its box
    (cell_pixel_box) whose centre lies in the cell, in ascending (row, column) order. Empty when the cell holds
    no pixel centre (the footprint rule then falls back to the centre pixel)."""
    row0, row1, col0, col1 = cell_pixel_box(grid, int(cell))
    values, valid = read_unwrapped(raster, grid, row0, row1, col0, col1)
    ii, jj = np.nonzero(valid)
    lats, lons = pixel_centres(grid, row0 + ii, unwrap_columns(grid, col0 + jj))
    inside = cells_of_pixels(lats, lons) == np.uint64(int(cell))
    return values[ii[inside], jj[inside]]


def _verify_dark(config, cells, records):
    """Independent verification of flagged hole cells: (verified dark ids, failures, diagnosis of verified cells).

    Each cell's tile-path value (the builder's TileFields evaluation) is compared with the station path
    (station_value, zone_legacy_recipe.station_field). A cell is verified dark only when the two are float32-identical
    in radiance and r and r is below the sparse edge. Without the raster, or outside the legacy-ladder chain (whose
    station path is the independent one), no cell can be verified and every flagged cell fails."""
    if not cells:
        return [], [], []
    if config.raster is None or config.chain != "legacy-ladder":
        return [], [{"h3": cell, "reason": "not verifiable without the raster and the legacy station path"}
                    for cell in cells], []
    ints = [int(cell, 16) for cell in cells]
    tile_radiance, tile_r = _evaluate_absent(config, np.asarray(ints, dtype=np.uint64))
    edge = config.edges32[0]
    verified, failures, values = [], [], {}
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, config.stride)
        for i, (cell, value) in enumerate(zip(cells, ints, strict=True)):
            radiance, r = station_value(config, raster, grid, value)
            radiance, r = np.float32(radiance), np.float32(r)
            identical = bool(radiance == np.float32(tile_radiance[i]) and r == np.float32(tile_r[i]))
            pixels = footprint_pixel_values(raster, grid, value)
            category = "no-pixel-centre" if not len(pixels) else ("zero" if bool(np.all(pixels <= 0)) else "lit")
            entry = {"footprint": category, "tileRadiance": float(tile_radiance[i]), "tileR": float(tile_r[i]),
                     "stationRadiance": float(radiance), "stationR": float(r), "pathsIdentical": identical}
            if not identical:
                failures.append({"h3": cell, "reason": "paths differ", **entry})
            elif not r < edge:
                failures.append({"h3": cell, "reason": "station r at or above the sparse edge", **entry})
            else:
                verified.append(cell)
                values[cell] = entry
    diagnosis = cell_components(config, [int(cell, 16) for cell in verified], records) if verified else []
    for row in diagnosis:
        row.update(values[row["h3"]])
    return verified, failures, diagnosis


def release_checks_sha256():
    """SHA-256 of the release-check source (check_release, _audit, _verify_dark, footprint_pixel_values)."""
    import inspect

    source = "".join(inspect.getsource(f) for f in (check_release, _audit, _verify_dark, footprint_pixel_values))
    return sha256(source.encode()).hexdigest()


def injected_hole_check(config, path, scratch):
    """Remove the highest-r record of a built file (a lit footprint surrounded by stored cells) and run the holes
    rule on the result: independent verification must not excuse it. The scratch copy is removed."""
    records = np.array(open_records(path))
    if not len(records):
        raise BuildError("No record to remove")
    position = int(np.argmax(records["r"]))
    cell = int(records["h3"][position])
    scratch = Path(scratch)
    try:
        with open(scratch, "wb") as stream:
            stream.write(HEADER.pack(MAGIC, 2, len(records) - 1))
            np.delete(records, position).tofile(stream)
        report = check_release(scratch, config, evaluate=False, audit=0, hole_cells=True)
    finally:
        scratch.unlink(missing_ok=True)
    with raster_env(), open_raster(config) as raster:
        values = footprint_pixel_values(raster, Grid.from_raster(raster, config.stride), cell)
    return {"method": "the highest-r record of the pilot release removed, then check_release holes (no perimeter, no audit)",
            "h3": f"{cell:x}", "removedR": float(records["r"][position]), "footprintPixels": int(len(values)),
            "maxPixelInCell": float(values.max()) if len(values) else None,
            "flagged": f"{cell:x}" in report["holeCells"] or f"{cell:x}" in report["verifiedDarkCells"]["cells"],
            "verifiedDark": f"{cell:x}" in report["verifiedDarkCells"]["cells"],
            "reason": next((f["reason"] for f in report["checks"]["holes"]["failures"] if f["h3"] == f"{cell:x}"), None),
            "holesPassed": report["checks"]["holes"]["passed"], "holesCount": report["checks"]["holes"]["count"]}


def _evaluate_absent(config, cells):
    fields = TileFields(config)
    try:
        return fields.evaluate(cells)
    finally:
        fields.close()


def _audit(config, keys, records, size, seed, in_domain):
    """Independent station-path sample: stored cells and random in-domain centres."""
    rng = np.random.default_rng(seed)
    sample = []
    if len(keys):
        sample.extend(int(k) for k in keys[rng.integers(0, len(keys), size // 2)])
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, config.stride)
        south, north = max(config.lat_min, grid.bottom), min(config.lat_max, grid.top)
        west, east = grid.left, grid.left + grid.width * grid.a
        attempts = 0
        while len(sample) < size and attempts < size * 200:
            attempts += 1
            lat = math.degrees(math.asin(rng.uniform(math.sin(math.radians(south)), math.sin(math.radians(north)))))
            lon = rng.uniform(max(-180.0, west), min(180.0, east))
            cell = h3i.latlng_to_cell(lat, lon, 8)
            clat, clon = h3i.cell_to_latlng(cell)
            if in_domain(np.asarray([clat]), np.asarray([clon]))[0]:
                sample.append(cell)
        mismatches = []
        for cell in sorted(set(sample)):
            radiance, r = station_value(config, raster, grid, cell)
            index = int(np.searchsorted(keys, np.uint64(cell)))
            present = index < len(keys) and int(keys[index]) == cell
            expected = bool(r >= config.edges32[0])
            if present != expected or (present and (records["r"][_position(records, cell)] != r
                                                     or records["radiance"][_position(records, cell)] != radiance)):
                mismatches.append(f"{cell:x}")
    return not mismatches, {"sampled": len(set(sample)), "mismatches": len(mismatches), "examples": mismatches[:10],
                            "method": "independent station path at seeded random stored and in-domain centres"}


def _position(records, cell):
    return int(np.searchsorted(records["h3"], np.uint64(cell)))


# Planning and resource measurement -------------------------------------------------------------

def global_block_maximum(config):
    """Per coarse block maximum of max(v, 0) over the whole raster, and the production float32 coarse means
    (apply_skyglow's strip-wise block mean, leftover rows and columns excluded), in one pass for planning."""
    s = config.stride
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, s)
        out = np.zeros((grid.ch, grid.cw), dtype=np.float32)
        coarse = np.zeros((grid.ch, grid.cw), dtype=np.float32)
        rows = s * 20
        for start in range(0, grid.height, rows):
            data = np.maximum(checked(raster.read(1, window=rasterio.windows.Window(0, start, grid.width, min(rows, grid.height - start))), grid), 0)
            usable = (data.shape[0] // s) * s
            if usable:
                coarse[start // s:start // s + usable // s] = data[:usable, :grid.cw * s].reshape(usable // s, s, grid.cw, s).mean(axis=(1, 3))
            for i, row in enumerate(range(start, start + data.shape[0])):
                cy = min(row // s, grid.ch - 1)
                line = data[i, :grid.cw * s].reshape(grid.cw, s).max(axis=1)
                line[-1] = max(line[-1], data[i, grid.cw * s:].max(initial=0))
                np.maximum(out[cy], line, out=out[cy])
    return grid, out, coarse


def planning_live(config, grid, blockmax, coarse, scatter):
    """Planning estimate of the live coarse blocks: block maximum (3 x 3 block neighbourhood for the footprint
    mean) plus the production scatter, plus fraction times the coarse mean for the own-block near field."""
    threshold = threshold_radiance(config.profile["edges"][0])
    if config.direct == "footprint-mean":
        # A footprint reaches at most one block beyond its centre's block at production resolution.
        blockmax = maximum_filter(blockmax, size=3, mode=["constant", "wrap" if grid.periodic else "constant"])
    estimate = blockmax + scatter
    recipe = config.recipe
    if recipe.near == "own-block":
        estimate = estimate + np.float32(recipe.fraction) * coarse
    return estimate >= np.float32(threshold * (1 - LIVE_MARGIN))


def plan(config, out_path=None):
    """Tile layout and live-block estimate from the production FFT scatter (planning only)."""
    from zone_fallback_evaluation import production_scatter

    started = time.perf_counter()
    grid, blockmax, coarse = global_block_maximum(config)
    # The production scatter depends on neither the direct-term nor the near-field rule: production_scatter keys
    # its per-raster cache on the v1 recipe (centre pixel, no near field) and reads only the configured raster.
    scatter = production_scatter(config.recipe, config.raster)
    live = planning_live(config, grid, blockmax, coarse, scatter)
    tiles = plan_tiles(grid, config.tile)
    per_tile = {t.id: int(live[t.cy0:t.cy1, t.cx0:t.cx1].sum()) for t in tiles}
    document = {
        "fingerprint": config.fingerprint(), "grid": grid.describe(), "tiles": len(tiles),
        "tilesWithLiveBlocks": sum(1 for v in per_tile.values() if v), "liveBlocks": int(live.sum()),
        "coarseBlocks": int(live.size), "liveBlocksPerTile": per_tile, "seconds": time.perf_counter() - started,
        "method": ("block max of native radiance (3 x 3 block neighbourhood for the footprint mean) plus the production "
                   "float32 FFT scatter, plus fraction times the production coarse mean for the own-block near field "
                   "(estimate; the build recomputes exactly)"),
    }
    if out_path is not None:
        Path(out_path).parent.mkdir(parents=True, exist_ok=True)
        Path(out_path).write_text(json.dumps(document, indent=2) + "\n")
    return document


def tile_at(config, lat, lon):
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, config.stride)
    row, col = grid.pixel_of(lat, lon)
    ty, tx = tile_index(grid, config.tile, np.asarray([row]), np.asarray([col]))
    return f"t{int(ty[0]):03d}-{int(tx[0]):03d}"


def directory_bytes(path):
    return sum(p.stat().st_size for p in Path(path).rglob("*") if p.is_file())


def release_digest(path):
    records = open_records(path)
    return {"sha256": sha256_file(path), "count": int(len(records)),
            "indexSha256": sha256(build_index(records)).hexdigest(), "crcSha256": sha256(build_crc(path)).hexdigest(),
            "sortedKeys": bool(np.all(records["h3"][1:] > records["h3"][:-1])) if len(records) > 1 else True}


def cell_components(config, cells, records=None, shipped=None):
    """Station-path components of each cell for review: centre and footprint direct terms, footprint
    pixels and their maximum, scatter, near field (None when the field has no near-field term), r, and
    (given records) stored neighbours and their minimum r."""
    from zone_legacy_recipe import station_footprint, station_near_field, station_scatter
    from zone_reference_locations import stored as shipped_status

    keys = None if records is None else np.ascontiguousarray(records["h3"])
    rows_out = []
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, config.stride)
        kernel = config.recipe.kernel64()
        for cell in [int(c) for c in cells]:
            lat, lon = h3i.cell_to_latlng(cell)
            row, col = grid.pixel_of(lat, lon)
            direct, pixels = station_footprint(raster, grid, cell)
            members = footprint_pixel_values(raster, grid, cell)
            scatter = station_scatter(raster, grid, config.recipe, *grid.coarse_of(row, col), kernel)
            near = station_near_field(raster, grid, config.recipe, lat, lon) if config.recipe.near == "own-block" else None
            _, _, radiance, r = station_field(raster, grid, config.recipe, lat, lon, kernel)
            entry = {"h3": f"{cell:x}", "lat": round(lat, 4), "lon": round(lon, 4),
                     "centreDirect": float(centre_direct(raster, grid, row, col)),
                     "footprintDirect": None if direct is None else float(direct), "pixelsInCell": int(pixels),
                     "maxPixelInCell": float(members.max()) if len(members) else None,
                     "scatter": scatter, "nearField": near, "radiance": float(radiance), "r": float(r),
                     "storedBySparseEdge": bool(r >= config.edges32[0])}
            if keys is not None:
                peers = np.asarray([p for p in h3i.grid_disk(cell, 1) if p != cell], dtype=np.uint64)
                index = np.minimum(np.searchsorted(keys, peers), max(0, len(keys) - 1))
                present = (keys[index] == peers) if len(keys) else np.zeros(len(peers), dtype=bool)
                position = int(np.searchsorted(keys, np.uint64(cell)))
                entry.update({"storedNeighbours": int(present.sum()),
                              "minNeighbourR": float(records["r"][index[present]].min()) if present.any() else None,
                              "storedInRelease": bool(position < len(keys) and keys[position] == cell)})
            if shipped is not None:
                status = shipped_status(shipped, f"{cell:x}")
                entry.update({"shippedStored": status["status"] == "stored", "shippedZone": status.get("zone")})
            rows_out.append(entry)
    return rows_out


def shipped_records():
    """The shipped legacy release, if present and matching its pinned hash (for review only)."""
    from zone_reference_locations import RELEASE, RELEASE_SHA

    if not RELEASE.exists() or sha256_file(RELEASE) != RELEASE_SHA:
        return None
    return open_records(RELEASE)


PILOT_SITES = {
    "urban": ("New York", 40.7128, -74.0060),
    "dark": ("Central Australia", -25.0, 133.0),
    "highLatitude": ("Hammerfest, includes the 75N coverage edge", 70.6634, 23.6821),
    "antimeridian": ("Suva, Fiji", -18.1416, 178.4419),
}


def interrupted_run(config, run, tiles, workers, checkpoints=2):
    """Start a build in a subprocess, SIGKILL its process group once `checkpoints` shards are published
    (so the resume has both a shard to corrupt and one to reuse), return whether it finished first."""
    command = [sys.executable, str(Path(__file__).resolve()), "shards", "--run-dir", str(run),
               "--tiles", ",".join(tiles), "--workers", str(workers), "--tile", str(config.tile)]
    process = subprocess.Popen(command, cwd=Path(__file__).parent, start_new_session=True,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    deadline = time.monotonic() + 1800
    while time.monotonic() < deadline and process.poll() is None:
        if len(list((Path(run) / "shards").glob("*.json"))) >= min(checkpoints, max(1, len(tiles) - 1)):
            break
        time.sleep(0.05)
    finished_before_kill = process.poll() is not None
    if not finished_before_kill:
        os.killpg(process.pid, signal.SIGKILL)
    process.wait()
    return finished_before_kill


def station_parity_method(fallback_path):
    """stationParity method text, naming the fallback evaluation whose station values are the reference."""
    return (f"builder tile path at the station centres versus the station path values in {Path(fallback_path).name} "
            "(stationValues, float32 radiance and r)")


def pilot_identity(config, fallback_path, evaluation):
    """Top-level identity of a pilot record: inputs, field and builder."""
    path = Path(fallback_path)
    return {
        "selectedProfile": config.profile["id"], "modelVersion": config.model_version, "chain": config.chain,
        "recipe": config.recipe.describe()["id"] if config.chain == "legacy-ladder" else None,
        "vnlYear": config.provenance.get("vnlYear"),
        "preregistrationCommit": config.provenance.get("preregistrationCommit"),
        "preregistrationVersion": config.provenance.get("preregistrationVersion"),
        "calibrationReportSha256": config.provenance.get("calibrationReportSha256"),
        "fallbackEvaluation": {"path": str(path.relative_to(ROOT)) if path.is_relative_to(ROOT) else str(path),
                               "sha256": config.provenance.get("fallbackEvaluationSha256"),
                               "stationValuesSha256": evaluation["stationValues"]["sha256"]},
        "rasterSha256": config.raster_sha256, "vnlGzipSha256": config.provenance.get("vnlGzipSha256"),
        "fingerprint": config.fingerprint(), "algorithm": ALGORITHM_VERSION,
    }


def last_commit(path):
    """The commit that last wrote path, or None when the file differs from HEAD or is not tracked."""
    relative = str(Path(path).resolve().relative_to(ROOT))
    try:
        if subprocess.run(["git", "diff", "--quiet", "HEAD", "--", relative], cwd=ROOT).returncode != 0:
            return None
        commit = subprocess.check_output(["git", "log", "-1", "--format=%H", "--", relative], cwd=ROOT, text=True).strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    return commit or None


def previous_pilot_record(config, previous, previous_sha, commit, outputs, pilot_records, hole_cells, verified_dark=()):
    """The replaced pilot, identified by its SHA-256 and commit, with its flagged hole cells re-evaluated on
    this field (and marked when this pilot verifies them as dark). No raster hash is copied from the
    replaced record."""
    field_label = previous.get("recipe") or PREVIOUS_PILOT_FIELDS.get(previous.get("algorithm"))
    record = {"sha256": previous_sha, "commit": commit, "status": previous.get("status"),
              "fingerprint": previous.get("fingerprint"), "algorithm": previous.get("algorithm"), "field": field_label,
              "holes": previous.get("checks", {}).get("holes", {}).get("count"),
              "histogram": previous.get("histogram"),
              "recordCount": previous.get("parity", {}).get("outputs", {}).get("serial", {}).get("count"),
              "estimatedRecords": previous.get("resources", {}).get("global", {}).get("estimatedRecords")}
    if record["recordCount"] and record["estimatedRecords"]:
        record["recordEstimateCrossCheck"] = {
            "method": "previous global estimate scaled by this pilot's record count over the previous pilot's (same four tiles)",
            "pilotRecordRatio": outputs["serial"]["count"] / record["recordCount"],
            "estimatedRecords": int(record["estimatedRecords"] * outputs["serial"]["count"] / record["recordCount"]),
            "note": "the budget's own estimate uses the planning pass's 3 x 3 dilated live blocks and is the conservative bound"}
    flagged = (previous.get("holesDiagnosis") or {}).get("cells", [])
    if flagged:
        revisited = cell_components(config, [h3.str_to_int(c["h3"]) for c in flagged], pilot_records)
        for entry, before in zip(revisited, flagged, strict=True):
            entry["previousR"] = before["r"]
            entry["stillHole"] = entry["h3"] in set(hole_cells)
            entry["verifiedDark"] = entry["h3"] in set(verified_dark)
        zones = Counter(int(zones_for(np.asarray([e["r"]], dtype=np.float32), config.edges32)[0]) if e["storedInRelease"] else 1
                        for e in revisited)
        record["revisitedHoles"] = {
            "method": ("the previous pilot's flagged cells evaluated by the station path on this pilot's field "
                       "(including the near-field term) and looked up in this pilot's release"),
            "count": len(revisited), "nowStored": sum(e["storedInRelease"] for e in revisited),
            "stillAbsent": sum(not e["storedInRelease"] for e in revisited),
            "stillHoles": sum(e["stillHole"] for e in revisited),
            "verifiedDark": sum(e["verifiedDark"] for e in revisited),
            "zones": {str(z): zones[z] for z in sorted(zones)},
            "rRange": [min(e["r"] for e in revisited), max(e["r"] for e in revisited)],
            "cells": revisited,
        }
    return record


def pilot(config, workers, tiles=None, out=EVIDENCE / "build-pilot.json", keep=False):
    """Serial, parallel and interrupted/resumed pilot of representative tiles."""
    from zone_fallback_evaluation import OUTPUT as FALLBACK

    disk_before = shutil.disk_usage(BUILD_ROOT.parent if BUILD_ROOT.parent.exists() else ROOT).free
    if disk_before < 5 * 1024**3:
        raise BuildError("The pilot needs at least 5 GiB free")
    previous = json.loads(out.read_text()) if Path(out).exists() else None
    previous_sha = sha256_file(out) if previous is not None else None
    previous_commit = last_commit(out) if previous is not None else None
    sites = {name: (label, lat, lon, tile_at(config, lat, lon)) for name, (label, lat, lon) in PILOT_SITES.items()}
    tiles = tiles or sorted({site[3] for site in sites.values()})
    base = BUILD_ROOT / "pilot" / config.fingerprint()[:16]
    shutil.rmtree(base, ignore_errors=True)
    outputs, runs = {}, {}

    started = time.perf_counter()
    serial = build(config, base / "serial", workers=1, tiles=tiles, isolate=True)
    serial_wall = time.perf_counter() - started
    started = time.perf_counter()
    parallel = build(config, base / "parallel", workers=workers, tiles=tiles, isolate=False)
    parallel_wall = time.perf_counter() - started

    resumed_run = base / "resumed"
    prepare_run(config, resumed_run)
    completed_by_subprocess = interrupted_run(config, resumed_run, tiles, workers)
    before = {}
    for tile in [t for t in plan_tiles_for(config) if t.id in tiles]:
        before[tile.id] = shard_state(config, resumed_run, tile)[0]
    partial_files = [str(p.relative_to(resumed_run)) for p in (resumed_run / "scratch").rglob("*") if p.is_file()]
    corrupted = None
    valid_before = sorted(t for t, s in before.items() if s == "valid")
    if valid_before:
        corrupted = valid_before[0]
        with open(shard_paths(resumed_run, corrupted)[0], "ab") as stream:
            stream.write(b"\0")
    started = time.perf_counter()
    resumed = build(config, resumed_run, workers=workers, tiles=tiles)
    resume_wall = time.perf_counter() - started
    expected_rebuild = sorted(t for t in tiles if before[t] != "valid" or t == corrupted)

    merges = {}
    for name, run in (("serial", base / "serial"), ("parallel", base / "parallel"), ("resumed", resumed_run)):
        target = base / f"pilot-{name}.bin"
        started = time.perf_counter()
        merge(config, run, target, tiles=tiles)
        merges[name] = time.perf_counter() - started
        outputs[name] = release_digest(target)
        runs[name] = run
    identical = len({json.dumps(v, sort_keys=True) for v in outputs.values()}) == 1 and \
        (base / "pilot-serial.bin").read_bytes() == (base / "pilot-parallel.bin").read_bytes() == (base / "pilot-resumed.bin").read_bytes()
    started = time.perf_counter()
    checks = check_release(base / "pilot-serial.bin", config, tiles=tiles, evaluate=True, audit=400, hole_cells=True)
    check_seconds = time.perf_counter() - started
    hole_cells = checks.pop("holeCells")
    verified_dark = checks.pop("verifiedDarkCells")
    injected = injected_hole_check(config, base / "pilot-serial.bin", base / "pilot-injected-hole.bin")

    evaluation = json.loads(FALLBACK.read_text())
    values = evaluation["stationValues"]["values"]
    station_cells = [h3.str_to_int(v["h3"]) for v in values]
    builder_values = evaluate_cells(config, station_cells)
    parity = [(v, b) for v, b in zip(values, builder_values, strict=True)]
    identical_stations = sum(np.float32(v["radiance"]) == b[0] and np.float32(v["r"]) == b[1] for v, b in parity)
    pilot_records = open_records(base / "pilot-serial.bin")
    pilot_keys = pilot_records["h3"]
    with raster_env(), open_raster(config) as raster:
        grid = Grid.from_raster(raster, config.stride)
    in_pilot = []
    for v in values:
        lat, lon = h3.cell_to_latlng(v["h3"])
        if tile_at_grid(grid, config.tile, lat, lon) in tiles:
            cell = np.uint64(h3.str_to_int(v["h3"]))
            index = int(np.searchsorted(pilot_keys, cell))
            present = index < len(pilot_keys) and pilot_keys[index] == cell
            in_pilot.append({"h3": v["h3"], "storedInArtifact": v["stored"], "storedInPilot": bool(present),
                             "matches": bool(present) == v["stored"] and (not present or (
                                 pilot_records["r"][index] == np.float32(v["r"]) and pilot_records["radiance"][index] == np.float32(v["radiance"])))})

    metas = serial["metas"]
    planning = plan(config, BUILD_ROOT / f"plan-{config.fingerprint()[:16]}.json")
    disk_after = shutil.disk_usage(BUILD_ROOT).free
    budget = resource_budget(config, metas, parallel, parallel_wall, serial_wall, workers, planning, merges, outputs, checks, check_seconds)
    document = {
        "status": "pilot-passed" if identical and checks["ok"] and identical_stations == len(values) and
        sorted(resumed["built"]) == expected_rebuild and all(p["matches"] for p in in_pilot) and
        not injected["holesPassed"] and not injected["verifiedDark"] else "pilot-failed",
        **pilot_identity(config, FALLBACK, evaluation), "createdOn": date.today().isoformat(),
        "tiles": {"sizeCoarseCells": config.tile, "count": planning["tiles"], "pilot": tiles,
                  "sites": {name: {"label": s[0], "lat": s[1], "lon": s[2], "tile": s[3]} for name, s in sites.items()},
                  "perTile": {t: {k: metas[t][k] for k in ("liveBlocks", "candidates", "records", "bytes", "seconds",
                                                          "fieldSeconds", "nearFieldCells", "nearFieldSeconds",
                                                          "peakRssBytes", "sha256")} for t in sorted(metas)}},
        "parity": {"identicalRecordBytes": identical, "outputs": outputs,
                   "serial": {"workers": 1, "wallSeconds": serial_wall, "processPerTile": True},
                   "parallel": {"workers": workers, "wallSeconds": parallel_wall},
                   "interruptedResume": {
                       "method": "subprocess build SIGKILLed (whole process group) once two checkpoints were published; one surviving shard then had a byte appended; resume in-process",
                       "subprocessFinishedBeforeKill": completed_by_subprocess, "statesAfterKill": before,
                       "leftoverScratchFiles": partial_files, "corruptedShard": corrupted,
                       "rebuilt": resumed["built"], "reused": resumed["reused"], "expectedRebuild": expected_rebuild,
                       "onlyInvalidRepeated": sorted(resumed["built"]) == expected_rebuild, "wallSeconds": resume_wall}},
        "checks": {name: {k: v for k, v in check.items()} for name, check in checks["checks"].items()} | {"ok": checks["ok"]},
        "histogram": checks["histogram"],
        "verifiedDarkCells": verified_dark,
        "injectedHole": injected,
        "checkSourceSha256": release_checks_sha256(),
        "stationParity": {"stations": len(values), "float32Identical": int(identical_stations),
                          "method": station_parity_method(FALLBACK), "insidePilotTiles": in_pilot},
        "resources": budget,
        "disk": {"freeBeforeBytes": disk_before, "freeAfterBytes": disk_after,
                 "pilotScratchBytes": directory_bytes(base)},
        "notRun": ["global shard generation", "global merge, index and CRC", "release manifest and Worker bundle", "upload"],
    }
    shipped = shipped_records()
    if previous is not None:
        document["previousPilot"] = previous_pilot_record(config, previous, previous_sha, previous_commit, outputs,
                                                          pilot_records, hole_cells, verified_dark["cells"])
    if hole_cells:
        diagnosis = cell_components(config, [int(c, 16) for c in hole_cells], pilot_records, shipped)
        document["holesDiagnosis"] = {
            "source": "each flagged cell evaluated by the station path on the revised field", "count": len(diagnosis),
            "byTile": dict(Counter(tile_at_grid(grid, config.tile, d["lat"], d["lon"]) for d in diagnosis)),
            "centreDirectZero": sum(d["centreDirect"] == 0 for d in diagnosis),
            "footprintDirectZero": sum((d["footprintDirect"] or 0) == 0 for d in diagnosis),
            "evaluatedR": [min(d["r"] for d in diagnosis), max(d["r"] for d in diagnosis)],
            "minNeighbourR": [min(d["minNeighbourR"] for d in diagnosis), max(d["minNeighbourR"] for d in diagnosis)],
            "storedInShippedRelease": None if shipped is None else sum(d["shippedStored"] for d in diagnosis),
            "globalExtrapolation": int(len(diagnosis) * budget["global"]["estimatedRecords"] / max(1, outputs["serial"]["count"])),
            "cells": diagnosis,
        }
    failed = [name for name, check in checks["checks"].items() if not check["passed"]]
    # Pilot conditions outside check_release also block; each is named so a failed record always says why.
    pilot_failures = [name for name, ok in (
        ("serial, parallel and resumed record bytes differ", identical),
        ("the resume did not repeat exactly the invalid tiles", sorted(resumed["built"]) == expected_rebuild),
        (f"station parity {identical_stations} of {len(values)} float32-identical", identical_stations == len(values)),
        ("a station inside the pilot tiles differs from the evaluation's stored status or values",
         all(p["matches"] for p in in_pilot)),
        ("an injected hole with a lit footprint passed the holes check or was verified as dark",
         not injected["holesPassed"] and not injected["verifiedDark"])) if not ok]
    if failed or pilot_failures:
        detail = []
        if "holes" in failed:
            holes = document["holesDiagnosis"]
            near = [d["nearField"] for d in holes["cells"] if d.get("nearField") is not None]
            perimeter = checks["checks"].get("perimeter", {})
            detail.append(f"holes: {holes['count']} absent in-coverage cells have 5 or more stored neighbours whose minimum r "
                          f"reaches the next edge; {holes['centreDirectZero']} have a zero centre pixel and "
                          f"{holes['footprintDirectZero']} a zero footprint mean; evaluated r {holes['evaluatedR'][0]:.4f} to "
                          f"{holes['evaluatedR'][1]:.4f}"
                          + (f"; near-field term N {min(near):.4f} to {max(near):.4f}" if near else "")
                          + ("; the perimeter check evaluated every absent neighbour below the edge"
                             if perimeter.get("passed") else ""))
        detail.extend(name for name in failed if name != "holes")
        detail.extend(pilot_failures)
        document["blockingFinding"] = ("Pilot failed (" + "; ".join(detail) + "). Full generation is blocked "
                                       "pending an owner decision; no check is relaxed.")
    out.write_text(json.dumps(document, indent=2, default=_json_default) + "\n")
    if not keep:
        shutil.rmtree(base, ignore_errors=True)
    return document


def _json_default(value):
    if isinstance(value, (np.integer,)):
        return int(value)
    if isinstance(value, (np.floating,)):
        return float(value)
    if isinstance(value, np.bool_):
        return bool(value)
    raise TypeError(type(value))


def tile_at_grid(grid, size, lat, lon):
    row, col = grid.pixel_of(lat, lon)
    ty, tx = tile_index(grid, size, np.asarray([row]), np.asarray([col]))
    return f"t{int(ty[0]):03d}-{int(tx[0]):03d}"


def resource_budget(config, metas, parallel, parallel_wall, serial_wall, workers, planning, merges, outputs, checks, check_seconds):
    """Extrapolate the global build from measured per-tile cost and the live-block plan."""
    names = sorted(metas)
    # Rates are per planning live block so they scale with the planning count they are multiplied by
    # (the build's own per-tile live bound is tighter than the planning estimate).
    live = np.asarray([planning["liveBlocksPerTile"][n] for n in names], dtype=float)
    seconds = np.asarray([metas[n]["seconds"] for n in names], dtype=float)
    fixed = float(seconds[live == live.min()].min())
    per_block = [(s - fixed) / b for s, b in zip(seconds, live, strict=True) if b > 0]
    rate, low, high = (float(np.median(per_block)), float(min(per_block)), float(max(per_block))) if per_block else (0.0, 0.0, 0.0)
    counts = np.asarray(list(planning["liveBlocksPerTile"].values()), dtype=float)
    serial_total = float(np.sum(fixed + rate * counts))
    serial_low, serial_high = float(np.sum(fixed + low * counts)), float(np.sum(fixed + high * counts))
    measured_speedup = serial_wall / parallel_wall if parallel_wall else 1.0
    efficiency = min(1.0, measured_speedup / min(workers, len(names)))
    records_per_block = float(sum(metas[n]["records"] for n in names) / max(1, live.sum()))
    records = int(records_per_block * planning["liveBlocks"])
    peak = max(metas[n]["peakRssBytes"] for n in names)
    memory = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
    cpus = os.cpu_count() or 1
    margin = 0.5
    recommended = max(1, min(cpus - 2, int(memory * margin // max(peak, 1))))
    merge_rate = outputs["serial"]["count"] / merges["serial"] if merges["serial"] else None
    release_bytes = HEADER_BYTES + records * RECORD_BYTES

    def wall(total, n):
        return total / (n * efficiency) if n else None

    # Near-field cost (plan 14-24 left it unmeasured): time spent in legacy_near_fields over the measured tiles,
    # and the same share applied to the global serial and wall-time estimates.
    near_cells = int(sum(metas[n].get("nearFieldCells", 0) for n in names))
    near_seconds = float(sum(metas[n].get("nearFieldSeconds", 0.0) for n in names))
    tile_seconds = float(seconds.sum())
    near_share = near_seconds / tile_seconds if tile_seconds else None
    near_field = {
        "cells": near_cells, "seconds": near_seconds,
        "secondsPerCell": near_seconds / near_cells if near_cells else None,
        "shareOfTileSeconds": near_share, "tileSeconds": tile_seconds,
        "globalSerialSeconds": None if near_share is None else near_share * serial_total,
        "globalWallSecondsAtRecommended": None if near_share is None else wall(near_share * serial_total, recommended),
        "method": ("time.perf_counter around legacy_near_fields in each measured tile (serial run, one process per tile), "
                   "summed; the global figures apply the measured share to the global estimates, which already include it"),
    }

    return {
        "nearField": near_field,
        "machine": {"cpus": cpus, "memoryBytes": memory},
        "perTilePeakRssBytes": peak, "perTileFixedSeconds": fixed,
        "secondsPerLiveBlock": {"median": rate, "min": low, "max": high},
        "parallelEfficiency": efficiency, "measuredSpeedup": measured_speedup,
        "workers": {"recommended": recommended, "safetyMargin": f"workers x per-tile peak RSS <= {margin:.0%} of RAM; two cores left free",
                    "maxRamBytes": recommended * peak, "concurrentPeakRssBytes": recommended * peak},
        "global": {"tiles": planning["tiles"], "tilesWithLiveBlocks": planning["tilesWithLiveBlocks"],
                   "liveBlocks": planning["liveBlocks"], "estimatedRecords": records, "estimatedReleaseBytes": release_bytes,
                   "serialSeconds": {"estimate": serial_total, "low": serial_low, "high": serial_high},
                   "wallSecondsAtRecommended": {"estimate": wall(serial_total, recommended), "low": wall(serial_low, recommended),
                                                "high": wall(serial_high, recommended)},
                   "mergeSeconds": records / merge_rate if merge_rate else None,
                   "checkSecondsEstimate": check_seconds * records / max(1, outputs["serial"]["count"]),
                   "scratchBytes": {"shards": release_bytes, "mergeTemporary": release_bytes,
                                    "perWorkerScratch": max(metas[n]["bytes"] for n in names),
                                    "peakTotal": 2 * release_bytes + recommended * max(metas[n]["bytes"] for n in names),
                                    "note": "shards are kept until the merged file passes check_release, so the peak holds both"}},
        "planningSeconds": planning["seconds"],
    }


# Publication (plan 14-15 Task 3) ---------------------------------------------------------------

RELEASE_ID = re.compile(r"^zr-[0-9]{8}-(cal|legacy)-[1-9][0-9]*$")
# D-14, CR-02: the rollback dataset is never a build target.
RESERVED_RELEASE_IDS = frozenset({"legacy-unversioned"})


def refuse_existing_release_id(release_id):
    """Raise BuildError when the id is reserved or any file of a release with this id already exists.

    A release id is single-use (D-14, owner ruling at UAT 2026-12-11, CR-02). The module roots are read at call
    time so tests can point them at temporary directories."""
    if release_id in RESERVED_RELEASE_IDS:
        raise BuildError(f"Release id {release_id} is reserved and is never a build target. "
                         "A release id is single-use; choose a new id.")
    for path in (RELEASE_ROOT / release_id, BUNDLE_ROOT / release_id, EVIDENCE / "releases" / f"{release_id}.json",
                 EVIDENCE / "releases" / "verified-dark" / f"{release_id}.json"):
        if path.exists():
            shown = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
            raise BuildError(f"Release {release_id} already exists at {shown}. "
                             "A release id is single-use; choose a new id.")


def publish(config, run, release_id, checks_report, pilot_sha256, extra=None):
    """Move the validated file into place and write the manifest and Worker bundle (no upload).

    Refuses a reserved or existing release id before anything is moved or written."""
    refuse_existing_release_id(release_id)
    if not RELEASE_ID.match(release_id) or ("-cal-" in release_id) != (config.chain == "calibrated"):
        raise BuildError("Release id does not follow the contract pattern for this chain")
    if not checks_report["ok"]:
        raise BuildError("Refusing to publish a release that failed its checks")
    # D-10, D-14: the manifest names its VNL source from the registry by the provenance hash. No file name is
    # hard-coded; an unregistered hash fails before anything is moved.
    vnl = registered_source(config.provenance.get("vnlGzipSha256"))
    report_path = EVIDENCE / "calibration-report.json"
    if sha256_file(report_path) != config.provenance.get("calibrationReportSha256"):
        raise BuildError("calibration-report.json differs from the report this build was configured from")
    # Lineage pointer only: the superseded report's path and hash are copied; that report is never opened.
    superseded = json.loads(report_path.read_text()).get("supersedes", {}).get("report")
    superseded = None if superseded is None else {"path": superseded["path"], "sha256": superseded["sha256"]}
    source = Path(run) / "merged.bin"
    target = RELEASE_ROOT / release_id / "zones.bin"
    target.parent.mkdir(parents=True, exist_ok=True)
    os.replace(source, target)
    bundle = write_bundle(target, release_id, f"releases/{release_id}/zones.bin", BUNDLE_ROOT / release_id,
                          {"schemaVersion": 2, "modelVersion": config.model_version,
                           "coverage": {"rule": COVERAGE_RULE, "latMin": config.lat_min, "latMax": config.lat_max}})
    profile = config.profile
    atmosphere = json.loads((EVIDENCE / "reference-atmosphere.json").read_text())
    checks_record = dict(checks_report)
    dark = checks_record.get("verifiedDarkCells")
    if dark is not None:
        # Owner ruling 2026-12-10 ("Verify independently, then publish"): the manifest records under checks the
        # verified dark count, the lit-footprint count and the per-cell list file with its SHA-256.
        listing = EVIDENCE / "releases" / "verified-dark" / f"{release_id}.json"
        listing.parent.mkdir(parents=True, exist_ok=True)
        listing.write_text(json.dumps({"releaseId": release_id, **dark}, indent=1, default=_json_default) + "\n")
        checks_record["verifiedDarkCells"] = {
            "count": dark["count"], "rule": dark["rule"], "litFootprint": dark["litFootprint"],
            "zeroFootprint": dark["zeroFootprint"], "noPixelCentre": dark["noPixelCentre"],
            "listPath": str(listing.relative_to(ROOT)) if listing.is_relative_to(ROOT) else str(listing),
            "listSha256": sha256_file(listing)}
    manifest = {
        "releaseId": release_id, "schemaVersion": 2, "modelVersion": config.model_version,
        "zoneScale": {"id": profile["id"], "edges": profile["edges"], "maxZone": profile["maxZone"],
                      "implicitUpperBound": profile["implicitUpperBound"], "spec": "docs/astr_zone_scale.md",
                      "sources": "docs/data/zones/scale-sources.json"},
        "format": {"magic": "ASTR", "version": 2, "headerBytes": HEADER_BYTES, "recordBytes": RECORD_BYTES,
                   "record": ["h3:u64 little-endian", "zone:u8", "radiance:f32 little-endian", "r:f32 little-endian", "reserved:3 zero bytes"]},
        "h3Resolution": 8, "recordCount": bundle["count"], "byteSize": bundle["byteSize"], "sha256": bundle["sha256"],
        "r2Key": bundle["key"], "r2Etag": None, "blockRecords": BLOCK_RECORDS,
        "indexSha256": bundle["indexSha256"], "crcSha256": bundle["crcSha256"],
        "coverage": {"rule": COVERAGE_RULE, "latMin": config.lat_min, "latMax": config.lat_max,
                     "absentInside": "implicit-zone-1", "outside": "missing-coverage"},
        "referenceAtmosphere": {"name": atmosphere["name"], "aod550": atmosphere["aod550"], "kV": atmosphere["kV"],
                                "matchesSkyModel": True},
        "sources": {"vnl": {"name": vnl["name"], "year": vnl["year"], "bytes": vnl["bytes"], "sha256": vnl["sha256"]},
                    "derivedRasterSha256": config.raster_sha256},
        "calibration": {"preregistrationCommit": config.provenance.get("preregistrationCommit"),
                        "preregistrationVersion": config.provenance.get("preregistrationVersion"),
                        "supersededReport": superseded,
                        "groundSnapshotSha256": config.provenance.get("groundSnapshotSha256"),
                        "calibrationReportSha256": config.provenance.get("calibrationReportSha256"),
                        "fallbackEvaluationSha256": config.provenance.get("fallbackEvaluationSha256"),
                        "adopted": config.chain == "calibrated", "chain": config.chain},
        "build": {"fingerprint": config.fingerprint(), "algorithm": ALGORITHM_VERSION, "pilotSha256": pilot_sha256,
                  "checkSourceSha256": release_checks_sha256()},
        "checks": checks_record, "supersedes": "legacy-unversioned",
        "createdAt": datetime.now(timezone.utc).isoformat(), **(extra or {}),
    }
    path = EVIDENCE / "releases" / f"{release_id}.json"
    path.write_text(json.dumps(manifest, indent=2, default=_json_default) + "\n")
    return manifest


# Command line ----------------------------------------------------------------------------------

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = parser.add_subparsers(dest="mode", required=True)
    for name in ("plan", "pilot", "build", "resume", "shards"):
        command = sub.add_parser(name)
        command.add_argument("--tile", type=int, default=DEFAULT_TILE)
        command.add_argument("--workers", type=int, default=1)
        if name in ("pilot", "shards"):
            command.add_argument("--tiles", help="comma-separated tile ids")
        if name in ("build", "resume", "shards"):
            command.add_argument("--run-dir", type=Path)
        if name in ("build", "resume"):
            command.add_argument("--release-id", required=True)
        if name == "pilot":
            command.add_argument("--keep", action="store_true")
    check = sub.add_parser("check")
    check.add_argument("path", type=Path)
    check.add_argument("--audit", type=int, default=200)
    args = parser.parse_args(argv)
    try:
        if args.mode == "check":
            report = check_release(args.path, config_for_release(args.path), audit=args.audit)
            print(json.dumps(report, indent=2, default=_json_default))
            return 0 if report["ok"] else 1
        if args.mode in ("build", "resume"):
            # CR-02: refuse an id that cannot be published before any configuration or tile work.
            refuse_existing_release_id(args.release_id)
        config = config_from_report(args.tile)
        if args.mode == "plan":
            document = plan(config, BUILD_ROOT / f"plan-{config.fingerprint()[:16]}.json")
            print(json.dumps({k: v for k, v in document.items() if k != "liveBlocksPerTile"}, indent=2))
        elif args.mode == "pilot":
            document = pilot(config, args.workers, args.tiles.split(",") if args.tiles else None, keep=args.keep)
            print(json.dumps({"status": document["status"], "resources": document["resources"]}, indent=2))
            return 0 if document["status"] == "pilot-passed" else 1
        elif args.mode == "shards":
            run = args.run_dir or BUILD_ROOT / f"run-{config.fingerprint()[:16]}"
            build(config, run, args.workers, args.tiles.split(",") if args.tiles else None)
        else:
            run = args.run_dir or BUILD_ROOT / f"run-{config.fingerprint()[:16]}"
            result = build(config, run, args.workers)
            print(f"built {len(result['built'])} tiles, reused {len(result['reused'])}")
            merge(config, run, Path(run) / "merged.bin")
            report = check_release(Path(run) / "merged.bin", config)
            if not report["ok"]:
                print(json.dumps(report, indent=2, default=_json_default))
                return 1
            manifest = publish(config, run, args.release_id, report, sha256_file(EVIDENCE / "build-pilot.json"))
            print(json.dumps({k: manifest[k] for k in ("releaseId", "recordCount", "byteSize", "sha256")}, indent=2))
    except (BuildError, NodataError, ReleaseFormatError, OSError, ValueError) as error:
        parser.exit(3, f"{error}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
