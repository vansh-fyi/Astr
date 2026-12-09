#!/usr/bin/env python3
"""Re-measure the legacy-ladder fallback on the field the release builder produces.

The calibration report (14-14) measured the legacy fallback on the shipped release, whose radiance
is the MAX of direct plus scatter over the pixel centres that fell in each cell. The release
builder (14-15) evaluates the same scatter recipe at the H3 cell centre and stores float32 r
only when it reaches the sparse edge. This script scores that field on the same held-out stations,
groups and metrics, and splits the change from the shipped field into ordered steps:

  F0 shipped          stored radiance of the legacy release (absent cell = 0)
  F1 implementation   production recipe re-run here: float32 global FFT scatter, MAX over the
                      pixel centres in the cell, production insertion filter (E >= 0.25)
  F2 centre sampling  the same production arrays read at the centre's native pixel
  F3 numerics         the builder recipe at the centre (direct float64 scatter, periodic longitude)
  F4 quantization     r rounded to float32 as stored
  F5 sparse omission  r below float32(edge0) is not stored and scores as r = 0 (the release field)

Run: scripts/.venv/bin/python scripts/zone_fallback_evaluation.py [--check]
Writes docs/data/zones/fallback-centre-evaluation.json. It never modifies the calibration report
or the preregistration; both are verified by hash and commit first.
"""

import argparse
from collections import defaultdict
from datetime import date
from hashlib import sha256
import json
from pathlib import Path

import h3
import numpy as np
import rasterio
from rasterio.transform import xy
from rasterio.windows import Window
from scipy.signal import fftconvolve

import astr_zone
from calibrate_zones import (
    EVIDENCE, REGIONS, CalibrationError, checked_records, json_file, read_stations,
    require_committed, require_committed_prereg,
)
from zone_legacy_recipe import Grid, Recipe, ratio64, station_field, threshold_radiance, window_crosses_antimeridian
from zone_profiles import TILED, VNL
from zone_reference_locations import RELEASE, RELEASE_SHA, stored
from zone_release_format import load_profile, sha256_file
from zone_validation import evaluate_station, group_metrics, grouped_interval, paired_transforms

REPORT = EVIDENCE / "calibration-report.json"
OUTPUT = EVIDENCE / "fallback-centre-evaluation.json"
CALIBRATION_REPORT_SHA256 = "651fcb5d03458c84e8b4c444c50b16c9ff9bd79c686478b77cb6e6cfff1163d6"
PREFLIGHT_COMMIT = "8582c04e99a44d4fac1ab482c4daf6cdcbfe2418"
PRODUCTION_SCATTER = Path(TILED).parent.parent / "calibration/production-scatter.npy"
PRODUCTION_INSERT = 0.25
METRICS = ("bias", "mae", "rmse", "exact", "withinOne")
STEPS = (
    ("F0", "shipped", "Shipped legacy release radiance (MAX over pixel centres in the cell, as served)."),
    ("F1", "implementation", "Production recipe re-run here: float32 global FFT scatter, MAX over pixel centres in the cell, production insertion filter E >= 0.25."),
    ("F2", "centreSampling", "Same production arrays read at the native pixel holding the H3 centre."),
    ("F3", "numerics", "Builder recipe at the centre: direct float64 scatter, periodic longitude, float32 radiance; r unrounded."),
    ("F4", "quantization", "r rounded to float32 as stored in ASTR v2."),
    ("F5", "sparseOmission", "Cells with float32 r below float32(0.32) are not stored and score as r = 0. This is the release field."),
)


def verify_inputs():
    """Pinned inputs: report hash, committed preregistration, raster and release hashes."""
    if sha256_file(REPORT) != CALIBRATION_REPORT_SHA256:
        raise CalibrationError("calibration-report.json differs from the sealed 14-14 report")
    report = json_file(REPORT)
    commit = require_committed_prereg()
    if report["preregistrationCommit"] != commit:
        raise CalibrationError("Report and committed preregistration disagree")
    if sha256_file(TILED) != report["derivedRasterSha256"]:
        raise CalibrationError("Tiled VNL raster differs from the report's derived raster")
    if sha256_file(VNL) != report["inputHashes"]["vnlGzipSha256"]:
        raise CalibrationError("Compressed VNL raster differs from the preregistered input")
    adoption, scale = report["adoption"], report["scaleDecision"]
    if adoption["chain"] != "legacy-ladder" or adoption["adopted"]:
        raise CalibrationError("This re-measurement applies only to the legacy-ladder fallback")
    profile = load_profile(adoption["modelVersion"])
    if profile["edges"] != scale["edges"] or profile["implicitUpperBound"] != scale["implicitUpperBound"]:
        raise CalibrationError("Scale decision disagrees with the contract profile")
    return report, commit, profile


