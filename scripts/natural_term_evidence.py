#!/usr/bin/env python3
"""R1 evidence per natural-sky term and the committed adopt or drop decisions (plan 14.1-02).

The rule (D-21, RESEARCH R1) is R1_TEXT below and is committed in
scripts/test_natural_term_evidence.py before any number here is computed. Every number in
docs/data/natural/natural-term-decisions.json is produced by this script from the data
files next to it:

    leinert-source.json   outcome of the lawful-source attempt per table (obtained or unavailable)
    leinert-tables.json   the transcribed tables (only when obtained)
    flux-monthly.json     observed and predicted monthly F10.7 with fetch receipts

Run:
    python3 scripts/natural_term_evidence.py            rewrite the evidence and decisions files
    python3 scripts/natural_term_evidence.py --check    fail if the committed files differ from a fresh run
    python3 scripts/natural_term_evidence.py --fetch    first refresh flux-monthly.json (two public GETs
                                                        to services.swpc.noaa.gov, nothing else)

Standard library only. Nothing here imports scripts/astr_sky.py: the geometry below is closed form and
is ported there by plan 04, after which this script is refactored to import it with its output unchanged.

Closed-form geometry (all angles in degrees)
    days          = epoch_seconds / 86400 + 2440587.5 - 2451545                 (days since J2000)
    GMST          = 280.46061837 + 360.98564736629 days + 0.000387933 T^2       (T = days / 36525)
    LST           = GMST + east longitude
    zenith        = right ascension LST, declination equal to the latitude
    Sun longitude = L0 + C   with L0 = 280.46646 + 36000.76983 T,  M = 357.52911 + 35999.05029 T,
                    C = (1.914602 - 0.004817 T) sin M + 0.019993 sin 2M + 0.000289 sin 3M   (Meeus, low accuracy)
    obliquity     = 23.4392911
    ecliptic      : lambda = atan2(sin a cos d cos e + sin d sin e, cos a cos d),  sin b = sin d cos e - cos d sin e sin a
    galactic      : pole (192.85948, 27.12825), node longitude 122.93192 (as natural_inputs.galactic_latitude)
    helioecliptic longitude = |lambda_zenith - lambda_sun| folded to 0..180;  ecliptic latitude = |beta_zenith|
    brightness    = bilinear interpolation of log10(table) on the transcribed grid, clamped to the grid edge

Sky model terms (RESEARCH "Deviation formulation"):
    n         = max(0.5, 1 + delta)                       delta_airglow = 10^(0.4 gamma (F30 - 129)) - 1
    delta_ZL  = (Z - Z_MEAN) / N22,  delta_ISL = (I - I_MEAN) / N22,  N22 = 10^(0.4 (27.78 - 22.0))
    SQM deviation = 2.5 log10 n   (so the airglow deviation is exactly gamma |F30 - 129| mag)
The S10(V) zero point 27.78 mag/arcsec2 is unverified (RESEARCH A4).
"""

import argparse
from bisect import bisect_right
from datetime import date, datetime, timedelta, timezone
import hashlib
import json
import math
from pathlib import Path
import re
import sys
import urllib.request
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "docs" / "data" / "natural"

# --- The committed rule --------------------------------------------------------------------------

RESOLUTION_MAG = 0.13
R1_TEXT = (
    "Adopt a term when (a) a peer-reviewed reference gives its form and size, "
    "(b) the 90th percentile of its absolute SQM deviation over the app's domain "
    "(latitude -70 to 70, every astronomically dark hour, 2026 to 2030, measured from "
    "the model's own reference mean) is at least 0.13 mag, and "
    "(c) it can be held to shared vectors in three languages. "
    "Otherwise document it and leave it out (D-21)."
)
DROP_NO_TABLE = "no lawful table (D-21)"
AURORA_LIMIT_TEXT = (
    "At geomagnetic latitudes where aurora is possible the natural sky can be brighter "
    "than modelled during auroral activity; this is not modelled."
)

DOMAIN = {
    "dayStep": 5,
    "end": "2030-12-12",
    "latMax": 70,
    "latMin": -70,
    "latStep": 10,
    "lonMax": 150,
    "lonMin": -180,
    "lonStep": 30,
    "start": "2026-12-12",
    "sunAltitudeMaxDeg": -18,
}
ENSEMBLE = {
    "dayStep": 5,
    "end": "2027-12-12",
    "fluxSfu": 129,
    "latMax": 65,
    "latMin": -65,
    "latStep": 10,
    "lonMax": 150,
    "lonMin": -180,
    "lonStep": 30,
    "start": "2026-12-12",
    "sunAltitudeMaxDeg": -18,
    "weight": "cos(latitude)",
}

