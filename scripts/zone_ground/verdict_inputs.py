#!/usr/bin/env python3
"""Acquire, once and under a cap, the historical inputs of the end-to-end verdict check (plan 14.1-16, D-28, D-29).

The design is docs/data/verdict/preregistration.json, committed alone before any input existed. This script reads
the sets, seed, strata, caps and exclusion codes from it and refuses to run unless it is committed and unmodified
and the model files still hash to the values it recorded. It then joins, for every report of Set A (the frozen
Globe at Night rows) and Set B (a seeded stratified sample of the raw 2023 to 2025 reports): the hourly archived
cloud (Open-Meteo Historical Forecast API, and the ERA5 archive as a sensitivity column), the CAMS aerosol (Set A
reuses Phase 14's cached values, Set B is requested), the trailing 30-day solar flux (Penticton table), the Moon's
illumination and altitude, and the live release's zone ratio r read from the local zones.bin.

The weather is an archived forecast, not actual weather; the aerosol is an archive of forecasts, not a reanalysis.
A report with any missing input is excluded and counted by the preregistered reason code. No default is ever filled.

Network rules (production-calls rule, T-14.1-22): read-only GETs to Open-Meteo's public archive hosts and the
Penticton flux table only, never an Astr host or the Worker; at most 1,500 location units per API and 4,500 in
total; at least 0.2 s between requests (and 0.15 s per location unit, to stay under the free tier's 600 per
minute); each failed request retried at most once; responses cached by sha256 of the URL so a rerun asks for
nothing again; --run refuses to run a second time.

New acquisitions stage the three evidence files beside the destination and publish the complete
generation in one rename. The existing top-level filenames are relative links for new runs.

Usage:
    python3 scripts/zone_ground/verdict_inputs.py --plan    # selection and unit counts, no network
    python3 scripts/zone_ground/verdict_inputs.py --run     # the one capped acquisition (network)
    python3 scripts/zone_ground/verdict_inputs.py --check   # validate the committed outputs, no network
"""

import argparse
import csv
import hashlib
import io
import json
import math
import os
import re
import struct
import subprocess
import sys
import tempfile
import time
from collections import Counter, namedtuple
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from urllib.parse import urlencode, urlparse

sys.path.insert(0, str(Path(__file__).resolve().parent))

from acquire import LICENCE_REGISTER, ROOT, SOURCE, file_hash  # noqa: E402
import natural_inputs  # noqa: E402
from natural_inputs import batch_groups, load_aod, parse_flux  # noqa: E402,F401
import sun_moon  # noqa: E402

sys.path.insert(0, str(ROOT / "scripts"))
import astr_sky  # noqa: E402
import verdict_prereg  # noqa: E402
from verdict_prereg import PreregError  # noqa: E402

import h3  # noqa: E402

HISTORICAL_FORECAST_URL = "https://historical-forecast-api.open-meteo.com/v1/forecast"
ARCHIVE_URL = "https://archive-api.open-meteo.com/v1/archive"
AIR_QUALITY_URL = natural_inputs.AOD_URL
FLUX_URL = natural_inputs.FLUX_URL

# The caps, the spacing and the flux rule are read from, and asserted equal to, the preregistration.
MAX_REQUESTS_PER_API = 1500
MAX_REQUESTS_TOTAL = 4500
SPACING_SECONDS = 0.2
PER_UNIT_SECONDS = 0.15       # 400 location units a minute at most, under the free tier's 600 per minute
FLUX_WINDOW_DAYS = 30
FLUX_MIN_DAYS = 24
BREAKER_FAILURES = 5          # this many failures before any success aborts that API
GRID_TOLERANCE_DEGREES = 0.5  # a returned grid point must lie within this of the requested place
H3_RESOLUTION = 8
SUN_GATE = astr_sky.SUN_ALTITUDE_DARK

API_IDS = ("historical-forecast", "cams-global", "era5")  # acquisition order: the sensitivity run goes last
WEATHER_APIS = {
    "historical-forecast": (HISTORICAL_FORECAST_URL, {}),
    "era5": (ARCHIVE_URL, {"models": "era5"}),
}
ALLOWED_HOSTS = frozenset({
    "historical-forecast-api.open-meteo.com",
    "archive-api.open-meteo.com",
    "air-quality-api.open-meteo.com",
    "www.spaceweather.gc.ca",
})
EXCLUSION_ORDER = ("chart-missing", "aod-missing", "weather-hour-missing", "flux-missing", "elevation-missing",
                   "no-zone", "outside-coverage", "sun-above-minus-18", "duplicate", "hour-not-covered",
                   "request-failed")
CLOUD_CLASSES = ("clear", "1/4 of sky", "1/2 of sky", "over 1/2 of sky")
WINDOW_START = date(2023, 1, 1)
WINDOW_END = date(2025, 12, 31)
IMPLICIT_SOURCE = "implicit-zone-1-r0"   # an absent cell inside coverage: zone 1 and the preregistered r of 0
STORED_SOURCE = "release-stored"
ACQUISITION_DIR = "acquisition"
OUTPUT_NAMES = ("verdict-inputs.csv", "exclusions-acquisition.json", "acquisition-receipts.json")

COLUMNS = ("set", "readingId", "utc", "lat", "lon", "h3", "limitingMag", "cloudClass", "sqm", "sunAlt", "moonAlt",
           "moonIllumination", "zoneR", "rSource", "aod550", "aodSource", "f30", "cloudForecast", "cloudEra5",
           "elevation", "excludedReason", "zone", "stratum", "elevationModel")
NOTES = (
    "archived forecast, not actual weather: the cloud is the Open-Meteo Historical Forecast API's archived model "
    "output for the hour containing the report instant",
    "cloudEra5 is the ERA5 reanalysis of the same hour, a sensitivity column; a blank excludes the report from the "
    "ERA5 run only",
    "aerosol is CAMS global through Open-Meteo's archive of forecasts, not a reanalysis",
    "all historical inputs are unverified, archived model output",
    "validation run is research use of Open-Meteo's non-commercial free tier; nothing from it ships in the app; "
    "the app's own store use of the free tier is a pre-existing licensing question for the owner (RESEARCH OQ10)",
)

