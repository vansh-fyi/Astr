#!/usr/bin/env python3
"""The only writer of the shared sky-model vectors, test/fixtures/astr_sky_model.vectors.json.

The Python reference (scripts/astr_sky.py) is the source of truth. This script recomputes ONLY the expected fields of
the vectors by calling it, leaves every input, name, description and untouched section as it is, and (re)creates the
four calibration sections from fixed input lists below. The Dart model and the website's TypeScript port are checked
against the file it writes; nothing else edits it, and a vector is never edited by hand.

    scripts/.venv/bin/python scripts/regenerate_sky_vectors.py --write   write the file
    scripts/.venv/bin/python scripts/regenerate_sky_vectors.py --check   exit 1 when a write would change one byte
    scripts/.venv/bin/python scripts/regenerate_sky_vectors.py --diff    print every changed row against the verbatim
                                                                         uncalibrated copy
                                                                         (section, case, field, old, new)

The verbatim pre-calibration file is test/fixtures/astr_sky_model.uncalibrated.vectors.json. Regenerating it with
CALIBRATION_ENABLED patched off reproduces it byte for byte (see recompute), which proves the script and the model
agree about everything the calibration does not touch.

It reads local files only, imports no network module and writes only VECTORS_PATH.
"""

import argparse
import copy
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import astr_sky as s  # noqa: E402
import astr_zone  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
VECTORS_PATH = ROOT / "test" / "fixtures" / "astr_sky_model.vectors.json"
UNCALIBRATED_PATH = ROOT / "test" / "fixtures" / "astr_sky_model.uncalibrated.vectors.json"

# A state decided by a ratio closer to a zone edge than this (relative) could be decided by rounding differences
# between Python, Dart and TypeScript, so the regeneration refuses to write such a file.
MIN_RELATIVE_EDGE_DISTANCE = 1e-9

# Input changes needed because a case's name or narrative stopped being true under the calibration. Applied by
# regenerate() only (never by recompute(), which must reproduce the uncalibrated copy exactly). Each entry is
# (section, list key, case name, field, new value, why). A field "hours.r_art" sets r_art on every hour of the case.
INPUT_FIXES = [
    ("natural_hours", "cases", "zone 1, natural 1.0", "r_art", 0.6,
     "the case exists to put the hour just below a ladder edge so the 200 sfu flux crosses it; the calibrated ratio "
     "G * (1 + 1.25) - 1 = 1.995 sits far from every edge for both fluxes, so the ratio moves to 0.6 "
     "(calibrated 1.1297, edge 1.28, crossed at 200 sfu: 1.3971)"),
    ("natural_hours", "cases", "zone 1, natural at 200 sfu: the state is worse", "r_art", 0.6,
     "the same ratio as the case above, as the test that pairs them requires"),
    ("natural_hours", "window_cases", "zone 1 night at 129 sfu", "hours.r_art", 0.6,
     "the pair of nights exists to show the state getting worse at 200 sfu; at the calibrated ratio the hour 1.25 reads "
     "Starry sky at both fluxes, so the ratio moves to 0.6 (calibrated 1.1297 reads Milky Way visible at 129 sfu)"),
    ("natural_hours", "window_cases", "zone 1 night at 200 sfu: worse state", "hours.r_art", 0.6,
     "the same ratio as the night above (calibrated 1.3971 at 200 sfu reads Starry sky)"),
]

CALIBRATION_RATIO_CASES = [(0.0, 0.0, 1.0), (0.9, 0.0, 1.0), (0.9, 0.3, 1.0), (0.9, 0.3, 1.2), (12.0, 3.0, 0.8),
                           (3.0, 38.96, 1.0), (40.0, 0.0, 1.0), (0.1, 0.0, 0.5)]

# (name, dark, cloud, r_art, b_moon, aod550, natural). aod550 None means no aerosol term.
CALIBRATION_HOUR_CASES = [
    ("haze: zone 3 moonless, AOD 0.30, r_eq from the loss and the calibrated sky", True, 0.1, 0.9, 0.0, 0.3, 1.0),
    ("haze: zone 5 with a half moon, AOD 0.60, natural at 200 sfu", True, 0.1, 3.0, 3.701259833603351, 0.6,
     1.2009363769052246),
    ("chart offset only: usable flips at the cutoff (3.675 before the offset, 3.464 reported)", True, 0.1, 0.1, 40.0,
     None, 1.0),
    ("chart offset only: usable just above the cutoff (3.511 reported)", True, 0.1, 0.1, 38.0, None, 1.0),
    ("zone 9 boundary: a zone 8 ratio of 40 now reads Too much light", True, 0.1, 40.0, 0.0, None, 1.0),
    ("zone 9 boundary: the moon alone cannot create Too much light", True, 0.1, 20.0, 12.0, None, 1.0),
    ("zone 1 moonless: calibrated ratios at no artificial light", True, 0.1, 0.0, 0.0, None, 1.0),
    ("natural at 50 sfu with a moon: the natural term enters the calibrated ratio", True, 0.1, 3.0, 0.5, None,
     0.8156803497361488),
    ("not dark: no state, the reported limiting magnitude still carries the offset", False, 0.1, 0.9, 0.0, None, 1.0),
]

