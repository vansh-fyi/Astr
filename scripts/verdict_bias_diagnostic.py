"""Explore the verdict bias using released inputs and a separate 2025 sample.

Run from any directory using Astr's scripts environment. Uses only local,
hash-checked inputs and prints the diagnostic as JSON.
"""

import csv
from collections import Counter
from datetime import date
import json
import math
from pathlib import Path
import statistics
import sys
from urllib.parse import parse_qs, urlsplit

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts/zone_ground"))

import astr_sky
from astr_zone import nelm_from_sqm
import h3
import sun_moon
import verdict_check
import verdict_inputs
from natural_inputs import hourly_values


def stats(values):
    n = len(values)
    if not n:
        return {"n": 0}
    return {
        "n": n,
        "bias": round(statistics.mean(values), 4),
        "median": round(statistics.median(values), 4),
        "rmse": round(math.sqrt(statistics.mean(v * v for v in values)), 4),
        "within1": round(statistics.mean(abs(v) <= 1 for v in values), 4),
    }


def zone_band(zone):
    return "1-3" if zone <= 3 else "4-6" if zone <= 6 else "7-9"


def decompose(row, model, regions):
    conversion = row["chart"] - nelm_from_sqm(row["sqm"])
    brightness = nelm_from_sqm(row["sqm"]) - nelm_from_sqm(model["sqm"])
    if not math.isclose(conversion + brightness + model["aerosol_loss"], model["e"], abs_tol=1e-10):
        raise ValueError("The decomposition does not reconstruct the current model's error")
    return {
        "cell": row["h3"],
        "region": verdict_check.region_of(row["lat"], row["lon"], regions),
        "band": zone_band(row["zone"]),
        "conversion": conversion,
        "brightness": brightness,
        "aerosol": model["aerosol_loss"],
        "e": model["e"],
        "sqm_error": model["sqm"] - row["sqm"],
    }


def slices(rows, score):
    def one(group):
        return {
            "cells": len({row["cell"] for row in group}),
            "regions": len({row["region"] for row in group}),
            **score(group),
        }

    return {
        "overall": one(rows),
        **{band: one([r for r in rows if r["band"] == band]) for band in ("1-3", "4-6", "7-9")},
    }


def training_score(group):
    fields = ("e", "conversion", "brightness", "aerosol", "sqm_error")
    return {field: stats([r[field] for r in group]) for field in fields}


def holdout_score(group, sqm_offset, chart_offset):
    end_to_end = [r for r in group if r["aerosol"] is not None]
    return {
        "matchedAerosolCells": len({r["cell"] for r in end_to_end}),
        "matchedAerosolRegions": len({r["region"] for r in end_to_end}),
        "matchedAerosolBaseline": stats([
            r["chart"] - nelm_from_sqm(r["predicted_sqm"]) + astr_sky.aerosol_loss_mag(r["aerosol"])
            for r in end_to_end
        ]),
        "matchedAerosolWithBothOffsets": stats([
            r["chart"] - nelm_from_sqm(r["predicted_sqm"] - sqm_offset)
            + astr_sky.aerosol_loss_mag(r["aerosol"]) - chart_offset
            for r in end_to_end
        ]),
        "sqm": stats([r["predicted_sqm"] - r["measured_sqm"] for r in group]),
        "sqmWithOffset": stats([r["predicted_sqm"] - sqm_offset - r["measured_sqm"] for r in group]),
        "chartGivenMeter": stats([r["chart"] - nelm_from_sqm(r["measured_sqm"]) for r in group]),
        "chartGivenMeterWithOffset": stats([
            r["chart"] - nelm_from_sqm(r["measured_sqm"]) - chart_offset for r in group
        ]),
    }


HOLDOUT_FIRST_DAY = "2025-07-01"


def frozen_rows(paths):
    """The frozen verdict reports whose readings and cells the holdout must never reuse."""
    return verdict_check.load_rows(paths.out_dir / "verdict-inputs.csv")


def fit_offsets(frozen, regions):
    """Fit the two exploratory offsets on frozen Set A only. Returns (train_rows, sqm_offset, chart_offset)."""
    train = []
    for row in frozen:
        if row["set"] != "A" or verdict_check.runtime_exclusion(row):
            continue
        model = verdict_check.model_hour(row)
        if model["cause"] in ("none", "light"):
            train.append(decompose(row, model, regions))
    chart_offset = statistics.mean(row["conversion"] for row in train)
    sqm_offset = statistics.median(row["sqm_error"] for row in train)
    return train, sqm_offset, chart_offset


def aerosol_from_log(log, cache_dir):
    """Read the archived CAMS blocks of the holdout days from an acquisition's requestsLog.

    Returns (values, keys): values maps (grid key, hour) to the CAMS value and keys is the set of grid keys
    (day, latitude index, longitude index) of every block read, including a block with no usable hour."""
    aerosol = {}
    keys = set()
    for receipt in log:
        if receipt["api"] != "cams-global":
            continue
        query = parse_qs(urlsplit(receipt["request"]).query)
        day = query["start_date"][0]
        if day < HOLDOUT_FIRST_DAY:
            continue
        lats = query["latitude"][0].split(",")
        lons = query["longitude"][0].split(",")
        payload = json.loads((Path(cache_dir) / receipt["file"]).read_bytes())
        blocks = payload if isinstance(payload, list) else [payload]
        for lat, lon, block in zip(lats, lons, blocks, strict=True):
            key = (day, round(float(lat) / 0.4), round(float(lon) / 0.4))
            keys.add(key)
            for hour, value in hourly_values(block, day).items():
                old = aerosol.setdefault((key, hour), value)
                if old != value:
                    raise ValueError("Conflicting values in archived aerosol cache")
    return aerosol, keys


