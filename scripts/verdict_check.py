#!/usr/bin/env python3
"""The preregistered end-to-end verdict check (plan 14.1-17, D-28, D-29, D-37, D-38).

It runs the complete Python reference model (scripts/astr_sky.py with astr_zone.py) for every kept Globe at Night
report in docs/data/verdict/verdict-inputs.csv, at the report's place and hour, with that hour's archived cloud
(Set B), CAMS aerosol, Moon and trailing 30-day solar flux and the live release's r, and compares the model's
limiting magnitude and sky state with what the observer reported. Every set definition, mapping, band rule,
margin, gate and variant list is read from the committed docs/data/verdict/preregistration.json, never from a
constant of this file; the model is imported and called, never re-implemented.

The check refuses to run unless the preregistration is committed and unmodified, the model files still hash to
the recorded values (a post-hoc re-run after a switch-off is the one exception and says so in its output), the
acquired inputs hash to their receipts and this script is itself committed. It computes nothing otherwise, and it
never fills a missing input: a report that lacks one is excluded and counted by its preregistered code.

The check reports agreement and scatter, not the accuracy of any single night. It cannot validate aurora, and it
cannot resolve natural-term effects below the observer scatter. It makes no network call.

Usage:
    python3 scripts/verdict_check.py --run              # write docs/data/verdict/verdict-check.json
    python3 scripts/verdict_check.py --check            # re-run in memory, compare byte for byte with the file
    python3 scripts/verdict_check.py --run --post-hoc   # write verdict-check-after.json, labelled post hoc
    python3 scripts/verdict_check.py --check --post-hoc
"""

import argparse
import contextlib
import csv
import itertools
import json
import math
import statistics
import subprocess
import sys
from collections import Counter, namedtuple
from datetime import datetime
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent
SCRIPT = Path(__file__).resolve()
sys.path.insert(0, str(SCRIPTS))
sys.path.insert(0, str(SCRIPTS / "zone_ground"))

import astr_sky  # noqa: E402
import astr_zone  # noqa: E402
import verdict_prereg as vp  # noqa: E402
from natural_inputs import galactic_latitude, zenith_radec  # noqa: E402

SCRIPT_RELATIVE = "scripts/verdict_check.py"
VERDICT_DIR = "docs/data/verdict"
INPUTS_RELATIVE = f"{VERDICT_DIR}/verdict-inputs.csv"
EXCLUSIONS_RELATIVE = f"{VERDICT_DIR}/exclusions-acquisition.json"
RECEIPTS_RELATIVE = f"{VERDICT_DIR}/acquisition-receipts.json"
RESULTS_RELATIVE = f"{VERDICT_DIR}/verdict-check.json"
AFTER_RELATIVE = f"{VERDICT_DIR}/verdict-check-after.json"
REGIONS_RELATIVE = "docs/data/zones/regions.json"
GROUND_INPUTS_RELATIVE = "docs/data/zones/ground-inputs.csv"

# The columns the acquisition script wrote (scripts/zone_ground/verdict_inputs.py COLUMNS); a test keeps them equal.
COLUMNS = ("set", "readingId", "utc", "lat", "lon", "h3", "limitingMag", "cloudClass", "sqm", "sunAlt", "moonAlt",
           "moonIllumination", "zoneR", "rSource", "aod550", "aodSource", "f30", "cloudForecast", "cloudEra5",
           "elevation", "excludedReason", "zone", "stratum", "elevationModel")
STATES = astr_sky.STATES

# Run-time exclusion order: the preregistration's `exclusions` list, restricted to the codes a table row can meet.
EXCLUSION_ORDER = ("chart-missing", "aod-missing", "weather-hour-missing", "flux-missing", "elevation-missing",
                   "no-zone", "sun-above-minus-18")
# Measure definitions of statistics.measures: within0.5 and within1.0 are shares of |e| <= 0.5 and <= 1.0 mag and
# robustScatter is the median absolute deviation times 1.4826.
WITHIN_BOUNDS = (("within0.5", 0.5), ("within1.0", 1.0))
MAD_SCALE = 1.4826
# regimes.galacticLatitude is keyed atOrAbove40 and below40; hemisphere.north is latitude 0 or greater; the Moon is up
# above an altitude of 0 degrees (sets.B.strata.dimensions.moon).
GALACTIC_CUT_DEG = 40.0
HEMISPHERE_SPLIT_DEG = 0.0
MOON_UP_ALTITUDE_DEG = 0.0
SLICES = ("overall", "causeNoneOrLight")
NONE_OR_LIGHT = ("none", "light")
REPORT_COLUMNS = ("set", "readingId", "h3", "region", "hemisphere", "zone", "band", "cloudClass", "moonState",
                  "galacticBand", "chart", "nelmPred", "e", "sqmResidual", "observedState", "predictedState", "cause")

# One model run: `natural` None is the model's own natural_term(F30), a number replaces it (the Phase 13 baseline is
# 1.0); `disabled` names the NATURAL_ENABLE_* constants set False for the run; `cloud` names the Set B cloud column.
Variant = namedtuple("Variant", "name natural disabled cloud")
FULL = Variant("full", None, (), "forecast")
BASELINE = Variant("phase13", 1.0, (), "forecast")
CLOUD_COLUMNS = {"forecast": "cloudForecast", "era5": "cloudEra5"}


class CheckError(Exception):
    """A guard or an input problem stopped the check; nothing was computed or written."""


# ------------------------------------------------------------------------------------------------ the model run