CALIBRATION_DESCRIPTION = (
    "The calibration (2026-12-13) to Globe at Night reports, not a physical explanation. The SQM offset is a "
    "brightness factor G on the total, so sqm_effective subtracts it once on raw ratios and the ratios the states are "
    "chosen from are G (n + r) - n and G b (calibrated_ratios). The chart offset is added to the reported limiting "
    "magnitude only (nelm, the usable cutoff, utility) and is never an input to a ratio or a state. The hour keys "
    "r_art and b_moon carry the calibrated ratios, r_eq is built from the limiting magnitude without the chart offset. "
    "Computed by scripts/regenerate_sky_vectors.py from scripts/astr_sky.py; the constants equal docs/data/verdict/"
    "offset-confirmation-prereg.json frozenConstants and docs/data/verdict/calibration-decisions.json."
)


def render(vectors):
    """The file text: json.dumps with indent 2 and no trailing newline (the existing file round-trips that way)."""
    return json.dumps(vectors, indent=2)


def _hour(row):
    return s.hour_quality(*row)


def _window(res):
    return None if res is None or res[1] is None else list(res[1])


def _state(res):
    return None if res is None else res[0]


def _hour_from_object(h, natural=None):
    loss = 0.0 if h.get("aod550") is None else s.aerosol_loss_mag(h["aod550"])
    if natural is None:
        return s.hour_quality(h["dark"], h["cloud"], h["r_art"], h["b_moon"], loss)
    return s.hour_quality(h["dark"], h["cloud"], h["r_art"], h["b_moon"], loss, natural)


def recompute(vectors):
    """A copy of the vectors with every expected field recomputed by the Python reference, under whatever the
    switch is now. No input, name or description is touched and no section is added."""
    v = copy.deepcopy(vectors)
    for c in v["sqm_effective"]["cases"]:
        c["sqm"] = s.sqm_effective(c["r_art"], c["b_moon"])
    for c in v["night_state"]["cases"]:
        res = s.night_state([_hour(r) for r in c["hours"]])
        c["window"], c["state"] = _window(res), _state(res)
    for c in v["best_window"]["cases"]:
        bw = s.best_window([_hour(r) for r in c["hours"]])
        c["window"] = None if bw is None else list(bw)
    for c in v["instant_state"]:
        c["state"] = s.instant_state(_hour(c["hour"]))
    for c in v["aerosol_hours"]["cases"]:
        h = _hour_from_object(c)
        e = c["expected"]
        e["aerosol_loss"], e["nelm"], e["usable"] = h["aerosol_loss"], h["nelm"], h["usable"]
        e["r_eq"], e["state"] = h["r_eq"], s.instant_state(h)
    for c in v["aerosol_night_state"]["cases"]:
        res = s.night_state([_hour_from_object(h) for h in c["hours"]])
        c["window"], c["state"] = _window(res), _state(res)
    for c in v["natural_hours"]["cases"]:
        h = _hour_from_object(c, c["natural"])
        e = c["expected"]
        e["sqm"], e["nelm"], e["usable"], e["r_eq"] = h["sqm"], h["nelm"], h["usable"], h["r_eq"]
        e["state"] = s.instant_state(h)
    for c in v["natural_hours"]["window_cases"]:
        hours = [_hour_from_object(h, c["natural"]) for h in c["hours"]]
        bw = s.best_window(hours)
        res = s.night_state(hours)
        c["best_window"] = None if bw is None else list(bw)
        c["window"], c["state"] = _window(res), _state(res)
    return v


def _with_switch(value, fn):
    old = s.CALIBRATION_ENABLED
    s.CALIBRATION_ENABLED = value
    try:
        return fn()
    finally:
        s.CALIBRATION_ENABLED = old


