#!/usr/bin/env python3
"""The calibrated sky model against the uncalibrated one on the frozen Globe at Night reports, labelled post hoc.

Quick task 261213-2ex applied the two confirmed offsets (docs/data/verdict/calibration-decisions.json) behind the
switch CALIBRATION_ENABLED. This script measures what that changed, on the same frozen inputs the preregistered
verdict check used (docs/data/verdict/verdict-inputs.csv, the 3,448 reports that survive its run-time exclusions):

  * how many report hours change state (overall, per set, per zone band, by transition), how many change usable,
    and how much the reported limiting magnitude moves;
  * the agreement of the model's state with the observed state on the five-state ladder (cloudy pairs left out), the
    limiting-magnitude error, before and after;
  * how much the chart offset alone moves a NIGHT state or best window. The chart offset never reaches an hour state,
    but it feeds the usable cutoff, which decides the best window, which sets the night state. N1 constructs nights
    at the real places and dates of the reports (estimate); N2 is a synthetic per-zone stress set (probe, not a rate).

Both models are the one imported model, scripts/astr_sky.py, called through verdict_check.model_hour; the uncalibrated
run is verdict_check.constants({"CALIBRATION_ENABLED": False}). Nothing is re-implemented here except the composition
of an hour from a place and an instant, which is pinned equal to model_hour by a test.

It is POST HOC: it never replaces or edits a preregistered result. Those describe the uncalibrated model at the
commit named in the decisions file. This script opens every frozen file read-only, writes only
docs/data/verdict/calibration-before-after.json, refuses to overwrite a different result, and makes no network call.

Set A is in-sample for the offsets (they were fitted on its gated rows); Set B was not used in the fit.

Usage:
    scripts/.venv/bin/python scripts/calibration_before_after.py --run     # write the result file
    scripts/.venv/bin/python scripts/calibration_before_after.py --check   # re-run in memory, compare byte for byte
"""

import argparse
import json
import math
import sys
from collections import Counter
from datetime import timedelta
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent
sys.path.insert(0, str(SCRIPTS))
sys.path.insert(0, str(SCRIPTS / "zone_ground"))

import astr_sky  # noqa: E402
import regenerate_sky_vectors  # noqa: E402
import sun_moon  # noqa: E402
import verdict_check as vc  # noqa: E402
import verdict_prereg as vp  # noqa: E402

OUT_RELATIVE = "docs/data/verdict/calibration-before-after.json"
DECISIONS_RELATIVE = "docs/data/verdict/calibration-decisions.json"
LABEL = ("post hoc: the calibrated sky model against the uncalibrated one on the frozen reports; it never replaces "
         "a preregistered result")
UNCALIBRATED = {"CALIBRATION_ENABLED": False}
NO_CHART_OFFSET = {"CHART_OFFSET_MAG": 0.0}
SETS = ("A", "B")
N1_HOURS_BEFORE, N1_HOURS_AFTER = 12, 11          # 24 hourly samples: 12 hours before the report's whole UTC hour to 11 after
N2_HOURS, N2_MOON_DOWN_HOURS, N2_MOON_ALTITUDE = 10, 4, 30.0
N2_NATURALS, N2_ILLUMINATIONS, N2_AODS, N2_CLOUDS = (1.0, 1.2), (1.0, 0.5), (0.05, 0.3), (0.0, 0.5)


class MeasureError(Exception):
    """A measure's own assertion failed (for example a state moved with the chart offset); nothing is written."""


# ------------------------------------------------------------------------------------- composing an hour


def hour_from_spec(spec):
    """astr_sky.hour_quality composed exactly as verdict_check.model_hour composes it, from a place's inputs at one
    instant: spec holds zone_r, natural, sun_alt, moon_alt, illumination, aod550, elevation and cloud."""
    dark = spec["sun_alt"] <= astr_sky.SUN_ALTITUDE_DARK
    moon_zenith = 90.0 - spec["moon_alt"]
    k_v = astr_sky.extinction_k_v(spec["aod550"], spec["elevation"])
    phase = astr_sky.phase_angle_from_illumination(spec["illumination"])
    b_moon = astr_sky.moon_ratio(0.0, moon_zenith, moon_zenith, phase, k_v)
    loss = astr_sky.aerosol_loss_mag(spec["aod550"])
    return astr_sky.hour_quality(dark, spec["cloud"], spec["zone_r"], b_moon, loss, spec["natural"])


