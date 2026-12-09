#!/usr/bin/env python3
"""Filter, attribute and verify the Phase 14 ground observation snapshot."""

import argparse
from collections import Counter
import csv
from datetime import date, datetime, timezone
import json
import math

import h3

from acquire import RAW, ROOT, SOURCE, LICENCE_REGISTER, file_hash
from sun_moon import altitudes

PROOF = ROOT / "docs/data/zones"
START = date(2023, 1, 1)
END = date(2025, 6, 30)
COLUMNS = ("source", "readingId", "utc", "lat", "lon", "sqm", "instrument", "cloudField",
           "limitingMag", "sunAlt", "moonAlt", "h3", "insideVnlCoverage")
INPUTS = {"ID", "Latitude", "Longitude", "UTDate", "UTTime", "SQMReading", "LimitingMag", "CloudCover"}
FILTERS = {
    "plausibleSqm": "Finite SQM from 14 to 23 mag/arcsec².",
    "timeWindow": "Valid UTC timestamp within the inclusive observation-date window.",
    "sun": "Sun altitude at or below -18.5°.",
    "moon": "Moon altitude at or below -1°.",
    "clouds": "Clear as reported by the observer.",
    "coordinates": "Finite and in range, excluding (0, 0) and rows explicitly marked as water when provided. Invalid coordinates are attributed here at the first geometry check so altitude is never computed for them.",
    "duplicates": "Exact normalized duplicate observations only. Conflicting repeat IDs are errors.",
}


def number(value):
    try:
        return float(value)
    except (ValueError, TypeError):
        return math.nan


def filter_observations(rows, compute_altitudes=altitudes):
    failures = Counter()
    seen = set()
    ids = {}
    kept = []
    for year, row in rows:
        sqm = number(row["SQMReading"])
        if not 14 <= sqm <= 23:
            failures["plausibleSqm"] += 1
            continue
        try:
            utc = datetime.fromisoformat(f"{row['UTDate']}T{row['UTTime']}").replace(tzinfo=timezone.utc)
        except (ValueError, TypeError):
            failures["timeWindow"] += 1
            continue
        if not START <= utc.date() <= END:
            failures["timeWindow"] += 1
            continue
        lat, lon = number(row["Latitude"]), number(row["Longitude"])
        if not (-90 <= lat <= 90 and -180 <= lon <= 180) or (lat, lon) == (0, 0):
            failures["coordinates"] += 1
            continue
        sun, moon = compute_altitudes(utc, lat, lon)
        if sun > -18.5:
            failures["sun"] += 1
            continue
        if moon > -1:
            failures["moon"] += 1
            continue
        cloud = row["CloudCover"].strip().casefold()
        if cloud != "clear":
            failures["clouds"] += 1
            continue
        if (row.get("LocationType") or "").strip().casefold() in {"water", "ocean", "sea"}:
            failures["coordinates"] += 1
            continue
        original_id = row["ID"].strip()
        if not original_id:
            raise ValueError("Retained Globe at Night record has no source ID")
        reading_id = f"{SOURCE}:{year}:{original_id}"
        utc_text = utc.isoformat().replace("+00:00", "Z")
        # Source IDs are assigned per submission. Ignore them when comparing exact observations.
        signature = (utc_text, lat, lon, sqm, cloud, row["LimitingMag"])
        if reading_id in ids and ids[reading_id] != signature:
            raise ValueError(f"Conflicting source reading ID {reading_id}")
        ids[reading_id] = signature
        if signature in seen:
            failures["duplicates"] += 1
            continue
        seen.add(signature)
        kept.append((SOURCE, reading_id, utc_text, lat, lon, sqm, "SQM", cloud,
                     row["LimitingMag"], round(sun, 6), round(moon, 6),
                     h3.latlng_to_cell(lat, lon, 8), -65 <= lat <= 75))
    kept.sort(key=lambda row: row[:2])
    return kept, failures