@contextlib.contextmanager
def constants(overrides):
    """Set astr_sky constants for one run and restore them afterwards, also when the body raises."""
    missing = [name for name in overrides if not hasattr(astr_sky, name)]
    if missing:
        raise CheckError(f"astr_sky defines no constant named {', '.join(missing)}")
    saved = {name: getattr(astr_sky, name) for name in overrides}
    try:
        for name, value in overrides.items():
            setattr(astr_sky, name, value)
        yield
    finally:
        for name, value in saved.items():
            setattr(astr_sky, name, value)


def _number(text):
    text = (text or "").strip()
    if not text:
        return None
    try:
        return float(text)
    except ValueError:
        return None


def _chart(text):
    text = (text or "").strip()
    return int(text) if text in {"1", "2", "3", "4", "5", "6", "7"} else None


def parse_rows(text):
    """Typed rows from the text of verdict-inputs.csv. A blank or unreadable value becomes None, never a default."""
    reader = csv.DictReader(text.splitlines())
    if tuple(reader.fieldnames or ()) != COLUMNS:
        raise CheckError(f"the input table's columns {reader.fieldnames} are not the acquisition columns")
    rows = []
    for raw in reader:
        zone = _number(raw["zone"])
        rows.append({
            "set": raw["set"], "readingId": raw["readingId"], "utc": raw["utc"], "lat": _number(raw["lat"]),
            "lon": _number(raw["lon"]), "h3": raw["h3"], "chart": _chart(raw["limitingMag"]),
            "cloudClass": raw["cloudClass"], "sqm": _number(raw["sqm"]), "sunAlt": _number(raw["sunAlt"]),
            "moonAlt": _number(raw["moonAlt"]), "moonIllumination": _number(raw["moonIllumination"]),
            "zoneR": _number(raw["zoneR"]), "rSource": raw["rSource"], "aod550": _number(raw["aod550"]),
            "f30": _number(raw["f30"]), "cloudForecast": _number(raw["cloudForecast"]),
            "cloudEra5": _number(raw["cloudEra5"]), "elevation": _number(raw["elevation"]),
            "zone": None if zone is None else int(zone), "stratum": raw["stratum"],
            "elevationModel": _number(raw["elevationModel"]),
        })
    return rows


def load_rows(path):
    return parse_rows(Path(path).read_text(encoding="utf-8"))


def _finite(value):
    return isinstance(value, (int, float)) and math.isfinite(value)


def runtime_exclusion(row, cloud="forecast"):
    """The first preregistered exclusion code a row meets at run time, or None. Nothing is defaulted.

    A value with no preregistered code (position, instant, Sun, Moon) is not excluded quietly: its absence means the
    receipted table was altered, so the run stops."""
    for field in ("lat", "lon", "sunAlt", "moonAlt", "moonIllumination"):
        if not _finite(row[field]):
            raise CheckError(f"{row['readingId']}: {field} is missing; the check has no code to exclude it under")
    if not (isinstance(row["chart"], int) and 1 <= row["chart"] <= 7):
        return "chart-missing"
    if not (_finite(row["aod550"]) and row["aod550"] >= 0):
        return "aod-missing"
    if row["set"] == "B":
        value = row[CLOUD_COLUMNS[cloud]]
        if not (_finite(value) and 0 <= value <= 100):
            return "weather-hour-missing"
    if not _finite(row["f30"]):
        return "flux-missing"
    if not _finite(row["elevation"]):
        return "elevation-missing"
    if not (_finite(row["zoneR"]) and row["zoneR"] >= 0):
        return "no-zone"
    if row["sunAlt"] > astr_sky.SUN_ALTITUDE_DARK:
        return "sun-above-minus-18"
    return None


def default_fractions():
    document = json.loads((ROOT / vp.PREREG_RELATIVE).read_text())
    return document["outcome"]["observedState"]["cloudFractions"]


def observed_state(row, fractions=None):
    """sky_state(cloud, r_obs, r_obs) with r_obs from the chart number taken as a limiting magnitude (A10)."""
    fractions = fractions or default_fractions()
    if row["cloudClass"] not in fractions:
        raise CheckError(f"{row['readingId']}: cloud class {row['cloudClass']!r} is not one of the preregistered four")
    r_obs = max(0.0, astr_zone.ratio_from_sqm(astr_sky.sqm_from_nelm(row["chart"])))
    return astr_sky.sky_state(fractions[row["cloudClass"]], r_obs, r_obs)


def _cloud(row, variant):
    if row["set"] == "A":
        return 0.0                      # Set A is clear as reported
    return row[CLOUD_COLUMNS[variant.cloud]] / 100.0


def model_hour(row, variant=FULL, fractions=None):
    """The complete model for one report's place and hour (D-28): dark from the Sun gate, cloud, r from the live
    release, the Moon through moon_ratio at the zenith with k_V from the hour's aerosol and the report's elevation,
    aerosol loss, the natural term, then hour_quality, instant_state and why."""
    with constants({name: False for name in variant.disabled}):
        natural = astr_sky.natural_term(row["f30"]) if variant.natural is None else float(variant.natural)
        dark = row["sunAlt"] <= astr_sky.SUN_ALTITUDE_DARK
        cloud = _cloud(row, variant)
        moon_zenith = 90.0 - row["moonAlt"]
        k_v = astr_sky.extinction_k_v(row["aod550"], row["elevation"])
        phase = astr_sky.phase_angle_from_illumination(row["moonIllumination"])
        b_moon = astr_sky.moon_ratio(0.0, moon_zenith, moon_zenith, phase, k_v)
        loss = astr_sky.aerosol_loss_mag(row["aod550"])
        hour = astr_sky.hour_quality(dark, cloud, row["zoneR"], b_moon, loss, natural)
        state = astr_sky.instant_state(hour)
        cause = astr_sky.why(cloud, row["zoneR"], row["zoneR"] + b_moon, loss, hour["r_eq"], natural)["primary"]
    if state is None:
        raise CheckError(f"{row['readingId']}: the model's own Sun gate says the hour is not dark")
    return {"nelm": hour["nelm"], "sqm": hour["sqm"], "state": state, "cause": cause, "cloud": cloud,
            "natural": natural, "b_moon": b_moon, "aerosol_loss": loss, "r_eq": hour["r_eq"],
            "e": row["chart"] - hour["nelm"], "observed": observed_state(row, fractions)}