F_REF = 129.0                       # sfu, mean of cycles 19 to 23 (Noll et al. 2012)
GAMMAS = (0.0017, 0.0028, 0.0044)   # mag per sfu: Patat 2008, central proposal (RESEARCH A3), Noll 2012
CENTRAL_GAMMA = 0.0028
NATURAL_MIN = 0.5                   # same floor as the sky model's natural term
S10_ZERO_POINT = 27.78              # unverified (RESEARCH A4)
N22 = 10 ** (0.4 * (S10_ZERO_POINT - 22.0))
OBLIQUITY = 23.4392911
PREDICTED_WINDOW = ("2026-12", "2030-12")
OBSERVED_YEARS = (2004, 2026)

SWPC_BASE = "https://services.swpc.noaa.gov/json/solar-cycle/"
FLUX_URLS = {
    "observed": SWPC_BASE + "f10-7cm-flux.json",
    "predicted": SWPC_BASE + "predicted-solar-cycle.json",
}
ALLOWED_HOSTS = ("services.swpc.noaa.gov",)
FLUX_BAND = (40.0, 400.0)           # sfu; a value outside this band is a bad payload, not data
MIN_MONTHS = 12


# --- Statistics ----------------------------------------------------------------------------------

def percentile(values, q):
    """Linear-interpolation percentile (q in 0..1) of a non-empty sequence."""
    ordered = sorted(values)
    if not ordered:
        raise ValueError("percentile of an empty sequence")
    rank = q * (len(ordered) - 1)
    low = int(math.floor(rank))
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (ordered[high] - ordered[low]) * (rank - low)


# --- Closed-form geometry ------------------------------------------------------------------------

def days_since_j2000(epoch_seconds):
    return epoch_seconds / 86400 + 2440587.5 - 2451545


def gmst_deg(days):
    t = days / 36525
    return (280.46061837 + 360.98564736629 * days + 0.000387933 * t * t) % 360


def sun_ecliptic_longitude(days):
    t = days / 36525
    l0 = 280.46646 + 36000.76983 * t
    m = math.radians(357.52911 + 35999.05029 * t)
    c = ((1.914602 - 0.004817 * t) * math.sin(m) + 0.019993 * math.sin(2 * m) + 0.000289 * math.sin(3 * m))
    return (l0 + c) % 360


def equatorial_to_ecliptic(ra_deg, dec_deg):
    ra, dec, eps = math.radians(ra_deg), math.radians(dec_deg), math.radians(OBLIQUITY)
    lam = math.atan2(math.sin(ra) * math.cos(dec) * math.cos(eps) + math.sin(dec) * math.sin(eps),
                     math.cos(ra) * math.cos(dec))
    sine = math.sin(dec) * math.cos(eps) - math.cos(dec) * math.sin(eps) * math.sin(ra)
    return math.degrees(lam) % 360, math.degrees(math.asin(min(1.0, max(-1.0, sine))))


def equatorial_to_galactic(ra_deg, dec_deg):
    ra, dec = math.radians(ra_deg), math.radians(dec_deg)
    pole_ra, pole_dec = math.radians(192.85948), math.radians(27.12825)
    node = 122.93192
    sine = math.sin(dec) * math.sin(pole_dec) + math.cos(dec) * math.cos(pole_dec) * math.cos(ra - pole_ra)
    b = math.degrees(math.asin(min(1.0, max(-1.0, sine))))
    y = math.cos(dec) * math.sin(ra - pole_ra)
    x = math.sin(dec) * math.cos(pole_dec) - math.cos(dec) * math.sin(pole_dec) * math.cos(ra - pole_ra)
    return (node - math.degrees(math.atan2(y, x))) % 360, b


def sun_equatorial(days):
    lam, eps = math.radians(sun_ecliptic_longitude(days)), math.radians(OBLIQUITY)
    ra = math.degrees(math.atan2(math.cos(eps) * math.sin(lam), math.cos(lam))) % 360
    dec = math.degrees(math.asin(math.sin(eps) * math.sin(lam)))
    return ra, dec