LICENCE_REGISTER.update({
    "open-meteo-historical-forecast": {
        "name": "CC BY 4.0 with Open-Meteo attribution (non-commercial free tier)",
        "url": "https://creativecommons.org/licenses/by/4.0/",
        "source": "https://open-meteo.com/en/docs/historical-forecast-api",
        "quote": "Non-commercial or commercial licence; CC BY 4.0 data (as recorded in 14.1-RESEARCH.md; the page "
                 "text was not re-fetched by this script)",
    },
    "open-meteo-era5": {
        "name": "CC BY 4.0 with Copernicus attribution (non-commercial free tier)",
        "url": "https://creativecommons.org/licenses/by/4.0/",
        "source": "https://open-meteo.com/en/docs/historical-weather-api",
        "quote": "Generated using Copernicus Climate Change Service information",
    },
})
# The Penticton table and CAMS global entries are registered by natural_inputs (Phase 14) and reused as they are.

Resolution = namedtuple("Resolution", "zone r rSource reason")
Paths = namedtuple("Paths", "raw_dir ground_csv ground_inputs zones_bin cache_dir out_dir")


class CapExceeded(Exception):
    """A request would have gone past a preregistered cap; nothing was sent."""


class HostNotAllowed(ValueError):
    """A URL names a host outside the preregistered public archives and the Penticton table."""


class RunError(Exception):
    """The run cannot start or cannot be trusted."""


RETRYABLE = (OSError, ValueError, KeyError, TypeError, IndexError, subprocess.CalledProcessError)


def default_paths(root=ROOT):
    root = Path(root)
    return Paths(raw_dir=root / "data/zones/ground/raw", ground_csv=root / "docs/data/zones/ground-readings.csv",
                 ground_inputs=root / "docs/data/zones/ground-inputs.csv",
                 zones_bin=root / "data/zones/releases/zr-20261210-legacy-1/zones.bin",
                 cache_dir=root / "data/zones/ground/verdict", out_dir=root / "docs/data/verdict")


# --------------------------------------------------------------------------------------- network and caps


def check_host(url):
    """Raise HostNotAllowed unless url is https on exactly one of the preregistered public hosts."""
    parsed = urlparse(url)
    try:
        port = parsed.port
    except ValueError as error:
        raise HostNotAllowed(f"unreadable port in {url!r}") from error
    if (parsed.scheme != "https" or parsed.hostname not in ALLOWED_HOSTS or parsed.username or parsed.password
            or port not in (None, 443)):
        raise HostNotAllowed(f"host not allowed (only the preregistered public hosts): {parsed.hostname!r}")


def fetch(url):
    """Fetch only the checked URL. Reject redirects before a different URL can be requested."""
    check_host(url)
    # The first curl option disables the caller's curl configuration. A
    # redirect is a failed request, so retries stay within the same charged URL.
    response = subprocess.check_output([
        "curl", "--disable", "--fail", "--silent", "--show-error", "--proto", "=https",
        "--max-time", "35", "--write-out", "\n%{http_code}", "--url", url,
    ])
    body, _, status = response.rpartition(b"\n")
    if status != b"200":
        raise OSError("historical source did not return HTTP 200")
    return body


class RequestCounter:
    """Location units charged per API against the preregistered caps; raises before a cap would be passed."""

    def __init__(self, per_api=MAX_REQUESTS_PER_API, total=MAX_REQUESTS_TOTAL):
        self.per_api = per_api
        self.total_cap = total
        self.units = Counter()
        self.http = Counter()

    @property
    def total(self):
        return sum(self.units.values())

    def charge(self, api, units):
        if self.units[api] + units > self.per_api:
            raise CapExceeded(f"{api}: {self.units[api]} + {units} location units would pass the cap {self.per_api}")
        if self.total + units > self.total_cap:
            raise CapExceeded(f"total: {self.total} + {units} location units would pass the cap {self.total_cap}")
        self.units[api] += units
        self.http[api] += 1


class Pacer:
    """Sleeps after each real request: at least SPACING_SECONDS, and PER_UNIT_SECONDS per location unit."""

    def __init__(self, sleep=time.sleep):
        self.sleep = sleep

    def after_request(self, units=1):
        self.sleep(max(SPACING_SECONDS, PER_UNIT_SECONDS * units))


class Acquirer:
    """Wraps the one fetch function with the counter and the pacing; cache hits never reach it."""

    def __init__(self, get, counter, pacer):
        self.get = get
        self.counter = counter
        self.pacer = pacer

    def getter(self, api, units):
        def counted(url):
            self.counter.charge(api, units)
            try:
                return self.get(url)
            finally:
                self.pacer.after_request(units)
        return counted


def with_retry(call, attempts=2):
    """Run call, retrying a failure at most once (two attempts). CapExceeded is never retried."""
    last = None
    for _ in range(attempts):
        try:
            return call()
        except CapExceeded:
            raise
        except RETRYABLE as error:
            last = error
    raise last


def check_against_prereg(document):
    """Raise ValueError unless every constant in this script equals the committed preregistration."""
    acquisition = document["acquisition"]
    set_b = document["sets"]["B"]
    expected = {
        "perApiLocationUnits": (acquisition["caps"]["perApiLocationUnits"], MAX_REQUESTS_PER_API),
        "totalLocationUnits": (acquisition["caps"]["totalLocationUnits"], MAX_REQUESTS_TOTAL),
        "spacingSeconds": (acquisition["spacingSeconds"], SPACING_SECONDS),
        "minDaysPresent": (acquisition["solarFlux"]["minDaysPresent"], FLUX_MIN_DAYS),
        "h3Resolution": (document["inputs"]["liveRelease"]["h3Resolution"], H3_RESOLUTION),
        "exclusions": ([entry["code"] for entry in document["exclusions"]], list(EXCLUSION_ORDER)),
        "cloudClasses": (set_b["strata"]["dimensions"]["cloudClass"], list(CLOUD_CLASSES)),
        "hosts": ({entry["host"] for entry in acquisition["apis"] if "host" in entry}
                  | {urlparse(entry["url"]).hostname for entry in acquisition["apis"] if "url" in entry},
                  set(ALLOWED_HOSTS)),
    }
    for name, (committed, here) in expected.items():
        if committed != here:
            raise ValueError(f"{name}: the preregistration says {committed!r}, this script has {here!r}")


# --------------------------------------------------------------------------------------- weather and flux


def weather_url(api, day, locations):
    """One-day hourly cloud_cover request for locations given as (latitude, longitude) in hundredths of a degree."""
    if api not in WEATHER_APIS:
        raise ValueError(f"unknown weather API {api!r}")
    base, extra = WEATHER_APIS[api]
    return base + "?" + urlencode({
        "latitude": ",".join(f"{lat / 100:.2f}" for lat, _ in locations),
        "longitude": ",".join(f"{lon / 100:.2f}" for _, lon in locations),
        "start_date": day, "end_date": day, "hourly": "cloud_cover", "timezone": "GMT", **extra,
    })


def _is_percent(value):
    return type(value) in (int, float) and math.isfinite(value) and 0 <= value <= 100