def run_variant(rows, variant, fractions=None):
    return [model_hour(row, variant, fractions) for row in rows]


# ----------------------------------------------------------------------------------------------- statistics


def _rmse(values):
    return math.sqrt(math.fsum(v * v for v in values) / len(values)) if values else None


def summarize(errors):
    """n, the two shares, bias, MAD times 1.4826 and RMSE of a list of errors; None (never zero) for no errors."""
    n = len(errors)
    result = {"n": n}
    if n == 0:
        result.update({name: None for name, _ in WITHIN_BOUNDS})
        result.update({"bias": None, "robustScatter": None, "rmse": None})
        return result
    for name, bound in WITHIN_BOUNDS:
        result[name] = sum(1 for e in errors if abs(e) <= bound) / n
    median = statistics.median(errors)
    result["bias"] = math.fsum(errors) / n
    result["robustScatter"] = statistics.median(abs(e - median) for e in errors) * MAD_SCALE
    result["rmse"] = _rmse(errors)
    return result


def stat_block(entries, band_rule=None):
    """summarize plus the distinct H3 cells (stations) and regions behind the figures. With a band rule the block is
    labelled not validated when it has fewer stations or regions than the rule asks (counted, never scored)."""
    block = summarize([entry["e"] for entry in entries])
    block["stations"] = len({entry["h3"] for entry in entries})
    block["regions"] = len({entry["region"] for entry in entries})
    if band_rule is not None:
        enough = block["stations"] >= band_rule["minStations"] and block["regions"] >= band_rule["minRegions"]
        block["status"] = "validatable" if enough else band_rule["label"]
    return block


def confusion(pairs):
    """6 by 6 counts (observed rows, predicted columns) over astr_sky.STATES, the exact and within-one shares on
    non-cloudy pairs (cloudy removed from the order) and the cloudy hit and miss rates of the observed-cloudy pairs."""
    states = list(STATES)
    index = {state: i for i, state in enumerate(states)}
    matrix = [[0] * len(states) for _ in states]
    for observed, predicted in pairs:
        if observed not in index or predicted not in index:
            raise CheckError(f"unknown state in the pair ({observed}, {predicted})")
        matrix[index[observed]][index[predicted]] += 1
    order = {state: i for i, state in enumerate(s for s in states if s != "cloudy")}
    non_cloudy = [(o, p) for o, p in pairs if o != "cloudy" and p != "cloudy"]
    observed_cloudy = [(o, p) for o, p in pairs if o == "cloudy"]
    hit = sum(1 for _, p in observed_cloudy if p == "cloudy")
    return {
        "states": states, "matrix": matrix, "n": len(pairs), "nonCloudyPairs": len(non_cloudy),
        "exact": sum(1 for o, p in non_cloudy if o == p) / len(non_cloudy) if non_cloudy else None,
        "withinOne": sum(1 for o, p in non_cloudy if abs(order[o] - order[p]) <= 1) / len(non_cloudy)
        if non_cloudy else None,
        "cloudy": {
            "observedCloudy": len(observed_cloudy), "hit": hit,
            "hitRate": hit / len(observed_cloudy) if observed_cloudy else None,
            "missRate": (len(observed_cloudy) - hit) / len(observed_cloudy) if observed_cloudy else None,
            "predictedCloudyNotObserved": sum(1 for o, p in pairs if p == "cloudy" and o != "cloudy"),
        },
    }


# --------------------------------------------------------------------------------------- paired comparison


def failure_test(rmse_full, rmse_base, margin):
    """RMSE_full - RMSE_baseline > max(minMag, minFraction * RMSE_baseline): the preregistered failure test."""
    threshold = max(margin["minMag"], margin["minFraction"] * rmse_base)
    difference = rmse_full - rmse_base
    return {"rmseFull": rmse_full, "rmseBaseline": rmse_base, "difference": difference, "threshold": threshold,
            "failed": difference > threshold}


def _slice_indices(mask):
    return {"overall": list(range(len(mask))), "causeNoneOrLight": [i for i, flag in enumerate(mask) if flag]}


def _pick(errors, indices):
    return [errors[i] for i in indices]


def _slice_tests(full, baseline, mask, margin):
    tests = {}
    for name, indices in _slice_indices(mask).items():
        if not indices:
            tests[name] = {"n": 0, "rmseFull": None, "rmseBaseline": None, "difference": None, "threshold": None,
                           "failed": False, "evaluable": False}
            continue
        test = failure_test(_rmse(_pick(full, indices)), _rmse(_pick(baseline, indices)), margin)
        test.update({"n": len(indices), "evaluable": True})
        tests[name] = test
    return tests