def sun_altitude(days, lat, lon):
    ra, dec = sun_equatorial(days)
    hour_angle = math.radians((gmst_deg(days) + lon - ra) % 360)
    phi, delta = math.radians(lat), math.radians(dec)
    sine = math.sin(phi) * math.sin(delta) + math.cos(phi) * math.cos(delta) * math.cos(hour_angle)
    return math.degrees(math.asin(min(1.0, max(-1.0, sine))))


def fold_180(angle):
    """Fold an angle difference to 0..180."""
    return abs((angle + 180) % 360 - 180)


def bilinear_log(table, x, y):
    """Bilinear interpolation in log10 of table['values'][iy][ix], clamped to the grid."""
    xs, ys, grid = table["axes"]["x"], table["axes"]["y"], table["values"]

    def bracket(axis, v):
        if v <= axis[0]:
            return 0, 0.0
        if v >= axis[-1]:
            return len(axis) - 2, 1.0
        i = bisect_right(axis, v) - 1
        return i, (v - axis[i]) / (axis[i + 1] - axis[i])

    ix, fx = bracket(xs, x)
    iy, fy = bracket(ys, y)
    log = [[math.log10(grid[iy + dy][ix + dx]) for dx in (0, 1)] for dy in (0, 1)]
    low = log[0][0] * (1 - fx) + log[0][1] * fx
    high = log[1][0] * (1 - fx) + log[1][1] * fx
    return 10 ** (low * (1 - fy) + high * fy)


# --- Sampling the domain and the reference ensemble ----------------------------------------------

def merged(spec, sampling):
    out = dict(spec)
    for key, value in (sampling or {}).items():
        out[key] = value
    return out


def dark_samples(spec, sampling=None):
    """Yield (lat, helioecliptic lon, |ecliptic lat|, galactic lon folded, |galactic lat|) for every
    place and hour of the sampled days with the Sun at or below the spec's altitude."""
    spec = merged(spec, sampling)
    lats = range(spec["latMin"], spec["latMax"] + 1, spec["latStep"])
    lons = range(spec["lonMin"], spec["lonMax"] + 1, spec["lonStep"])
    day = date.fromisoformat(spec["start"])
    end = date.fromisoformat(spec["end"])
    sin_lat = {lat: math.sin(math.radians(lat)) for lat in lats}
    cos_lat = {lat: math.cos(math.radians(lat)) for lat in lats}
    limit = math.sin(math.radians(spec["sunAltitudeMaxDeg"]))
    while day <= end:
        midnight = datetime(day.year, day.month, day.day, tzinfo=timezone.utc).timestamp()
        for hour in range(24):
            days = days_since_j2000(midnight + hour * 3600)
            gmst = gmst_deg(days)
            sun_ra, sun_dec = sun_equatorial(days)
            sun_lam = sun_ecliptic_longitude(days)
            sin_dec, cos_dec = math.sin(math.radians(sun_dec)), math.cos(math.radians(sun_dec))
            for lat in lats:
                for lon in lons:
                    angle = math.radians((gmst + lon - sun_ra) % 360)
                    if sin_lat[lat] * sin_dec + cos_lat[lat] * cos_dec * math.cos(angle) > limit:
                        continue
                    ra = (gmst + lon) % 360
                    lam, beta = equatorial_to_ecliptic(ra, lat)
                    gal_l, gal_b = equatorial_to_galactic(ra, lat)
                    yield lat, fold_180(lam - sun_lam), abs(beta), fold_180(gal_l), abs(gal_b)
        day += timedelta(days=spec["dayStep"])


def table_value(name, table, sample):
    _, helio, abs_beta, gal_l, abs_b = sample
    return bilinear_log(table, helio, abs_beta) if name == "zodiacal" else bilinear_log(table, gal_l, abs_b)


def ensemble_mean(name, table, sampling=None):
    """Area-weighted mean brightness of a table over the reference ensemble (F = F_REF, one year)."""
    total = weight_sum = 0.0
    for sample in dark_samples(ENSEMBLE, sampling):
        weight = math.cos(math.radians(sample[0]))
        total += weight * table_value(name, table, sample)
        weight_sum += weight
    if weight_sum == 0:
        raise ValueError("The reference ensemble has no dark hours")
    return total / weight_sum


def natural_sqm_deviation(value, mean):
    return abs(2.5 * math.log10(max(NATURAL_MIN, 1 + (value - mean) / N22)))


# --- Citations (as in the RESEARCH per-term table) -----------------------------------------------