def hourly_cloud(block, day):
    """The hour -> cloud_cover percent (or None for a null hour) of one location; ValueError if malformed."""
    if not isinstance(block, dict) or block.get("utc_offset_seconds") != 0:
        raise ValueError("weather response is not in UTC")
    hourly = block["hourly"]
    stamps = hourly["time"]
    if not stamps or any(not isinstance(stamp, str) or not stamp.startswith(day + "T") for stamp in stamps):
        raise ValueError("weather response did not cover the requested day")
    hours = {}
    for stamp, value in zip(stamps, hourly["cloud_cover"], strict=True):
        if value is None:
            hours[stamp] = None
        elif _is_percent(value):
            hours[stamp] = float(value)
        else:
            raise ValueError(f"cloud_cover outside 0 to 100 or not finite: {value!r}")
    return hours


def load_weather(api, day, locations, directory, get):
    """Fetch (or read from the hash-named cache) one day for several locations; nothing is written if malformed.

    Mirrors natural_inputs.load_aod. Returns ({(day, lat, lon): {'hours', 'elevation'}}, receipt)."""
    url = weather_url(api, day, locations)
    name = hashlib.sha256(url.encode()).hexdigest() + ".json"
    path = Path(directory) / name
    cached = path.is_file()
    data = path.read_bytes() if cached else get(url)
    payload = json.loads(data)
    if not isinstance(payload, list):
        payload = [payload]
    if len(payload) != len(locations):
        raise ValueError("Unexpected weather location count")
    values = {}
    for location, block in zip(locations, payload, strict=True):
        lat, lon = location[0] / 100, location[1] / 100
        longitude_delta = (block["longitude"] - lon + 180) % 360 - 180
        if abs(block["latitude"] - lat) > GRID_TOLERANCE_DEGREES or abs(longitude_delta) > GRID_TOLERANCE_DEGREES:
            raise ValueError("weather locations do not match the requested sequence")
        elevation = block.get("elevation")
        values[(day, *location)] = {
            "hours": hourly_cloud(block, day),
            "elevation": float(elevation) if type(elevation) in (int, float) and math.isfinite(elevation) else None,
        }
    if not cached:
        temp = path.with_suffix(".tmp")
        temp.write_bytes(data)
        temp.replace(path)
    return values, {"request": url, "file": name, "sha256": file_hash(path), "cached": cached,
                    "locations": len(locations)}


def load_flux(directory, get):
    """The Penticton daily flux table, cached by sha256 of its URL. Returns (daily, receipt)."""
    name = hashlib.sha256(FLUX_URL.encode()).hexdigest() + ".txt"
    path = Path(directory) / name
    cached = path.is_file()
    data = path.read_bytes() if cached else get(FLUX_URL)
    daily = parse_flux(data.decode("utf-8-sig"))
    if not cached:
        temp = path.with_suffix(".tmp")
        temp.write_bytes(data)
        temp.replace(path)
    return daily, {"request": FLUX_URL, "file": name, "sha256": file_hash(path), "cached": cached,
                   "bytes": len(data), "firstDay": min(daily), "lastDay": max(daily), "days": len(daily)}


def trailing_flux(daily, day, window=FLUX_WINDOW_DAYS, minimum=FLUX_MIN_DAYS, lag_days=0):
    """Mean of the daily values of the `window` UTC days ending `lag_days` before `day`; None under `minimum`."""
    end = date.fromisoformat(day) - timedelta(days=lag_days)
    present = [daily[stamp] for stamp in ((end - timedelta(days=k)).isoformat() for k in range(window))
               if stamp in daily]
    if len(present) < minimum:
        return None
    return sum(present) / len(present)


def moon_illumination(utc):
    """Illuminated fraction (1 - cos psi) / 2 from the Schlyter ecliptic elements of sun_moon (elongation psi)."""
    if utc.tzinfo is None:
        raise ValueError("Moon illumination needs a timezone-aware time")
    days = utc.timestamp() / 86400 + 2440587.5 - 2451543.5
    sun_longitude, (moon_longitude, moon_latitude, _) = sun_moon._positions(days)
    cos_psi = math.cos(math.radians(moon_latitude)) * math.cos(math.radians(moon_longitude - sun_longitude))
    return (1 - max(-1.0, min(1.0, cos_psi))) / 2


# --------------------------------------------------------------------------------------------- release

_HEADER = struct.Struct("<4sB3xQ")
_RECORD = struct.Struct("<QBff3x")
_MAGIC = b"ASTR"


class ReleaseFile:
    """Read-only binary search of an ASTR v2 zones.bin: 16-byte header, then sorted 20-byte records."""

    def __init__(self, path):
        self.path = Path(path)
        self.fd = os.open(self.path, os.O_RDONLY)
        try:
            size = os.fstat(self.fd).st_size
            head = os.pread(self.fd, _HEADER.size, 0)
            if len(head) != _HEADER.size:
                raise ValueError("Truncated ASTR header")
            magic, version, count = _HEADER.unpack(head)
            if magic != _MAGIC:
                raise ValueError("Invalid ASTR header")
            if version != 2:
                raise ValueError(f"The verdict check needs an ASTR v2 release (r), found version {version}")
            if size != _HEADER.size + count * _RECORD.size:
                raise ValueError("ASTR record count does not match byte length")
        except Exception:
            os.close(self.fd)
            raise
        self.count = count

    def close(self):
        if self.fd is not None:
            os.close(self.fd)
            self.fd = None

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        self.close()

    def find(self, key):
        """(zone, r) of the record with this h3 key, or None."""
        if not 0 <= key < 2**64:
            return None
        low, high = 0, self.count - 1
        while low <= high:
            middle = (low + high) // 2
            record = os.pread(self.fd, _RECORD.size, _HEADER.size + middle * _RECORD.size)
            found, zone, _, r = _RECORD.unpack(record)
            if found == key:
                return int(zone), float(r)
            if found < key:
                low = middle + 1
            else:
                high = middle - 1
        return None


def release_r(zones_bin, h3_hex):
    """(zone, r) stored for an H3 cell in zones_bin, or None when the key is absent."""
    with ReleaseFile(zones_bin) as release:
        return release.find(int(h3_hex, 16))