def zone_representatives():
    """0 for zone 1, the geometric mean of consecutive zone edges for zones 2 to 8, twice the last edge for zone 9."""
    edges = astr_zone.EDGES
    return [0.0] + [math.sqrt(a * b) for a, b in zip(edges, edges[1:])] + [edges[-1] * 2.0]


def calibration_sections():
    """The four calibration sections, computed with the calibration on (state_off is computed with it off)."""
    constants = {
        "description": CALIBRATION_DESCRIPTION,
        "enabled": s.CALIBRATION_ENABLED,
        "sqm_offset_mag": s.SQM_OFFSET_MAG,
        "chart_offset_mag": s.CHART_OFFSET_MAG,
        "brightness_factor": 10.0 ** (0.4 * s.SQM_OFFSET_MAG),
        "tolerance": 1e-12,
    }
    ratios = {
        "description": "calibrated_ratios(r_art, b_moon, natural) gives the ratios the states are chosen from: "
                       "G (natural + r_art) - natural and G b_moon.",
        "tolerance": 1e-9,
        "cases": [],
    }
    for r, b, n in CALIBRATION_RATIO_CASES:
        ra, bb = s.calibrated_ratios(r, b, n)
        ratios["cases"].append({"r_art": r, "b_moon": b, "natural": n, "calibrated_r_art": ra, "calibrated_b_moon": bb})
    zones = {
        "description": "The nine representative zone ratios (0, the geometric mean of consecutive zone edges, twice the "
                       "last edge), clear sky c = 0.1, no moon, natural 1: the state without the calibration "
                       "(state_off) and with it (state_on). Only zones 3 and 5 change.",
        "tolerance": 1e-9,
        "cases": [],
    }
    for zone, r in enumerate(zone_representatives(), start=1):
        ra, bb = s.calibrated_ratios(r, 0.0)
        on = s.sky_state(0.1, ra, ra + bb)
        off = _with_switch(False, lambda r=r: s.sky_state(0.1, r, r))
        zones["cases"].append({"zone": zone, "r": r, "calibrated_r": ra, "state_off": off, "state_on": on})
    hours = {
        "description": "hour_quality(dark, cloud, r_art, b_moon, aerosol_loss_mag(aod550), natural) with the calibration "
                       "on; aod550 null means no aerosol loss. r_art and b_moon in expected are the calibrated ratios, "
                       "nelm is the reported limiting magnitude, state is instant_state of the hour.",
        "tolerance": 1e-9,
        "cases": [],
    }
    for name, dark, cloud, r, b, aod, n in CALIBRATION_HOUR_CASES:
        loss = 0.0 if aod is None else s.aerosol_loss_mag(aod)
        h = s.hour_quality(dark, cloud, r, b, loss, n)
        hours["cases"].append({
            "name": name, "dark": dark, "cloud": cloud, "r_art": r, "b_moon": b, "aod550": aod, "natural": n,
            "expected": {"sqm": h["sqm"], "nelm": h["nelm"], "r_art": h["r_art"], "b_moon": h["b_moon"],
                         "r_eq": h["r_eq"], "usable": h["usable"], "state": s.instant_state(h)},
        })
    return {"calibration_constants": constants, "calibration_ratios": ratios, "calibration_zone_states": zones,
            "calibration_hours": hours}


def apply_input_fixes(vectors):
    v = copy.deepcopy(vectors)
    for section, list_key, name, field, value, _why in INPUT_FIXES:
        matches = [c for c in v[section][list_key] if c["name"] == name]
        if len(matches) != 1:
            raise SystemExit(f"input fix names {section}/{name}: {len(matches)} matches")
        if field.startswith("hours."):
            for h in matches[0]["hours"]:
                h[field.split(".", 1)[1]] = value
        else:
            matches[0][field] = value
    return v


def regenerate(vectors):
    """The full shipped file: input fixes, recomputed expectations, the four calibration sections."""
    v = recompute(apply_input_fixes(vectors))
    v.update(calibration_sections())
    return v


