#!/usr/bin/env python3
"""Measure the legacy-ladder release field on the 2025 input (version 3, the only mode).

The calibration report (plan 14-23, VNL 2025, preregistration version 2) did not adopt the calibrated
chain, so the release ships the legacy-ladder fallback with measured limits (D-04). The release field is
recipe legacy-scatter-footprint-nearfield-v3 (zone_legacy_recipe): the footprint-mean direct term D, the
production scatter S and the near-field term N at the H3 res-8 centre, E = float32(D) + float32(max(S + N, 0)),
stored as float32 r only when r reaches float32(edge0). This script scores that field on the calibration
report's held-out stations (130) and all scored stations (167), with the same resolution-4 groups, strata,
bootstrap seed and metrics, and splits the change from the shipped field into the preregistered steps:

  F0 shipped          stored radiance of the legacy release, as recorded (absent cell = 0)
  F1 implementation   not run
  F2 centreSampling   production arrays (float32 global FFT scatter on 2025, centre-pixel direct) at the
                      native pixel holding the H3 centre
  F3 numerics         builder recipe with the centre-pixel direct term and no near field; r unrounded
  F4 footprint        the direct term becomes the footprint mean; no near field; r unrounded
  F5 inputYear        not run
  F6 nearField        the own-block near-field term is added (the release recipe); r unrounded
  F7 quantization     r rounded to float32 as stored
  F8 sparseOmission   r below float32(edge0) is not stored and scores as r = 0 (the release field)

Owner decision 2026-12-10, "Drop the 2024 map entirely": no step opens, hashes, compares against or
recomputes from the 2024 VNL raster or its tiled derivative. The raster is selected only through
zone_profiles.vnl_source(calibration-report inputHashes.vnlGzipSha256). F1 (separating the
re-implementation from the shipped field needs the shipped field's own input) and F5 (the input-year
change) therefore cannot be measured; they are recorded as not run, and the artifact's
preregistrationDeviation block quotes the preregistration's measurement text. Preregistration version 2
is not changed.

The earlier versions cannot be regenerated any more, because both were measured on the 2024 input:
version 1 (centre-pixel direct term, docs/data/zones/fallback-centre-evaluation.json) and version 2
(footprint-mean direct term, docs/data/zones/fallback-footprint-evaluation.json). Their modes were removed;
the committed artifacts stay byte-unchanged and are cited by SHA-256.

Run: scripts/.venv/bin/python scripts/zone_fallback_evaluation.py [--check]
Writes docs/data/zones/fallback-nearfield-evaluation.json. --check regenerates and compares with the
committed file, ignoring only createdOn. Neither run modifies the calibration report, the
preregistration or the version 1 and version 2 artifacts; all are verified by hash first.
"""

import argparse
from collections import defaultdict
import dataclasses
from datetime import date
from hashlib import sha256
import json

import h3
import numpy as np
import rasterio
from rasterio.windows import Window
from scipy.signal import fftconvolve

import astr_zone
from calibrate_zones import (
    EVIDENCE, PREREG, REGIONS, CalibrationError, checked_records, json_file, read_stations,
    require_committed, require_committed_prereg,
)
from zone_legacy_recipe import (
    NEAR_FIELD_RULE, Grid, Recipe, combine, ratio64, station_field, station_footprint, station_near_field,
    station_scatter, threshold_radiance, window_crosses_antimeridian,
)
from zone_profiles import ROOT, verify_source, vnl_source
from zone_reference_locations import RELEASE_SHA
from zone_release_format import load_profile, sha256_file
from zone_validation import evaluate_station, group_metrics, grouped_interval, paired_transforms

REPORT = EVIDENCE / "calibration-report.json"
# The committed 2025 calibration report (plan 14-23, preregistration version 2).
CALIBRATION_REPORT_SHA256 = "752a98deb87eb07cfa74e324654d3a76cfc7ffdf6ef621750223395514527512"
OUTPUT = EVIDENCE / "fallback-nearfield-evaluation.json"
# Version 1 (centre-pixel direct term) and version 2 (footprint-mean direct term): cited by hash only.
CENTRE_OUTPUT = EVIDENCE / "fallback-centre-evaluation.json"
CENTRE_SHA256 = "56a4a1ebe5f0f9622688c42ab3420228605ac474b6d6ee9e412a8a7b87d721b1"
FOOTPRINT_OUTPUT = EVIDENCE / "fallback-footprint-evaluation.json"
FOOTPRINT_SHA256 = "e14ae4d61fa103d9c4ce4c0d0be5ecc456a3f5c53568b8b078e7a4674c7685fc"
FOOTPRINT_STATION_VALUES_SHA256 = "22e122cda7eac1a263ef8099510c00cd0c5e3c1158c7ddbcac6c3c2d5bf81b3f"
# One production-scatter cache per raster: production-scatter-<first 16 hex of the raster SHA-256>.npy.
SCATTER_DIR = ROOT / "data/zones/calibration"
CHAIN = "legacy-ladder"
PREREG_VERSION = 2
METRICS = ("bias", "mae", "rmse", "exact", "withinOne")