CITATIONS = {
    "airglowSolarCycle": (
        "Patat 2008, A&A 481, 575 (arXiv:0801.2270) Table 4 and section 4.1: V full-cycle excursion 0.30 mag over "
        "80 to 240 sfu (0.0017 mag/sfu), 30-day mean flux correlates best; Noll et al. 2012, A&A 543, A92 "
        "(arXiv:1205.2003) Table 5 and section 4.3.2: model V 22.0, 21.8, 21.6 mag at 90, 130, 180 sfu "
        "(0.0044 mag/sfu), reference flux 129 sfu. Central slope 0.0028 mag/sfu is a proposal between them "
        "(RESEARCH A3, unverified)."),
    "zodiacal": (
        "Leinert et al. 1998, A&A Suppl. 127, 1, doi:10.1051/aas:1998105 (form: brightness against ecliptic "
        "latitude and helioecliptic longitude); size: 27.5% of mean zenith V flux at 40N, larger near the "
        "Equator (Masana et al. 2021, MNRAS 501, 5443, Table 4 and section 8.2); about 50% of the moonless V sky "
        "at Paranal, 1 sigma variation about 0.1 mag (Noll et al. 2012, sections 3.3 and 5.2)."),
    "starlight": (
        "Leinert et al. 1998, A&A Suppl. 127, 1 (integrated starlight, Pioneer based); size: up to 1 mag at the "
        "zenith near the Galactic centre, about 0.4 mag elsewhere in the plane, negligible for |b| >= 40 deg "
        "(Alarcon et al. 2021, ApJ, arXiv:2105.01066, section 3.2.3); 21.7% + 2.9% of mean zenith flux at 40N "
        "(Masana et al. 2021, Table 4)."),
    "airglowSeasonal": (
        "Patat 2008, section 5 (semiannual oscillation, maxima Apr-May and Oct); Alarcon et al. 2021, section 5.3 "
        "(0.1 mag amplitude, brightening near the equinoxes); Benn and Ellison 1998 as quoted by Patat 2008 "
        "section 5 (dark-of-moon sky does not vary significantly, 0.1 mag or less, with season at La Palma)."),
    "airglowLatitude": (
        "Noll et al. 2012, section 5.2, citing Davis and Smith 1965 (continuum depends significantly on "
        "geographic latitude); Masana et al. 2021, section 6 (geomagnetic latitude for the [OI] 630 nm line); "
        "no formula read."),
    "airglowNightDecay": (
        "Alarcon et al. 2021, section 6 (no evidence for systematic darkening during the first hours of the "
        "night, compatible with insufficient zodiacal subtraction)."),
    "airglowShortTerm": (
        "Alarcon et al. 2021, section 3.3.1 (up to 20% in tens of minutes); Krisciunas et al. 2007, section 4 "
        "(10 to 50% on a night)."),
    "auroraBrightening": (
        "No cited relation between Kp or auroral power and zenith V brightness was found (RESEARCH, Aurora and "
        "the natural term, Q4); D-24 and D-34 keep aurora out of the verdict."),
    "aodDependenceDiffuse": (
        "Noll et al. 2012, section 3.3 (zodiacal light has an effective extinction factor f_ext of at most about "
        "0.75, so it is attenuated less than a star)."),
}


# --- Evidence ------------------------------------------------------------------------------------

def airglow_window(rows, low, high):
    return [row["f107"] for row in rows if low <= row["month"] <= high]


def airglow_block(values):
    deviations = [abs(value - F_REF) for value in values]
    by_gamma = {}
    for gamma in GAMMAS:
        by_gamma[str(gamma)] = {
            "medianMag": gamma * percentile(deviations, 0.5),
            "p90Mag": gamma * percentile(deviations, 0.9),
        }
    return {
        "byGamma": by_gamma,
        "count": len(values),
        "maxFluxSfu": max(values),
        "medianAbsDeltaFluxSfu": percentile(deviations, 0.5),
        "minFluxSfu": min(values),
        "p90AbsDeltaFluxSfu": percentile(deviations, 0.9),
    }