def production_scatter(recipe):
    """The shipped pipeline's scatter grid, replicated from apply_skyglow.py (cached, hash-keyed)."""
    receipt = PRODUCTION_SCATTER.with_suffix(".json")
    key = {"rasterSha256": sha256_file(TILED), "recipe": recipe.describe(), "method": "apply_skyglow.py phases 1-2"}
    if PRODUCTION_SCATTER.exists() and receipt.exists():
        proof = json.loads(receipt.read_text())
        if proof["key"] == key and proof["sha256"] == sha256_file(PRODUCTION_SCATTER):
            return np.load(PRODUCTION_SCATTER)
    s = recipe.stride
    with rasterio.Env(GDAL_CACHEMAX=256 * 1024**2), rasterio.open(TILED) as src:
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
    scattered = np.maximum(fftconvolve(coarse, recipe.kernel32(), mode="same").astype(np.float32), 0)
    PRODUCTION_SCATTER.parent.mkdir(parents=True, exist_ok=True)
    np.save(PRODUCTION_SCATTER, scattered)
    receipt.write_text(json.dumps({"key": key, "sha256": sha256_file(PRODUCTION_SCATTER)}, indent=2) + "\n")
    return scattered


def production_values(raster, grid, scattered, cell):
    """(MAX over the cell's pixel centres after the insertion filter, value at the centre pixel)."""
    boundary = h3.cell_to_boundary(cell)
    lats = [p[0] for p in boundary]
    lons = [p[1] for p in boundary]
    if max(lons) - min(lons) > 180:
        raise CalibrationError(f"Station cell {cell} crosses the antimeridian")
    r0, c0 = grid.pixel_of(max(lats), min(lons))
    r1, c1 = grid.pixel_of(min(lats), max(lons))
    r0, c0, r1, c1 = max(r0 - 1, 0), max(c0 - 1, 0), min(r1 + 2, grid.height), min(c1 + 2, grid.width)
    data = np.maximum(raster.read(1, window=Window(c0, r0, c1 - c0, r1 - r0)), 0)
    ch, cw = scattered.shape
    best = 0.0
    for i in range(r1 - r0):
        for j in range(c1 - c0):
            row, col = r0 + i, c0 + j
            lon, lat = xy(raster.transform, [row], [col])
            lat, lon = float(np.ravel(lat)[0]), float(np.ravel(lon)[0])
            if lat < -85 or lat > 85 or lon < -180 or lon > 180 or h3.latlng_to_cell(lat, lon, 8) != cell:
                continue
            value = data[i, j] + scattered[min(row // grid.stride, ch - 1), min(col // grid.stride, cw - 1)]
            if value >= PRODUCTION_INSERT:
                best = max(best, float(np.float32(value)))
    lat, lon = h3.cell_to_latlng(cell)
    row, col = grid.pixel_of(lat, lon)
    direct = np.maximum(raster.read(1, window=Window(col, row, 1, 1))[0, 0], np.float32(0))
    centre = direct + scattered[min(row // grid.stride, ch - 1), min(col // grid.stride, cw - 1)]
    return best, float(np.float32(centre))


def field_steps(stations, recipe, edges32):
    """Per-station ratio for every step F0-F5 plus the release's stored values."""
    scattered = production_scatter(recipe)
    kernel64 = recipe.kernel64()
    steps = defaultdict(dict)
    values = {}
    wrapped = 0
    with rasterio.Env(GDAL_CACHEMAX=64 * 1024**2), rasterio.open(TILED) as raster:
        grid = Grid.from_raster(raster, recipe.stride)
        for station in stations:
            cell = station["h3"]
            shipped = station["legacy"].get("radiance", 0.0)
            maximum, centre = production_values(raster, grid, scattered, cell)
            lat, lon = h3.cell_to_latlng(cell)
            row, col, radiance, r32 = station_field(raster, grid, recipe, lat, lon, kernel64)
            wrapped += window_crosses_antimeridian(grid, recipe, grid.coarse_of(row, col)[1])
            keep = bool(r32 >= edges32[0])
            steps["F0"][cell] = astr_zone.legacy_ratio_from_radiance(shipped)
            steps["F1"][cell] = astr_zone.legacy_ratio_from_radiance(maximum)
            steps["F2"][cell] = astr_zone.legacy_ratio_from_radiance(centre)
            steps["F3"][cell] = float(ratio64(radiance))
            steps["F4"][cell] = float(r32)
            steps["F5"][cell] = float(r32) if keep else 0.0
            values[cell] = {"h3": cell, "row": row, "col": col, "radiance": float(radiance), "r": float(r32),
                            "stored": keep, "zone": int(np.searchsorted(edges32, r32, side="right") + 1) if keep else 1,
                            "shippedRadiance": float(shipped), "productionMax": maximum, "productionCentre": centre}
    return steps, values, wrapped, grid


def scored(stations, ratios):
    return [(s, evaluate_station(s, ratios[s["h3"]])) for s in stations]


def metric_block(stations, ratios):
    return group_metrics(scored(stations, ratios))


def paired(stations, release, shipped, seed):
    a, x = metric_block(stations, release)
    b, y = metric_block(stations, shipped)
    intervals = grouped_interval(np.column_stack((x, y)), seed, paired_transforms)
    named = None
    if intervals is not None:
        names = [f"{side}.{metric}" for side in ("release", "shipped", "releaseMinusShipped") for metric in METRICS]
        named = dict(zip(names, intervals, strict=True))
    return {"release": a, "shipped": b, "groupBootstrap95": named, "stations": [s["h3"] for s in stations]}


def label(ratio):
    return astr_zone.zone_from_ratio(ratio)


def status(steps, edge32):
    """Ladder label and sparse status per step. Sparse means the release would not store the cell:
    r < 0.32 for the float64 steps, float32 r < float32(0.32) once r is quantized (F4, F5)."""
    labels, sparse = {}, {}
    for index, (step, _, _) in enumerate(STEPS):
        labels[step] = {cell: label(r) for cell, r in steps[step].items()}
        if index >= 4:
            sparse[step] = {cell: bool(np.float32(r) < edge32) for cell, r in steps[step].items()}
        else:
            sparse[step] = {cell: r < 0.32 for cell, r in steps[step].items()}
    return labels, sparse


def decomposition(stations, adoption, steps, labels, sparse):
    rows = []
    for index, (step, name, description) in enumerate(STEPS):
        entry = {"step": step, "name": name, "description": description,
                 "heldOut130": metric_block(adoption, steps[step])[0]}
        references = []
        if index:
            previous = STEPS[index - 1][0]
            references = [("Previous", previous), ("Shipped", "F0")]
            entry["maxAbsRatioChangeFromPrevious"] = max(abs(steps[step][s["h3"]] - steps[previous][s["h3"]]) for s in stations)
        for reference_name, reference in references:
            for scope, members in (("130", adoption), ("167", stations)):
                entry[f"labelsChangedFrom{reference_name}{scope}"] = sum(
                    labels[step][s["h3"]] != labels[reference][s["h3"]] for s in members)
                entry[f"sparseChangedFrom{reference_name}{scope}"] = sum(
                    sparse[step][s["h3"]] != sparse[reference][s["h3"]] for s in members)
        rows.append(entry)
    return rows


def changed_stations(stations, steps, labels, sparse, adoption_cells):
    changed = []
    names = [step for step, _, _ in STEPS]
    for s in stations:
        cell = s["h3"]
        if labels["F0"][cell] == labels["F5"][cell] and sparse["F0"][cell] == sparse["F5"][cell]:
            continue
        changed.append({
            "h3": cell, "region": s["region"], "band": s["band"], "inHeldOut130": cell in adoption_cells,
            "observedZone": label(max(0, s["centre"])),
            "shipped": {"r": steps["F0"][cell], "zone": labels["F0"][cell], "sparse": sparse["F0"][cell]},
            "release": {"r": steps["F5"][cell], "zone": labels["F5"][cell], "sparse": sparse["F5"][cell]},
            "labelByStep": {step: labels[step][cell] for step in names},
            "labelChangedAt": [name for (step, name, _), before in zip(STEPS[1:], names[:-1], strict=True)
                               if labels[step][cell] != labels[before][cell]],
            "sparseChangedAt": [name for (step, name, _), before in zip(STEPS[1:], names[:-1], strict=True)
                                if sparse[step][cell] != sparse[before][cell]],
        })
    return changed


def preflight_comparison(overall, decomposition_rows):
    """Compare with the 14-15 preflight (local FFT diagnostic) as committed in PREFLIGHT_COMMIT."""
    import subprocess

    text = subprocess.check_output(["git", "show", f"{PREFLIGHT_COMMIT}:docs/data/zones/build-pilot.json"],
                                   cwd=EVIDENCE.parents[2], text=True)
    preflight = json.loads(text)["comparison"]
    release = overall["release"]
    before = preflight["centreWithSparsePolicy"]
    final = decomposition_rows[-1]
    return {
        "source": f"{PREFLIGHT_COMMIT}:docs/data/zones/build-pilot.json comparison.centreWithSparsePolicy",
        "method": preflight["method"],
        "metricDifference": {metric: release[metric] - before[metric] for metric in METRICS},
        "confusionIdentical": release["confusion"] == before["confusion"],
        "changedLadderLabels": {"preflight": preflight["changedLadderLabels"], "remeasured": final["labelsChangedFromShipped130"]},
        "changedSparseStatus": {"preflight": preflight["changedSparseStatus"], "remeasured": final["sparseChangedFromShipped130"]},
    }


def build_report(check=False):
    report, commit, profile = verify_inputs()
    recipe = Recipe.from_parameters(report["adoption"]["parameters"])
    edge32 = np.float32(profile["edges"][0])
    held = report["heldOut"]
    adoption_cells = set(held["overall"]["stations"])
    all_cells = set(held["allScored"]["stations"])
    regions = json_file(REGIONS)
    stations = [s for s in read_stations(regions, checked_records()) if s["h3"] in all_cells]
    adoption = [s for s in stations if s["h3"] in adoption_cells]
    if len(stations) != len(all_cells) or len(adoption) != len(adoption_cells):
        raise CalibrationError("Station set differs from the calibration report")
    edges32 = np.asarray(profile["edges"], dtype="<f4")
    steps, values, wrapped, grid = field_steps(stations, recipe, edges32)
    labels, sparse_status = status(steps, edge32)
    seed = json_file(EVIDENCE / "preregistration.json")["cv"]["seed"]

    # The shipped step must reproduce the sealed report exactly before anything is published.
    shipped_overall = metric_block(adoption, steps["F0"])[0]
    if shipped_overall != held["overall"]["legacy"]:
        raise CalibrationError("Shipped-field metrics do not reproduce calibration-report heldOut.overall.legacy")
    strata = defaultdict(list)
    for s in stations:
        strata["/".join((s["region"], s["band"], s["source"]))].append(s)
    for key, members in strata.items():
        if metric_block(members, steps["F0"])[0] != held["strata"][key]["legacy"]:
            raise CalibrationError(f"Shipped-field metrics do not reproduce stratum {key}")

    overall = paired(adoption, steps["F5"], steps["F0"], seed)
    all_scored = paired(stations, steps["F5"], steps["F0"], seed)
    by_stratum = {key: paired(members, steps["F5"], steps["F0"], seed) for key, members in sorted(strata.items())}
    targets = json_file(EVIDENCE / "preregistration.json")["targets"]
    failing = []
    for s, (measures, _, _) in scored(stations, steps["F5"]):
        if abs(float(measures[0])) > targets["rmse"]:
            failing.append({"h3": s["h3"], "region": s["region"], "bias": float(measures[0]), "tag": "cause unconfirmed"})
    ordered = sorted(values.values(), key=lambda v: int(v["h3"], 16))
    packed = np.zeros(len(ordered), dtype=[("h3", "<u8"), ("radiance", "<f4"), ("r", "<f4")])
    packed["h3"] = [int(v["h3"], 16) for v in ordered]
    packed["radiance"] = [v["radiance"] for v in ordered]
    packed["r"] = [v["r"] for v in ordered]
    disagree = sum(int(np.searchsorted(edges32, np.float32(steps["F5"][c]), side="right") + 1) != label(steps["F5"][c])
                   for c in values if steps["F5"][c] > 0)
    implementation = [v for v in ordered if v["productionMax"] != v["shippedRadiance"]]
    release = overall["release"]
    rows = decomposition(stations, adoption, steps, labels, sparse_status)
    document = {
        "artifact": "fallback-centre-evaluation", "version": 1, "createdOn": date.today().isoformat(),
        "purpose": ("Measured limits of the legacy-ladder fallback as the release builder produces it "
                    "(centre evaluation, float32 r, sparse omission), on the calibration report's held-out stations."),
        "inputs": {
            "calibrationReportSha256": CALIBRATION_REPORT_SHA256, "preregistrationCommit": commit,
            "derivedRasterSha256": report["derivedRasterSha256"], "vnlGzipSha256": report["inputHashes"]["vnlGzipSha256"],
            "legacyReleaseSha256": RELEASE_SHA, "treatedSha256": report["inputHashes"]["treatedSha256"],
            "regionsCommit": require_committed(REGIONS), "preflightCommit": PREFLIGHT_COMMIT,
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
            "bootstrapSeed": seed, "bootstrapColumnOrder": ["release", "shipped", "release-minus-shipped"],
        },
        "measuredLimits": {
            "field": "F5 (release field)", "n": release["n"], "nGroups": release["nGroups"],
            **{metric: release[metric] for metric in METRICS},
            "interval95": {metric: overall["groupBootstrap95"][f"release.{metric}"] for metric in METRICS} if overall["groupBootstrap95"] else None,
            "targets": {"absBias": targets["absBias"], "rmse": targets["rmse"]},
            "meetsTargets": abs(release["bias"]) <= targets["absBias"] and release["rmse"] <= targets["rmse"],
            "notValidatedBands": report["notValidatedBands"],
            "statement": ("These are the release's measured limits. They replace the shipped-field legacy numbers in "
                          "calibration-report.json, which describe a different (MAX-valued) field."),
        },
        "heldOut": {"overall": overall, "allScored": all_scored, "strata": by_stratum},
        "shippedReproducesCalibrationReport": True,
        "decomposition": rows,
        "preflightComparison": preflight_comparison(overall, rows),
        "implementationCheck": {
            "stationsWhereRecomputedMaxDiffersFromShipped": len(implementation),
            "maxAbsRadianceDifference": max((abs(v["productionMax"] - v["shippedRadiance"]) for v in ordered), default=0.0),
            "stations": [v["h3"] for v in implementation],
        },
        "changedStations": changed_stations(stations, steps, labels, sparse_status, adoption_cells),
        "failingStations": {"absBiasAboveMag": targets["rmse"], "count": len(failing), "stations": failing},
        "boundaryAgreement": {"storedCellsWhereFloat32EdgesAndZoneFromRatioDisagree": disagree},
        "antimeridian": {"stationsWhoseScatterWindowWraps": wrapped},
        "stationValues": {"order": "ascending unsigned H3", "packing": "<u8 h3, <f4 radiance, <f4 r",
                          "sha256": sha256(packed.tobytes()).hexdigest(), "values": ordered},
    }
    text = json.dumps(document, ensure_ascii=False, indent=2) + "\n"
    if check:
        if not OUTPUT.exists() or OUTPUT.read_text(encoding="utf-8") != text:
            raise CalibrationError("Regenerated re-measurement differs from the committed artifact")
    else:
        OUTPUT.write_text(text, encoding="utf-8")
    return document


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="regenerate and compare with the committed artifact")
    options = parser.parse_args()
    try:
        document = build_report(options.check)
    except (OSError, ValueError) as error:
        parser.exit(3, f"{error}\n")
    limits = document["measuredLimits"]
    print(f"release field: n {limits['n']}, bias {limits['bias']:+.3f}, RMSE {limits['rmse']:.3f}, "
          f"exact {limits['exact']:.3f}, within one {limits['withinOne']:.3f}; "
          f"{len(document['changedStations'])} stations changed; sha {sha256_file(OUTPUT)}")


if __name__ == "__main__":
    main()