def build_holdout(paths, document, frozen, regions, aerosol):
    """Select the July to December 2025 reports no frozen report shares a reading or an H3 cell with.

    Returns (holdout_rows, counts). Every row carries the reading id, the UTC day and hour and the CAMS grid key
    so a caller can match aerosol later; a row's aerosol is None when the mapping holds no value for it."""
    all_seen_ids = {row["readingId"] for row in frozen}
    all_seen_cells = {row["h3"] for row in frozen}

    def no_fetch(url):
        raise ValueError(f"Offline diagnostic is missing a locally cached input for {url}")

    daily, _ = verdict_inputs.load_flux(paths.cache_dir, no_fetch)
    locate = verdict_inputs.locate_factory()
    release = verdict_inputs.Release(paths.zones_bin, document["inputs"]["liveRelease"]["coverage"])
    first_day = date.fromisoformat(HOLDOUT_FIRST_DAY)
    counts = Counter()
    seen = set()
    holdout = []
    try:
        with (paths.raw_dir / "GaN2025.csv").open(newline="", encoding="utf-8-sig") as stream:
            for raw in csv.DictReader(stream):
                row = verdict_inputs.parse_report(2025, raw)
                utc = row["utc"]
                if utc is None or utc.date() < first_day:
                    continue
                counts["secondHalfRows"] += 1
                if row["sqm"] is None or not 14 <= row["sqm"] <= 23 or row["chart"] is None or row["cloud"] != "clear":
                    counts["notClearWithMeterAndChart"] += 1
                    continue
                lat, lon = row["lat"], row["lon"]
                if not (-90 <= lat <= 90 and -180 <= lon <= 180) or (lat, lon) == (0, 0):
                    counts["position"] += 1
                    continue
                sun, moon = sun_moon.altitudes(utc, lat, lon)
                if sun > -18.5 or moon > -1:
                    counts["sunOrMoon"] += 1
                    continue
                signature = (utc, lat, lon, row["sqm"], row["chart"])
                if signature in seen:
                    counts["duplicate"] += 1
                    continue
                seen.add(signature)
                cell = h3.latlng_to_cell(lat, lon, 8)
                if row["readingId"] in all_seen_ids or cell in all_seen_cells:
                    counts["seenReadingOrCell"] += 1
                    continue
                resolved = release.resolve(cell)
                if resolved.reason:
                    counts[resolved.reason] += 1
                    continue
                flux = verdict_inputs.trailing_flux(daily, utc.date().isoformat())
                if flux is None:
                    counts["noFlux"] += 1
                    continue
                raw_sqm = astr_sky.sqm_effective(resolved.r, natural=astr_sky.natural_term(flux))
                _, aerosol_key = locate({"day": utc.date().isoformat(), "h3": cell})
                hour = utc.replace(minute=0, second=0, microsecond=0).strftime("%Y-%m-%dT%H:%M")
                aod = aerosol.get((aerosol_key, hour))
                holdout.append({
                    "cell": cell, "region": verdict_check.region_of(lat, lon, regions),
                    "band": zone_band(resolved.zone), "chart": row["chart"], "measured_sqm": row["sqm"],
                    "predicted_sqm": raw_sqm, "aerosol": aod,
                    "readingId": row["readingId"], "day": utc.date().isoformat(), "hour": hour,
                    "aerosol_key": aerosol_key,
                })
                counts["kept"] += 1
    finally:
        release.close()
    return holdout, counts


def main():
    paths = verdict_inputs.default_paths(ROOT)
    document, _ = verdict_inputs.startup_guard(ROOT)
    verdict_inputs.verify_inputs(document, paths, ROOT)
    issues = verdict_inputs.check_outputs(paths.out_dir, paths.cache_dir)
    if issues:
        raise ValueError("Historical inputs failed validation: " + " | ".join(issues))

    with (ROOT / "docs/data/zones/regions.json").open(encoding="utf-8") as stream:
        regions = json.load(stream)

    frozen = frozen_rows(paths)
    train, sqm_offset, chart_offset = fit_offsets(frozen, regions)
    with (paths.out_dir / "acquisition-receipts.json").open(encoding="utf-8") as stream:
        receipts = json.load(stream)
    aerosol, _ = aerosol_from_log(receipts["requestsLog"], paths.cache_dir)
    holdout, counts = build_holdout(paths, document, frozen, regions, aerosol)

    print(json.dumps({
        "fittedExploratoryOffsets": {
            "sqmModelMinusMeasuredMedian": sqm_offset,
            "chartMinusMeterMean": chart_offset,
        },
        "frozen": slices(train, training_score),
        "holdoutCounts": counts,
        "holdout": slices(holdout, lambda group: holdout_score(group, sqm_offset, chart_offset)),
    }, indent=2))


if __name__ == "__main__":
    main()