class Release:
    """The live release as the app sees it: stored cell, implicit zone 1 inside coverage, or outside coverage."""

    def __init__(self, zones_bin, coverage):
        self.file = ReleaseFile(zones_bin)
        self.lat_min, self.lat_max = coverage["latMin"], coverage["latMax"]

    def close(self):
        self.file.close()

    def resolve(self, cell):
        try:
            if not h3.is_valid_cell(cell):
                return Resolution(None, None, None, "no-zone")
            lat = h3.cell_to_latlng(cell)[0]
            key = int(cell, 16)
        except (ValueError, TypeError):
            return Resolution(None, None, None, "no-zone")
        if not self.lat_min <= lat <= self.lat_max:
            return Resolution(None, None, None, "outside-coverage")
        found = self.file.find(key)
        if found is None:
            return Resolution(1, 0.0, IMPLICIT_SOURCE, None)
        return Resolution(found[0], found[1], STORED_SOURCE, None)


# -------------------------------------------------------------------------------------------- selection


def _number(text):
    try:
        value = float(text)
    except (TypeError, ValueError):
        return math.nan
    return value


def _chart(text):
    text = (text or "").strip()
    return int(text) if re.fullmatch(r"[1-7]", text) else None


def _utc(day, clock):
    try:
        return datetime.fromisoformat(f"{(day or '').strip()}T{(clock or '').strip()}").replace(tzinfo=timezone.utc)
    except (ValueError, TypeError):
        return None


def parse_report(year, row):
    """One raw Globe at Night row as a report dict; unparsable fields are None or NaN, never defaulted."""
    ident = (row.get("ID") or "").strip()
    elevation = _number(row.get("Elevation(m)"))
    sqm = _number(row.get("SQMReading"))
    return {
        "readingId": f"{SOURCE}:{year}:{ident}", "year": year,
        "lat": _number(row.get("Latitude")), "lon": _number(row.get("Longitude")),
        "utc": _utc(row.get("UTDate"), row.get("UTTime")), "chart": _chart(row.get("LimitingMag")),
        "cloud": (row.get("CloudCover") or "").strip().casefold(),
        "elevation": elevation if math.isfinite(elevation) else None,
        "sqm": sqm if math.isfinite(sqm) else None,
    }


def read_raw_reports(raw_dir):
    """Every row of the raw GaN files as report dicts, in file order."""
    reports = []
    for path in sorted(Path(raw_dir).glob("GaN*.csv")):
        match = re.fullmatch(r"GaN(\d{4})\.csv", path.name)
        if not match:
            continue
        with path.open(newline="", encoding="utf-8-sig") as stream:
            for row in csv.DictReader(stream):
                reports.append(parse_report(int(match.group(1)), row))
    return reports


def set_b_filter(report, altitudes):
    """The first Set B filter a report fails ('chart', 'coordinates', 'time', 'cloud', 'sun') or None."""
    if report["chart"] is None:
        return "chart", None
    lat, lon = report["lat"], report["lon"]
    if not (math.isfinite(lat) and math.isfinite(lon) and -90 <= lat <= 90 and -180 <= lon <= 180) \
            or (lat, lon) == (0, 0):
        return "coordinates", None
    utc = report["utc"]
    if utc is None or not WINDOW_START <= utc.date() <= WINDOW_END:
        return "time", None
    if report["cloud"] not in CLOUD_CLASSES:
        return "cloud", None
    sun, moon = altitudes(utc, lat, lon)
    if sun > SUN_GATE:
        return "sun", None
    return None, (sun, moon)


def first_code(codes):
    """The first preregistered exclusion code among `codes`, in the preregistered order; None when empty."""
    codes = set(codes)
    unknown = codes - set(EXCLUSION_ORDER)
    if unknown:
        raise ValueError(f"unknown exclusion code(s): {sorted(unknown)}")
    return next((code for code in EXCLUSION_ORDER if code in codes), None)


def zone_band(zone):
    return "1-3" if zone <= 3 else "4-6" if zone <= 6 else "7-9"


def select_set_b(reports, release, *, seed, target, altitudes=sun_moon.altitudes):
    """The preregistered Set B: filter, dedupe, resolve the release cell, stratify, order by sha256(id + seed).

    Returns an object with strata {(cloud, moon, hemisphere, band): [report, ...]} (each at most `target` long, in
    selection order), population counts, `excluded` [(report, code)] for what was dropped before stratification
    and `sizes` (stratum population before truncation). Independent of the input order."""
    filtered = Counter()
    pre = Counter()
    excluded = []
    seen_ids, seen_signatures = set(), set()
    stratified = {}
    passed = 0
    for original in sorted(reports, key=lambda item: item["readingId"]):
        reason, sun_moon_alt = set_b_filter(original, altitudes)
        if reason:
            filtered[reason] += 1
            continue
        passed += 1
        report = dict(original)
        report["sunAlt"], report["moonAlt"] = sun_moon_alt
        signature = (report["lat"], report["lon"], report["utc"].isoformat(), report["chart"], report["cloud"])
        conditions = set()
        if report["readingId"] in seen_ids or signature in seen_signatures:
            conditions.add("duplicate")
        seen_ids.add(report["readingId"])
        seen_signatures.add(signature)
        cell = h3.latlng_to_cell(report["lat"], report["lon"], H3_RESOLUTION)
        resolution = release.resolve(cell)
        if resolution.reason:
            conditions.add(resolution.reason)
        code = first_code(conditions)
        if code:
            pre[code] += 1
            excluded.append((report, code))
            continue
        moon = "up" if report["moonAlt"] > 0 else "down"
        hemisphere = "north" if report["lat"] >= 0 else "south"
        key = (report["cloud"], moon, hemisphere, zone_band(resolution.zone))
        report.update(h3=cell, day=report["utc"].date().isoformat(), zone=resolution.zone, r=resolution.r,
                      rSource=resolution.rSource, stratum=key,
                      order=hashlib.sha256(f"{report['readingId']}{seed}".encode()).hexdigest())
        stratified.setdefault(key, []).append(report)
    strata, sizes = {}, {}
    for key, members in stratified.items():
        members.sort(key=lambda item: item["order"])
        sizes[key] = len(members)
        strata[key] = members[:target]
    population = {"input": len(reports), "filtered": dict(filtered), "passedFilters": passed,
                  "preSelection": {code: pre.get(code, 0) for code in ("duplicate", "outside-coverage", "no-zone")},
                  "stratified": sum(sizes.values())}
    return SimpleNamespace(strata=strata, sizes=sizes, population=population, excluded=excluded)


def take(strata, n):
    """The first n reports of every stratum, strata in key order."""
    return [report for key in sorted(strata) for report in strata[key][:n]]


def location_units(reports):
    return {(report["h3"], report["day"]) for report in reports}


