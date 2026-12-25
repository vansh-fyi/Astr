"""Astr object visibility reference (Phase 18, plan 18-11, CAT-08).

Scores one object over one selected night from three typed inputs: its altitude samples, one compatible visual
magnitude, and the night's hourly sky (the same keyed samples that give Home its verdict). It returns the classified
intervals, the five-tier rating, the chosen window and the typed reason when there is none.

The Dart implementation (lib/features/catalog/domain/services/catalogue_visibility.dart) and the web port
(website/src/lib/astr-object-visibility.ts) are held to docs/data/object-visibility-vectors.json, which this file
writes and checks:

    python3 scripts/astr_object_visibility.py --check      recompute and compare with the committed vectors
    python3 scripts/astr_object_visibility.py --write      rewrite the vectors from the cases below

Everything here is a proposal: the thresholds adapt Asteria's reference behaviour (18-CONTEXT.md, D-16, D-17) to
Astr's own limiting magnitude and cloud limits, and none of it has been compared with an observation. Times are
integer milliseconds since the epoch. A transition between two altitude samples is found by linear interpolation
and rounded to the nearest millisecond, floor(x + 0.5), the same operation in all three implementations.
Fixtures only: no provider, no clock.
"""

import argparse
import json
import math
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VECTORS = ROOT / "docs/data/object-visibility-vectors.json"

EPOCH = datetime(1970, 1, 1, tzinfo=timezone.utc)
MINUTE = 60000
HOUR = 3600000
DAY = 86400000

# Limits: AstrSkyModel.cloudUsableMax and cloudStarryMax; the rest are proposals (docs/planets-sky.mdx).
POLICY = {
    "usable": {"altitudeAboveDegrees": 10.0, "magnitudeMarginAtLeast": 0.0, "cloudAtMost": 0.70},
    "strong": {"altitudeAboveDegrees": 30.0, "magnitudeMarginAtLeast": 1.0, "cloudAtMost": 0.50},
    "twilightPlanet": {"sunAtMostDegrees": -12.0, "magnitudeAtMost": 0.0, "altitudeAtLeastDegrees": 10.0, "cloudAtMost": 0.70},
    "tiers": {"excellentStrongOverMinutes": 60, "goodStrongOverMinutes": 30, "fairUsableOverMinutes": 60, "poorUsableOverMinutes": 30},
}

UNSUPPORTED_FAMILIES = ("sun", "satellite")
NOT_VISUAL_SCOPE = ("deepSky", "comet")  # an integrated or total magnitude of an extended source (evidence limit)


def to_ms(text):
    return (datetime.fromisoformat(text.replace("Z", "+00:00")) - EPOCH) // timedelta(milliseconds=1)


def finite(x):
    return isinstance(x, (int, float)) and math.isfinite(x)


# ---------------------------------------------------------------------------------------------------------------
# Classification
# ---------------------------------------------------------------------------------------------------------------


def above(a, b, alt_a, alt_b, level, strict):
    """The part of [a, b] where a linearly changing altitude is above (strict) or at least (not strict) `level`."""
    ok_a = alt_a > level if strict else alt_a >= level
    ok_b = alt_b > level if strict else alt_b >= level
    if ok_a and ok_b:
        return (a, b)
    if not ok_a and not ok_b:
        return None
    f = (level - alt_a) / (alt_b - alt_a)
    t = int(math.floor(a + f * (b - a) + 0.5))
    t = min(max(t, a), b)
    return (a, t) if ok_a else (t, b)


def add(spans, piece, twilight):
    if piece is None or piece[1] <= piece[0]:
        return
    if spans and spans[-1][1] == piece[0]:
        spans[-1] = [spans[-1][0], piece[1], 1 if (spans[-1][2] or twilight) else 0]
    else:
        spans.append([piece[0], piece[1], 1 if twilight else 0])


def unavailable(cause):
    return {"cause": cause}


