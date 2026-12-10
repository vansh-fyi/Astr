#!/usr/bin/env python3
"""Recheck the 25 reference locations against zone releases (ZREL-02, D-07 to D-09).

Each place is read at its documented landmark coordinate and pinned res-8 cell from
docs/data/zones/reference-locations.json. Release values come through the shared reader
(zone_release_format.lookup). A place's expected zone comes only from measured ground data
near it: the kept readings of docs/data/zones/ground-treated.csv within the match radius.

- measured: at least one kept station within the radius. Measured r is the median of those
  stations' rMeas, and its zone is astr_zone.zone_from_ratio (edges lower-inclusive).
- atlas-only: inside coverage with no kept station within the radius. The Phase 2 Lorenz-atlas
  expectation is shown as a labelled comparison and never counts towards accuracy.
- no-data: the cell centre is outside the release's coverage. It is never read as Zone 1.

Measured accuracy and formula parity are separate blocks of the output, and the parity block
states that agreement is not accuracy (D-09).

Run:
    scripts/.venv/bin/python scripts/validate_zones_db.py \
        --release data/zones/releases/<id>/zones.bin --release data/zones/zones.db \
        --out docs/data/zones/recheck-25.json [--run-parity]
    scripts/.venv/bin/python scripts/validate_zones_db.py --check --out docs/data/zones/recheck-25.json

--check rebuilds the document from the releases and inputs recorded in the committed file,
carries its createdOn and parity record, and fails when the bytes differ.
"""

import argparse
import csv
from datetime import date
import hashlib
import json
import math
from pathlib import Path
from statistics import median
import subprocess
import sys
import tempfile

import h3
import numpy as np

import astr_zone
from zone_release_format import ReleaseFormatError, load_profile, lookup, read_header

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "docs/data/zones"
REFERENCE = EVIDENCE / "reference-locations.json"
TREATED = EVIDENCE / "ground-treated.csv"
INVESTIGATION = EVIDENCE / "failure-investigation.json"
RELEASE_MANIFESTS = EVIDENCE / "releases"
ATLAS = ROOT / "website/content/data/validation-25.json"
CALIBRATION_REPORT = EVIDENCE / "calibration-report.json"
COMPARATOR_BENCHMARK = EVIDENCE / "comparator-benchmark.json"
NEARFIELD_EVALUATION = EVIDENCE / "fallback-nearfield-evaluation.json"
EVIDENCE_FILES = (CALIBRATION_REPORT, COMPARATOR_BENCHMARK, NEARFIELD_EVALUATION)
DEFAULT_OUT = EVIDENCE / "recheck-25.json"

# Match radius, fixed before the recheck was run (plan 14-16 proposal). A res-8 cell is about
# 0.74 km^2 (edge about 0.46 km), so 2 km admits the cell itself and roughly its first two rings.
# That keeps the measurement local to the landmark's own light field while allowing for SQM
# readings logged a few hundred metres away. It is a declared choice and is recorded in the output.
MATCH_RADIUS_KM = 2.0
MATCH_RADIUS_REASON = (
    "Chosen before running: the city's own res-8 cell or a kept station whose cell centre lies within "
    "2 km of the landmark coordinate, so the measurement describes the landmark's own light field.")
H3_RESOLUTION = 8

ATLAS_LABEL = "Lorenz atlas with legacy thresholds, comparison only"
ATLAS_SOURCE = "website/content/data/validation-25.json"
INVESTIGATION_LINK = "docs/data/zones/failure-investigation.json"
HISTORICAL_FAILURES = ("Reykjavik", "Singapore", "Ushuaia")
# Owner decisions 2026-12-10: the shipped legacy release is identified by its manifest path and
# SHA-256 only. Its source vintage is not restated and is not set beside the rebuilt release's.
LEGACY_RELEASE_ID = "legacy-unversioned"
COMPARISON_PROFILE = "astr-nine"
COMPARISON_EDGES = tuple(astr_zone.EDGES)
UNCONFIRMED = "cause unconfirmed"
NO_DATA = "no data"
METRIC_KEYS = ("n", "nGroups", "bias", "mae", "rmse", "exact", "withinOne")

PARITY_NOTE = "Formula parity shows the three implementations agree; it is not accuracy (D-09)."
VECTOR_FIXTURE = "test/fixtures/astr_zone_scale.vectors.json"
TEMP = "<temporary directory>"
TSC_VECTOR_FLAGS = ["--module", "commonjs", "--target", "es2022", "--moduleResolution", "node",
                    "--skipLibCheck", "--esModuleInterop", "--types", "node", "src/lib/sky-vectors.ts"]