def airglow_evidence(flux):
    """R1(b) for the solar-cycle airglow term. SQM deviation is gamma * |F - F_REF| mag."""
    low, high = PREDICTED_WINDOW
    predicted = airglow_window(flux["predicted"], low, high)
    observed = [row["f107"] for row in flux["observed"] if OBSERVED_YEARS[0] <= int(row["month"][:4]) <= OBSERVED_YEARS[1]]
    if not predicted or not observed:
        raise ValueError("Flux data does not cover the predicted window or the observed years")
    block_predicted = airglow_block(predicted)
    block_predicted.update({"first": low, "last": high})
    observed_months = [row["month"] for row in flux["observed"] if OBSERVED_YEARS[0] <= int(row["month"][:4]) <= OBSERVED_YEARS[1]]
    block_observed = airglow_block(observed)
    block_observed.update({"first": observed_months[0], "last": observed_months[-1]})
    return {"observed": block_observed, "predicted": block_predicted, "referenceFluxSfu": F_REF}


def airglow_decision(evidence):
    predicted, observed = evidence["predicted"]["byGamma"], evidence["observed"]["byGamma"]
    central = predicted[str(CENTRAL_GAMMA)]["p90Mag"]
    adopt = central >= RESOLUTION_MAG
    reason = (
        f"R1(b): the 90th percentile of the absolute SQM deviation is {central:.3f} mag at the central slope "
        f"{CENTRAL_GAMMA} mag/sfu over the predicted months {evidence['predicted']['first']} to "
        f"{evidence['predicted']['last']} and {observed[str(CENTRAL_GAMMA)]['p90Mag']:.3f} mag over the observed "
        f"months {evidence['observed']['first']} to {evidence['observed']['last']}, against a resolution of "
        f"{RESOLUTION_MAG} mag. Sensitivity: at 0.0017 mag/sfu (Patat) it is {predicted['0.0017']['p90Mag']:.3f} "
        f"(predicted) and {observed['0.0017']['p90Mag']:.3f} (observed), which is "
        f"{'at or above' if predicted['0.0017']['p90Mag'] >= RESOLUTION_MAG else 'below'} the resolution; at "
        f"0.0044 mag/sfu (Noll) it is {predicted['0.0044']['p90Mag']:.3f} and {observed['0.0044']['p90Mag']:.3f}. "
        "R1(a): Patat 2008 and Noll 2012 give the form and size. R1(c): held to shared vectors in three languages "
        "by plan 14.1-01. The slope is the stated sensitivity of this term, not a fitted value.")
    if not adopt:
        reason = "Below the resolution. " + reason
    return {
        "citation": CITATIONS["airglowSolarCycle"],
        "decision": "adopt" if adopt else "drop",
        "evidence": evidence,
        "reason": reason,
    }


def table_term_decision(name, outcome, table=None, sampling=None):
    """Decide zodiacal or starlight. Returns (decision dict, ensemble mean or None)."""
    if name not in ("zodiacal", "starlight"):
        raise ValueError(f"Unknown table term {name}")
    if outcome != "obtained":
        return {
            "citation": CITATIONS[name],
            "decision": "drop",
            "evidence": None,
            "reason": f"{DROP_NO_TABLE}: the Leinert et al. 1998 table could not be obtained lawfully "
                      "(docs/data/natural/leinert-source.json), and a table is never digitised, typed from "
                      "memory or replaced by a stand-in, so the term is left out and the model ships airglow only.",
        }, None
    if table is None or table.get("unit", "S10(V)") != "S10(V)":
        raise ValueError(f"{name}: an obtained table must be present in S10(V)")
    mean = ensemble_mean(name, table, sampling)
    deviations = [natural_sqm_deviation(table_value(name, table, sample), mean)
                  for sample in dark_samples(DOMAIN, sampling)]
    if not deviations:
        raise ValueError("The domain has no dark hours")
    p90 = percentile(deviations, 0.9)
    adopt = p90 >= RESOLUTION_MAG
    evidence = {
        "ensembleMeanS10V": mean,
        "maxMag": max(deviations),
        "medianMag": percentile(deviations, 0.5),
        "n22": N22,
        "p90Mag": p90,
        "samples": len(deviations),
    }
    reason = (f"R1(b): the 90th percentile of the absolute SQM deviation is {p90:.3f} mag over the domain, "
              f"{'at or above' if adopt else 'below'} the resolution of {RESOLUTION_MAG} mag.")
    return {"citation": CITATIONS[name], "decision": "adopt" if adopt else "drop", "evidence": evidence,
            "reason": reason}, mean