def choose_target(strata, target, cap):
    """Shrink the per-stratum target evenly by floor when the location units pass the cap (preregistered rule).

    N = floor(target * min(1, cap / units at target)); if that N still passes the cap, N is lowered until it does
    not (the cap is never exceeded). Returns (N, info)."""
    units_at_target = len(location_units(take(strata, target)))
    info = {"cap": cap, "target": target, "unitsAtTarget": units_at_target, "capBound": units_at_target > cap}
    n = target
    if info["capBound"]:
        n = math.floor(target * cap / units_at_target)
        info["formulaTarget"] = n
        while n > 0 and len(location_units(take(strata, n))) > cap:
            n -= 1
    info["targetUsed"] = n
    info["unitsAtTargetUsed"] = len(location_units(take(strata, n)))
    return n, info


# ------------------------------------------------------------------------------------------ acquisition


def acquire_api(api, groups, loader, directory, acquirer, failures, log):
    """Load every (day, a, b) group of one API in batches. Returns (values, cap_hit, aborted).

    Every batch is attempted once; the batches that failed are retried once, after the whole first pass, so a
    cap that binds never starves untouched batches and a throttled host has time to recover. If the first
    BREAKER_FAILURES attempts all fail with no success yet, the API is aborted (a systematic fault such as a wrong
    parameter must not burn the cap). Batches that stay unloaded are recorded in `failures`."""
    values = {}
    cap_hit = aborted = False
    attempts, last_error = {}, {}
    remaining = list(batch_groups(groups, len(groups)))
    for attempt in (1, 2):
        failed = []
        for position, (day, locations) in enumerate(remaining):
            name = (day, tuple(locations))
            try:
                attempts[name] = attempts.get(name, 0) + 1
                found, receipt = loader(day, locations, directory, acquirer.getter(api, len(locations)))
            except CapExceeded as error:
                attempts[name] -= 1
                cap_hit = True
                last_error[name] = ("CapExceeded", str(error))
                failed.extend(remaining[position:])
                break
            except RETRYABLE as error:
                last_error[name] = (type(error).__name__, str(error)[:200])
                failed.append((day, locations))
                if attempt == 1 and not values and len(failed) >= BREAKER_FAILURES:
                    aborted = True
                    failed.extend(remaining[position + 1:])
                    break
                continue
            values.update(found)
            log.append({"api": api, **receipt})
        remaining = failed
        if cap_hit or aborted or not remaining:
            break
    for day, locations in remaining:
        name = (day, tuple(locations))
        error, message = last_error.get(name, ("NotAttempted", "the API was stopped before this batch"))
        failures.append({"api": api, "day": day, "locations": len(locations), "attempts": attempts.get(name, 0),
                         "error": error, "message": message})
    return values, cap_hit, aborted


def _stop_if_aborted(api, aborted, failures):
    if aborted:
        raise RunError(f"{api}: the first {BREAKER_FAILURES} requests all failed; stopped to protect the free "
                       f"tier. Nothing was written. First failures: {failures[:BREAKER_FAILURES]}")


def _aod_loader(day, locations, directory, get):
    return load_aod(day, locations, directory, get=get)


def _weather_loader(api):
    return lambda day, locations, directory, get: load_weather(api, day, locations, directory, get)


def _stamp(utc):
    return utc.strftime("%Y-%m-%dT%H:00")


def _iso_z(utc):
    return utc.isoformat().replace("+00:00", "Z")


def _fmt(value, digits=6):
    return f"{value:.{digits}f}"


def build_set_a(doc, paths, release, daily, raw_by_id):
    """Kept rows and exclusions of the frozen Set A. A blank aod550 or a missing raw elevation excludes the row."""
    with paths.ground_inputs.open(newline="", encoding="utf-8") as stream:
        inputs = {row["readingId"]: row for row in csv.DictReader(stream)}
    with paths.ground_csv.open(newline="", encoding="utf-8") as stream:
        readings = sorted(csv.DictReader(stream), key=lambda row: row["readingId"])
    kept, excluded = [], {}
    seen_ids, seen_signatures = set(), set()
    for row in readings:
        reading_id = row["readingId"]
        utc = datetime.fromisoformat(row["utc"].replace("Z", "+00:00"))
        raw = raw_by_id.get(reading_id)
        extra = inputs.get(reading_id, {})
        aod = _number(extra.get("aod550")) if extra.get("aodSource") == "cams_global" else math.nan
        chart = _chart(row.get("limitingMag"))
        f30 = trailing_flux(daily, utc.date().isoformat())
        resolution = release.resolve(row["h3"])
        sun = _number(row.get("sunAlt"))
        conditions = set()
        if chart is None:
            conditions.add("chart-missing")
        if not (math.isfinite(aod) and aod >= 0):
            conditions.add("aod-missing")
        if f30 is None:
            conditions.add("flux-missing")
        if raw is None or raw["elevation"] is None:
            conditions.add("elevation-missing")
        if resolution.reason:
            conditions.add(resolution.reason)
        if not math.isfinite(sun) or sun > SUN_GATE:
            conditions.add("sun-above-minus-18")
        signature = (row["lat"], row["lon"], row["utc"], row.get("limitingMag"), row.get("cloudField"))
        if reading_id in seen_ids or signature in seen_signatures:
            conditions.add("duplicate")
        seen_ids.add(reading_id)
        seen_signatures.add(signature)
        code = first_code(conditions)
        if code:
            excluded.setdefault(code, []).append(reading_id)
            continue
        kept.append({
            "set": "A", "readingId": reading_id, "utc": row["utc"], "lat": row["lat"], "lon": row["lon"],
            "h3": row["h3"], "limitingMag": chart, "cloudClass": row["cloudField"], "sqm": row["sqm"],
            "sunAlt": row["sunAlt"], "moonAlt": row["moonAlt"], "moonIllumination": _fmt(moon_illumination(utc)),
            "zoneR": f"{resolution.r:.9g}", "rSource": resolution.rSource, "aod550": f"{aod:.6g}",
            "aodSource": "cams_global", "f30": _fmt(f30), "cloudForecast": "", "cloudEra5": "",
            "elevation": repr(raw["elevation"]), "excludedReason": "", "zone": resolution.zone, "stratum": "",
            "elevationModel": "",
        })
    return kept, excluded, len(readings)