PARITY_COMMANDS = (
    {"name": "python", "command": "python3 scripts/test_astr_zone.py", "cwd": ".",
     "steps": [["python3", "scripts/test_astr_zone.py"]]},
    {"name": "dart", "command": "flutter test --no-pub test/core/utils/astr_zone_scale_test.dart", "cwd": ".",
     "steps": [["flutter", "test", "--no-pub", "test/core/utils/astr_zone_scale_test.dart"]]},
    {"name": "typescript", "command": "(cd website && npx --no-install tsc --noEmit)", "cwd": "website",
     "steps": [["npx", "--no-install", "tsc", "--noEmit"]]},
    {"name": "website vector assertions",
     "command": ("(cd website && npx --no-install tsc --outDir " + TEMP + " " + " ".join(TSC_VECTOR_FLAGS)
                 + " && node -e \"require('" + TEMP + "/sky-vectors.js').assertAstrVectors()\")"),
     "cwd": "website",
     "steps": [["npx", "--no-install", "tsc", "--outDir", TEMP, *TSC_VECTOR_FLAGS],
               ["node", "-e", "require('" + TEMP + "/sky-vectors.js').assertAstrVectors(); console.log('assertAstrVectors passed')"]]},
)


class RecheckError(Exception):
    """An input or output violates the recheck contract."""


def lat_lon_to_h3(lat: float, lon: float, resolution: int = H3_RESOLUTION) -> int:
    """H3 index of a coordinate as an integer, as stored in ASTR releases."""
    return int(h3.latlng_to_cell(lat, lon, resolution), 16)


# Phase 2 test table (name, lat, lon, historical expected zone). Kept for reference: the recheck
# reads landmark coordinates from reference-locations.json, and zone_reference_locations.py pins
# them against these previous coordinates. The expected zones are Lorenz-atlas values classified
# with the legacy thresholds, so they are comparisons only, never measurements (D-07, Pitfall 9).
TEST_LOCATIONS = [
    # Major cities
    ("New York, USA", 40.7128, -74.0060, 9),
    ("London, UK", 51.5074, -0.1278, 9),
    ("Tokyo, Japan", 35.6762, 139.6503, 8),
    ("Sydney, Australia", -33.8688, 151.2093, 9),
    ("Paris, France", 48.8566, 2.3522, 8),
    ("Berlin, Germany", 52.5200, 13.4050, 8),
    ("Mumbai, India", 19.0760, 72.8777, 8),
    ("São Paulo, Brazil", -23.5505, -46.6333, 9),
    ("Cairo, Egypt", 30.0444, 31.2357, 9),
    ("Cape Town, South Africa", -33.9249, 18.4241, 8),

    # Dark sky locations
    ("Death Valley, USA", 36.5054, -117.0794, 1),
    ("Atacama Desert, Chile", -24.5000, -69.2500, 1),
    ("Teide, Canary Islands", 28.2916, -16.5094, 3),
    ("Mauna Kea, Hawaii", 19.8208, -155.4681, 1),
    ("Namib Desert, Namibia", -24.7500, 15.5000, 1),

    # Remote areas
    ("Antarctica McMurdo", -77.8419, 166.6863, 1),
    ("Greenland Nuuk", 64.1836, -51.7214, 6),
    ("Sahara Desert", 23.4162, 25.6628, 1),
    ("Gobi Desert, Mongolia", 42.5000, 103.5000, 1),
    ("Outback, Australia", -25.0000, 134.0000, 1),

    # Edge cases (the three historical failures are investigated in failure-investigation.json)
    ("Reykjavik, Iceland", 64.1466, -21.9426, 7),
    ("Singapore", 1.3521, 103.8198, 9),
    ("Wellington, NZ", -41.2865, 174.7762, 8),
    ("Anchorage, Alaska", 61.2181, -149.9003, 8),
    ("Ushuaia, Argentina", -54.8019, -68.3030, 7),
]


# ---------------------------------------------------------------------------- inputs