STATIC_TERMS = {
    "airglowSeasonal": ("drop", "Sites disagree on the semiannual oscillation and its amplitude of about 0.1 mag "
                                "is below the 0.13 mag resolution. Documented as a limit of 0.1 mag."),
    "airglowLatitude": ("drop", "Not quantified in any source read, so no form and size exist (R1(a) is not met). "
                                "Documented."),
    "airglowNightDecay": ("drop", "No evidence for a systematic darkening in the first hours of the night "
                                  "(the Walker effect); the reported decay is compatible with insufficient "
                                  "zodiacal subtraction."),
    "airglowShortTerm": ("not-modelled", "Variability of up to 20% in tens of minutes and 10 to 50% over a night "
                                         "cannot be predicted from place and time. It is reported as irreducible "
                                         "scatter of about 0.13 to 0.14 mag, which sets the floor of any verdict "
                                         "agreement."),
    "auroraBrightening": ("drop", "No cited relation between Kp or auroral power and zenith V brightness was found "
                                  "and aurora is storm-driven, not smooth in place and time. No size is claimed. "
                                  "Aurora never changes the verdict (D-34); the limit is tagged in the text."),
    "aodDependenceDiffuse": ("omit", "A constant extinction factor cancels in the normalisation and no AOD "
                                     "dependence of the diffuse terms is added in this version. Stated as a limit."),
}


# --- Flux data -----------------------------------------------------------------------------------

def http_get(url):
    request = urllib.request.Request(url, headers={"User-Agent": "astr-natural-term-evidence/1.0"})
    with urllib.request.urlopen(request, timeout=30) as response:  # noqa: S310 - host checked in get_json
        return response.read()


def cached_get(cache_dir, inner=http_get):
    """Reuse a raw payload saved under cache_dir so a rerun makes no further request."""
    directory = Path(cache_dir)
    directory.mkdir(parents=True, exist_ok=True)

    def get(url):
        path = directory / Path(urlparse(url).path).name
        if path.is_file():
            return path.read_bytes()
        data = inner(url)
        path.write_bytes(data)
        return data

    return get


def get_json(url, get=http_get):
    parsed = urlparse(url)
    if parsed.scheme != "https" or parsed.hostname not in ALLOWED_HOSTS:
        raise ValueError(f"Refusing to call {url}: only {', '.join(ALLOWED_HOSTS)} is allowed")
    raw = get(url)
    try:
        return json.loads(raw), raw
    except (ValueError, TypeError) as error:
        raise ValueError(f"{url} did not return JSON") from error


def month_index(tag):
    year, month = int(tag[:4]), int(tag[5:7])
    return year * 12 + month - 1


def validate_months(payload, value_key, label):
    if not isinstance(payload, list) or len(payload) < MIN_MONTHS:
        raise ValueError(f"{label}: expected a list of at least {MIN_MONTHS} monthly rows")
    rows = []
    previous = None
    for row in payload:
        if not isinstance(row, dict):
            raise ValueError(f"{label}: a row is not an object")
        tag, value = row.get("time-tag"), row.get(value_key)
        if not isinstance(tag, str) or not re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", tag):
            raise ValueError(f"{label}: bad time-tag {tag!r}")
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) \
                or not FLUX_BAND[0] <= value <= FLUX_BAND[1]:
            raise ValueError(f"{label}: bad {value_key} {value!r} for {tag}")
        if previous is not None and month_index(tag) != previous + 1:
            raise ValueError(f"{label}: months are not consecutive at {tag}")
        previous = month_index(tag)
        rows.append({"f107": float(value), "month": tag})
    return rows


def fetch_flux(get=http_get, today=None):
    """Fetch and validate both payloads. Returns the flux-monthly structure; writes nothing."""
    fetched_on = today or datetime.now(timezone.utc).date().isoformat()
    out = {}
    receipts = []
    for kind, key, label in (("observed", "f10.7", "observed flux"), ("predicted", "predicted_f10.7", "predicted flux")):
        payload, raw = get_json(FLUX_URLS[kind], get)
        out[kind] = validate_months(payload, key, label)
        receipts.append({"bytes": len(raw), "fetchedOn": fetched_on, "sha256": hashlib.sha256(raw).hexdigest(),
                         "url": FLUX_URLS[kind]})
    out["receipts"] = receipts
    return out


def refresh_flux(path, get=http_get, today=None):
    flux = fetch_flux(get, today)
    path = Path(path)
    temp = path.with_suffix(".tmp")
    temp.write_text(render(flux), encoding="utf-8")
    temp.replace(path)
    return flux


# --- Output --------------------------------------------------------------------------------------