def paired_comparison(errors, none_or_light, margin, terms):
    """The paired comparison of the full model with the Phase 13 baseline on the same rows, overall and on the rows
    whose cause (the full model's) is none or light, and of each single-term ablation. `errors` holds the lists
    'full', 'baseline' and 'ablations' {term: errors}. `suggested` orders, on the first failing slice, the terms
    whose ablation lowers the RMSE, most first."""
    slices = _slice_tests(errors["full"], errors["baseline"], none_or_light, margin)
    indices = _slice_indices(none_or_light)
    ablations = {}
    for term in terms:
        values = errors["ablations"][term["term"]]
        ablations[term["term"]] = {name: _rmse(_pick(values, indices[name])) if indices[name] else None
                                   for name in SLICES}
    failed = [name for name in SLICES if slices[name]["failed"]]
    suggested = []
    if failed:
        first = failed[0]
        full_rmse = slices[first]["rmseFull"]
        ranked = sorted((ablations[t["term"]][first], i, t["term"]) for i, t in enumerate(terms)
                        if ablations[t["term"]][first] is not None and ablations[t["term"]][first] < full_rmse)
        suggested = [name for _, _, name in ranked]
    return {"rows": len(none_or_light), "margin": margin, "slices": slices, "ablations": ablations,
            "failed": bool(failed), "failedSlices": failed, "suggested": suggested}


def identify_switch_off(errors_for, baseline_errors, none_or_light, margin, terms):
    """The preregistered identification: while the remaining model fails the test, switch off the term whose
    single-term ablation lowers the RMSE most on the first failing slice; stop when the model passes or no ablation
    helps. `errors_for(disabled)` returns the full model's errors with those constants set False.
    Returns (disabled constants in switch-off order, the steps taken)."""
    disabled, steps = [], []
    while True:
        current = errors_for(tuple(disabled))
        tests = _slice_tests(current, baseline_errors, none_or_light, margin)
        failing = [name for name in SLICES if tests[name]["failed"]]
        remaining = [term for term in terms if term["constant"] not in disabled]
        if not failing or not remaining:
            break
        indices = _slice_indices(none_or_light)[failing[0]]
        before = _rmse(_pick(current, indices))
        best = None
        for term in remaining:
            after = _rmse(_pick(errors_for(tuple(disabled) + (term["constant"],)), indices))
            if after < before and (best is None or after < best[0]):
                best = (after, term)
        if best is None:
            break
        disabled.append(best[1]["constant"])
        steps.append({"constant": best[1]["constant"], "term": best[1]["term"], "slice": failing[0],
                      "rmseBefore": before, "rmseAfter": best[0]})
    return disabled, steps


def evaluate_gates(doc, none_or_light_errors, paired):
    """Every preregistered gate as {passed, value, threshold, n}. The thresholds come from the preregistration; a gate
    with no rows to judge is not passed. Set B has no gate."""
    gate = doc["gates"]["setA"]
    n = len(none_or_light_errors)
    summary = summarize(none_or_light_errors)
    share, bias = summary["within1.0"], summary["bias"]
    verdicts = {
        "setA.minShareWithin1Mag": {"passed": share is not None and share >= gate["minShareWithin1Mag"],
                                    "value": share, "threshold": gate["minShareWithin1Mag"], "n": n},
        "setA.maxAbsBias": {"passed": bias is not None and abs(bias) <= gate["maxAbsBias"],
                            "value": None if bias is None else abs(bias), "signedBias": bias,
                            "threshold": gate["maxAbsBias"], "n": n},
    }
    for name, label in (("overall", "pairedComparison.overall"), ("causeNoneOrLight", "pairedComparison.causeNoneOrLight")):
        test = paired["slices"][name]
        verdicts[label] = {"passed": test["evaluable"] and not test["failed"], "value": test["difference"],
                           "threshold": test["threshold"], "n": test["n"]}
    return {"verdicts": verdicts, "setB": doc["gates"]["setB"], "assumption": doc["gates"]["assumption"],
            "looseness": doc["gates"]["looseness"], "setARows": gate["rows"]}


# ----------------------------------------------------------------------------------------------- the run


def region_of(lat, lon, regions):
    """First matching half-open rectangle of docs/data/zones/regions.json, lower edge inclusive, else the fallback."""
    for rule in regions["rules"]:
        if rule.get("fallback"):
            return rule["id"]
        south, north = rule["latitude"]
        west, east = rule["longitude"]
        if south <= lat < north and west <= lon < east:
            return rule["id"]
    raise CheckError("the region rules have no fallback")


def _band_of(zone, thresholds):
    for name, (low, high) in sorted(thresholds.items(), key=lambda item: item[1][0]):
        if low <= zone <= high:
            return name
    raise CheckError(f"zone {zone} lies in no preregistered band")