def sha256_path(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def display_path(path):
    path = Path(path).resolve()
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return str(path)


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def read_rows(path):
    with Path(path).open(newline="", encoding="utf-8") as stream:
        return list(csv.DictReader(stream))


def find_manifest(sha256, manifest_dir=RELEASE_MANIFESTS):
    matches = [path for path in sorted(Path(manifest_dir).glob("*.json")) if read_json(path).get("sha256") == sha256]
    if len(matches) != 1:
        raise RecheckError(f"Expected one release manifest with SHA-256 {sha256}, found {len(matches)}")
    return matches[0]


def load_release(path, manifest_path=None, manifest_dir=RELEASE_MANIFESTS):
    """Release binary, its manifest and its profile. The binary must hash to the manifest's SHA-256."""
    path = Path(path)
    try:
        version, count = read_header(path)
    except ReleaseFormatError as error:
        raise RecheckError(f"{path}: {error}") from error
    sha256 = sha256_path(path)
    manifest_path = Path(manifest_path) if manifest_path else find_manifest(sha256, manifest_dir)
    manifest = read_json(manifest_path)
    if manifest.get("sha256") != sha256:
        raise RecheckError(f"{path} does not match the SHA-256 in {manifest_path}")
    if manifest.get("format", {}).get("version") != version or manifest.get("recordCount") != count:
        raise RecheckError(f"{path} header disagrees with {manifest_path}")
    profile = load_profile(manifest["modelVersion"])
    bound = manifest.get("zoneScale", {}).get("implicitUpperBound", profile["implicitUpperBound"])
    if bound != profile["implicitUpperBound"]:
        raise RecheckError(f"{manifest_path}: implicitUpperBound disagrees with profile {manifest['modelVersion']}")
    coverage = manifest["coverage"]
    if coverage.get("rule") != "H3 cell centre latitude":
        raise RecheckError(f"{manifest_path}: unsupported coverage rule {coverage.get('rule')!r}")
    return {"id": manifest["releaseId"], "path": path, "manifestPath": Path(manifest_path), "manifest": manifest,
            "sha256": sha256, "version": version, "count": count, "modelVersion": manifest["modelVersion"],
            "profile": profile, "implicitUpperBound": bound, "coverage": coverage}


# ---------------------------------------------------------------------------- release values

def ladder_zone(r, version):
    """Zone of r on the common declared ladder, compared in the precision the value is held in.

    ASTR v2 stores r as float32 and its zone is the float32 ladder of r (zone_release_format), so a
    stored r is compared with float32 edges, as the release checks do. A v1 release stores radiance;
    its r is the double-precision legacy ratio and is compared with astr_zone.zone_from_ratio.
    """
    if version == 2:
        return int(np.searchsorted(np.asarray(COMPARISON_EDGES, dtype="<f4"), np.float32(r), side="right")) + 1
    return astr_zone.zone_from_ratio(r)


def inside_coverage(release, cell):
    lat, _ = h3.cell_to_latlng(cell)
    coverage = release["coverage"]
    return coverage["latMin"] <= lat <= coverage["latMax"]


def release_value(release, cell):
    """Released value at a cell: stored, implicit Zone 1 inside coverage, or outside coverage."""
    if not inside_coverage(release, cell):
        return {"coverage": "outside", "zone": None, "ladderZone": None, "r": None, "implicit": False}
    record = lookup(release["path"], int(cell, 16))
    if record is None:
        return {"coverage": "inside", "zone": 1, "ladderZone": 1, "r": None,
                "rUpperBound": release["implicitUpperBound"], "implicit": True}
    radiance = float(record["radiance"])
    if release["version"] == 2:
        r = float(record["r"])
    else:
        r = astr_zone.legacy_ratio_from_radiance(radiance)
    return {"coverage": "inside", "zone": int(record["zone"]), "ladderZone": ladder_zone(r, release["version"]),
            "r": r, "radiance": radiance, "implicit": False}


# ---------------------------------------------------------------------------- measured expectations

def kept_stations(rows):
    """Kept readings grouped by res-8 cell. A station's rMeas is the median of its kept readings."""
    grouped = {}
    for row in rows:
        if row["kept"] == "True":
            grouped.setdefault(row["h3"], []).append(row)
    stations = {}
    for cell_id, readings in sorted(grouped.items()):
        ids = sorted(row["readingId"] for row in readings)
        stations[cell_id] = {"h3": cell_id, "readings": len(readings), "firstReadingId": ids[0],
                             "rMeas": median(float(row["rMeas"]) for row in readings),
                             "latlng": h3.cell_to_latlng(cell_id)}
    return stations


def within_match(distance_km, same_cell):
    return same_cell or distance_km <= MATCH_RADIUS_KM


def order_stations(stations):
    """Fixed order: distance, then the station's first readingId."""
    return sorted(stations, key=lambda station: (station["distanceKm"], station["firstReadingId"]))


def station_distances(lat, lon, stations):
    return [{**station, "distanceKm": h3.great_circle_distance((lat, lon), station["latlng"], unit="km")}
            for station in stations.values()]


def measured_expectation(lat, lon, cell, stations):
    near = order_stations([s for s in station_distances(lat, lon, stations) if within_match(s["distanceKm"], s["h3"] == cell)])
    if not near:
        return None
    r = median(station["rMeas"] for station in near)
    return {"r": r, "zone": astr_zone.zone_from_ratio(r), "stations": len(near),
            "readings": sum(station["readings"] for station in near),
            "stationCells": [station["h3"] for station in near],
            "stationDistancesKm": [round(station["distanceKm"], 3) for station in near]}


def nearest_station_km(lat, lon, stations):
    distances = [station["distanceKm"] for station in station_distances(lat, lon, stations)]
    return round(min(distances), 3) if distances else None


def mismatch_tag(investigation):
    """Preregistered rule: tag when local evidence supports it, otherwise cause unconfirmed."""
    if investigation:
        return investigation["conclusion"]["failureTag"]
    return UNCONFIRMED


def mag_difference(released_r, measured_r):
    """Released minus measured zenith brightness in mag/arcsec^2 (positive: release reads darker)."""
    return astr_zone.sqm_from_ratio(released_r) - astr_zone.sqm_from_ratio(measured_r)


# ---------------------------------------------------------------------------- rows

def city_key(name):
    return name.split(",")[0].strip()


def investigation_block(entry, name, primary, releases, row, historical):
    conclusion = entry["conclusion"]
    fixed = bool(conclusion.get("fixableInRebuild"))
    readings = "; ".join(
        f"{release['id']} reads zone {row['releases'][release['id']]['zone']}" for release in releases)
    atlas = row["atlasComparison"]
    atlas_text = f"the atlas comparison ({atlas['label']}) is zone {atlas['zone']}" if atlas else "no atlas comparison"
    if row["kind"] == "measured":
        evidence = f"the measured zone is {row['measured']['zone']}"
    elif row["kind"] == "no-data":
        evidence = "the cell is outside coverage, so there is no release value to judge"
    else:
        evidence = (f"no kept ground station lies within {MATCH_RADIUS_KM:g} km, so this is not an accuracy claim "
                    "and the atlas value is not a measurement")
    if fixed:
        statement = (f"Fixed: the cause ({conclusion['cause']}) is removed in this recheck. {conclusion['fix']} "
                     f"At the landmark cell {readings}; {atlas_text}; {evidence}.")
    else:
        statement = (f"Remains a limit tagged '{conclusion['failureTag']}' (cause: {conclusion['cause']}); "
                     f"rebuilding the release does not establish the cause. At the landmark cell {readings}; "
                     f"{atlas_text}; {evidence}. Uncertainty: {conclusion['uncertainty']}")
    return {"path": INVESTIGATION_LINK, "city": entry["city"], "historicalFailure": city_key(name) in historical,
            "cause": conclusion["cause"], "failureTag": conclusion["failureTag"],
            "outcome": "fixed" if fixed else "limit", "statement": statement,
            "uncertainty": conclusion["uncertainty"]}


def build_row(ref, releases, stations, atlas, investigations, historical):
    name, lat, lon, cell = ref["name"], ref["lat"], ref["lon"], ref["h3"]
    if h3.latlng_to_cell(lat, lon, H3_RESOLUTION) != cell:
        raise RecheckError(f"{name}: pinned cell {cell} does not hold the landmark coordinate")
    values = {release["id"]: release_value(release, cell) for release in releases}
    primary = releases[0]
    coverage = values[primary["id"]]["coverage"]
    measured = measured_expectation(lat, lon, cell, stations) if coverage == "inside" else None
    kind = "no-data" if coverage == "outside" else ("measured" if measured else "atlas-only")
    investigation = investigations.get(city_key(name))
    for release in releases:
        block = values[release["id"]]
        block["exact"] = block["withinOne"] = None
        if block["coverage"] == "outside":
            block["failureTag"] = NO_DATA
        elif measured:
            difference = block["ladderZone"] - measured["zone"]
            block["zoneDifference"] = difference
            block["exact"] = difference == 0
            block["withinOne"] = abs(difference) <= 1
            block["failureTag"] = None if difference == 0 else mismatch_tag(investigation)
            if block["implicit"]:
                block["measuredBelowUpperBound"] = measured["r"] < block["rUpperBound"]
                block["clientConventionMagDifference"] = mag_difference(0.0, measured["r"])
            else:
                block["magDifference"] = mag_difference(block["r"], measured["r"])
        else:
            block["failureTag"] = investigation["conclusion"]["failureTag"] if investigation else None
    expected = atlas.get(name)
    row = {
        "name": name, "landmark": ref.get("landmark"), "lat": lat, "lon": lon, "h3": cell,
        "coverage": coverage, "kind": kind,
        "releases": values,
        "measured": measured,
        "nearestKeptStationKm": nearest_station_km(lat, lon, stations),
        "atlasComparison": None if expected is None else {"zone": expected, "label": ATLAS_LABEL, "source": ATLAS_SOURCE},
        "withinOne": values[primary["id"]]["withinOne"],
        "failureTag": values[primary["id"]]["failureTag"],
    }
    row["investigation"] = (investigation_block(investigation, name, primary, releases, row, historical)
                            if investigation else None)
    return row


# ---------------------------------------------------------------------------- summaries

def mean(values):
    return sum(values) / len(values) if values else None


def rmse(values):
    return math.sqrt(sum(value * value for value in values) / len(values)) if values else None


def accuracy_block(rows, release_id):
    measured = [row for row in rows if row["kind"] == "measured"]
    blocks = [row["releases"][release_id] for row in measured]
    stored = [block for block in blocks if not block["implicit"]]
    implicit = [(block, row) for block, row in zip(blocks, measured) if block["implicit"]]
    client = [block["magDifference"] if not block["implicit"] else block["clientConventionMagDifference"]
              for block in blocks]
    tags = {}
    for block in blocks:
        if block["failureTag"]:
            tags[block["failureTag"]] = tags.get(block["failureTag"], 0) + 1
    n = len(measured)
    result = {
        "releaseId": release_id,
        "comparisonProfile": COMPARISON_PROFILE,
        "measuredCities": n,
        "atlasOnlyCities": sum(row["kind"] == "atlas-only" for row in rows),
        "noDataCities": sum(row["kind"] == "no-data" for row in rows),
        "exactMatches": sum(block["exact"] for block in blocks),
        "withinOneMatches": sum(block["withinOne"] for block in blocks),
        "withinOneShare": (sum(block["withinOne"] for block in blocks) / n) if n else None,
        "pointPrediction": {
            "rule": "Stored cells only: released r (float32 for ASTR v2, legacy ratio for v1) against measured r.",
            "cells": len(stored),
            "meanMagDifference": mean([block["magDifference"] for block in stored]),
            "rmseMagDifference": rmse([block["magDifference"] for block in stored]),
        },
        "implicitInterval": {
            "rule": "Absent cells inside coverage certify only r below the release's implicitUpperBound.",
            "cells": len(implicit),
            "measuredBelowUpperBound": sum(block["measuredBelowUpperBound"] for block, _ in implicit),
            "zoneOneMatches": sum(row["measured"]["zone"] == 1 for _, row in implicit),
        },
        "clientConvention": {
            "rule": "All measured cells, absent cells read as r = 0 (the sky verdict's convention).",
            "cells": len(client),
            "meanMagDifference": mean(client),
            "rmseMagDifference": rmse(client),
        },
        "citiesByFailureTag": dict(sorted(tags.items())),
        "magnitudeConvention": "released minus measured zenith brightness, mag/arcsec^2",
    }
    if n == 0:
        result["note"] = (f"No reference place has a kept ground station within {MATCH_RADIUS_KM:g} km, "
                          "so no accuracy figure is reported for the 25 places.")
    return result


def atlas_summary(rows, releases, phase2):
    inside = [row for row in rows if row["coverage"] == "inside" and row["atlasComparison"]]
    per_release = []
    for release in releases:
        pairs = [(row["releases"][release["id"]]["ladderZone"], row["atlasComparison"]["zone"]) for row in inside]
        per_release.append({"releaseId": release["id"], "places": len(pairs),
                            "sameZone": sum(a == b for a, b in pairs),
                            "withinOneZone": sum(abs(a - b) <= 1 for a, b in pairs)})
    return {
        "note": (f"{ATLAS_LABEL}: Lorenz-atlas expectations classified with the legacy radiance thresholds, compared "
                 f"with each release's zone on the common {COMPARISON_PROFILE} ladder at the landmark cells. This is "
                 "not accuracy: atlas values are model output, not measurements, and some Phase 2 expectations were "
                 "edited to match the data (Pitfall 9)."),
        "phase2": phase2,
        "releases": per_release,
    }


def historical_summary(rows, releases):
    summary = []
    for row in rows:
        investigation = row["investigation"]
        if investigation and investigation["historicalFailure"]:
            summary.append({
                "name": row["name"], "kind": row["kind"], "investigation": investigation["path"],
                "outcome": investigation["outcome"], "failureTag": investigation["failureTag"],
                "releases": {r["id"]: {"zone": row["releases"][r["id"]]["zone"],
                                        "ladderZone": row["releases"][r["id"]]["ladderZone"]} for r in releases},
                "atlasComparisonZone": row["atlasComparison"]["zone"] if row["atlasComparison"] else None,
                "statement": investigation["statement"],
            })
    return summary


def release_provenance(release):
    entry = {"id": release["id"], "path": display_path(release["path"]), "manifest": display_path(release["manifestPath"]),
             "sha256": release["sha256"], "encodingVersion": release["version"], "recordCount": release["count"],
             "modelVersion": release["modelVersion"], "implicitUpperBound": release["implicitUpperBound"]}
    if release["id"] != LEGACY_RELEASE_ID:
        vnl = release["manifest"].get("sources", {}).get("vnl")
        if vnl:
            entry["source"] = {key: vnl[key] for key in ("name", "year", "sha256") if key in vnl}
    return entry


# ---------------------------------------------------------------------------- ground evidence

def ground_evidence():
    """Links and copies (not recomputes) the current station-level results and the claim scope."""
    report, bench, near = (read_json(path) for path in EVIDENCE_FILES)
    for doc, path in ((report, CALIBRATION_REPORT), (bench, COMPARATOR_BENCHMARK)):
        if doc.get("preregistrationVersion") != 2:
            raise RecheckError(f"{display_path(path)} is not preregistration version 2")

    def metrics(values):
        return {key: values[key] for key in METRIC_KEYS}

    steps = {step["name"]: step for step in near["decomposition"]}

    def step(name, description):
        found = steps[name]
        if found["status"] != "measured":
            return {"step": found["step"], "status": found["status"], "description": description}
        return {"step": found["step"], "status": "measured", "description": description, **metrics(found["heldOut130"])}

    adoption = report["adoption"]
    dark = report["darkEdgeStats"]
    decision = report["scaleDecision"]
    limits = near["measuredLimits"]
    common = bench["commonStationComparison"]
    layers = {key: layer["status"] for key, layer in sorted(bench["layers"].items())}
    unavailable = [key for key, status in layers.items() if status == "numeric benchmark unavailable"]
    scope = [
        (f"Calibrated candidate: {'adopted' if adoption['adopted'] else 'not adopted'}"
         + (f" (failed: {', '.join(adoption['failedConditions'])})" if adoption["failedConditions"] else "")
         + f"; releases use the {adoption['chain']} chain, so the candidate's scores describe an unreleased model."),
        (f"Released chain ({near['chain']['chain']}): measured limits "
         + ("meet" if limits["meetsTargets"] else "do not meet")
         + f" the targets (|bias| <= {limits['targets']['absBias']} mag, RMSE <= {limits['targets']['rmse']} mag); "
         + f"bands {', '.join(limits['notValidatedBands'])} are not validated."),
        (f"Dark edge: the {decision['profile']} profile is kept; a finer dark split is not supported "
         f"(failed: {', '.join(dark['failedConditions'])})."),
        ("Comparator maps: " + ("a comparative claim is supported" if bench["comparativeClaimSupported"]
                                else "no comparative claim is supported")
         + (f"; no numeric benchmark for {', '.join(unavailable)}" if unavailable else "") + "."),
    ]
    return {
        "note": ("Station-level ground results copied from the files below, not recomputed. They describe the "
                 "calibration report's held-out stations, not the 25 reference places."),
        "calibrationReport": {
            "path": display_path(CALIBRATION_REPORT), "sha256": sha256_path(CALIBRATION_REPORT),
            "preregistrationVersion": report["preregistrationVersion"],
            "darkEdgeVerdict": {"profile": decision["profile"], "groupsBelow": dark["groupsBelow"],
                                "groupsAbove": dark["groupsAbove"], "ambiguous": dark["ambiguous"],
                                "failedConditions": dark["failedConditions"],
                                "decisionReasons": decision["decisionReasons"]},
            "adoption": {"adopted": adoption["adopted"], "chain": adoption["chain"],
                         "failedConditions": adoption["failedConditions"]},
            "notValidatedBands": report["notValidatedBands"],
        },
        "comparatorBenchmark": {
            "path": display_path(COMPARATOR_BENCHMARK), "sha256": sha256_path(COMPARATOR_BENCHMARK),
            "preregistrationVersion": bench["preregistrationVersion"],
            "commonStation": {"calibratedCandidate": metrics(common["candidate"]),
                              "shippedLegacyField": metrics(common["legacy"])},
            "comparativeClaimSupported": bench["comparativeClaimSupported"],
            "layers": layers,
        },
        "releasedChainEvaluation": {
            "path": display_path(NEARFIELD_EVALUATION), "sha256": sha256_path(NEARFIELD_EVALUATION),
            "chain": near["chain"]["chain"], "modelVersion": near["chain"]["modelVersion"],
            "sample": {"heldOutStations": near["sample"]["heldOutStations"],
                       "heldOutGroups": near["sample"]["heldOutGroups"]},
            "audited": {
                "continuousModel": step("nearField", "Release field with r unrounded, before float32 storage and sparse omission."),
                "serializedDataset": step("quantization", "r rounded to float32 as stored in ASTR v2. The release omits cells below the sparse edge; those are only known to lie below 0.32."),
                "clientConvention": step("sparseOmission", "Omitted cells scored as r = 0, the sky verdict's convention. This is the release as the app reads it."),
            },
            "measuredLimits": {"field": limits["field"], "meetsTargets": limits["meetsTargets"],
                               "targets": limits["targets"], "interval95": limits["interval95"],
                               "notValidatedBands": limits["notValidatedBands"]},
            "magnitudeConvention": "errors in observed SQM magnitudes",
        },
        "claimScope": scope,
    }


# ---------------------------------------------------------------------------- archived-file guard

def _strings(value):
    if isinstance(value, str):
        yield value
    elif isinstance(value, dict):
        for item in value.values():
            yield from _strings(item)
    elif isinstance(value, list):
        for item in value:
            yield from _strings(item)


def archived_references(releases, evidence_files, extra=()):
    """Strings that name archived or removed inputs; none may appear in the output.

    Owner decisions 2026-12-10 ("Drop the 2024 map entirely", "Drop the links"): the recheck links
    only the current reports and identifies the shipped legacy release by manifest path and SHA-256.
    The strings are read from the manifests and reports themselves, so this file names none of them.
    """
    found = set(extra)
    for release in releases:
        manifest = release["manifest"]
        found.update(_strings((manifest.get("calibration") or {}).get("supersededReport")))
        if release["id"] == LEGACY_RELEASE_ID:
            found.update(_strings(manifest.get("sources")))
    for path in evidence_files:
        doc = read_json(path)
        for key in ("supersedes", "previousVintage"):
            block = doc.get(key)
            if isinstance(block, dict) and isinstance(block.get("report"), dict):
                found.update(_strings(block["report"]))
    return sorted(value for value in found if value)


def assert_no_archived_references(text, forbidden):
    leaked = [value for value in forbidden if value in text]
    if leaked:
        raise RecheckError(f"Output names archived or removed inputs: {leaked}")


# ---------------------------------------------------------------------------- parity

def command_status(exit_code, *, ran):
    if not ran:
        return "not run"
    return "passed" if exit_code == 0 else "failed"


def parity_block(results):
    commands = []
    for spec in PARITY_COMMANDS:
        result = (results or {}).get(spec["name"])
        if result is None:
            commands.append({"name": spec["name"], "command": spec["command"], "exitCode": None,
                             "status": "not run", "ranOn": None, "summary": None})
        else:
            commands.append({"name": spec["name"], "command": spec["command"], "exitCode": result["exitCode"],
                             "status": command_status(result["exitCode"], ran=result["ran"]),
                             "ranOn": result["ranOn"], "summary": result["summary"]})
    return {"note": PARITY_NOTE, "vectors": VECTOR_FIXTURE,
            "vectorsSha256": sha256_path(ROOT / VECTOR_FIXTURE) if results else None,
            "commands": commands}


def run_parity(timeout=1800):
    """Runs the parity commands. No package is installed: npx runs with --no-install."""
    results = {}
    today = date.today().isoformat()
    for spec in PARITY_COMMANDS:
        with tempfile.TemporaryDirectory() as scratch:
            exit_code, output, ran = 0, "", True
            for argv in spec["steps"]:
                argv = [arg.replace(TEMP, scratch) for arg in argv]
                try:
                    done = subprocess.run(argv, cwd=ROOT / spec["cwd"], capture_output=True, text=True, timeout=timeout)
                except FileNotFoundError as error:
                    exit_code, output, ran = None, str(error), False
                    break
                except subprocess.TimeoutExpired:
                    exit_code, output = -1, f"timed out after {timeout} s"
                    break
                output = (done.stdout + done.stderr).replace(scratch, TEMP)
                exit_code = done.returncode
                if exit_code != 0:
                    break
        lines = [line.strip() for line in output.splitlines() if line.strip()]
        results[spec["name"]] = {"exitCode": exit_code, "ran": ran, "ranOn": today,
                                 "summary": (lines[-1][:240] if lines else "(no output)")}
        print(f"parity {spec['name']}: {command_status(exit_code, ran=ran)} (exit {exit_code})")
    return results


# ---------------------------------------------------------------------------- document

def build_recheck(releases, reference_rows, stations, atlas, investigations, *, created_on, parity,
                  inputs, evidence, historical=HISTORICAL_FAILURES, phase2=None):
    if not releases:
        raise RecheckError("At least one release is required")
    rows = [build_row(ref, releases, stations, atlas, investigations, historical) for ref in reference_rows]
    doc = {
        "artifact": "recheck-25",
        "requirement": "ZREL-02",
        "provenance": {
            "createdOn": created_on,
            "script": "scripts/validate_zones_db.py",
            "releases": [release_provenance(release) for release in releases],
            "releaseUnderTest": releases[0]["id"],
            "inputs": inputs,
            "match": {"radiusKm": MATCH_RADIUS_KM, "resolution": H3_RESOLUTION, "reason": MATCH_RADIUS_REASON,
                      "stationRule": "kept readings grouped by res-8 cell; station rMeas is the median of its readings; "
                                     "a place's measured r is the median over the matched stations",
                      "order": "stations by distance, then readingId"},
            "comparisonProfile": {"id": COMPARISON_PROFILE, "edges": list(COMPARISON_EDGES),
                                  "rule": "edges lower-inclusive (astr_zone.zone_from_ratio); a stored ASTR v2 r "
                                          "is compared in float32, as the release checks do"},
            "kinds": {"measured": "a kept ground station within the match radius",
                      "atlas-only": "inside coverage, no kept station within the match radius; excluded from accuracy",
                      "no-data": "cell centre outside the release's coverage; never read as Zone 1"},
        },
        "rows": rows,
        "accuracy": [accuracy_block(rows, release["id"]) for release in releases],
        "historicalFailures": historical_summary(rows, releases),
        "atlasComparisonSummary": atlas_summary(rows, releases, phase2),
        "parity": parity,
    }
    if evidence is not None:
        doc["groundEvidence"] = evidence
    return doc


def render(doc):
    return json.dumps(doc, indent=2, ensure_ascii=False) + "\n"


def default_context():
    reference = read_json(REFERENCE)
    investigation = read_json(INVESTIGATION)
    atlas_doc = read_json(ATLAS)
    readings = read_rows(TREATED)
    kept = [row for row in readings if row["kept"] == "True"]
    atlas_rows = atlas_doc["rows"]
    removed_inputs = [doc["provenance"].get("vnlSha256") for doc in (reference, investigation)]
    return {
        "reference": reference["rows"],
        "readings": readings,
        "atlas": {row["name"]: row["expected"] for row in atlas_rows},
        "phase2": {"places": len(atlas_rows), "sameZone": sum(row["expected"] == row["got"] for row in atlas_rows),
                   "source": ATLAS_SOURCE,
                   "note": "Phase 2 run on the legacy release at the previous test coordinates."},
        "investigations": {entry["city"]: entry for entry in investigation["entries"]},
        "historical": HISTORICAL_FAILURES,
        "inputs": {
            "referenceLocations": {"path": display_path(REFERENCE), "sha256": sha256_path(REFERENCE)},
            "groundTreated": {"path": display_path(TREATED), "sha256": sha256_path(TREATED),
                              "keptReadings": len(kept), "keptStations": len({row["h3"] for row in kept})},
            "failureInvestigation": {"path": display_path(INVESTIGATION), "sha256": sha256_path(INVESTIGATION)},
            "atlasComparison": {"path": display_path(ATLAS), "sha256": sha256_path(ATLAS)},
        },
        "evidence": ground_evidence(),
        "evidenceFiles": EVIDENCE_FILES,
        "removedInputs": [value for value in removed_inputs if value],
    }


def parse_release(value):
    path, _, manifest = value.partition("=")
    return Path(path), (Path(manifest) if manifest else None)


def main(argv=None, context=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--release", action="append", default=[], metavar="PATH[=MANIFEST]",
                        help="Release binary, optionally with its manifest; repeatable. The first is the release "
                             "under test. Without =MANIFEST the manifest is found by SHA-256.")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--check", action="store_true", help="Rebuild and compare with --out byte for byte.")
    parser.add_argument("--run-parity", action="store_true", help="Run the formula-parity commands and record them.")
    parser.add_argument("--created-on", help="Date recorded in the output (default today).")
    args = parser.parse_args(argv)
    if args.check and args.run_parity:
        parser.error("--check carries the committed parity record; do not combine it with --run-parity")
    existing_text = args.out.read_text(encoding="utf-8") if args.out.exists() else None
    existing = json.loads(existing_text) if existing_text else None
    if args.check and existing is None:
        print(f"{args.out} does not exist", file=sys.stderr)
        return 1
    try:
        if args.release:
            pairs = [parse_release(value) for value in args.release]
        elif existing:
            pairs = [(ROOT / r["path"] if not Path(r["path"]).is_absolute() else Path(r["path"]),
                      ROOT / r["manifest"] if not Path(r["manifest"]).is_absolute() else Path(r["manifest"]))
                     for r in existing["provenance"]["releases"]]
        else:
            parser.error("--release is required when --out does not exist yet")
        releases = [load_release(path, manifest) for path, manifest in pairs]
        ctx = default_context() if context is None else context
        if args.check:
            created_on, parity = existing["provenance"]["createdOn"], existing["parity"]
        else:
            created_on = args.created_on or date.today().isoformat()
            if args.run_parity:
                parity = parity_block(run_parity())
            else:
                parity = existing["parity"] if existing else parity_block(None)
        doc = build_recheck(releases, ctx["reference"], kept_stations(ctx["readings"]), ctx["atlas"],
                            ctx["investigations"], created_on=created_on, parity=parity, inputs=ctx["inputs"],
                            evidence=ctx["evidence"], historical=ctx["historical"], phase2=ctx.get("phase2"))
        text = render(doc)
        forbidden = archived_references(releases, ctx.get("evidenceFiles", ()), ctx.get("removedInputs", ()))
        assert_no_archived_references(text, forbidden)
    except (RecheckError, OSError, KeyError) as error:
        print(f"recheck failed: {error}", file=sys.stderr)
        return 2
    kinds = {kind: sum(row["kind"] == kind for row in doc["rows"]) for kind in ("measured", "atlas-only", "no-data")}
    print(f"rows {len(doc['rows'])}: " + ", ".join(f"{kind} {count}" for kind, count in kinds.items()))
    for block in doc["accuracy"]:
        share = block["withinOneShare"]
        print(f"accuracy {block['releaseId']}: measured {block['measuredCities']}, exact {block['exactMatches']}, "
              f"within one {block['withinOneMatches']}" + (f" ({share:.3f})" if share is not None else " (no figure)"))
    if args.check:
        if text != existing_text:
            print(f"DIFFERS from {args.out}", file=sys.stderr)
            return 1
        print(f"identical to {args.out}")
        return 0
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(text, encoding="utf-8")
    print(f"wrote {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