def build_set_b(selected, hf, aod, era5, daily, locate):
    """Kept rows and exclusions of the selected Set B reports after acquisition.

    A report whose weather or aerosol response never arrived has no block in `hf` or `aod` (the request failed
    after its retry, or the cap bound) and is excluded as request-failed; a block that arrived but holds no value
    for the report's hour is excluded as aod-missing, weather-hour-missing or hour-not-covered."""
    kept, excluded, era5_missing = [], {}, 0
    for report in selected:
        utc = report["utc"]
        hour = _stamp(utc)
        weather_key, aod_key = locate(report)
        hf_block = hf.get(weather_key)
        aod_hours = aod.get(aod_key)
        era5_block = era5.get(weather_key)
        f30 = trailing_flux(daily, report["day"])
        conditions = set()
        if aod_hours is not None and hour not in aod_hours:
            conditions.add("aod-missing")
        if hf_block is not None and hour in hf_block["hours"] and hf_block["hours"][hour] is None:
            conditions.add("weather-hour-missing")
        if f30 is None:
            conditions.add("flux-missing")
        if report["elevation"] is None:
            conditions.add("elevation-missing")
        if hf_block is not None and hour not in hf_block["hours"]:
            conditions.add("hour-not-covered")
        if hf_block is None or aod_hours is None:
            conditions.add("request-failed")
        code = first_code(conditions)
        if code:
            excluded.setdefault(code, []).append(report["readingId"])
            continue
        forecast = hf_block["hours"][hour]
        era5_value = era5_block["hours"].get(hour) if era5_block else None
        if era5_value is None:
            era5_missing += 1
        kept.append({
            "set": "B", "readingId": report["readingId"], "utc": _iso_z(utc), "lat": repr(report["lat"]),
            "lon": repr(report["lon"]), "h3": report["h3"], "limitingMag": report["chart"],
            "cloudClass": report["cloud"], "sqm": "" if report["sqm"] is None else repr(report["sqm"]),
            "sunAlt": _fmt(report["sunAlt"]), "moonAlt": _fmt(report["moonAlt"]),
            "moonIllumination": _fmt(moon_illumination(utc)), "zoneR": f"{report['r']:.9g}",
            "rSource": report["rSource"], "aod550": f"{aod_hours[hour]:.6g}", "aodSource": "cams_global",
            "f30": _fmt(f30), "cloudForecast": str(forecast),
            "cloudEra5": "" if era5_value is None else str(era5_value),
            "elevation": repr(report["elevation"]), "excludedReason": "", "zone": report["zone"],
            "stratum": "|".join(report["stratum"]),
            "elevationModel": "" if hf_block["elevation"] is None else repr(hf_block["elevation"]),
        })
    return kept, excluded, era5_missing


def locate_factory():
    """Map a report to its weather location key (hundredths of a degree) and its CAMS 0.4 degree grid key."""
    def locate(report):
        lat, lon = h3.cell_to_latlng(report["h3"])
        weather = (report["day"], round(lat * 100), round(lon * 100))
        aerosol = (report["day"], round(lat / .4), round(lon / .4))
        return weather, aerosol
    return locate