def spec_of_row(row, sun_alt, moon_alt):
    """A frozen report's place and archived hour as an hour spec, with the Sun and Moon altitudes of the instant."""
    return {"zone_r": row["zoneR"], "natural": astr_sky.natural_term(row["f30"]), "sun_alt": sun_alt,
            "moon_alt": moon_alt, "illumination": row["moonIllumination"], "aod550": row["aod550"],
            "elevation": row["elevation"], "cloud": vc._cloud(row, vc.FULL)}


def night_specs_of_row(row, altitudes=sun_moon.altitudes):
    """24 hourly specs at the report's place, from 12 hours before to 11 hours after its whole UTC hour. The Sun and
    Moon altitudes come from `altitudes` (the airless screening model the acquisition already uses); the Moon's
    illumination, the cloud, the aerosol, the elevation, the stored zone ratio and the flux are held at the report
    hour's values (the archive holds one hour per report)."""
    start = vc._instant(row["utc"]).replace(minute=0, second=0, microsecond=0)
    specs = []
    for k in range(-N1_HOURS_BEFORE, N1_HOURS_AFTER + 1):
        sun, moon = altitudes(start + timedelta(hours=k), row["lat"], row["lon"])
        specs.append(spec_of_row(row, sun, moon))
    return specs


def synthetic_nights():
    """N2: for each of the nine representative zone ratios, natural 1.0 and 1.2, Moon illumination 1.0 and 0.5, aerosol
    0.05 and 0.3 and cloud 0.0 and 0.5 held constant, a 10-hour dark night with the Moon down for hours 0 to 3 and up
    at 30 degrees for hours 4 to 9. It puts hours near the usable cutoff (zones 7 to 9), so the worst-case reach of
    the chart offset is visible. A probe, not a rate."""
    nights = []
    for zone_r in regenerate_sky_vectors.zone_representatives():
        for natural in N2_NATURALS:
            for illumination in N2_ILLUMINATIONS:
                for aod in N2_AODS:
                    for cloud in N2_CLOUDS:
                        nights.append([{
                            "zone_r": zone_r, "natural": natural, "sun_alt": -40.0,
                            "moon_alt": -10.0 if hour < N2_MOON_DOWN_HOURS else N2_MOON_ALTITUDE,
                            "illumination": illumination, "aod550": aod, "elevation": 0.0, "cloud": cloud}
                            for hour in range(N2_HOURS)])
    return nights


# ------------------------------------------------------------------------------------- the night-state measure


def assert_instant_invariance(real, zero):
    """P-2 proved on data: no hour's instant state, r_art, b_moon or r_eq differs between the real chart offset and 0."""
    if len(real) != len(zero):
        raise MeasureError("the two settings built different numbers of hours")
    for index, (a, b) in enumerate(zip(real, zero)):
        if astr_sky.instant_state(a) != astr_sky.instant_state(b):
            raise MeasureError(f"hour {index}: the instant state moved with the chart offset")
        for key in ("r_art", "b_moon", "r_eq"):
            if a[key] != b[key]:
                raise MeasureError(f"hour {index}: {key} moved with the chart offset ({b[key]!r} to {a[key]!r})")