def classify(case):
    """The classified intervals of the case, or {"cause": ...} when the evidence is not enough to score."""
    night_start, night_end = to_ms(case["night"]["startUtc"]), to_ms(case["night"]["endUtc"])
    family = case["family"]
    mag = case["magnitude"]
    if family in UNSUPPORTED_FAMILIES:
        return unavailable("unsupportedFamily")
    geometry = case.get("geometry")
    if geometry is None:
        return unavailable(case.get("geometryCause") or "calculationFailed")
    start = to_ms(geometry["startUtc"])
    step = geometry["stepSeconds"] * 1000
    samples = [(start + int(o) * 1000, a) for o, a in geometry["samples"]]
    if night_end <= night_start:
        return unavailable("noAstronomicalNight")
    valid = step > 0 and len(samples) >= 2 and all(finite(a) for _, a in samples)
    valid = valid and all(0 < samples[i][0] - samples[i - 1][0] <= step for i in range(1, len(samples)))
    valid = valid and samples[0][0] <= night_start and samples[-1][0] >= night_end
    if not valid:
        return unavailable("calculationFailed")
    value = mag.get("value")
    if not finite(value):
        return unavailable("unknownBrightness")
    if mag["kind"] != "visualApparent" or family in NOT_VISUAL_SCOPE:
        return unavailable("incompatibleBrightness")
    sky = case.get("sky")
    if sky is None:
        return unavailable(case.get("skyCause") or "skyUnavailable")
    sky_start = to_ms(sky["startUtc"])
    hours = sky["hours"]
    for h in hours:
        if not (finite(h["sun"]) and finite(h["nelm"])) or (h["cloud"] is not None and not (finite(h["cloud"]) and 0 <= h["cloud"] <= 1)):
            return unavailable("skyUnavailable")
    if not hours or sky_start > night_start or sky_start + len(hours) * HOUR < night_end:
        return unavailable("skyUnavailable")

    planet_twilight = family == "planet" and value <= POLICY["twilightPlanet"]["magnitudeAtMost"]
    overlapping = [h for i, h in enumerate(hours) if sky_start + i * HOUR < night_end and sky_start + (i + 1) * HOUR > night_start]
    if not any(h["dark"] for h in overlapping) and not (
        planet_twilight and any(h["sun"] <= POLICY["twilightPlanet"]["sunAtMostDegrees"] for h in overlapping)
    ):
        return unavailable("noAstronomicalNight")

    marks = {night_start, night_end}
    marks.update(t for t, _ in samples if night_start < t < night_end)
    marks.update(sky_start + i * HOUR for i in range(len(hours) + 1) if night_start < sky_start + i * HOUR < night_end)
    marks = sorted(marks)

    layers = {name: {"strong": [], "usable": []} for name in ("clear", "forecast")}
    cloud_missing = False
    span = 0
    for a, b in zip(marks, marks[1:]):
        while samples[span + 1][0] < b:
            span += 1
        (t0, a0), (t1, a1) = samples[span], samples[span + 1]
        alt_a = a0 + (a1 - a0) * ((a - t0) / (t1 - t0))
        alt_b = a0 + (a1 - a0) * ((b - t0) / (t1 - t0))
        hour = hours[(a - sky_start) // HOUR]
        cloud = hour["cloud"]
        usable_piece = strong_piece = None
        twilight = False
        if hour["dark"]:
            margin = hour["nelm"] - value
            if margin >= POLICY["usable"]["magnitudeMarginAtLeast"]:
                usable_piece = above(a, b, alt_a, alt_b, POLICY["usable"]["altitudeAboveDegrees"], True)
            if margin >= POLICY["strong"]["magnitudeMarginAtLeast"]:
                strong_piece = above(a, b, alt_a, alt_b, POLICY["strong"]["altitudeAboveDegrees"], True)
        elif planet_twilight and hour["sun"] <= POLICY["twilightPlanet"]["sunAtMostDegrees"]:
            usable_piece = above(a, b, alt_a, alt_b, POLICY["twilightPlanet"]["altitudeAtLeastDegrees"], False)
            twilight = True
        add(layers["clear"]["usable"], usable_piece, twilight)
        add(layers["clear"]["strong"], strong_piece, False)
        if usable_piece is not None and cloud is None:
            cloud_missing = True
        if cloud is not None:
            if cloud <= POLICY["usable"]["cloudAtMost"]:
                add(layers["forecast"]["usable"], usable_piece, twilight)
            if cloud <= POLICY["strong"]["cloudAtMost"]:
                add(layers["forecast"]["strong"], strong_piece, False)
    return {"layers": layers, "cloudMissing": cloud_missing}


# ---------------------------------------------------------------------------------------------------------------
# Projection at a reference instant
# ---------------------------------------------------------------------------------------------------------------


def clip(spans, lo, hi):
    out = []
    for s, e, t in spans:
        s2, e2 = max(s, lo), min(e, hi)
        if e2 > s2:
            out.append([s2, e2, t])
    return out


def total(spans):
    return sum(e - s for s, e, _ in spans)


def tier_of(strong, usable):
    t = POLICY["tiers"]
    if strong > t["excellentStrongOverMinutes"] * MINUTE:
        return "excellent"
    if strong > t["goodStrongOverMinutes"] * MINUTE:
        return "good"
    if usable > t["fairUsableOverMinutes"] * MINUTE:
        return "fair"
    if usable > t["poorUsableOverMinutes"] * MINUTE:
        return "poor"
    if usable > 0:
        return "veryPoor"
    return None


def empty_result(status, cause=None):
    return {
        "status": status, "cause": cause, "tier": None, "strongMs": 0, "usableMs": 0,
        "strongWindows": [], "usableWindows": [], "window": None,
        "cloudIncluded": None, "twilightEstimate": False, "endedAtMs": None,
    }


def choose(strong_r, usable_r, reference):
    pool, strength = (strong_r, "strong") if strong_r else (usable_r, "usable")
    ongoing = [w for w in pool if w[0] <= reference]
    if ongoing:
        w, is_ongoing = ongoing[0], True
    else:
        w, is_ongoing = sorted(pool, key=lambda x: (-(x[1] - x[0]), x[0]))[0], False
    return {"startMs": w[0], "endMs": w[1], "strength": strength, "ongoing": is_ongoing, "twilight": bool(w[2])}


def project(case, classified, reference):
    if "cause" in classified:
        return empty_result("unavailable", classified["cause"])
    night_start, night_end = to_ms(case["night"]["startUtc"]), to_ms(case["night"]["endUtc"])
    layers = classified["layers"]
    missing = classified["cloudMissing"]
    layer = layers["clear" if missing else "forecast"]
    lo = max(reference, night_start)
    strong_r = clip(layer["strong"], lo, night_end) if lo < night_end else []
    usable_r = clip(layer["usable"], lo, night_end) if lo < night_end else []
    past = clip(layer["usable"], night_start, min(reference, night_end)) if reference > night_start else []
    clear_r = clip(layers["clear"]["usable"], lo, night_end) if lo < night_end else []
    if usable_r:
        out = empty_result("rated")
        out.update(
            tier=tier_of(total(strong_r), total(usable_r)), strongMs=total(strong_r), usableMs=total(usable_r),
            strongWindows=strong_r, usableWindows=usable_r, window=choose(strong_r, usable_r, reference),
            cloudIncluded=not missing, twilightEstimate=any(w[2] for w in usable_r),
        )
        return out
    if not missing and clear_r:
        out = empty_result("tooCloudy")
        out["cloudIncluded"] = True
        return out
    if past:
        out = empty_result("ended")
        out.update(cloudIncluded=not missing, endedAtMs=past[-1][1])
        return out
    return empty_result("notVisible")


def local_parts(instant, offsets):
    minutes = offsets["initialMinutes"]
    for change in offsets["changes"]:
        if to_ms(change["atUtc"]) <= instant:
            minutes = change["minutes"]
    local = instant + minutes * MINUTE
    return (local // HOUR) % 24, (local // MINUTE) % 60, local // DAY


def clock(result, reference, offsets):
    """The local from/until label of the chosen window: from rounds up to the minute, until rounds down."""
    window = result["window"]
    if window is None:
        return None
    if window["ongoing"]:
        kind, instant = "until", (window["endMs"] // MINUTE) * MINUTE
    else:
        kind, instant = "from", -((-window["startMs"]) // MINUTE) * MINUTE
    hour, minute, day = local_parts(instant, offsets)
    return {"kind": kind, "hour": hour, "minute": minute, "dayOffset": day - local_parts(reference, offsets)[2]}


# ---------------------------------------------------------------------------------------------------------------
# Cases (inputs written by hand, expected values computed here and held to hand-written intent)
# ---------------------------------------------------------------------------------------------------------------

NIGHT = {"startUtc": "2026-12-26T18:00:00.000Z", "endUtc": "2026-12-27T06:00:00.000Z"}
T0 = "2026-12-26T18:00:00.000Z"


def at(hh, mm=0, day=26):
    return f"2026-12-{day:02d}T{hh:02d}:{mm:02d}:00.000Z"


def after_midnight(hh, mm=0):
    return at(hh, mm, 27)


def geometry(alts, step=900, start=T0):
    return {"startUtc": start, "stepSeconds": step, "samples": [[i * step, a] for i, a in enumerate(alts)]}


def constant(alt, count=49):
    return geometry([alt] * count)


def hour(dark, sun, nelm=5.5, cloud=0.1):
    return {"dark": dark, "sun": sun, "nelm": nelm, "cloud": cloud}


def sky(nelm=5.5, cloud=0.1, dark_hours=range(2, 10), twilight_sun=-14.0, start=T0, count=12):
    """Twelve hours from 18:00 UTC. Hours in dark_hours are dark (Sun -30). The others are twilight or day."""
    hours = []
    for i in range(count):
        if i in dark_hours:
            hours.append(hour(True, -30.0, nelm, cloud[i] if isinstance(cloud, list) else cloud))
        else:
            sun = twilight_sun if i in (1, 10) else -8.0 if i == 0 else -9.0 if i == 11 else twilight_sun
            hours.append(hour(False, sun, 3.0, cloud[i] if isinstance(cloud, list) else cloud))
    return {"startUtc": start, "hours": hours}


def magnitude(value, kind="visualApparent", estimated=False):
    return {"value": value, "kind": kind, "estimated": estimated}


def case(key, group, label, family, mag, geom, skyset, refs, note, clock_spec=None, **extra):
    c = {"key": key, "group": group, "label": label, "note": note, "night": dict(NIGHT), "family": family, "magnitude": mag,
         "geometry": geom, "sky": skyset, "references": [{"at": r[0], "want": r[1]} for r in refs]}
    if clock_spec:
        c["clock"] = clock_spec
    c.update(extra)
    return c


def build_cases():
    cases = []
    start = at(18)
    mid = at(22)

    def add_case(*args, **kwargs):
        cases.append(case(*args, **kwargs))

    # --- Margin, altitude and cloud bands: just below, at and above ---------------------------------------
    for key, mag, want in [
        ("margin-below-usable", 5.51, {"status": "notVisible"}),
        ("margin-at-usable", 5.5, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("margin-below-strong", 4.51, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("margin-at-strong", 4.5, {"status": "rated", "tier": "excellent", "strongMs": 8 * HOUR}),
        ("margin-above-strong", 4.4, {"status": "rated", "tier": "excellent", "strongMs": 8 * HOUR}),
    ]:
        add_case(key, "margin", key.replace("-", " "), "star", magnitude(mag), constant(60.0), sky(), [(start, want)],
                 "The limiting magnitude is 5.5 here. Usable needs the limit minus the magnitude to be 0 or more, strong 1.0 or more.")
    for key, alt, want in [
        ("altitude-at-10", 10.0, {"status": "notVisible"}),
        ("altitude-above-10", 10.001, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("altitude-at-30", 30.0, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("altitude-above-30", 30.001, {"status": "rated", "tier": "excellent", "strongMs": 8 * HOUR}),
    ]:
        add_case(key, "altitude", key.replace("-", " "), "star", magnitude(2.0), constant(alt), sky(), [(start, want)],
                 "Altitude is compared strictly: exactly 10 or 30 degrees does not count.")
    for key, cloud, want in [
        ("cloud-at-50", 0.5, {"status": "rated", "tier": "excellent", "cloudIncluded": True}),
        ("cloud-above-50", 0.51, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("cloud-at-70", 0.7, {"status": "rated", "tier": "fair", "strongMs": 0}),
        ("cloud-above-70", 0.71, {"status": "tooCloudy", "cloudIncluded": True}),
    ]:
        add_case(key, "cloud", key.replace("-", " "), "star", magnitude(2.0), constant(60.0), sky(cloud=cloud), [(start, want)],
                 "Cloud is compared inclusively: 50% still allows strong, 70% still allows usable.")

    # --- The ladder: strong and usable minutes, strictly more than ----------------------------------------
    # Sample index i is 18:00 + 15 min * i: 20:00 is 8, 21:00 is 12, 21:15 is 13, 21:30 is 14, 22:00 is 16.
    add_case("strong-60-exact", "ladder", "strong exactly 60 minutes", "star", magnitude(2.0), constant(45.0), sky(dark_hours=[2]),
             [(start, {"status": "rated", "tier": "good", "strongMs": HOUR, "usableMs": HOUR})], "60 strong minutes is not more than 60: Good.")
    add_case("strong-82-5", "ladder", "strong 82.5 minutes", "star", magnitude(2.0), geometry([45.0] * 14 + [15.0] * 35), sky(dark_hours=[2, 3]),
             [(start, {"status": "rated", "tier": "excellent", "strongMs": 82 * MINUTE + 30000, "usableMs": 2 * HOUR})],
             "The altitude falls through 30 degrees at 21:22:30 and stays usable: more than 60 strong minutes is Excellent.")
    add_case("strong-30-exact", "ladder", "strong exactly 30 minutes", "star", magnitude(2.0), geometry([25.0] * 14 + [30.0] + [40.0] * 34), sky(dark_hours=[2, 3]),
             [(start, {"status": "rated", "tier": "fair", "strongMs": 30 * MINUTE, "usableMs": 2 * HOUR})],
             "The object reaches exactly 30 degrees at 21:30 and passes it from there: 30 strong minutes is not more than 30, so the 120 usable minutes rate Fair.")
    add_case("strong-37-5", "ladder", "strong 37.5 minutes", "star", magnitude(2.0), geometry([25.0] * 14 + [35.0] + [45.0] * 34), sky(dark_hours=[2, 3]),
             [(start, {"status": "rated", "tier": "good", "strongMs": 37 * MINUTE + 30000, "usableMs": 2 * HOUR})],
             "More than 30 strong minutes: Good.")
    add_case("usable-60-exact", "ladder", "usable exactly 60 minutes", "star", magnitude(2.0), constant(25.0), sky(dark_hours=[2]),
             [(start, {"status": "rated", "tier": "poor", "strongMs": 0, "usableMs": HOUR})], "60 usable minutes is not more than 60: Poor.")
    add_case("usable-30-exact", "ladder", "usable exactly 30 minutes", "star", magnitude(2.0), geometry([5.0] * 10 + [10.0] + [15.0] * 38), sky(dark_hours=[2]),
             [(start, {"status": "rated", "tier": "veryPoor", "strongMs": 0, "usableMs": 30 * MINUTE})],
             "The altitude is exactly 10 degrees at 20:30 and above it from there: 30 usable minutes is not more than 30, so Very poor.")
    add_case("usable-37-5", "ladder", "usable 37.5 minutes", "star", magnitude(2.0), geometry([5.0] * 10 + [15.0] * 39), sky(dark_hours=[2]),
             [(start, {"status": "rated", "tier": "poor", "strongMs": 0, "usableMs": 37 * MINUTE + 30000})], "More than 30 usable minutes: Poor.")

    # --- Disjoint intervals, one rating; ongoing, later, tie ---------------------------------------------
    alts = [5.0] * 8 + [45.0] * 3 + [5.0] * 9 + [45.0] * 3 + [5.0] * 26
    add_case("disjoint-windows", "windows", "two windows, one rating", "star", magnitude(2.0), geometry(alts), sky(),
             [(start, {"status": "rated", "tier": "excellent"}), (at(20, 10), {"status": "rated", "tier": "excellent"}),
              (at(21, 10), {"status": "rated", "tier": "good"}), (at(23, 0), {"status": "rated", "tier": "good"})],
             "Two stretches above 30 degrees, 35.6 and 41.25 minutes, rate together as 76.9: Excellent. Once the first is over only the second counts. The longer one is chosen.")
    add_case("tie-earliest", "windows", "two equal windows", "star", magnitude(2.0), constant(45.0), sky(dark_hours=[2, 4]),
             [(start, {"status": "rated", "tier": "excellent", "strongMs": 2 * HOUR})], "Equal length: the earliest window is chosen.")
    add_case("ongoing-usable-later-strong", "windows", "usable now, strong later", "star", magnitude(2.0), geometry([25.0] * 16 + [45.0] * 33), sky(),
             [(at(20, 30), {"status": "rated", "tier": "excellent"}), (at(23, 0), {"status": "rated", "tier": "excellent"})],
             "A usable window under way does not beat a later strong window: the strong class comes first.")
    alts = [5.0] * 8 + [45.0] * 6 + [5.0] * 6 + [45.0] * 29
    add_case("ongoing-strong-vs-longer", "windows", "short ongoing, longer later", "star", magnitude(2.0), geometry(alts), sky(),
             [(at(20, 30), {"status": "rated"}), (at(22, 30), {"status": "rated"})],
             "Within the strong class an ongoing window wins over a longer later one; once it has ended the longer one is chosen.")

    # --- Reference instant: future, active, ended ---------------------------------------------------------
    add_case("reference-instants", "reference", "future, active, ended", "star", magnitude(2.0), constant(45.0), sky(),
             [("2026-12-20T12:00:00.000Z", {"status": "rated", "tier": "excellent"}), (at(18), {"status": "rated", "tier": "excellent"}),
              (at(22), {"status": "rated", "tier": "excellent"}), (after_midnight(3, 59), {"status": "rated", "tier": "veryPoor", "usableMs": MINUTE}),
              (after_midnight(4), {"status": "ended"}), (after_midnight(4, 30), {"status": "ended"}),
              ("2026-12-28T12:00:00.000Z", {"status": "ended"})],
             "A reference before the night rates the whole night; later ones rate what is left, and when nothing is left the window ended.")
    alts = [45.0] * 17 + [-10.0] * 32
    add_case("ended-then-dark", "reference", "window ended, none later", "star", magnitude(2.0), geometry(alts), sky(),
             [(at(18), {"status": "rated"}), (at(21, 0), {"status": "rated"}), (at(22, 30), {"status": "ended"}), (after_midnight(2), {"status": "ended"})],
             "Once the object has set the only reason left is that the window ended. The chosen window is ongoing at 21:00 and reads until, floored to the minute.",
             clock_spec={"initialMinutes": 0, "changes": []})

    # --- Clear-sky baseline versus forecast ---------------------------------------------------------------
    add_case("not-visible-below-horizon", "reason", "never above the horizon", "star", magnitude(2.0), constant(-5.0), sky(),
             [(start, {"status": "notVisible"}), (mid, {"status": "notVisible"})], "No clear interval at all: Not visible.")
    add_case("not-visible-too-faint", "reason", "too faint for this sky", "star", magnitude(7.5), constant(60.0), sky(cloud=None),
             [(start, {"status": "notVisible"})], "Weather does not matter when the clear sky already rules it out.")
    add_case("too-cloudy", "reason", "cloud rules out every clear interval", "star", magnitude(2.0), constant(60.0), sky(cloud=0.9),
             [(start, {"status": "tooCloudy", "cloudIncluded": True}), (after_midnight(4, 30), {"status": "notVisible"})],
             "A relevant clear interval exists and usable cloud rules all of it out: Too cloudy. When the dark hours are over there is nothing relevant left: Not visible.")
    add_case("cloud-closes-later", "reason", "clear early, cloudy later", "star", magnitude(2.0), constant(60.0), sky(cloud=[0.1] * 5 + [0.9] * 7),
             [(start, {"status": "rated", "tier": "excellent", "cloudIncluded": True}), (at(23, 30), {"status": "tooCloudy"}),
              (after_midnight(5), {"status": "ended"})],
             "When the clouds close, what is left of the clear sky reads Too cloudy, which comes before ended; with no clear sky left, the usable window that went before has ended.")
    add_case("weather-missing", "reason", "no forecast cloud", "star", magnitude(2.0), constant(60.0), sky(cloud=None),
             [(start, {"status": "rated", "tier": "excellent", "cloudIncluded": False})],
             "Without weather the rating is a clear-sky estimate and says clouds are not included.")
    cloud = [0.1] * 12
    cloud[4] = None
    add_case("weather-partial", "reason", "one hour without cloud", "star", magnitude(2.0), constant(60.0), sky(cloud=cloud),
             [(start, {"status": "rated", "tier": "excellent", "cloudIncluded": False})],
             "One relevant hour with no forecast makes the whole answer an estimate; the gap is never read as clear.")
    add_case("weather-missing-irrelevant", "reason", "gap where the sky already rules it out", "star", magnitude(2.0), constant(60.0), sky(cloud=[None] * 2 + [0.1] * 10),
             [(start, {"status": "rated", "tier": "excellent", "cloudIncluded": True})],
             "The two hours without cloud are twilight: they are not part of any clear interval, so the forecast answers.")
    add_case("cloud-ended", "reason", "cloudy window ended", "star", magnitude(2.0), geometry([45.0] * 17 + [-10.0] * 32), sky(cloud=0.1),
             [(at(23, 0), {"status": "ended", "cloudIncluded": True})], "A forecast-usable window that is over with none later: ended.")

    # --- Bright planets in nautical twilight ---------------------------------------------------------------
    add_case("planet-dark-and-twilight", "twilight", "Venus, dark night with twilight at both ends", "planet", magnitude(-4.0), constant(40.0), sky(),
             [(start, {"status": "rated", "tier": "excellent", "twilightEstimate": True})],
             "Twilight hours (Sun at or below -12) add usable time for a planet of magnitude 0 or brighter; strong time stays dark-sky only.")
    add_case("planet-twilight-only", "twilight", "Venus, no astronomical night", "planet", magnitude(-4.0), constant(20.0), sky(dark_hours=[], twilight_sun=-14.0),
             [(start, {"status": "rated", "tier": "fair", "strongMs": 0, "twilightEstimate": True})],
             "Without a dark hour a bright planet is still rated from the nautical twilight estimate, usable only.")
    add_case("planet-twilight-at-10", "twilight", "twilight altitude exactly 10 degrees", "planet", magnitude(0.0), constant(10.0),
             sky(dark_hours=[], twilight_sun=-12.0), [(start, {"status": "rated", "tier": "fair", "twilightEstimate": True})],
             "The twilight estimate takes altitude 10 degrees, Sun -12 degrees and magnitude 0 inclusively.")
    add_case("planet-twilight-below-10", "twilight", "twilight altitude just below 10 degrees", "planet", magnitude(0.0), constant(9.999),
             sky(dark_hours=[], twilight_sun=-12.0), [(start, {"status": "notVisible"})], "Just below the twilight altitude: Not visible.")
    add_case("planet-twilight-sun-above", "twilight", "Sun just above -12 degrees", "planet", magnitude(-2.0), constant(30.0),
             sky(dark_hours=[], twilight_sun=-11.99), [(start, {"status": "unavailable", "cause": "noAstronomicalNight"})],
             "A Sun above -12 degrees is neither dark nor nautical twilight: no night.")
    add_case("planet-too-faint-for-twilight", "twilight", "planet fainter than magnitude 0", "planet", magnitude(0.01), constant(30.0),
             sky(dark_hours=[], twilight_sun=-14.0), [(start, {"status": "unavailable", "cause": "noAstronomicalNight"})],
             "A planet fainter than magnitude 0 gets no twilight estimate: no astronomical night means no verdict.")
    add_case("star-no-twilight", "twilight", "a bright star is not in the estimate", "star", magnitude(-1.46), constant(30.0),
             sky(dark_hours=[], twilight_sun=-14.0), [(start, {"status": "unavailable", "cause": "noAstronomicalNight"})],
             "The estimate is for planets; a star in twilight is not rated.")
    add_case("planet-twilight-cloud", "twilight", "twilight under 71% cloud", "planet", magnitude(-4.0), constant(30.0),
             sky(dark_hours=[], twilight_sun=-14.0, cloud=0.71), [(start, {"status": "tooCloudy"})], "The twilight estimate respects the usable cloud limit.")
    add_case("polar-day", "twilight", "polar day", "star", magnitude(2.0), constant(30.0), sky(dark_hours=[], twilight_sun=-5.0),
             [(start, {"status": "unavailable", "cause": "noAstronomicalNight"})], "No dark hour at all: there is no astronomical night and no verdict.")

    # --- Other families ------------------------------------------------------------------------------------
    add_case("moon-dark-sky", "family", "the Moon in a dark sky", "moon", magnitude(-12.0), constant(40.0), sky(),
             [(start, {"status": "rated", "tier": "excellent"})], "A point-source style magnitude, scored as stars are.")
    add_case("asteroid-estimate", "family", "asteroid from a model estimate", "asteroid", magnitude(8.0, estimated=True), constant(40.0), sky(),
             [(start, {"status": "notVisible"})], "An estimated apparent magnitude is used, and flagged; this one is too faint.")
    add_case("comet-total", "family", "comet total magnitude", "comet", magnitude(5.0, "cometTotal"), constant(40.0), sky(),
             [(start, {"status": "unavailable", "cause": "incompatibleBrightness"})], "A comet's total magnitude is an extended source's brightness: no naked-eye claim from it.")
    add_case("deep-sky-integrated", "family", "galaxy integrated magnitude", "deepSky", magnitude(3.4, "integratedExtended"), constant(60.0), sky(),
             [(start, {"status": "unavailable", "cause": "incompatibleBrightness"})], "Integrated brightness of an extended object does not by itself justify a naked-eye claim.")
    add_case("deep-sky-visual", "family", "deep-sky object even with a visual magnitude", "deepSky", magnitude(3.4), constant(60.0), sky(),
             [(start, {"status": "unavailable", "cause": "incompatibleBrightness"})], "The extended-source limit applies to the family, not to the label on the number.")
    add_case("absolute-magnitude", "family", "absolute magnitude H", "asteroid", magnitude(14.0, "absolute"), constant(40.0), sky(),
             [(start, {"status": "unavailable", "cause": "incompatibleBrightness"})], "H and M1 are not apparent magnitudes.")
    add_case("other-band", "family", "magnitude in another band", "star", magnitude(5.0, "otherBand"), constant(40.0), sky(),
             [(start, {"status": "unavailable", "cause": "incompatibleBrightness"})], "A magnitude in a band that is not visual is not compared with the visual limit.")
    add_case("sun", "family", "the Sun", "sun", magnitude(-26.7), constant(40.0), sky(),
             [(start, {"status": "unavailable", "cause": "unsupportedFamily"})], "Daytime solar visibility is excluded.")
    add_case("satellite", "family", "a satellite", "satellite", magnitude(-3.0), constant(40.0), sky(),
             [(start, {"status": "unavailable", "cause": "unsupportedFamily"})], "Satellites have their own visibility rules (Phase 17).")

    # --- Unavailable causes and their order ---------------------------------------------------------------
    add_case("unsupported-position", "cause", "position not supported", "star", magnitude(2.0), None, sky(),
             [(start, {"status": "unavailable", "cause": "unsupportedPosition"})], "The position model does not cover this object.", geometryCause="unsupportedPosition")
    add_case("stale-orbit", "cause", "orbit solution outside its validity", "asteroid", magnitude(8.0, estimated=True), None, sky(),
             [(start, {"status": "unavailable", "cause": "staleOrbit"})], "The solution does not cover the night.", geometryCause="staleOrbit")
    add_case("unknown-brightness", "cause", "no magnitude", "star", magnitude(None, "unknown"), constant(60.0), sky(),
             [(start, {"status": "unavailable", "cause": "unknownBrightness"})], "Position and timing only: no naked-eye verdict without a magnitude.")
    add_case("zone-unavailable", "cause", "no Astr Zone", "star", magnitude(2.0), constant(60.0), None,
             [(start, {"status": "unavailable", "cause": "unavailableZone"})], "The sky samples could not be built without a zone.", skyCause="unavailableZone")
    add_case("sky-unavailable", "cause", "no sky samples", "star", magnitude(2.0), constant(60.0), None,
             [(start, {"status": "unavailable", "cause": "skyUnavailable"})], "The sky samples could not be built.", skyCause="skyUnavailable")
    add_case("order-position-first", "cause", "position, brightness and zone all missing", "star", magnitude(None, "unknown"), None, None,
             [(start, {"status": "unavailable", "cause": "unsupportedPosition"})],
             "The first cause in the order position, orbit, brightness, zone is the one named.", geometryCause="unsupportedPosition", skyCause="unavailableZone")
    add_case("order-brightness-before-zone", "cause", "brightness and zone missing", "star", magnitude(None, "unknown"), constant(60.0), None,
             [(start, {"status": "unavailable", "cause": "unknownBrightness"})], "Brightness is named before the zone.", skyCause="unavailableZone")
    add_case("sky-short", "cause", "sky samples end before the night does", "star", magnitude(2.0), constant(60.0), {"startUtc": T0, "hours": sky()["hours"][:6]},
             [(start, {"status": "unavailable", "cause": "skyUnavailable"})], "A sky that does not cover the night is never extended.")

    # --- Geometry steps ----------------------------------------------------------------------------------
    add_case("step-five-minutes", "step", "five-minute samples", "asteroid", magnitude(2.0, estimated=True), geometry([45.0] * 145, step=300), sky(),
             [(start, {"status": "rated", "tier": "excellent"})], "A small body's trajectory is sampled every 5 minutes; the step is read, not assumed.")
    gap = geometry([45.0] * 145, step=300)
    gap["samples"] = [s for i, s in enumerate(gap["samples"]) if i != 40]
    add_case("step-gap", "step", "a missing five-minute sample", "asteroid", magnitude(2.0, estimated=True), gap, sky(),
             [(start, {"status": "unavailable", "cause": "calculationFailed"})], "A span longer than the stated step is a missing sample and is never bridged.")
    fifteen = geometry([45.0] * 49)
    fifteen["stepSeconds"] = 300
    add_case("step-claimed-shorter", "step", "15-minute samples under a 5-minute claim", "star", magnitude(2.0), fifteen, sky(),
             [(start, {"status": "unavailable", "cause": "calculationFailed"})], "The stated step is the limit on every gap.")
    add_case("trajectory-short", "step", "trajectory ends before the night", "star", magnitude(2.0), geometry([45.0] * 40), sky(),
             [(start, {"status": "unavailable", "cause": "calculationFailed"})], "A trajectory that does not cover the night is never extended.")
    add_case("transition-interpolated", "step", "transition between two samples", "star", magnitude(2.0), geometry([-5.0] * 9 + [25.0] * 40), sky(dark_hours=[2]),
             [(start, {"status": "rated", "tier": "poor", "strongMs": 0, "usableMs": 52 * MINUTE + 30000})],
             "The altitude rises from -5 to 25 degrees between 20:00 and 20:15 and reaches 10 halfway, at 20:07:30; the dark hour ends at 21:00.")

    # --- Local from/until: DST, day offset and rounding ------------------------------------------------
    london = {"initialMinutes": 0, "changes": [{"atUtc": "2027-03-29T01:00:00.000Z", "minutes": 60}]}
    c = case("clock-spring-forward", "clock", "from, across the spring change", "star", magnitude(2.0),
             geometry([45.0] * 49, start="2027-03-28T18:00:00.000Z"), sky(dark_hours=[7, 8, 9], start="2027-03-28T18:00:00.000Z"),
             [("2027-03-28T18:00:00.000Z", {"status": "rated"}), ("2027-03-29T01:30:00.000Z", {"status": "rated"})],
             "A window that starts at 01:00 UTC reads 02:00 on the clock after the change; the clock never shows the skipped hour.", clock_spec=london)
    c["night"] = {"startUtc": "2027-03-28T18:00:00.000Z", "endUtc": "2027-03-29T06:00:00.000Z"}
    cases.append(c)
    fall_zone = {"initialMinutes": 60, "changes": [{"atUtc": "2027-10-31T01:00:00.000Z", "minutes": 0}]}
    c = case("clock-fall-back", "clock", "until, across the autumn change", "star", magnitude(2.0),
             geometry([45.0] * 49, start="2027-10-30T18:00:00.000Z"), sky(dark_hours=[5, 6, 7], start="2027-10-30T18:00:00.000Z"),
             [("2027-10-30T23:30:00.000Z", {"status": "rated"}), ("2027-10-31T00:30:00.000Z", {"status": "rated"})],
             "A window that ends at 02:00 UTC reads 02:00 once the clocks have gone back; an hour earlier the same instant would have read 03:00.", clock_spec=fall_zone)
    c["night"] = {"startUtc": "2027-10-30T18:00:00.000Z", "endUtc": "2027-10-31T06:00:00.000Z"}
    cases.append(c)
    add_case("clock-day-offset", "clock", "from on the next local day", "star", magnitude(2.0), constant(45.0), sky(dark_hours=[7, 8]),
             [("2026-12-26T12:00:00.000Z", {"status": "rated"}), (start, {"status": "rated"})],
             "Ten hours east of UTC, a reference at 12:00 UTC is 22:00 local and the window from 01:00 UTC is 11:00 on the next local day.",
             clock_spec={"initialMinutes": 600, "changes": []})
    add_case("clock-rounding", "clock", "from rounds up, until rounds down", "star", magnitude(2.0), geometry([25.0] * 14 + [35.0] + [45.0] * 34), sky(dark_hours=[2, 3]),
             [(at(21, 0), {"status": "rated"}), (at(21, 30), {"status": "rated"})],
             "A window that starts at 21:22:30 reads from 21:23; one that ends at 22:00:00 reads until 22:00.", clock_spec={"initialMinutes": 0, "changes": []})
    return cases


def evaluate(c):
    classified = classify(c)
    refs = []
    for r in c["references"]:
        reference = to_ms(r["at"])
        result = project(c, classified, reference)
        if c.get("clock"):
            result["clock"] = clock(result, reference, c["clock"])
        refs.append({"at": r["at"], "expected": result})
    out = {k: v for k, v in c.items() if k != "references"}
    out["intervals"] = classified if "cause" in classified else {
        "cloudMissing": classified["cloudMissing"], "clear": classified["layers"]["clear"], "forecast": classified["layers"]["forecast"]}
    out["references"] = refs
    return out


def check_intent(cases):
    names = {"status", "tier", "strongMs", "usableMs", "cause", "cloudIncluded", "twilightEstimate"}
    for c in cases:
        for want, got in zip(c["references"], evaluate(c)["references"]):
            for k, v in want["want"].items():
                assert k in names, (c["key"], k)
                actual = got["expected"][k]
                assert actual == v, f"{c['key']} at {want['at']}: {k} is {actual!r}, intent {v!r}"


def build():
    cases = build_cases()
    check_intent(cases)
    evaluated = []
    for c in cases:
        e = evaluate(c)
        for ref, source in zip(e["references"], c["references"]):
            ref["want"] = source["want"]
        evaluated.append(e)
    return {
        "schema": 1,
        "scope": "Made-up inputs only; no provider data, no observation. Agreement here is agreement between three implementations of one proposal, "
                 "not accuracy on the sky. Written by scripts/astr_object_visibility.py --write; times are milliseconds since the epoch.",
        "policy": POLICY,
        "cases": evaluated,
    }


def render(value, level=0):
    """JSON with two-space indentation, keeping lists of numbers and of short number lists on one line."""
    pad = "  " * (level + 1)
    flat = lambda v: not isinstance(v, (dict, list)) or (isinstance(v, list) and all(not isinstance(x, (dict, list)) for x in v))
    if isinstance(value, dict):
        if not value:
            return "{}"
        if level >= 3 and all(not isinstance(v, (dict, list)) for v in value.values()):
            return "{" + ", ".join(f"{json.dumps(k)}: {json.dumps(v)}" for k, v in value.items()) + "}"
        return "{\n" + ",\n".join(f"{pad}{json.dumps(k)}: {render(v, level + 1)}" for k, v in value.items()) + "\n" + "  " * level + "}"
    if isinstance(value, list):
        if all(flat(v) for v in value):
            return "[" + ", ".join(json.dumps(v) if not isinstance(v, list) else render(v) for v in value) + "]"
        return "[\n" + ",\n".join(pad + render(v, level + 1) for v in value) + "\n" + "  " * level + "]"
    return json.dumps(value)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="recompute the cases and compare them with the committed vectors")
    parser.add_argument("--write", action="store_true", help="rewrite the committed vectors")
    args = parser.parse_args()
    vectors = build()
    text = render(vectors) + "\n"
    if args.write:
        VECTORS.write_text(text)
        print(f"wrote {len(vectors['cases'])} cases to {VECTORS.relative_to(ROOT)}")
        return 0
    if args.check:
        if not VECTORS.exists() or VECTORS.read_text() != text:
            print("FAIL: docs/data/object-visibility-vectors.json differs from the cases (run --write after a deliberate change)", file=sys.stderr)
            return 1
        statuses = {}
        for c in vectors["cases"]:
            for r in c["references"]:
                statuses[r["expected"]["status"]] = statuses.get(r["expected"]["status"], 0) + 1
        print(f"ok   Python object visibility: {len(vectors['cases'])} cases, intent held, vectors identical ({statuses})")
        return 0
    parser.error("choose --check or --write")


if __name__ == "__main__":
    sys.exit(main())