def prepare(doc, paths, release, altitudes=sun_moon.altitudes):
    """Read the raw reports, select Set B at the preregistered target and shrink it to the caps."""
    reports = read_raw_reports(paths.raw_dir)
    set_b = doc["sets"]["B"]
    selection = select_set_b(reports, release, seed=set_b["seed"], target=set_b["perStratumTarget"],
                             altitudes=altitudes)
    n, info = choose_target(selection.strata, set_b["perStratumTarget"],
                            min(MAX_REQUESTS_PER_API, MAX_REQUESTS_TOTAL // len(API_IDS)))
    return reports, selection, take(selection.strata, n), n, info


def _check_output_alias(path):
    if path.is_symlink():
        if path.readlink() == Path(ACQUISITION_DIR) / path.name:
            return
        raise RunError(f"{path} points outside the expected acquisition layout")
    if path.exists():
        raise RunError(f"{path} already exists; refusing to replace legacy acquisition evidence")


def _publish_acquisition(out_dir, output_bytes):
    """Validate a complete generation before exposing it at the stable output paths."""
    destination = out_dir / ACQUISITION_DIR
    with tempfile.TemporaryDirectory(prefix=".acquisition-staging-", dir=out_dir) as staging:
        staged = Path(staging)
        for name in OUTPUT_NAMES:
            (staged / name).write_bytes(output_bytes[name])
        problems = check_outputs(staged)
        if problems:
            raise RunError("staged acquisition failed validation: " + " | ".join(problems))

        # The aliases are unreadable until the one directory rename publishes
        # their targets. A retry can reuse aliases left by an interrupted run.
        for name in OUTPUT_NAMES:
            alias = out_dir / name
            _check_output_alias(alias)
            if not alias.is_symlink():
                try:
                    alias.symlink_to(Path(ACQUISITION_DIR) / name)
                except FileExistsError:
                    _check_output_alias(alias)
        if destination.exists() or destination.is_symlink():
            raise RunError(f"{destination} already exists; refusing to replace an acquisition")
        # On a concurrent publication a populated destination also makes the
        # rename fail, preserving the other run's complete generation.
        staged.rename(destination)


def run(doc, paths, *, commit, get=fetch, sleep=time.sleep, counter=None, altitudes=sun_moon.altitudes):
    """The capped acquisition: writes verdict-inputs.csv, exclusions-acquisition.json, acquisition-receipts.json."""
    paths = Paths(*[Path(item) for item in paths])
    destination = paths.out_dir / ACQUISITION_DIR
    if destination.exists() or destination.is_symlink():
        raise RunError(f"{destination} exists: the network step runs once; use --check to validate it")
    for name in OUTPUT_NAMES:
        _check_output_alias(paths.out_dir / name)
    counter = counter or RequestCounter()
    acquirer = Acquirer(get, counter, Pacer(sleep))
    paths.cache_dir.mkdir(parents=True, exist_ok=True)
    paths.out_dir.mkdir(parents=True, exist_ok=True)
    started = datetime.now(timezone.utc)

    # The flux table first: without it every report is flux-missing, so spend nothing else if it fails.
    log, failures = [], []
    try:
        daily, flux_receipt = with_retry(lambda: load_flux(paths.cache_dir, lambda url: _paced(acquirer, get, url)))
    except RETRYABLE as error:
        raise RunError(f"the Penticton flux table could not be read: {type(error).__name__}: {error}") from error
    log.append({"api": "penticton-flux", **flux_receipt})

    release = Release(paths.zones_bin, doc["inputs"]["liveRelease"]["coverage"])
    try:
        reports, selection, selected, n, info = prepare(doc, paths, release, altitudes)
        raw_by_id = {report["readingId"]: report for report in reports}
        locate = locate_factory()
        weather_groups = {locate(report)[0] for report in selected}
        aod_groups = {locate(report)[1] for report in selected}

        hf, cap1, abort1 = acquire_api("historical-forecast", weather_groups, _weather_loader("historical-forecast"),
                                       paths.cache_dir, acquirer, failures, log)
        _stop_if_aborted("historical-forecast", abort1, failures)
        aod, cap2, abort2 = acquire_api("cams-global", aod_groups, _aod_loader, paths.cache_dir, acquirer,
                                        failures, log)
        _stop_if_aborted("cams-global", abort2, failures)
        era5, cap3, abort3 = acquire_api("era5", weather_groups, _weather_loader("era5"), paths.cache_dir,
                                         acquirer, failures, log)
        kept_b, excluded_b, era5_missing = build_set_b(selected, hf, aod, era5, daily, locate)
        kept_a, excluded_a, a_reports = build_set_a(doc, paths, release, daily, raw_by_id)
    finally:
        release.close()

    rows = sorted(kept_a + kept_b, key=lambda row: (row["set"], row["readingId"]))
    with io.StringIO(newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=COLUMNS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
        csv_bytes = stream.getvalue().encode("utf-8")

    def by_reason(excluded):
        return {code: len(excluded.get(code, [])) for code in EXCLUSION_ORDER}

    population = selection.population
    exclusions = {
        "version": 1, "preregistrationCommit": commit, "reasonCodes": list(EXCLUSION_ORDER),
        "note": "A report is attributed to the first code it meets in the preregistered order. A missing input is "
                "never filled with a default.",
        "setA": {"reports": a_reports, "kept": len(kept_a), "excluded": a_reports - len(kept_a),
                 "byReason": by_reason(excluded_a), "ids": {code: ids for code, ids in excluded_a.items()}},
        "setB": {"populationRows": population["input"], "filteredOut": population["filtered"],
                 "passedFilters": population["passedFilters"], "preSelection": population["preSelection"],
                 "preSelectionIds": {code: sorted(report["readingId"] for report, why in selection.excluded
                                                  if why == code) for code in population["preSelection"]
                                     if population["preSelection"][code]},
                 "stratified": population["stratified"], "selected": len(selected), "kept": len(kept_b),
                 "excluded": len(selected) - len(kept_b), "byReason": by_reason(excluded_b),
                 "ids": {code: ids for code, ids in excluded_b.items()}},
        "sensitivity": {"era5Missing": era5_missing,
                        "meaning": "kept Set B reports with no ERA5 value; they stay in the primary run and drop "
                                   "out of the ERA5 sensitivity run only"},
    }
    exclusions_bytes = (json.dumps(exclusions, indent=2, sort_keys=True) + "\n").encode("utf-8")
    output_bytes = {OUTPUT_NAMES[0]: csv_bytes, OUTPUT_NAMES[1]: exclusions_bytes}

    set_a_ids = {row["readingId"] for row in kept_a}
    set_a_report_ids = _read_ids(paths.ground_csv)
    selected_ids = {report["readingId"] for report in selected}
    listing = "".join(f"{entry['file']}:{entry['sha256']}\n" for entry in sorted(log, key=lambda item: item["file"]))
    receipts = {
        "version": 1, "preregistrationCommit": commit, "startedAt": started.isoformat().replace("+00:00", "Z"),
        "finishedAt": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
        "caps": {"perApiLocationUnits": MAX_REQUESTS_PER_API, "totalLocationUnits": MAX_REQUESTS_TOTAL},
        "spacingSeconds": SPACING_SECONDS, "perUnitPaceSeconds": PER_UNIT_SECONDS,
        "requests": {"total": counter.total, "byApi": {api: counter.units.get(api, 0) for api in API_IDS},
                     "http": {api: counter.http.get(api, 0) for api in API_IDS},
                     "cacheHits": sum(1 for entry in log if entry["cached"]), "failed": len(failures)},
        "capBound": bool(info["capBound"] or cap1 or cap2 or cap3),
        "abortedApis": ["era5"] if abort3 else [],
        "hosts": sorted({urlparse(entry["request"]).hostname for entry in log}),
        "failedRequests": failures,
        "penticton": {key: flux_receipt[key] for key in ("request", "file", "sha256", "bytes", "firstDay", "lastDay",
                                                          "days", "cached")},
        "setA": {"reports": a_reports, "kept": len(kept_a)},
        "setB": {"seed": doc["sets"]["B"]["seed"], "perStratumTarget": doc["sets"]["B"]["perStratumTarget"],
                 "targetUsed": n, "capBound": info["capBound"], "unitsAtTarget": info["unitsAtTarget"],
                 "unitsAtTargetUsed": info["unitsAtTargetUsed"], "cap": info["cap"],
                 "strata": {"|".join(key): {"population": selection.sizes[key],
                                            "selected": len(selection.strata[key][:n])}
                            for key in sorted(selection.strata)},
                 "emptyStrata": 48 - len(selection.strata), "selected": len(selected), "kept": len(kept_b)},
        "rows": {"A": len(kept_a), "B": len(kept_b)},
        "overlap": {"selectedBInSetAReports": len(selected_ids & set_a_report_ids),
                    "keptBInKeptA": len({row["readingId"] for row in kept_b} & set_a_ids)},
        "requestsLog": log,
        "cacheFiles": {"count": len(log), "listingSha256": hashlib.sha256(listing.encode()).hexdigest()},
        "outputs": {name: hashlib.sha256(content).hexdigest() for name, content in output_bytes.items()},
        "licences": {key: LICENCE_REGISTER[key] for key in ("open-meteo-historical-forecast", "open-meteo-era5",
                                                            "cams_global", "penticton-f107")},
        "notes": list(NOTES),
    }
    output_bytes[OUTPUT_NAMES[2]] = (json.dumps(receipts, indent=2, sort_keys=True) + "\n").encode("utf-8")
    _publish_acquisition(paths.out_dir, output_bytes)
    return {"rows": receipts["rows"], "requests": receipts["requests"], "capBound": receipts["capBound"],
            "targetUsed": n}


def _read_ids(path):
    with Path(path).open(newline="", encoding="utf-8") as stream:
        return {row["readingId"] for row in csv.DictReader(stream)}


def _paced(acquirer, get, url):
    try:
        return get(url)
    finally:
        acquirer.pacer.after_request(1)


# ---------------------------------------------------------------------------------------- guard and check


def startup_guard(root=ROOT):
    """The committed, unmodified preregistration and unchanged model files, or PreregError. No network."""
    root = Path(root)
    path = root / verdict_prereg.PREREG_RELATIVE
    commit = verdict_prereg.require_committed(path, root)
    document = json.loads(path.read_text())
    verdict_prereg.validate(document)
    verdict_prereg.verify_model_unchanged(document, root)
    return document, commit


def verify_inputs(doc, paths, root=ROOT):
    """Raise RunError unless every local input hashes to what the preregistration recorded."""
    root = Path(root)
    inputs = doc["inputs"]
    expected = [(paths.zones_bin, inputs["liveRelease"]["zonesBinSha256"]),
                (paths.ground_csv, inputs["groundCsv"]["sha256"]),
                (paths.ground_inputs, inputs["groundInputs"]["sha256"]),
                (root / inputs["liveRelease"]["manifest"], inputs["liveRelease"]["manifestSha256"]),
                (root / inputs["groundSnapshot"]["path"], inputs["groundSnapshot"]["sha256"])]
    expected += [(paths.raw_dir / entry["name"], entry["sha256"]) for entry in inputs["rawFiles"]]
    for path, sha in expected:
        if not Path(path).is_file():
            raise RunError(f"required local input is missing: {path}")
        if file_hash(Path(path)) != sha:
            raise RunError(f"{path} does not hash to the preregistered {sha}")
    with ReleaseFile(paths.zones_bin) as release:
        if release.count != inputs["liveRelease"]["recordCount"]:
            raise RunError("zones.bin record count differs from the preregistration")


def check_outputs(out_dir, cache_dir=None):
    """Problems found validating the three outputs against each other and the receipts (empty list when sound)."""
    out_dir = Path(out_dir)
    problems = []
    names = OUTPUT_NAMES
    for name in names:
        if not (out_dir / name).is_file():
            problems.append(f"{name} is missing")
    if problems:
        return problems
    receipts = json.loads((out_dir / names[2]).read_text())
    exclusions = json.loads((out_dir / names[1]).read_text())
    with (out_dir / names[0]).open(newline="", encoding="utf-8") as stream:
        rows = list(csv.DictReader(stream))

    requests = receipts["requests"]
    if requests["total"] > MAX_REQUESTS_TOTAL:
        problems.append(f"requests total {requests['total']} exceeds the cap {MAX_REQUESTS_TOTAL}")
    for api, units in requests["byApi"].items():
        if units > MAX_REQUESTS_PER_API:
            problems.append(f"{api} used {units} location units, over the cap {MAX_REQUESTS_PER_API}")
    if sum(requests["byApi"].values()) != requests["total"]:
        problems.append("the per-API request counts do not add up to the total")
    for host in receipts["hosts"]:
        if host not in ALLOWED_HOSTS:
            problems.append(f"host {host} is not allowed")
    for entry in receipts["requestsLog"]:
        try:
            check_host(entry["request"])
        except ValueError as error:
            problems.append(str(error))

    for name, sha in receipts["outputs"].items():
        if file_hash(out_dir / name) != sha:
            problems.append(f"{name} no longer hashes to the receipt's {sha}")

    for row in rows:
        label = f"{row['set']} {row['readingId']}"
        if row["set"] not in ("A", "B"):
            problems.append(f"{label}: unknown set")
        if row["excludedReason"]:
            problems.append(f"{label}: an excluded report is in the table")
        for column in ("aod550", "f30", "zoneR"):
            if not row[column]:
                problems.append(f"{label}: {column} is empty")
        if row["set"] == "B" and not row["cloudForecast"]:
            problems.append(f"{label}: cloudForecast is empty")

    counts = Counter(row["set"] for row in rows)
    a, b = exclusions["setA"], exclusions["setB"]
    if counts["A"] != a["kept"] or counts["B"] != b["kept"]:
        problems.append("the table's row counts differ from the exclusions file's kept counts")
    if receipts["rows"] != {"A": counts["A"], "B": counts["B"]}:
        problems.append("the receipts' row counts differ from the table")
    if a["kept"] + a["excluded"] != a["reports"]:
        problems.append("Set A: kept plus excluded does not equal the report count")
    if b["kept"] + b["excluded"] != b["selected"]:
        problems.append("Set B: kept plus excluded does not equal the selected count")
    if sum(a["byReason"].values()) != a["excluded"] or sum(b["byReason"].values()) != b["excluded"]:
        problems.append("the reasons do not add up to the excluded counts")
    if b["passedFilters"] != sum(b["preSelection"].values()) + b["stratified"]:
        problems.append("Set B: the pre-selection exclusions and the stratified count do not add up")
    if (set(a["byReason"]) | set(b["byReason"])) - set(EXCLUSION_ORDER):
        problems.append("an exclusion code is not one of the preregistered codes")

    if cache_dir and Path(cache_dir).is_dir():
        for entry in receipts["requestsLog"]:
            cached = Path(cache_dir) / entry["file"]
            if cached.is_file() and file_hash(cached) != entry["sha256"]:
                problems.append(f"cache file {entry['file']} no longer hashes to its receipt")
    return problems


# --------------------------------------------------------------------------------------------------- main


def main(argv=None, root=ROOT, get=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--run", action="store_true", help="the one capped acquisition (uses the network)")
    mode.add_argument("--check", action="store_true", help="validate the committed outputs, no network")
    mode.add_argument("--plan", action="store_true", help="selection and unit counts, no network")
    args = parser.parse_args(argv)
    try:
        doc, commit = startup_guard(root)
        check_against_prereg(doc)
    except (PreregError, ValueError, OSError, KeyError) as error:
        print(f"verdict inputs refused to start: {error}", file=sys.stderr)
        return 1
    paths = default_paths(root)
    try:
        if args.check:
            problems = check_outputs(paths.out_dir, paths.cache_dir)
            if not problems:
                receipts = json.loads((paths.out_dir / "acquisition-receipts.json").read_text())
                if receipts["preregistrationCommit"] != commit:
                    problems.append("the receipts were written against another preregistration commit")
            for problem in problems:
                print(f"check failed: {problem}", file=sys.stderr)
            if problems:
                return 1
            receipts = json.loads((paths.out_dir / "acquisition-receipts.json").read_text())
            print(f"check ok: {receipts['rows']['A']} Set A and {receipts['rows']['B']} Set B rows; "
                  f"{receipts['requests']['total']} of {MAX_REQUESTS_TOTAL} location units "
                  f"({receipts['requests']['byApi']}), caps {MAX_REQUESTS_PER_API} per API")
            return 0
        verify_inputs(doc, paths, root)
        if args.plan:
            release = Release(paths.zones_bin, doc["inputs"]["liveRelease"]["coverage"])
            try:
                _, selection, selected, n, info = prepare(doc, paths, release)
            finally:
                release.close()
            print(json.dumps({"population": selection.population, "targetUsed": n, "info": info,
                              "selected": len(selected), "strata": len(selection.strata)}, indent=2))
            return 0
        summary = run(doc, paths, commit=commit, get=get or fetch)
        print(json.dumps(summary, indent=2))
        return 0
    except (RunError, PreregError, OSError, ValueError, KeyError) as error:
        print(f"verdict inputs stopped: {type(error).__name__}: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