def night_effect(nights):
    """For each night (a list of hour specs): night_state and best_window with the real chart offset against
    CHART_OFFSET_MAG patched to 0.0. A night with no astronomical night is counted and left out of the measures."""
    counts = Counter()
    transitions = Counter()
    for night in nights:
        counts["nightsBuilt"] += 1
        real = [hour_from_spec(spec) for spec in night]
        with vc.constants(NO_CHART_OFFSET):
            zero = [hour_from_spec(spec) for spec in night]
        assert_instant_invariance(real, zero)
        counts["hoursChecked"] += len(real)
        state_real = astr_sky.night_state(real)
        if state_real is None:
            counts["noAstronomicalNight"] += 1
            continue
        state_zero = astr_sky.night_state(zero)
        counts["nightsMeasured"] += 1
        if state_real[0] != state_zero[0]:
            counts["stateChanged"] += 1
            transitions[f"{state_zero[0]} to {state_real[0]}"] += 1
        if astr_sky.best_window(real) != astr_sky.best_window(zero):
            counts["bestWindowMoved"] += 1
        if state_real[1] != state_zero[1]:
            counts["nightWindowMoved"] += 1
        usable_real, usable_zero = sum(h["usable"] for h in real), sum(h["usable"] for h in zero)
        if usable_real != usable_zero:
            counts["usableCountChanged"] += 1
        counts["usableHoursLost"] += sum(1 for a, b in zip(real, zero) if b["usable"] and not a["usable"])
        counts["usableHoursGained"] += sum(1 for a, b in zip(real, zero) if a["usable"] and not b["usable"])
    keys = ("nightsBuilt", "noAstronomicalNight", "nightsMeasured", "stateChanged", "bestWindowMoved",
            "nightWindowMoved", "usableCountChanged", "usableHoursLost", "usableHoursGained", "hoursChecked")
    result = {key: counts[key] for key in keys}
    result["instantStateChanged"] = 0       # the assertion above raises on any difference, so reaching here means none
    result["stateTransitions"] = sorted(transitions.items(), key=lambda item: (-item[1], item[0]))
    return result


# ------------------------------------------------------------------------------------- the paired comparison


def paired_rows(rows, fractions, band_of):
    """Every kept row through verdict_check.model_hour with the switch off and with the shipped switch."""
    if not astr_sky.CALIBRATION_ENABLED:
        raise MeasureError("the shipped CALIBRATION_ENABLED is False; the calibrated side would be the uncalibrated model")
    pairs = []
    for row in rows:
        spec = spec_of_row(row, row["sunAlt"], row["moonAlt"])
        with vc.constants(UNCALIBRATED):
            before = vc.model_hour(row, vc.FULL, fractions)
            hour_before = hour_from_spec(spec)
        after = vc.model_hour(row, vc.FULL, fractions)
        hour_after = hour_from_spec(spec)
        if hour_before["nelm"] != before["nelm"] or hour_after["nelm"] != after["nelm"]:
            raise MeasureError(f"{row['readingId']}: the composed hour differs from model_hour")
        pairs.append({"set": row["set"], "band": band_of(row["zone"]), "observed": after["observed"],
                      "before": before["state"], "after": after["state"],
                      "usableBefore": hour_before["usable"], "usableAfter": hour_after["usable"],
                      "nelmBefore": before["nelm"], "nelmAfter": after["nelm"],
                      "eBefore": before["e"], "eAfter": after["e"]})
    return pairs


def _share(items):
    changed = sum(1 for item in items if item["before"] != item["after"])
    return {"n": len(items), "changed": changed, "share": changed / len(items) if items else None}


def state_changes(pairs, bands):
    """The share of hours whose state changes, overall, per set and per zone band (by the report's stored zone)."""
    return {"overall": _share(pairs),
            "sets": {name: _share([p for p in pairs if p["set"] == name]) for name in SETS},
            "bands": {name: _share([p for p in pairs if p["band"] == name]) for name in bands}}


def transitions(pairs):
    """[(from to to, count)] for every changed state, the most frequent first (ties by name)."""
    counted = Counter(f"{p['before']} to {p['after']}" for p in pairs if p["before"] != p["after"])
    return sorted(counted.items(), key=lambda item: (-item[1], item[0]))


def usable_flips(pairs):
    lost = sum(1 for p in pairs if p["usableBefore"] and not p["usableAfter"])
    gained = sum(1 for p in pairs if not p["usableBefore"] and p["usableAfter"])
    return {"flips": lost + gained, "lostUsable": lost, "gainedUsable": gained}


def nelm_change(pairs):
    changes = [p["nelmAfter"] - p["nelmBefore"] for p in pairs]
    return {"n": len(changes), "mean": math.fsum(changes) / len(changes) if changes else None,
            "min": min(changes) if changes else None, "max": max(changes) if changes else None}