def _state_ratios(vectors):
    """Every ratio that decides a state in the vectors, as (label, value): hour r_art and r_eq, window and night means.
    The sky_state section is excluded: its inputs sit exactly on the edges on purpose."""
    out = []

    def hour_ratios(label, h):
        out.append((label + " r_art", h["r_art"]))
        out.append((label + " r_eq", h["r_eq"]))

    def night(label, hours):
        dark = [h for h in hours if h["dark"]]
        for i, h in enumerate(hours):
            hour_ratios(f"{label} hour {i}", h)
        if not dark:
            return
        window = s.best_window(hours)
        spans = [dark] + ([hours[window[0]:window[1]]] if window else [])
        for span in spans:
            out.append((label + " mean r_art", sum(h["r_art"] for h in span) / len(span)))
            out.append((label + " mean r_eq", sum(h["r_eq"] for h in span) / len(span)))

    for c in vectors["night_state"]["cases"]:
        night("night_state/" + c["name"], [_hour(r) for r in c["hours"]])
    for c in vectors["best_window"]["cases"]:
        night("best_window/" + c["name"], [_hour(r) for r in c["hours"]])
    for i, c in enumerate(vectors["instant_state"]):
        hour_ratios(f"instant_state/{i}", _hour(c["hour"]))
    for c in vectors["aerosol_hours"]["cases"]:
        hour_ratios("aerosol_hours/" + c["name"], _hour_from_object(c))
    for c in vectors["aerosol_night_state"]["cases"]:
        night("aerosol_night_state/" + c["name"], [_hour_from_object(h) for h in c["hours"]])
    for c in vectors["natural_hours"]["cases"]:
        hour_ratios("natural_hours/" + c["name"], _hour_from_object(c, c["natural"]))
    for c in vectors["natural_hours"]["window_cases"]:
        night("natural_hours/" + c["name"], [_hour_from_object(h, c["natural"]) for h in c["hours"]])
    if "calibration_hours" in vectors:
        for c in vectors["calibration_hours"]["cases"]:
            hour_ratios("calibration_hours/" + c["name"], _hour_from_object(c, c["natural"]))
        for c in vectors["calibration_zone_states"]["cases"]:
            out.append((f"calibration_zone_states/zone {c['zone']}", c["calibrated_r"]))
    return out


def smallest_relative_edge_distance(vectors, detail=False):
    """The smallest |ratio - edge| / edge over every state-determining ratio and every zone edge."""
    best = (math.inf, None)
    for label, value in _state_ratios(vectors):
        for edge in astr_zone.EDGES:
            d = abs(value - edge) / edge
            if d < best[0]:
                best = (d, f"{label} = {value!r} against edge {edge}")
    return best if detail else best[0]


def diff_rows(old, new):
    """(section, case, field, old, new) for every leaf that differs; a section only in new is one row."""
    rows = []

    def walk(section, case, path, a, b):
        if isinstance(a, dict) and isinstance(b, dict):
            for k in b:
                if k not in a:
                    rows.append((section, case, "/".join(path + [k]), "(absent)", "(new)"))
                else:
                    walk(section, case, path + [k], a[k], b[k])
        elif isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
            for i, (x, y) in enumerate(zip(a, b)):
                name = y.get("name") if isinstance(y, dict) and "name" in y else f"#{i}"
                walk(section, name if not path or path[-1] in ("cases", "window_cases") else case, path + [f"[{i}]"], x, y)
        elif a != b:
            rows.append((section, case, "/".join(path), a, b))

    for key in new:
        if key not in old:
            rows.append((key, "", "", "(absent)", "(new section)"))
        else:
            walk(key, "", [], old[key], new[key])
    return rows


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true", help="write test/fixtures/astr_sky_model.vectors.json")
    mode.add_argument("--check", action="store_true", help="exit 1 if a write would change one byte")
    mode.add_argument("--diff", action="store_true", help="print every changed row against the uncalibrated copy")
    args = ap.parse_args(argv)

    source = json.loads(UNCALIBRATED_PATH.read_text())
    new = regenerate(source)
    text = render(new)
    distance, where = smallest_relative_edge_distance(new, detail=True)
    print(f"smallest relative distance between a state-determining ratio and a zone edge: {distance:.3e} ({where})")
    if distance < MIN_RELATIVE_EDGE_DISTANCE:
        print("refusing: a state would be decided by cross-language rounding", file=sys.stderr)
        return 1

    if args.diff:
        for section, case, field, old, now in diff_rows(source, new):
            print(f"{section} | {case} | {field} | {old!r} -> {now!r}")
        for section, _list_key, name, field, value, why in INPUT_FIXES:
            print(f"input change | {section} | {name} | {field} = {value!r}: {why}")
        return 0
    current = VECTORS_PATH.read_text() if VECTORS_PATH.exists() else None
    if args.check:
        if current != text:
            print("the vectors file would change; run --write", file=sys.stderr)
            return 1
        print("the vectors file is exactly what the Python reference produces")
        return 0
    if current == text:
        print("no change")
        return 0
    VECTORS_PATH.write_text(text)
    print(f"wrote {VECTORS_PATH.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
