#!/usr/bin/env python3
"""Join licensed solar flux and archived CAMS aerosol data to frozen readings."""

import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
import csv
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import statistics
import subprocess
import sys
import time
from urllib.parse import urlencode

from acquire import LICENCE_REGISTER, RAW, ROOT, file_hash
from freeze import PROOF, verify_snapshot

sys.path.insert(0, str(ROOT / "scripts"))
import astr_sky

FLUX_URL = "https://www.spaceweather.gc.ca/solar_flux_data/daily_flux_values/fluxtable.txt"
AOD_URL = "https://air-quality-api.open-meteo.com/v1/air-quality"
VARIABLE = "aerosol_optical_depth"
MAX_REQUESTS = 3000
CUTOFFS = (.05, .08, .10, .15)
COLUMNS = ("readingId", "f107", "galacticB", "aod550", "aodSource")

LICENCE_REGISTER.update({
    "penticton-f107": {
        "name": "Open Government Licence – Canada",
        "url": "https://open.canada.ca/en/open-government-licence-canada",
        "source": "https://donnees-data.asc-csa.gc.ca/dataset/cfd2331e-6d68-41c0-9cf2-f2e9c4d68eb7",
        "quote": "Open Government Licence - Canada",
    },
    "cams_global": {
        "name": "CC BY 4.0 with CAMS and Open-Meteo attribution",
        "url": "https://creativecommons.org/licenses/by/4.0/",
        "source": "https://open-meteo.com/en/docs/air-quality-api#citation",
        "quote": "All users of Open-Meteo data must provide a clear attribution to CAMS ENSEMBLE data provider as well as a reference to Open-Meteo.",
    },
})


def zenith_radec(utc, lat, lon):
    if utc.tzinfo is None:
        raise ValueError("Observation time must be timezone-aware")
    days = utc.timestamp() / 86400 + 2440587.5 - 2451545
    t = days / 36525
    return (280.46061837 + 360.98564736629 * days + .000387933 * t**2 + lon) % 360, lat


def galactic_latitude(ra_deg, dec_deg):
    ra, dec = map(math.radians, (ra_deg, dec_deg))
    pole_ra, pole_dec = map(math.radians, (192.85948, 27.12825))
    sine = math.sin(dec) * math.sin(pole_dec) + math.cos(dec) * math.cos(pole_dec) * math.cos(ra - pole_ra)
    return math.degrees(math.asin(min(1, max(-1, sine))))


def groups_for(readings):
    groups = defaultdict(list)
    for row in readings:
        lat = round(float(row["lat"]) / .4)
        lon = round(float(row["lon"]) / .4)
        day = row["utc"][:10]
        groups[(day, lat, lon)].append(row)
    return groups


def request_json(day, locations):
    return AOD_URL + "?" + urlencode({
        "latitude": ",".join(f"{lat * .4:.1f}" for lat, _ in locations),
        "longitude": ",".join(f"{lon * .4:.1f}" for _, lon in locations),
        "start_date": day, "end_date": day, "hourly": VARIABLE, "domains": "cams_global", "timezone": "GMT",
    })