def ladder_agreement(pairs):
    """Exact and within-one share against the observed state on the five-state ladder, cloudy pairs left out
    (verdict_check.confusion), before and after."""
    before = vc.confusion([(p["observed"], p["before"]) for p in pairs])
    after = vc.confusion([(p["observed"], p["after"]) for p in pairs])
    return {"nonCloudyPairs": before["nonCloudyPairs"],
            "exactBefore": before["exact"], "exactAfter": after["exact"],
            "withinOneBefore": before["withinOne"], "withinOneAfter": after["withinOne"],
            "cloudyBefore": before["cloudy"], "cloudyAfter": after["cloudy"]}


def error_statistics(pairs):
    """verdict_check.summarize of the limiting-magnitude error (chart minus model), before and after."""
    return {"before": vc.summarize([p["eBefore"] for p in pairs]), "after": vc.summarize([p["eAfter"] for p in pairs])}


# ------------------------------------------------------------------------------------- the result


DEFINITIONS = {
    "stateChange": "share of the frozen report hours whose model state differs between the uncalibrated and the "
                   "calibrated model; the hour is the report's own archived hour",
    "bands": "the report's stored zone: 1-3, 4-6, 7-9",
    "usable": "the hour's usable flag (dark, cloud at most 0.70, reported limiting magnitude at least 3.5); a flip is a "
              "change of that flag",
    "limitingMagnitudeChange": "calibrated reported limiting magnitude minus uncalibrated, per hour",
    "agreement": "exact and within-one share of non-cloudy (observed, predicted) pairs on the five-state ladder "
                 "milkyWayVisible, starrySkies, planetsVisible, fewStars, tooMuchLight; the observed state is the "
                 "preregistered one from the chart number",
    "limitingMagnitudeError": "e = chart number minus the model's limiting magnitude; the uncalibrated side is the "
                              "preregistered measure, the calibrated side uses the reported (chart-shifted) value",
    "N1": "constructed report nights (an ESTIMATE of the effect at real places and dates): the frozen data holds one "
          "archived hour per report, so a real observed night cannot be formed; for each kept report 24 hourly "
          "samples from 12 hours before to 11 hours after its whole UTC hour, Sun and Moon altitudes from "
          "scripts/zone_ground/sun_moon.py, and the Moon's illumination, cloud, aerosol, elevation, stored zone ratio "
          "and flux held at the report hour's values",
    "N2": "synthetic per-zone stress set (a PROBE of the worst-case reach, not a rate): 9 representative zone "
          "ratios x natural 1.0, 1.2 x Moon illumination 1.0, 0.5 x aerosol 0.05, 0.3 x cloud 0.0, 0.5, each a "
          "10-hour dark night with the Moon down for hours 0 to 3 and up at 30 degrees for hours 4 to 9",
    "nightMeasures": "night_state and best_window with the real chart offset against CHART_OFFSET_MAG patched to 0.0, "
                     "the calibrated switch on in both; nightsBuilt, noAstronomicalNight (counted and left out), "
                     "nightsMeasured, stateChanged (with transitions from the offset-0 state to the real one), "
                     "bestWindowMoved (start or end differs, or a window appears or disappears), nightWindowMoved "
                     "(the same for the window that speaks for the night), usableCountChanged, usableHoursLost; "
                     "instantStateChanged is asserted 0 (no hour's state, r_art, b_moon or r_eq moves)",
}


def _bands(document):
    return [name for name, _ in sorted(document["bands"]["thresholds"].items(), key=lambda item: item[1][0])]