NOT_RUN_REASON = "not run: owner removed the 2024 input on 2026-12-10"
OWNER_DECISION = {"date": "2026-12-10", "statement": "Drop the 2024 map entirely",
                  "recordedAs": "Record F5 as not run"}
PRIOR_STATUS = "cited by hash, not recomputed: the owner removed the input they were measured on (2026-12-10)"
CHANGE_FROM_SHIPPED_INCLUDES = ["implementation", "inputYear", "centreSampling"]
STEPS_V3 = (
    {"step": "F0", "name": "shipped",
     "description": "Shipped legacy release radiance as recorded (MAX over pixel centres in the cell, as served; absent cell = 0)."},
    {"step": "F1", "name": "implementation",
     "description": ("Production recipe re-run against the shipped field. Separating the re-implementation from the shipped "
                     "field needs the shipped field's own input."),
     "status": "notRun", "reason": NOT_RUN_REASON},
    {"step": "F2", "name": "centreSampling",
     "description": ("Production arrays on the 2025 input (float32 global FFT scatter, centre-pixel direct term) read at the "
                     "native pixel holding the H3 centre.")},
    {"step": "F3", "name": "numerics",
     "description": ("Builder recipe with the centre-pixel direct term and no near field: direct float64 scatter, periodic "
                     "longitude, float32 radiance; r unrounded.")},
    {"step": "F4", "name": "footprint",
     "description": ("Direct term becomes the area-weighted mean over the pixel centres in the cell (centre pixel when the cell "
                     "holds none); scatter unchanged; no near field; float32 radiance; r unrounded.")},
    {"step": "F5", "name": "inputYear",
     "description": "Change of VNL input from 2024 to 2025, all else fixed.",
     "status": "notRun", "reason": NOT_RUN_REASON},
    {"step": "F6", "name": "nearField",
     "description": ("The own-block near-field term N is added to the scatter (recipe legacy-scatter-footprint-nearfield-v3); "
                     "float32 radiance; r unrounded.")},
    {"step": "F7", "name": "quantization", "description": "r rounded to float32 as stored in ASTR v2."},
    {"step": "F8", "name": "sparseOmission",
     "description": "Cells with float32 r below float32(0.32) are not stored and score as r = 0. This is the release field."},
)
QUANTIZED_FROM = 7
FINAL = STEPS_V3[-1]["step"]


def measured(step_table=STEPS_V3):
    return [row for row in step_table if row.get("status") != "notRun"]


# Inputs ------------------------------------------------------------------------------------------------

def select_raster(report, prereg):
    """The registry-selected tiled raster for the report's gz hash: (path, SHA-256, registry record).

    The gz is checked against its registry record (size, SHA-256); the tiled file's hash and its receipt's
    derivedSha256 must equal the report's derivedRasterSha256 and the preregistration's inputs.vnlDerivedSha256."""
    gz_sha = report["inputHashes"]["vnlGzipSha256"]
    try:
        record = verify_source(vnl_source(gz_sha))
    except ValueError as error:
        raise CalibrationError(f"VNL input {gz_sha} is unregistered or fails its registry record: {error}") from error
    if prereg["inputs"]["vnlGzipSha256"] != gz_sha:
        raise CalibrationError("Report inputHashes.vnlGzipSha256 differs from preregistration inputs.vnlGzipSha256")
    tiled = record["tiled"]
    tiled_sha = sha256_file(tiled)
    receipt = json_file(tiled.with_suffix(".json"))
    if receipt.get("sourceSha256") != gz_sha or receipt.get("derivedSha256") != tiled_sha:
        raise CalibrationError("The tiled raster's receipt differs from the registry-selected gz or the tiled file")
    if tiled_sha != report["derivedRasterSha256"]:
        raise CalibrationError("Tiled raster differs from calibration-report derivedRasterSha256")
    if tiled_sha != prereg["inputs"]["vnlDerivedSha256"]:
        raise CalibrationError("Tiled raster differs from preregistration inputs.vnlDerivedSha256")
    return tiled, tiled_sha, record