def verify_snapshot(proof=PROOF, raw=RAW):
    snapshot = json.loads((proof / "ground-snapshot.json").read_text())
    csv_path = proof / "ground-readings.csv"
    if file_hash(csv_path) != snapshot["csv"]["sha256"]:
        raise ValueError("Ground CSV SHA-256 mismatch")
    with csv_path.open(newline="", encoding="utf-8") as source:
        rows = csv.DictReader(source)
        if rows.fieldnames != snapshot["csv"]["columns"]:
            raise ValueError("Ground CSV header mismatch")
        ids = [row["readingId"] for row in rows]
    if len(ids) != snapshot["csv"]["rows"] or len(ids) != len(set(ids)):
        raise ValueError("Ground snapshot row count or ID mismatch")
    for source in snapshot["sources"]:
        for entry in source["files"]:
            path = raw / entry["name"]
            if path.exists() and file_hash(path) != entry["sha256"]:
                raise ValueError(f"Raw input SHA-256 mismatch: {entry['name']}")
    return len(ids)


def freeze(proof=PROOF, raw=RAW):
    acquisition = json.loads((raw / "acquisition.json").read_text())
    if acquisition["source"] not in LICENCE_REGISTER:
        raise ValueError("Acquisition source lacks a verified licence")
    entries = acquisition["files"]
    all_rows = []
    for entry in entries:
        path = raw / entry["name"]
        if file_hash(path) != entry["sha256"]:
            raise ValueError(f"Raw input SHA-256 mismatch: {entry['name']}")
        with path.open(newline="", encoding="utf-8-sig") as stream:
            rows = csv.DictReader(stream)
            if not INPUTS.issubset(rows.fieldnames or []):
                raise ValueError(f"Unexpected CSV columns: {entry['name']}")
            entry["columns"] = rows.fieldnames
            for row in rows:
                all_rows.append((entry["year"], row))
    kept, failures = filter_observations(all_rows)
    if not kept:
        raise ValueError("No ground data survived the filters")
    count = len(all_rows)
    counts = []
    for name, rule in FILTERS.items():
        count -= failures[name]
        counts.append({"name": name, "rule": rule, "countAfter": count})
    assert count == len(kept)
    proof.mkdir(parents=True, exist_ok=True)
    csv_path = proof / "ground-readings.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as output:
        writer = csv.writer(output, lineterminator="\n")
        writer.writerow(COLUMNS)
        writer.writerows(kept)
    snapshot = {
        "sources": [{"id": SOURCE, "licence": LICENCE_REGISTER[SOURCE], "files": entries}],
        "attribution": "Globe at Night, NSF NOIRLab, CC BY 4.0. Astr filtered the published observations.",
        "sourceDecision": {
            "selected": "gan-sqm-tess",
            "tessW": "Comparison only. No in-window TESS-W file with verified file-level licensing and matching station metadata was established for this snapshot, so none is included.",
        },
        "window": {"start": START.isoformat(), "end": END.isoformat(), "timeZone": "UTC"},
        "filters": counts,
        "csv": {"path": "docs/data/zones/ground-readings.csv", "sha256": file_hash(csv_path), "rows": len(kept), "columns": list(COLUMNS)},
        "ephemerisAccuracy": "Screening altitudes checked at 10 independent airless JPL Horizons reference locations and times for both Sun and Moon, with a tolerance of 0.5 degrees.",
        "createdOn": datetime.now(timezone.utc).date().isoformat(),
        "reuse": {"phase": "14.1", "decisions": ["D-28", "D-29"], "joinKey": "readingId", "naturalInputs": "docs/data/zones/ground-inputs.csv (plan 06)"},
    }
    (proof / "ground-snapshot.json").write_text(json.dumps(snapshot, indent=2, ensure_ascii=False) + "\n")
    return verify_snapshot(proof, raw)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    try:
        rows = verify_snapshot() if args.verify else freeze()
        print(f"Ground snapshot verified: {rows} readings")
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