def clean(value):
    if isinstance(value, dict):
        return {key: clean(item) for key, item in value.items()}
    if isinstance(value, (list, tuple)):
        return [clean(item) for item in value]
    if isinstance(value, float):
        if not math.isfinite(value):
            raise ValueError("Non-finite number in output")
        return float(f"{value:.12g}")
    return value


def render(obj):
    return json.dumps(clean(obj), indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def sha256_file(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest() if Path(path).is_file() else None


def build_outputs(data_dir=DATA, sampling=None):
    """Return (evidence, decisions) computed from the data files. Deterministic, no network."""
    data_dir = Path(data_dir)
    source = json.loads((data_dir / "leinert-source.json").read_text(encoding="utf-8"))
    flux = json.loads((data_dir / "flux-monthly.json").read_text(encoding="utf-8"))
    outcome = source["outcome"]
    obtained = [name for name in ("zodiacal", "starlight") if outcome[name] == "obtained"]
    tables = json.loads((data_dir / "leinert-tables.json").read_text(encoding="utf-8")) if obtained else {}
    airglow = airglow_evidence(flux)

    terms = {"airglowSolarCycle": airglow_decision(airglow)}
    means = {}
    for name in ("zodiacal", "starlight"):
        if outcome[name] == "obtained" and name not in tables:
            raise ValueError(f"{name} is marked obtained but leinert-tables.json has no such table")
        terms[name], means[name] = table_term_decision(name, outcome[name], tables.get(name), sampling)
    for name, (decision, reason) in STATIC_TERMS.items():
        terms[name] = {"citation": CITATIONS[name], "decision": decision, "evidence": None, "reason": reason}
    terms["auroraBrightening"]["limitText"] = AURORA_LIMIT_TEXT

    def mean_reason(name):
        return None if means[name] is not None else DROP_NO_TABLE

    evidence = {
        "airglow": airglow,
        "domain": DOMAIN,
        "ensemble": {
            "definition": ENSEMBLE,
            "iMean": means["starlight"],
            "iMeanReason": mean_reason("starlight"),
            "zMean": means["zodiacal"],
            "zMeanReason": mean_reason("zodiacal"),
        },
        "inputs": {
            "fluxMonthlySha256": sha256_file(data_dir / "flux-monthly.json"),
            "leinertSourceSha256": sha256_file(data_dir / "leinert-source.json"),
            "leinertTablesSha256": sha256_file(data_dir / "leinert-tables.json"),
        },
        "n22": N22,
        "resolutionMag": RESOLUTION_MAG,
        "s10ZeroPointMagArcsec2": S10_ZERO_POINT,
        "starlight": terms["starlight"]["evidence"],
        "zodiacal": terms["zodiacal"]["evidence"],
    }
    decisions = {
        "enable": {
            "airglow": terms["airglowSolarCycle"]["decision"] == "adopt",
            "starlight": terms["starlight"]["decision"] == "adopt",
            "zodiacal": terms["zodiacal"]["decision"] == "adopt",
        },
        "leinertOutcome": outcome,
        "resolutionMag": RESOLUTION_MAG,
        "rule": R1_TEXT,
        "terms": terms,
    }
    return evidence, decisions


OUTPUTS = ("natural-term-evidence.json", "natural-term-decisions.json")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="fail if the committed files differ from a fresh run")
    parser.add_argument("--fetch", action="store_true", help="refresh flux-monthly.json from services.swpc.noaa.gov first")
    parser.add_argument("--cache-dir", help="save and reuse raw NOAA payloads here so a rerun makes no request")
    args = parser.parse_args(argv)
    if args.check and args.fetch:
        parser.error("--check never touches the network")
    if args.fetch:
        get = cached_get(args.cache_dir) if args.cache_dir else http_get
        refresh_flux(DATA / "flux-monthly.json", get)
    texts = [render(part) for part in build_outputs()]
    if args.check:
        differing = [name for name, text in zip(OUTPUTS, texts)
                     if not (DATA / name).is_file() or (DATA / name).read_text(encoding="utf-8") != text]
        if differing:
            print("FAILED: committed files differ from a fresh run: " + ", ".join(differing), file=sys.stderr)
            return 1
        print("OK: committed files match a fresh run")
        return 0
    for name, text in zip(OUTPUTS, texts):
        (DATA / name).write_text(text, encoding="utf-8")
    print("wrote " + ", ".join(OUTPUTS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