def verify_inputs():
    """Every pinned input of the version 3 measurement. Raises CalibrationError naming the first mismatch."""
    if sha256_file(REPORT) != CALIBRATION_REPORT_SHA256:
        raise CalibrationError("calibration-report.json differs from the committed 2025 report (CALIBRATION_REPORT_SHA256)")
    report = json_file(REPORT)
    commit = require_committed_prereg()
    if report["preregistrationVersion"] != PREREG_VERSION:
        raise CalibrationError(f"Report preregistrationVersion is {report['preregistrationVersion']!r}, not {PREREG_VERSION}")
    if report["preregistrationCommit"] != commit:
        raise CalibrationError("Report preregistrationCommit differs from the committed preregistration")
    prereg = json_file(PREREG)
    if prereg["version"] != PREREG_VERSION:
        raise CalibrationError(f"preregistration.json is version {prereg['version']!r}, not {PREREG_VERSION}")
    raster, raster_sha, record = select_raster(report, prereg)
    adoption, scale = report["adoption"], report["scaleDecision"]
    if adoption["chain"] != CHAIN or adoption["adopted"]:
        raise CalibrationError("This measurement applies only to the legacy-ladder fallback (adoption.chain)")
    recipe_id = Recipe.from_parameters(adoption["parameters"], direct="footprint-mean", near="own-block").describe()["id"]
    if prereg["fallbackRecipe"]["id"] != recipe_id or adoption.get("recipe") != recipe_id:
        raise CalibrationError(f"preregistration fallbackRecipe.id or report adoption.recipe differs from {recipe_id}")
    if sha256_file(CENTRE_OUTPUT) != CENTRE_SHA256:
        raise CalibrationError("fallback-centre-evaluation.json (version 1) differs from CENTRE_SHA256")
    if sha256_file(FOOTPRINT_OUTPUT) != FOOTPRINT_SHA256:
        raise CalibrationError("fallback-footprint-evaluation.json (version 2) differs from FOOTPRINT_SHA256")
    if json_file(FOOTPRINT_OUTPUT)["stationValues"]["sha256"] != FOOTPRINT_STATION_VALUES_SHA256:
        raise CalibrationError("fallback-footprint-evaluation.json stationValues.sha256 differs from FOOTPRINT_STATION_VALUES_SHA256")
    identical = report["previousVintage"]["heldOutStationsIdentical"]
    if not (identical.get("130") is True and identical.get("167") is True):
        raise CalibrationError(f"previousVintage.heldOutStationsIdentical must be true for 130 and 167, got {identical!r}")
    profile = load_profile(adoption["modelVersion"])
    if profile["edges"] != scale["edges"] or profile["implicitUpperBound"] != scale["implicitUpperBound"]:
        raise CalibrationError("Scale decision disagrees with the contract profile")
    return {"report": report, "commit": commit, "prereg": prereg, "profile": profile, "raster": raster,
            "rasterSha256": raster_sha, "source": record, "regionsCommit": require_committed(REGIONS)}


# Field -------------------------------------------------------------------------------------------------

def scatter_key(recipe, raster_sha256):
    """Cache key: the scatter depends on neither the direct-term nor the near-field rule, so it is keyed on
    the v1 (centre-pixel, near none) description."""
    base = dataclasses.replace(recipe, direct="centre-pixel", near="none")
    return {"rasterSha256": raster_sha256, "recipe": base.describe(), "method": "apply_skyglow.py phases 1-2"}