def _instant(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


def _galactic(row, galactic_a):
    if row["set"] == "A":
        if row["readingId"] not in galactic_a:
            raise CheckError(f"{row['readingId']}: no galacticB in the Phase 14 inputs for a Set A report")
        return galactic_a[row["readingId"]]
    return galactic_latitude(*zenith_radec(_instant(row["utc"]), row["lat"], row["lon"]))


def _group(items, key, order, band_rule=None):
    """A stat_block per key value, every value in `order` present (an empty one has n 0 and no statistics)."""
    out = {}
    for value in order:
        out[value] = stat_block([item["entry"] for item in items if key(item) == value], band_rule)
    return out


def _measures_row(values):
    block = summarize(values)
    return {name: block[name] for name in ("n", "within0.5", "within1.0", "bias", "robustScatter", "rmse")}


def _difference(a, b):
    return {key: (None if a[key] is None or b[key] is None else a[key] - b[key])
            for key in ("within0.5", "within1.0", "bias", "robustScatter", "rmse")}


def _same_night_pairs(items):
    """Pairs of used reports at the same H3 cell on the same UTC calendar date, each report counted once overall."""
    groups, seen = {}, set()
    for item in items:
        row = item["row"]
        if row["readingId"] in seen:
            continue
        seen.add(row["readingId"])
        groups.setdefault((row["h3"], row["utc"][:10]), []).append(row["chart"])
    squares, pairs, cells = [], 0, 0
    for charts in groups.values():
        if len(charts) >= 2:
            cells += 1
            for a, b in itertools.combinations(charts, 2):
                squares.append((a - b) ** 2)
                pairs += 1
    sd = math.sqrt(math.fsum(squares) / pairs / 2.0) if pairs else None
    return {"pairs": pairs, "cells": cells, "sd": sd, "reportsUsed": len(seen),
            "definition": "RMS of the chart-number differences over all pairs at one H3 cell on one UTC date, "
                          "divided by sqrt(2)"}


def run_check(doc, rows, *, regions, galactic_a, acquisition, provenance, post_hoc=None):
    """Compute every preregistered table. Pure: the inputs are the committed preregistration, the typed rows and the
    small context files; nothing is read or written here. Rows are processed in (set, readingId) order, so the
    result does not depend on the input order."""
    fractions = doc["outcome"]["observedState"]["cloudFractions"]
    band_rule = doc["bands"]["notValidatedRule"]
    thresholds = {name: tuple(bounds) for name, bounds in doc["bands"]["thresholds"].items()}
    margin = doc["pairedComparison"]["margin"]
    terms = [{"term": entry["term"], "constant": entry["constant"]} for entry in doc["pairedComparison"]["ablations"]]
    cause_values = doc["causes"]["values"]
    galactic_keys = doc["regimes"]["galacticLatitude"]
    if not {"atOrAbove40", "below40"} <= set(galactic_keys):
        raise CheckError("the preregistration's galactic regimes are not the ones this script cuts at 40 degrees")

    ordered = sorted(rows, key=lambda row: (row["set"], row["readingId"]))
    kept, runtime = [], {"A": Counter(), "B": Counter()}
    for row in ordered:
        code = runtime_exclusion(row, FULL.cloud)
        if code:
            runtime[row["set"]][code] += 1
            continue
        kept.append(row)

    full = [model_hour(row, FULL, fractions) for row in kept]
    items = []
    for row, result in zip(kept, full):
        region = region_of(row["lat"], row["lon"], regions)
        band = _band_of(row["zone"], thresholds)
        items.append({
            "row": row, "res": result, "region": region, "set": row["set"], "band": band,
            "hemisphere": "north" if row["lat"] >= HEMISPHERE_SPLIT_DEG else "south",
            "moonState": "up" if row["moonAlt"] > MOON_UP_ALTITUDE_DEG else "down",
            "galacticBand": "atOrAbove40" if abs(_galactic(row, galactic_a)) >= GALACTIC_CUT_DEG else "below40",
            "sqmBand": (_band_of(astr_zone.zone_from_ratio(astr_zone.ratio_from_sqm(row["sqm"])), thresholds)
                        if row["set"] == "A" and _finite(row["sqm"]) else None),
            "entry": {"e": result["e"], "h3": row["h3"], "region": region},
        })

    by_set = {key: [item for item in items if item["set"] == key] for key in ("A", "B")}
    results = {
        "version": 1,
        "label": "post-hoc" if post_hoc else "preregistered",
        "purpose": doc["purpose"],
        "preregistrationCommit": provenance["preregistrationCommit"],
        "provenance": provenance,
        "modelConstants": {name: getattr(astr_sky, name) for name in (
            "NATURAL_ENABLE_AIRGLOW", "NATURAL_ENABLE_ZODIACAL", "NATURAL_ENABLE_STARLIGHT", "GAMMA_MAG_PER_SFU",
            "F_REF", "NATURAL_MIN", "SUN_ALTITUDE_DARK", "AOD_REFERENCE", "AOD_TESTED_MAX")},
        "outcome": {"e": doc["outcome"]["e"], "chartMagnitude": doc["outcome"]["chartMagnitude"],
                    "weather": doc["acquisition"]["unverified"]},
        "limits": list(doc["reporting"]["limits"]) + [
            doc["observerScatter"]["aurora"], doc["observerScatter"]["resolution"], doc["gates"]["looseness"],
            "historical inputs are archived, unverified model output"],
    }
    if post_hoc:
        results["postHoc"] = post_hoc

    results["sets"] = {}
    results["statistics"], results["bands"], results["causes"] = {}, {}, {}
    results["hemispheres"], results["regimes"], results["confusion"] = {}, {}, {}
    for key, group in by_set.items():
        definition = doc["sets"][key]
        results["sets"][key] = {
            "name": definition["name"], "definition": definition["rows"] if key == "A" else definition["selection"],
            "analysed": len(group), "acquisition": acquisition["setA" if key == "A" else "setB"],
            "excludedAtRunTime": dict(sorted(runtime[key].items())),
        }
        results["statistics"][key] = stat_block([item["entry"] for item in group])
        bands = {"basis": {"release": doc["bands"]["basis"]["primary"]},
                 "notValidatedRule": band_rule,
                 "release": _group(group, lambda item: item["band"], list(thresholds), band_rule)}
        if key == "A":
            bands["basis"]["measuredSqm"] = doc["bands"]["basis"]["setAAlso"]
            sqm_items = [item for item in group if item["sqmBand"] is not None]
            bands["measuredSqm"] = _group(sqm_items, lambda item: item["sqmBand"], list(thresholds), band_rule)
        results["bands"][key] = bands
        results["causes"][key] = {"source": doc["causes"]["source"], "confirmation": doc["causes"]["confirmation"],
                                  "values": _group(group, lambda item: item["res"]["cause"], cause_values)}
        results["hemispheres"][key] = _group(group, lambda item: item["hemisphere"], list(doc["hemisphere"]))
        results["regimes"][key] = {
            "galacticLatitude": _group(group, lambda item: item["galacticBand"], ["atOrAbove40", "below40"]),
            "zodiacal": doc["regimes"]["zodiacal"]}
        results["confusion"][key] = confusion([(item["res"]["observed"], item["res"]["state"]) for item in group])
    results["cloudClasses"] = {"B": _group(by_set["B"], lambda item: item["row"]["cloudClass"],
                                           list(doc["outcome"]["observedState"]["cloudFractions"]))}
    results["moonStates"] = {"B": _group(by_set["B"], lambda item: item["moonState"], ["up", "down"])}
    sqm_residuals = [item["res"]["sqm"] - item["row"]["sqm"] for item in by_set["A"] if _finite(item["row"]["sqm"])]
    results["sqmResidual"] = {"A": _measures_row(sqm_residuals),
                              "definition": doc["statistics"]["alsoSetA"]}
    results["aerosolOutOfTestedRange"] = {
        "threshold": astr_sky.AOD_TESTED_MAX, "note": "flagged, never clamped",
        **{key: sum(1 for item in group if not astr_sky.aerosol_in_tested_range(item["row"]["aod550"]))
           for key, group in by_set.items()}}

    # The paired comparison (Set A, the full model against the Phase 13 baseline and each single-term ablation).
    set_a_rows = [item["row"] for item in by_set["A"]]
    cache = {}

    def errors_for(disabled):
        disabled = tuple(sorted(disabled))
        if disabled not in cache:
            variant = Variant("full-minus-" + "-".join(disabled), None, disabled, "forecast")
            cache[disabled] = [item["e"] for item in run_variant(set_a_rows, variant, fractions)]
        return cache[disabled]

    full_errors = errors_for(())
    baseline_errors = [item["e"] for item in run_variant(set_a_rows, BASELINE, fractions)]
    mask = [item["res"]["cause"] in NONE_OR_LIGHT for item in by_set["A"]]
    ablation_errors = {term["term"]: errors_for((term["constant"],)) for term in terms}
    paired = paired_comparison({"full": full_errors, "baseline": baseline_errors, "ablations": ablation_errors},
                               mask, margin, terms)
    paired["baseline"] = doc["pairedComparison"]["baseline"]
    paired["full"] = doc["pairedComparison"]["full"]
    paired["failureTest"] = doc["pairedComparison"]["failureTest"]
    paired["rowsDescription"] = doc["pairedComparison"]["rows"]
    paired["variants"] = {"full": _measures_row(full_errors), "baseline": _measures_row(baseline_errors),
                          **{"ablation:" + name: _measures_row(values) for name, values in ablation_errors.items()}}
    disabled, steps = identify_switch_off(errors_for, baseline_errors, mask, margin, terms)
    paired["identification"] = {"rule": doc["pairedComparison"]["switchOffIdentification"], "steps": steps}
    results["pairedComparison"] = paired

    none_or_light_errors = [e for e, flag in zip(full_errors, mask) if flag]
    results["gates"] = evaluate_gates(doc, none_or_light_errors, paired)
    results["adoption"] = {
        "switchOff": disabled, "pairedFailed": paired["failed"],
        "setAGatesMet": all(results["gates"]["verdicts"][name]["passed"]
                            for name in ("setA.minShareWithin1Mag", "setA.maxAbsBias")),
        "rule": doc["adoptionRule"]["ruleText"], "decision": doc["adoptionRule"]["decision"],
        "gateMiss": doc["adoptionRule"]["gateMiss"], "adoptedTerms": doc["inputs"]["modelUnderTest"]["adoptedNaturalTerms"]}

    results["exclusions"] = {"acquisition": {"setA": acquisition["setA"], "setB": acquisition["setB"],
                                             "sensitivity": acquisition["sensitivity"]},
                             "runTime": {key: {**dict(sorted(runtime[key].items())), "excluded": sum(runtime[key].values())}
                                         for key in ("A", "B")},
                             "codes": [entry["code"] for entry in doc["exclusions"]]}
    results["acquisition"] = {key: acquisition[key] for key in ("requests", "overlap", "penticton",
                                                                "preregistrationCommit") if key in acquisition}

    scatter_pairs = [item["row"]["chart"] - astr_zone.nelm_from_sqm(item["row"]["sqm"]) for item in by_set["A"]
                     if _finite(item["row"]["sqm"])]
    results["observerScatter"] = {
        "integerRounding": next(m for m in doc["observerScatter"]["measures"] if m["id"] == "integerRounding"),
        "chartMinusNelmSqm": {"n": len(scatter_pairs),
                              "mean": math.fsum(scatter_pairs) / len(scatter_pairs) if scatter_pairs else None,
                              "sd": statistics.stdev(scatter_pairs) if len(scatter_pairs) > 1 else None,
                              "definition": next(m["definition"] for m in doc["observerScatter"]["measures"]
                                                 if m["id"] == "chartMinusNelmSqm")},
        "samePairDifferences": _same_night_pairs(items),
        "purpose": doc["observerScatter"]["purpose"], "resolution": doc["observerScatter"]["resolution"],
        "aurora": doc["observerScatter"]["aurora"],
    }

    results["eraSensitivity"] = _era_sensitivity(by_set["B"], fractions)

    results["reportColumns"] = list(REPORT_COLUMNS)
    results["reports"] = [[
        item["set"], item["row"]["readingId"], item["row"]["h3"], item["region"], item["hemisphere"],
        item["row"]["zone"], item["band"], item["row"]["cloudClass"], item["moonState"], item["galacticBand"],
        item["row"]["chart"], item["res"]["nelm"], item["res"]["e"],
        (item["res"]["sqm"] - item["row"]["sqm"]) if item["set"] == "A" and _finite(item["row"]["sqm"]) else None,
        item["res"]["observed"], item["res"]["state"], item["res"]["cause"]] for item in items]
    return results


def _era_sensitivity(group, fractions):
    """The Set B run again with the ERA5 cloud on the reports that have an ERA5 value, beside the primary run on the
    same reports. A report with no ERA5 value drops out of this run only and is counted."""
    era5 = Variant("full-era5", None, (), "era5")
    excluded, used = Counter(), []
    for item in group:
        code = runtime_exclusion(item["row"], "era5")
        if code:
            excluded[code] += 1
        else:
            used.append(item)
    primary = [item["res"] for item in used]
    secondary = run_variant([item["row"] for item in used], era5, fractions)
    p_block, s_block = _measures_row([r["e"] for r in primary]), _measures_row([r["e"] for r in secondary])
    same_state = sum(1 for p, s in zip(primary, secondary) if p["state"] == s["state"])
    return {
        "n": len(used), "excluded": dict(sorted(excluded.items())),
        "meaning": "ERA5 reanalysis cloud in place of the archived forecast cloud, Set B reports with an ERA5 value",
        "primary": {**p_block, "confusion": _shares(primary)}, "era5": {**s_block, "confusion": _shares(secondary)},
        "difference": {**_difference(s_block, p_block),
                       "sameStateShare": same_state / len(used) if used else None},
    }


def _shares(results):
    block = confusion([(r["observed"], r["state"]) for r in results])
    return {"exact": block["exact"], "withinOne": block["withinOne"], "nonCloudyPairs": block["nonCloudyPairs"],
            "cloudyHitRate": block["cloudy"]["hitRate"], "cloudyMissRate": block["cloudy"]["missRate"]}


# ------------------------------------------------------------------------------------------ serialization


def _round(value):
    if value is None or isinstance(value, (bool, int, str)):
        return value
    if isinstance(value, float):
        if not math.isfinite(value):
            raise CheckError("a non-finite number reached the output")
        return float(f"{value:.6g}") + 0.0
    if isinstance(value, dict):
        return {str(key): _round(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [_round(item) for item in value]
    raise CheckError(f"cannot serialize {type(value).__name__}")


def _dump(value, level):
    pad = "  " * level
    if isinstance(value, dict):
        if not value:
            return "{}"
        inner = ",\n".join(f"{pad}  {json.dumps(key)}: {_dump(value[key], level + 1)}" for key in sorted(value))
        return "{\n" + inner + "\n" + pad + "}"
    if isinstance(value, list):
        if not value:
            return "[]"
        if all(not isinstance(item, (dict, list)) for item in value):
            return "[" + ", ".join(json.dumps(item, ensure_ascii=False) for item in value) + "]"
        inner = ",\n".join(f"{pad}  {_dump(item, level + 1)}" for item in value)
        return "[\n" + inner + "\n" + pad + "]"
    return json.dumps(value, ensure_ascii=False)


def dumps(results):
    """Sorted keys, floats rounded to 6 significant digits, rows of scalars on one line, a final newline."""
    return _dump(_round(results), 0) + "\n"


# ------------------------------------------------------------------------------------------ guards and main


def _git_last_commit(root, paths):
    done = subprocess.run(["git", "log", "-1", "--format=%H", "--", *paths], cwd=root, capture_output=True, text=True,
                          check=False)
    commit = done.stdout.strip()
    if not commit:
        raise CheckError("no commit touches the check's code and inputs; commit them before running")
    return commit


def guards(root=ROOT, *, post_hoc=False, script=SCRIPT):
    """The committed, unmodified preregistration (and, unless post hoc, unchanged model files), inputs that hash to
    their receipts, and this script committed. Raises CheckError before anything is computed."""
    root = Path(root)
    path = root / vp.PREREG_RELATIVE
    try:
        commit = vp.require_committed(path, root)
        document = json.loads(path.read_text())
        vp.validate(document)
        if not post_hoc:
            vp.verify_model_unchanged(document, root)
        if script is not None:
            vp.require_committed(script, ROOT)
    except vp.PreregError as error:
        raise CheckError(str(error)) from error
    receipts = json.loads((root / RECEIPTS_RELATIVE).read_text())
    for name in ("verdict-inputs.csv", "exclusions-acquisition.json"):
        recorded = receipts.get("outputs", {}).get(name)
        target = root / VERDICT_DIR / name
        if recorded is None:
            raise CheckError(f"the receipts record no hash for {name}")
        if not target.is_file():
            raise CheckError(f"{name} is missing")
        if vp.file_sha256(target) != recorded:
            raise CheckError(f"{name} does not hash to the receipts' {recorded}")
    if receipts.get("preregistrationCommit") != commit:
        raise CheckError("the receipts were written against another preregistration commit")
    ground = root / GROUND_INPUTS_RELATIVE
    if vp.file_sha256(ground) != document["inputs"]["groundInputs"]["sha256"]:
        raise CheckError(f"{GROUND_INPUTS_RELATIVE} does not hash to the preregistered "
                         f"{document['inputs']['groundInputs']['sha256']}")
    return document, commit


def _without(mapping, *keys):
    return {key: value for key, value in mapping.items() if key not in keys}


def acquisition_summary(root):
    """The acquisition facts the results carry: counts and exclusions by reason, without the long id lists."""
    root = Path(root)
    receipts = json.loads((root / RECEIPTS_RELATIVE).read_text())
    exclusions = json.loads((root / EXCLUSIONS_RELATIVE).read_text())
    set_b = _without(exclusions["setB"], "ids", "preSelectionIds")
    set_b.update({key: receipts["setB"][key] for key in ("strata", "targetUsed", "perStratumTarget", "cap", "capBound",
                                                         "unitsAtTarget", "unitsAtTargetUsed", "seed")
                  if key in receipts["setB"]})
    return {
        "preregistrationCommit": receipts["preregistrationCommit"],
        "requests": receipts["requests"], "overlap": receipts["overlap"],
        "penticton": _without(receipts["penticton"], "request", "file", "cached"),
        "setA": _without(exclusions["setA"], "ids"), "setB": set_b, "sensitivity": exclusions["sensitivity"],
    }


def _read_galactic(path):
    with Path(path).open(newline="", encoding="utf-8") as stream:
        return {row["readingId"]: float(row["galacticB"]) for row in csv.DictReader(stream)}


def _write_atomic(path, text):
    temp = path.with_suffix(path.suffix + ".tmp")
    temp.write_text(text, encoding="utf-8")
    temp.replace(path)


def compute(root, document, commit, *, post_hoc=None):
    """Read the committed inputs and run the check; returns the text of the results file."""
    root = Path(root)
    code = _git_last_commit(root, [SCRIPT_RELATIVE, vp.PREREG_RELATIVE, INPUTS_RELATIVE, RECEIPTS_RELATIVE,
                                   EXCLUSIONS_RELATIVE])
    provenance = {
        "preregistrationCommit": commit, "codeCommit": code,
        "modelSha256": {entry["path"]: vp.file_sha256(root / entry["path"])
                        for entry in document["inputs"]["modelUnderTest"]["files"]},
        "inputsSha256": {name: vp.file_sha256(root / VERDICT_DIR / name)
                         for name in ("verdict-inputs.csv", "exclusions-acquisition.json")},
        "groundInputsSha256": vp.file_sha256(root / GROUND_INPUTS_RELATIVE),
        "regionsSha256": vp.file_sha256(root / REGIONS_RELATIVE),
        "note": "codeCommit is the newest commit touching this script, the preregistration and the acquired inputs; "
                "the commit that holds the results follows it",
    }
    results = run_check(document, load_rows(root / INPUTS_RELATIVE),
                        regions=json.loads((root / REGIONS_RELATIVE).read_text()),
                        galactic_a=_read_galactic(root / GROUND_INPUTS_RELATIVE),
                        acquisition=acquisition_summary(root), provenance=provenance, post_hoc=post_hoc)
    return dumps(results), results


def main(argv=None, root=ROOT, script=SCRIPT):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--run", action="store_true", help="write the results file")
    mode.add_argument("--check", action="store_true", help="re-run in memory and compare byte for byte")
    parser.add_argument("--post-hoc", action="store_true",
                        help="the labelled re-run after a switch-off; writes verdict-check-after.json")
    args = parser.parse_args(argv)
    root = Path(root)
    try:
        document, commit = guards(root, post_hoc=args.post_hoc, script=script)
        target = root / (AFTER_RELATIVE if args.post_hoc else RESULTS_RELATIVE)
        post_hoc = None
        if args.post_hoc:
            preregistered = root / RESULTS_RELATIVE
            if not preregistered.is_file():
                raise CheckError(f"{preregistered.name} does not exist; a post-hoc re-run needs the preregistered "
                                 "results beside it")
            results_commit = vp.require_committed(preregistered, root)
            post_hoc = {"preregisteredResults": RESULTS_RELATIVE, "preregisteredResultsCommit": results_commit,
                        "preregisteredResultsSha256": vp.file_sha256(preregistered),
                        "statement": "post hoc: run after a switch-off; it never replaces the preregistered results "
                                     "and changes no gate, threshold, set or mapping"}
        text, results = compute(root, document, commit, post_hoc=post_hoc)
        if args.check:
            if not target.is_file():
                raise CheckError(f"{target.name} does not exist; nothing to check")
            vp.require_committed(target, root)
            if target.read_text(encoding="utf-8") != text:
                raise CheckError(f"the committed results differ from a fresh run: {target.name}")
            print(f"check ok: {target.name} is byte-identical to a fresh run "
                  f"(A {results['statistics']['A']['n']}, B {results['statistics']['B']['n']} reports)")
            return 0
        if target.exists():
            if target.read_text(encoding="utf-8") == text:
                print(f"{target.name} already holds exactly this result")
                return 0
            raise CheckError(f"{target.name} exists and a fresh run differs from it; a changed result is a new "
                             "reported run, never an overwrite")
        _write_atomic(target, text)
        print(f"wrote {target.name}: A {results['statistics']['A']['n']}, B {results['statistics']['B']['n']} "
              f"reports; switchOff {results['adoption']['switchOff']}")
        return 0
    except (CheckError, vp.PreregError, OSError, ValueError, KeyError) as error:
        print(f"verdict check refused to run: {type(error).__name__}: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