def compute(root):
    """The result text (deterministic) and the result dict. Reads committed files only; nothing is written."""
    root = Path(root)
    document, commit = vc.guards(root, post_hoc=True, script=None)
    decisions_path = root / DECISIONS_RELATIVE
    decisions = json.loads(decisions_path.read_text())
    fractions = document["outcome"]["observedState"]["cloudFractions"]
    thresholds = {name: tuple(bounds) for name, bounds in document["bands"]["thresholds"].items()}
    bands = _bands(document)
    rows = [row for row in sorted(vc.load_rows(root / vc.INPUTS_RELATIVE), key=lambda r: (r["set"], r["readingId"]))
            if vc.runtime_exclusion(row, vc.FULL.cloud) is None]
    pairs = paired_rows(rows, fractions, lambda zone: vc._band_of(zone, thresholds))

    changes = state_changes(pairs, bands)
    changes["transitions"] = transitions(pairs)
    results = {
        "version": 1,
        "label": LABEL,
        "definitions": DEFINITIONS,
        "provenance": {
            "uncalibratedModelCommit": decisions["uncalibratedModelCommit"],
            "calibrationDecisionsSha256": vp.file_sha256(decisions_path),
            "preregistrationCommit": commit,
            "preregistrationSha256": vp.file_sha256(root / vp.PREREG_RELATIVE),
            "modelSha256": {entry["path"]: vp.file_sha256(root / entry["path"])
                            for entry in document["inputs"]["modelUnderTest"]["files"]},
            "inputsSha256": {name: vp.file_sha256(root / vc.VERDICT_DIR / name)
                             for name in ("verdict-inputs.csv", "exclusions-acquisition.json")},
            "groundInputsSha256": vp.file_sha256(root / vc.GROUND_INPUTS_RELATIVE),
            "calibration": {"enabled": astr_sky.CALIBRATION_ENABLED, "sqmOffsetMag": astr_sky.SQM_OFFSET_MAG,
                            "chartOffsetMag": astr_sky.CHART_OFFSET_MAG},
            "setA": "Set A is in-sample for the offsets: both were fitted on its gated rows",
            "setB": "Set B was not used in the fit",
            "preregisteredResults": "the preregistered results describe the uncalibrated model at the commit above and "
                                    "are never replaced by this file",
        },
        "frozenHours": {"n": len(pairs), **{name: sum(1 for p in pairs if p["set"] == name) for name in SETS}},
        "stateChange": changes,
        "usable": usable_flips(pairs),
        "limitingMagnitudeChange": nelm_change(pairs),
        "agreement": {name: ladder_agreement([p for p in pairs if p["set"] == name]) for name in SETS},
        "limitingMagnitudeError": {name: error_statistics([p for p in pairs if p["set"] == name]) for name in SETS},
        "nightStateEffect": {
            "N1": {"role": "estimate (constructed nights at real places and dates)",
                   **night_effect([night_specs_of_row(row) for row in rows])},
            "N2": {"role": "probe (synthetic per-zone stress set, not a rate)", **night_effect(synthetic_nights())},
        },
    }
    return vc.dumps(results), results


def _write_atomic(path, text):
    temp = path.with_suffix(path.suffix + ".tmp")
    temp.write_text(text, encoding="utf-8")
    temp.replace(path)


def main(argv=None, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--run", action="store_true", help="write docs/data/verdict/calibration-before-after.json")
    mode.add_argument("--check", action="store_true", help="re-run in memory and compare byte for byte")
    args = parser.parse_args(argv)
    root = Path(root)
    target = root / OUT_RELATIVE
    try:
        text, results = compute(root)
        if args.check:
            if not target.is_file():
                raise vc.CheckError(f"{target.name} does not exist; nothing to check")
            if target.read_text(encoding="utf-8") != text:
                raise vc.CheckError(f"the committed result differs from a fresh run: {target.name}")
            print(f"check ok: {target.name} is byte-identical to a fresh run "
                  f"({results['frozenHours']['n']} frozen hours, {results['stateChange']['overall']['changed']} change state)")
            return 0
        if target.exists():
            if target.read_text(encoding="utf-8") == text:
                print(f"{target.name} already holds exactly this result")
                return 0
            raise vc.CheckError(f"{target.name} exists and a fresh run differs from it; a changed result is a new "
                                "reported run, never an overwrite")
        _write_atomic(target, text)
        print(f"wrote {target.name}: {results['frozenHours']['n']} frozen hours, "
              f"{results['stateChange']['overall']['changed']} change state")
        return 0
    except (vc.CheckError, vp.PreregError, MeasureError, OSError, ValueError, KeyError) as error:
        print(f"calibration before/after refused to run: {type(error).__name__}: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