def production_scatter(recipe, raster, raster_sha256=None):
    """The shipped pipeline's scatter grid on the given raster, replicated from apply_skyglow.py.

    Cached once per raster as production-scatter-<first 16 hex of its SHA-256>.npy with a key receipt."""
    raster_sha256 = sha256_file(raster) if raster_sha256 is None else raster_sha256
    key = scatter_key(recipe, raster_sha256)
    cache = SCATTER_DIR / f"production-scatter-{raster_sha256[:16]}.npy"
    receipt = cache.with_suffix(".json")
    if cache.exists() and receipt.exists():
        proof = json.loads(receipt.read_text())
        if proof["key"] == key and proof["sha256"] == sha256_file(cache):
            return np.load(cache)
    s = recipe.stride
    with rasterio.Env(GDAL_CACHEMAX=256 * 1024**2), rasterio.open(raster) as src:
        h, w = src.height, src.width
        coarse = np.zeros((h // s, w // s), dtype=np.float32)
        strip_h = s * 20
        for i in range(0, h, strip_h):
            rows = min(strip_h, h - i)
            usable = (rows // s) * s
            if usable == 0:
                continue
            data = np.maximum(src.read(1, window=Window(0, i, w, usable)), 0)
            ny, nx = usable // s, w // s
            coarse[i // s:i // s + ny, :] = data[:ny * s, :nx * s].reshape(ny, s, nx, s).mean(axis=(1, 3))
    base = dataclasses.replace(recipe, direct="centre-pixel", near="none")
    scattered = np.maximum(fftconvolve(coarse, base.kernel32(), mode="same").astype(np.float32), 0)
    cache.parent.mkdir(parents=True, exist_ok=True)
    np.save(cache, scattered)
    receipt.write_text(json.dumps({"key": key, "sha256": sha256_file(cache)}, indent=2) + "\n")
    return scattered


def production_centre(raster, grid, scattered, cell):
    """F2: production direct plus production scatter at the native pixel holding the H3 centre (float32)."""
    lat, lon = h3.cell_to_latlng(cell)
    row, col = grid.pixel_of(lat, lon)
    ch, cw = scattered.shape
    direct = np.maximum(raster.read(1, window=Window(col, row, 1, 1))[0, 0], np.float32(0))
    centre = direct + scattered[min(row // grid.stride, ch - 1), min(col // grid.stride, cw - 1)]
    return float(np.float32(centre))


def field_steps(stations, recipe, edges32, raster_path, raster_sha256):
    """Per-station ratio for every measured step (F0, F2, F3, F4, F6, F7, F8) and the release values."""
    footprint_recipe = dataclasses.replace(recipe, near="none")
    centre_recipe = dataclasses.replace(recipe, direct="centre-pixel", near="none")
    scattered = production_scatter(recipe, raster_path, raster_sha256)
    kernel64 = recipe.kernel64()
    steps = defaultdict(dict)
    values = {}
    wrapped = 0
    with rasterio.Env(GDAL_CACHEMAX=64 * 1024**2), rasterio.open(raster_path) as raster:
        grid = Grid.from_raster(raster, recipe.stride)
        for station in stations:
            cell = station["h3"]
            shipped = station["legacy"].get("radiance", 0.0)
            lat, lon = h3.cell_to_latlng(cell)
            _, _, centre_radiance, _ = station_field(raster, grid, centre_recipe, lat, lon, kernel64)
            _, _, footprint_radiance, _ = station_field(raster, grid, footprint_recipe, lat, lon, kernel64)
            row, col, radiance, r32 = station_field(raster, grid, recipe, lat, lon, kernel64)
            cy, cx = grid.coarse_of(row, col)
            wrapped += window_crosses_antimeridian(grid, recipe, cx)
            direct, pixels = station_footprint(raster, grid, h3.str_to_int(cell))
            if direct is None:
                direct = np.maximum(np.float32(raster.read(1, window=Window(col, row, 1, 1))[0, 0]), np.float32(0))
            scatter = station_scatter(raster, grid, recipe, cy, cx, kernel64)
            near = station_near_field(raster, grid, recipe, lat, lon)
            if np.float32(combine(direct, scatter + near)) != radiance:
                raise CalibrationError(f"Station {cell}: D, S and N do not reproduce the release radiance")
            keep = bool(r32 >= edges32[0])
            steps["F0"][cell] = astr_zone.legacy_ratio_from_radiance(shipped)
            steps["F2"][cell] = astr_zone.legacy_ratio_from_radiance(production_centre(raster, grid, scattered, cell))
            steps["F3"][cell] = float(ratio64(centre_radiance))
            steps["F4"][cell] = float(ratio64(footprint_radiance))
            steps["F6"][cell] = float(ratio64(radiance))
            steps["F7"][cell] = float(r32)
            steps["F8"][cell] = float(r32) if keep else 0.0
            values[cell] = {"h3": cell, "row": row, "col": col, "D": float(direct), "footprintPixels": pixels,
                            "S": float(scatter), "N": float(near), "radiance": float(radiance), "r": float(r32),
                            "stored": keep, "zone": int(np.searchsorted(edges32, r32, side="right") + 1) if keep else 1,
                            "shippedRadiance": float(shipped)}
    return dict(steps), values, wrapped, grid


# Scoring -----------------------------------------------------------------------------------------------

def scored(stations, ratios):
    return [(s, evaluate_station(s, ratios[s["h3"]])) for s in stations]


def metric_block(stations, ratios):
    return group_metrics(scored(stations, ratios))


def paired(stations, release, shipped, seed, names=("release", "shipped")):
    a, x = metric_block(stations, release)
    b, y = metric_block(stations, shipped)
    intervals = grouped_interval(np.column_stack((x, y)), seed, paired_transforms)
    named = None
    difference = f"{names[0]}Minus{names[1][0].upper()}{names[1][1:]}"
    if intervals is not None:
        keys = [f"{side}.{metric}" for side in (*names, difference) for metric in METRICS]
        named = dict(zip(keys, intervals, strict=True))
    return {names[0]: a, names[1]: b, "groupBootstrap95": named, "stations": [s["h3"] for s in stations]}


def label(ratio):
    return astr_zone.zone_from_ratio(ratio)


def status(steps, edge32, step_table=STEPS_V3, quantized_from=QUANTIZED_FROM):
    """Ladder label and sparse status per measured step. Sparse means the release would not store the cell:
    r < 0.32 for the float64 steps, float32 r < float32(0.32) once r is quantized (F7, F8)."""
    labels, sparse = {}, {}
    for index, row in enumerate(step_table):
        if row.get("status") == "notRun":
            continue
        step = row["step"]
        labels[step] = {cell: label(r) for cell, r in steps[step].items()}
        if index >= quantized_from:
            sparse[step] = {cell: bool(np.float32(r) < edge32) for cell, r in steps[step].items()}
        else:
            sparse[step] = {cell: r < 0.32 for cell, r in steps[step].items()}
    return labels, sparse


def decomposition(stations, adoption, steps, labels, sparse, step_table=STEPS_V3):
    """One row per step. notRun rows carry the reason and no metrics; a measured row is compared with the
    nearest earlier measured step (Previous) and with F0 (Shipped)."""
    rows = []
    previous = None
    for row in step_table:
        step = row["step"]
        entry = {"step": step, "name": row["name"], "description": row["description"]}
        if row.get("status") == "notRun":
            entry.update({"status": "notRun", "reason": row["reason"]})
            rows.append(entry)
            continue
        entry["status"] = "measured"
        entry["heldOut130"] = metric_block(adoption, steps[step])[0]
        references = []
        if previous is not None:
            entry["previous"] = previous
            before = metric_block(adoption, steps[previous])[0]
            entry["heldOut130ChangeFromPrevious"] = {metric: entry["heldOut130"][metric] - before[metric] for metric in METRICS}
            references = [("Previous", previous), ("Shipped", "F0")]
            entry["maxAbsRatioChangeFromPrevious"] = max(abs(steps[step][s["h3"]] - steps[previous][s["h3"]]) for s in stations)
        if step == "F2":
            entry["changeFromShippedIncludes"] = list(CHANGE_FROM_SHIPPED_INCLUDES)
        for reference_name, reference in references:
            for scope, members in (("130", adoption), ("167", stations)):
                entry[f"labelsChangedFrom{reference_name}{scope}"] = sum(
                    labels[step][s["h3"]] != labels[reference][s["h3"]] for s in members)
                entry[f"sparseChangedFrom{reference_name}{scope}"] = sum(
                    sparse[step][s["h3"]] != sparse[reference][s["h3"]] for s in members)
        rows.append(entry)
        previous = step
    return rows


def changed_stations(stations, steps, labels, sparse, adoption_cells, step_table=STEPS_V3):
    """Stations whose label or sparse status differs between F0 and the release field, with the measured
    step at which each change happened (each measured step against the nearest earlier measured step)."""
    rows = measured(step_table)
    names = [row["step"] for row in rows]
    final = names[-1]
    pairs = list(zip(rows[1:], names[:-1], strict=True))
    changed = []
    for s in stations:
        cell = s["h3"]
        if labels["F0"][cell] == labels[final][cell] and sparse["F0"][cell] == sparse[final][cell]:
            continue
        changed.append({
            "h3": cell, "region": s["region"], "band": s["band"], "inHeldOut130": cell in adoption_cells,
            "observedZone": label(max(0, s["centre"])),
            "shipped": {"r": steps["F0"][cell], "zone": labels["F0"][cell], "sparse": sparse["F0"][cell]},
            "release": {"r": steps[final][cell], "zone": labels[final][cell], "sparse": sparse[final][cell]},
            "labelByStep": {step: labels[step][cell] for step in names},
            "labelChangedAt": [row["name"] for row, before in pairs if labels[row["step"]][cell] != labels[before][cell]],
            "sparseChangedAt": [row["name"] for row, before in pairs if sparse[row["step"]][cell] != sparse[before][cell]],
        })
    return changed


def check_shipped(stations, adoption, strata, steps, held):
    """F0 must reproduce calibration-report heldOut.overall.legacy and every stratum's legacy metrics."""
    if metric_block(adoption, steps["F0"])[0] != held["overall"]["legacy"]:
        raise CalibrationError("Shipped-field metrics do not reproduce calibration-report heldOut.overall.legacy")
    for key, members in strata.items():
        if metric_block(members, steps["F0"])[0] != held["strata"][key]["legacy"]:
            raise CalibrationError(f"Shipped-field metrics do not reproduce calibration-report stratum {key} legacy")


def preregistration_deviation(prereg, commit):
    """The recorded deviation from preregistration version 2 fallbackRecipe.measurement (F1 and F5 not run)."""
    return {
        "preregistrationCommit": commit,
        "preregistrationVersion": prereg["version"],
        "measurementPath": "fallbackRecipe.measurement",
        "measurementText": prereg["fallbackRecipe"]["measurement"],
        "notRun": [row["step"] for row in STEPS_V3 if row.get("status") == "notRun"],
        "reason": ("F5 (inputYear) compares the 2024 and 2025 inputs with all else fixed, and F1 (implementation) "
                   "separates the re-implementation from the shipped field, which needs the shipped field's own input. "
                   "The owner removed the 2024 input, so neither step can be measured. " + NOT_RUN_REASON + "."),
        "ownerDecision": dict(OWNER_DECISION),
        "preregistrationUnchanged": True,
        "attribution": ("The change from F0 (shipped) to F2 (centreSampling) combines the implementation, input year and "
                        "centre sampling changes and cannot be split. Steps F2 to F8 are each measured on the 2025 input."),
    }


def load_stations(held):
    """The calibration report's 167 scored stations, its 130 held-out stations and their strata."""
    adoption_cells = set(held["overall"]["stations"])
    all_cells = set(held["allScored"]["stations"])
    stations = [s for s in read_stations(json_file(REGIONS), checked_records()) if s["h3"] in all_cells]
    adoption = [s for s in stations if s["h3"] in adoption_cells]
    if len(stations) != len(all_cells) or len(adoption) != len(adoption_cells):
        raise CalibrationError("Station set differs from the calibration report")
    strata = defaultdict(list)
    for s in stations:
        strata["/".join((s["region"], s["band"], s["source"]))].append(s)
    return stations, adoption, dict(strata)


def render(document):
    return json.dumps(document, ensure_ascii=False, indent=2) + "\n"


def publish(document, check, output=None):
    """Write the artifact, or with check compare it with the committed file ignoring only createdOn."""
    output = OUTPUT if output is None else output
    if not check:
        output.write_text(render(document), encoding="utf-8")
        return
    if not output.exists():
        raise CalibrationError(f"{output.name} does not exist; run without --check first")
    committed_text = output.read_text(encoding="utf-8")
    committed = json.loads(committed_text)
    if render(dict(document, createdOn=committed.get("createdOn"))) != committed_text:
        raise CalibrationError("Regenerated measurement differs from the committed artifact (beyond createdOn)")


def near_field_summary(stations, adoption, steps, labels, sparse, values):
    adoption_cells = {s["h3"] for s in adoption}
    n_values = [values[s["h3"]]["N"] for s in stations]
    changed = []
    for s in stations:
        cell = s["h3"]
        if labels["F4"][cell] == labels["F6"][cell] and sparse["F4"][cell] == sparse["F6"][cell]:
            continue
        changed.append({"h3": cell, "region": s["region"], "band": s["band"], "inHeldOut130": cell in adoption_cells,
                        "N": values[cell]["N"],
                        "F4": {"r": steps["F4"][cell], "zone": labels["F4"][cell], "sparse": sparse["F4"][cell]},
                        "F6": {"r": steps["F6"][cell], "zone": labels["F6"][cell], "sparse": sparse["F6"][cell]}})
    return {
        "rule": "recipe.nearField", "evaluationStep": "F6", "comparedWith": "F4",
        "N": {"unit": "nW/cm2/sr", "stations": len(n_values), "min": min(n_values) if n_values else None,
              "median": float(np.median(n_values)) if n_values else None, "max": max(n_values) if n_values else None,
              "positive": sum(v > 0 for v in n_values)},
        "labelsChanged130": sum(labels["F4"][s["h3"]] != labels["F6"][s["h3"]] for s in adoption),
        "labelsChanged167": sum(labels["F4"][s["h3"]] != labels["F6"][s["h3"]] for s in stations),
        "sparseChanged130": sum(sparse["F4"][s["h3"]] != sparse["F6"][s["h3"]] for s in adoption),
        "sparseChanged167": sum(sparse["F4"][s["h3"]] != sparse["F6"][s["h3"]] for s in stations),
        "changedStations": changed,
    }


def build_report(check=False):
    checked = verify_inputs()
    report, profile, prereg = checked["report"], checked["profile"], checked["prereg"]
    recipe = Recipe.from_parameters(report["adoption"]["parameters"], direct="footprint-mean", near="own-block")
    edge32 = np.float32(profile["edges"][0])
    edges32 = np.asarray(profile["edges"], dtype="<f4")
    held = report["heldOut"]
    stations, adoption, strata = load_stations(held)
    steps, values, wrapped, grid = field_steps(stations, recipe, edges32, checked["raster"], checked["rasterSha256"])
    # The shipped step must reproduce the calibration report exactly before anything is published.
    check_shipped(stations, adoption, strata, steps, held)

    seed = prereg["cv"]["seed"]
    labels, sparse_status = status(steps, edge32)
    adoption_cells = {s["h3"] for s in adoption}
    overall = paired(adoption, steps[FINAL], steps["F0"], seed)
    all_scored = paired(stations, steps[FINAL], steps["F0"], seed)
    by_stratum = {key: paired(members, steps[FINAL], steps["F0"], seed) for key, members in sorted(strata.items())}
    targets = prereg["targets"]
    failing = []
    for s, (measures, _, _) in scored(stations, steps[FINAL]):
        if abs(float(measures[0])) > targets["rmse"]:
            failing.append({"h3": s["h3"], "region": s["region"], "bias": float(measures[0]), "tag": "cause unconfirmed"})
    ordered = sorted(values.values(), key=lambda v: int(v["h3"], 16))
    packed = np.zeros(len(ordered), dtype=[("h3", "<u8"), ("radiance", "<f4"), ("r", "<f4")])
    packed["h3"] = [int(v["h3"], 16) for v in ordered]
    packed["radiance"] = [v["radiance"] for v in ordered]
    packed["r"] = [v["r"] for v in ordered]
    disagree = sum(int(np.searchsorted(edges32, np.float32(steps[FINAL][c]), side="right") + 1) != label(steps[FINAL][c])
                   for c in values if steps[FINAL][c] > 0)
    release = overall["release"]
    identical = report["previousVintage"]["heldOutStationsIdentical"]
    source = checked["source"]
    document = {
        "artifact": "fallback-nearfield-evaluation", "version": 3, "createdOn": date.today().isoformat(),
        "purpose": ("Measured limits of the legacy-ladder release field (footprint-mean direct term, production scatter and "
                    "the own-block near-field term at the H3 centre, float32 r, sparse omission) on the 2025 VNL input, on the "
                    "calibration report's held-out stations, with an ordered step decomposition measured on 2025 alone."),
        "supersedes": {"path": "docs/data/zones/fallback-footprint-evaluation.json", "sha256": FOOTPRINT_SHA256, "version": 2,
                       "reason": ("Owner decisions 2026-12-09 #1 and #2: the release is built from the 2025 input and its field "
                                  "gains the near-field term (preregistration version 2 fallbackRecipe "
                                  "legacy-scatter-footprint-nearfield-v3). Version 2 is kept unchanged and cited by hash.")},
        "priorEvaluations": [
            {"path": "docs/data/zones/fallback-centre-evaluation.json", "sha256": CENTRE_SHA256, "version": 1,
             "status": PRIOR_STATUS},
            {"path": "docs/data/zones/fallback-footprint-evaluation.json", "sha256": FOOTPRINT_SHA256, "version": 2,
             "stationValuesSha256": FOOTPRINT_STATION_VALUES_SHA256, "status": PRIOR_STATUS},
        ],
        "inputs": {
            "calibrationReportSha256": CALIBRATION_REPORT_SHA256, "preregistrationCommit": checked["commit"],
            "preregistrationVersion": report["preregistrationVersion"],
            "vnlGzipSha256": source["sha256"], "vnlYear": source["year"], "vnlName": source["name"],
            "derivedRasterSha256": checked["rasterSha256"], "legacyReleaseSha256": RELEASE_SHA,
            "treatedSha256": report["inputHashes"]["treatedSha256"], "regionsCommit": checked["regionsCommit"],
        },
        "chain": {"chain": report["adoption"]["chain"], "modelVersion": report["adoption"]["modelVersion"],
                  "profile": profile["id"], "edges": profile["edges"], "implicitUpperBound": profile["implicitUpperBound"],
                  "storedEdgeFloat32": float(edge32), "thresholdRadianceFloat32": threshold_radiance(profile["edges"][0])},
        "recipe": recipe.describe(), "grid": grid.describe(),
        "sample": {
            "heldOutStations": len(adoption), "heldOutGroups": overall["release"]["nGroups"],
            "allScoredStations": len(stations), "allScoredGroups": all_scored["release"]["nGroups"],
            "grouping": ("Same station IDs, resolution-4 groups, strata and bootstrap seed as calibration-report.json heldOut. "
                         "The legacy ladder has no fitted parameters, so its out-of-fold and in-fold predictions coincide."),
            "absentScoring": "An omitted cell scores as r = 0, as the shipped evaluation scored absent cells.",
            "previousVintage": ("The 130 held-out and 167 scored station lists equal the previous vintage's, as recorded in "
                                "calibration-report.json previousVintage.heldOutStationsIdentical "
                                f"({json.dumps(identical, sort_keys=True)}). The archived previous-vintage report is not opened."),
            "bootstrapSeed": seed, "bootstrapColumnOrder": ["release", "shipped", "release-minus-shipped"],
        },
        "measuredLimits": {
            "field": f"{FINAL} (release field)", "n": release["n"], "nGroups": release["nGroups"],
            **{metric: release[metric] for metric in METRICS},
            "interval95": {metric: overall["groupBootstrap95"][f"release.{metric}"] for metric in METRICS} if overall["groupBootstrap95"] else None,
            "targets": {"absBias": targets["absBias"], "rmse": targets["rmse"]},
            "meetsTargets": abs(release["bias"]) <= targets["absBias"] and release["rmse"] <= targets["rmse"],
            "notValidatedBands": report["notValidatedBands"],
            "statement": ("These are the release's measured limits on the 2025 input (D-04). They replace the version 2 limits "
                          "in fallback-footprint-evaluation.json (superseded, kept unchanged and cited by hash) and the "
                          "shipped-field legacy numbers in calibration-report.json, which describe a different (MAX-valued) field."),
        },
        "heldOut": {"overall": overall, "allScored": all_scored, "strata": by_stratum},
        "shippedReproducesCalibrationReport": True,
        "decomposition": decomposition(stations, adoption, steps, labels, sparse_status),
        "preregistrationDeviation": preregistration_deviation(prereg, checked["commit"]),
        "nearField": near_field_summary(stations, adoption, steps, labels, sparse_status, values),
        "changedStations": changed_stations(stations, steps, labels, sparse_status, adoption_cells),
        "failingStations": {"absBiasAboveMag": targets["rmse"], "count": len(failing), "stations": failing},
        "boundaryAgreement": {"storedCellsWhereFloat32EdgesAndZoneFromRatioDisagree": disagree},
        "antimeridian": {"stationsWhoseScatterWindowWraps": wrapped},
        "stationValues": {"order": "ascending unsigned H3", "packing": "<u8 h3, <f4 radiance, <f4 r",
                          "fields": {"D": "float32 footprint-mean direct term", "S": "production scatter (float64)",
                                     "N": "own-block near-field term (float64)", "radiance": "E = float32(D) + float32(max(S + N, 0))",
                                     "r": "float32 ratio", "stored": "r >= float32(edge0)", "zone": "stored zone (1 when omitted)"},
                          "nearFieldRule": NEAR_FIELD_RULE,
                          "sha256": sha256(packed.tobytes()).hexdigest(), "values": ordered},
    }
    publish(document, check)
    return document


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true",
                        help="regenerate and compare with the committed artifact, ignoring createdOn")
    options = parser.parse_args()
    try:
        document = build_report(options.check)
    except (OSError, ValueError) as error:
        parser.exit(3, f"{error}\n")
    limits = document["measuredLimits"]
    print(f"release field: n {limits['n']}, bias {limits['bias']:+.3f}, RMSE {limits['rmse']:.3f}, "
          f"exact {limits['exact']:.3f}, within one {limits['withinOne']:.3f}; "
          f"{len(document['changedStations'])} stations changed; sha {sha256_file(OUTPUT)}"
          + (" (check: identical except createdOn)" if options.check else ""))


if __name__ == "__main__":
    main()