def fetch(url):
    return subprocess.check_output(["curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                                    "--max-redirs", "2", "--max-time", "35", url])


def parse_flux(text):
    daily = {}
    for line in text.splitlines():
        columns = line.split()
        if len(columns) < 7 or not columns[0].isdigit() or len(columns[0]) != 8:
            continue
        day = datetime.strptime(columns[0], "%Y%m%d").date().isoformat()
        observed = float(columns[4])
        time_value = abs(int(columns[1]) - 200000)
        if observed > 0 and (day not in daily or time_value < daily[day][0]):
            daily[day] = time_value, observed
    if not daily:
        raise ValueError("No observed F10.7 rows in the Penticton table")
    return {day: observed for day, (_, observed) in daily.items()}


def hourly_values(payload, day):
    if payload.get("utc_offset_seconds") != 0:
        raise ValueError("CAMS response is not in UTC")
    hourly = payload["hourly"]
    values = dict(zip(hourly["time"], hourly[VARIABLE], strict=True))
    if not values or any(not stamp.startswith(day + "T") for stamp in values):
        raise ValueError("CAMS response did not cover the requested day")
    return {stamp: value for stamp, value in values.items()
            if type(value) in (int, float) and math.isfinite(value) and value >= 0}


def load_aod(day, locations, directory, get=fetch):
    url = request_json(day, locations)
    name = hashlib.sha256(url.encode()).hexdigest() + ".json"
    path = directory / name
    cached = path.is_file()
    data = path.read_bytes() if cached else get(url)
    payload = json.loads(data)
    if not isinstance(payload, list):
        payload = [payload]
    if len(payload) != len(locations):
        raise ValueError("Unexpected CAMS location count")
    values = {}
    for location, block in zip(locations, payload, strict=True):
        lat, lon = location
        longitude_delta = (block["longitude"] - lon * .4 + 180) % 360 - 180
        if abs(block["latitude"] - lat * .4) > .401 or abs(longitude_delta) > .401:
            raise ValueError("CAMS locations do not match the requested sequence")
        values[(day, *location)] = hourly_values(block, day)
    if not cached:
        temp = path.with_suffix(".tmp")
        temp.write_bytes(data)
        temp.replace(path)
    return values, {"request": url, "file": name, "sha256": file_hash(path), "cached": cached,
                    "locations": len(locations)}


def batch_groups(groups, limit):
    by_day = defaultdict(list)
    for day, lat, lon in sorted(groups):
        by_day[day].append((lat, lon))
    return [(day, coords[index:index + 16]) for day, coords in by_day.items()
            for index in range(0, len(coords), 16)][:limit]


def acquire_inputs(max_requests=MAX_REQUESTS):
    verify_snapshot()
    with (PROOF / "ground-readings.csv").open(newline="", encoding="utf-8") as f:
        readings = list(csv.DictReader(f))
    groups = groups_for(readings)
    directory = RAW.parent / "aod"
    directory.mkdir(parents=True, exist_ok=True)

    path = directory / "f107.txt"
    if not path.exists():
        path.write_bytes(fetch(FLUX_URL))
    flux = parse_flux(path.read_text(encoding="utf-8-sig"))
    missing_flux = {row["utc"][:10] for row in readings} - flux.keys()
    if missing_flux:
        raise ValueError(f"Penticton observed flux missing {len(missing_flux)} reading days")

    probes = []
    values = {}
    failures = []
    receipts = []
    # Independently establish archived UTC samples in every relevant year before bulk.
    for year in sorted({row["utc"][:4] for row in readings}):
        key = next(key for key in sorted(groups) if key[0].startswith(year))
        day, lat, lon = key
        found, receipt = load_aod(day, [(lat, lon)], directory)
        if not found[key]:
            raise ValueError(f"No non-missing CAMS archived probe for {year}")
        probes.append(receipt)
        values.update(found)

    batches = batch_groups(groups.keys() - values.keys(), max(0, max_requests - len(probes)))
    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = []
        for day, locations in batches:
            futures.append((day, locations, pool.submit(load_aod, day, locations, directory)))
            time.sleep(.16)
        for day, locations, future in futures:
            try:
                found, receipt = future.result()
            except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
                failures.append({"day": day, "cells": locations, "type": type(error).__name__})
                continue
            values.update(found)
            receipts.append(receipt)

    joined = []
    for (day, lat, lon), observations in sorted(groups.items()):
        hours = values.get((day, lat, lon), {})
        for row in observations:
            instant = datetime.fromisoformat(row["utc"])
            hour = row["utc"][:13] + ":00"
            aod = hours.get(hour)
            joined.append({
                "readingId": row["readingId"], "f107": flux[day],
                "galacticB": round(galactic_latitude(*zenith_radec(instant, float(row["lat"]), float(row["lon"]))), 7),
                "aod550": aod, "aodSource": "cams_global" if aod is not None else "missing",
            })
    joined.sort(key=lambda row: row["readingId"])
    csv_path = PROOF / "ground-inputs.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=COLUMNS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(joined)
    summary = {
        "sources": [
            {"id": "penticton-f107", "licence": LICENCE_REGISTER["penticton-f107"], "url": FLUX_URL,
             "sha256": file_hash(path), "selection": "Observed SFU value closest to 20:00 UTC on the reading date"},
            {"id": "cams_global", "licence": LICENCE_REGISTER["cams_global"], "url": AOD_URL,
             "notes": "Dimensionless AOD at 550 nm. API provides hourly samples from the 3-hourly CAMS global model."},
        ],
        "groundSnapshotSha256": file_hash(PROOF / "ground-snapshot.json"),
        "csvSha256": file_hash(csv_path),
        "rows": len(joined),
        "requestCount": sum(not receipt["cached"] for receipt in probes + receipts) + len(failures),
        "requestCap": max_requests,
        "cellDayCount": len(groups),
        "locationWorkUnits": sum(receipt["locations"] for receipt in probes + receipts),
        "probes": probes,
        "files": receipts,
        "failedRequests": failures,
        "createdOn": datetime.now(timezone.utc).date().isoformat(),
    }
    (PROOF / "natural-inputs.json").write_text(json.dumps(summary, indent=2) + "\n")
    table()


def table():
    output = PROOF / "natural-inputs.json"
    summary = json.loads(output.read_text())
    source = PROOF / "ground-inputs.csv"
    if file_hash(source) != summary["csvSha256"]:
        raise ValueError("Natural inputs CSV hash mismatch")
    with source.open(newline="", encoding="utf-8") as reader:
        rows = list(csv.DictReader(reader))
    with (PROOF / "ground-readings.csv").open(newline="", encoding="utf-8") as f:
        observations = {row["readingId"]: row for row in csv.DictReader(f)}
    if len(rows) != len(observations) or {row["readingId"] for row in rows} != observations.keys():
        raise ValueError("Natural inputs do not match the frozen readings")
    by_region = defaultdict(list)
    for row in rows:
        reading = observations[row["readingId"]]
        lat, lon = float(reading["lat"]), float(reading["lon"])
        lat_min = math.floor(lat / 30) * 30
        lon_min = math.floor(lon / 60) * 60
        by_region[(reading["instrument"], lat_min, lon_min)].append(
            float(row["aod550"]) if row["aodSource"] == "cams_global" else None
        )
    summary["distribution"] = [
        {"instrument": instrument, "latitudeBandStart": lat, "longitudeBandStart": lon,
         "count": len(sample), "withAod": sum(value is not None for value in sample),
         "countsAtOrBelow": {str(cutoff): sum(value is not None and value <= cutoff for value in sample)
                             for cutoff in CUTOFFS}}
        for (instrument, lat, lon), sample in sorted(by_region.items())
    ]
    values = [float(row["aod550"]) for row in rows if row["aodSource"] == "cams_global"]
    median = statistics.median(values) if values else None
    summary["cutoffs"] = {
        "thresholds": [{"aod550": cutoff, "count": sum(value <= cutoff for value in values),
                        "kV": astr_sky.extinction_k_v(cutoff, 0)} for cutoff in CUTOFFS],
        "median": {"aod550": median, "kV": astr_sky.extinction_k_v(median, 0) if median is not None else None},
        "available": len(values),
        "missing": len(rows) - len(values),
        "reference": {"aod550": astr_sky.AOD_REFERENCE, "kV": astr_sky.extinction_k_v(astr_sky.AOD_REFERENCE, 0)},
        "falchiComparisonKV": .33,
    }
    output.write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary["cutoffs"], indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["acquire", "table"])
    parser.add_argument("--max-requests", type=int, default=MAX_REQUESTS)
    args = parser.parse_args()
    if not 3 <= args.max_requests <= MAX_REQUESTS:
        parser.error("Request cap must be between 3 and 3000")
    if args.command == "acquire":
        acquire_inputs(args.max_requests)
    else:
        table()


if __name__ == "__main__":
    main()
