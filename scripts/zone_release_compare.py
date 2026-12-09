#!/usr/bin/env python3
"""Prepare a bounded equivalence sample and optionally verify the legacy object."""

import argparse
from collections import Counter
from datetime import datetime, timezone
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import random

import h3
import numpy as np
import requests

from zone_release_format import open_records, sha256_file

ROOT = Path(__file__).resolve().parents[1]
RELEASE = ROOT / "data/zones/zones.db"
MANIFEST = ROOT / "docs/data/zones/releases/legacy-unversioned.json"
EVIDENCE = ROOT / "docs/data/zones/d1-r2-comparison.json"
BASE = "https://astr-zones.astr-vansh-fyi.workers.dev"
MAX_REQUESTS = 500
SPOT_COUNT = 25
MAX_COMPARE_COVERED = 199
RELEASE_ID = "legacy-unversioned"


def write_json(path, document):
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def is_present(keys, cell):
    value = int(cell, 16)
    i = int(np.searchsorted(keys, np.uint64(value)))
    return i < len(keys) and int(keys[i]) == value


def strata_sample(records, coverage, seed):
    rng = random.Random(seed)
    keys = np.ascontiguousarray(records["h3"])

    def inside(cell):
        lat, _ = h3.cell_to_latlng(cell)
        return coverage["latMin"] <= lat <= coverage["latMax"]

    rows = []
    populated_zones = int(np.count_nonzero(np.bincount(records["zone"], minlength=10)[1:]))
    per_zone = min(22, (MAX_COMPARE_COVERED - 20) // max(1, populated_zones))
    for zone in range(1, 10):
        candidates = np.flatnonzero(records["zone"] == zone)
        for i in rng.sample(range(len(candidates)), min(per_zone, len(candidates))):
            record = records[candidates[i]]
            cell = format(int(record["h3"]), "x")
            if not inside(cell) or h3.get_resolution(cell) != 8:
                raise ValueError(f"Stored cell {cell} is inconsistent with release coverage")
            rows.append({"h3": cell, "kind": f"stored-{zone}", "radiance": float(record["radiance"]),
                         "sqm": float(record["sqm"])})

    seen = set()
    absent = []
    for index in rng.sample(range(len(keys)), min(40_000, len(keys))):
        parent = format(int(keys[index]), "x")
        for cell in sorted(h3.grid_ring(parent, 1)):
            if cell in seen or is_present(keys, cell) or not inside(cell):
                continue
            seen.add(cell)
            neighbours = h3.grid_ring(cell, 1)
            if len(neighbours) == 6 and all(is_present(keys, peer) and inside(peer) for peer in neighbours):
                absent.append({"h3": cell, "kind": "absent"})
                if len(absent) == 20:
                    break
        if len(absent) == 20:
            break
    if len(absent) != 20:
        raise ValueError(f"Found {len(absent)} of the required 20 interior gaps")
    rows.extend(absent)
    for lon in (-144, -72, 0, 72, 144):
        cell = h3.latlng_to_cell(-85, lon, 8)
        if inside(cell):
            raise ValueError("Outside test locations fall inside the release coverage")
        rows.append({"h3": cell, "kind": "outside"})
    return rows


def compare_pair(row, bare_status, bare, versioned_status, versioned):
    cell = row["h3"]
    if versioned_status != 200 or versioned.get("release") != RELEASE_ID or versioned.get("schemaVersion") != 2 \
            or versioned.get("h3") != cell or versioned.get("modelVersion") != "astr-zone-legacy-thresholds-2":
        return "mismatch"
    if row["kind"] == "outside":
        return "equal" if (bare_status == 404 and bare.get("reason") == "outside_coverage" and bare.get("h3") == cell
                           and versioned.get("coverage") == "outside" and versioned.get("implicit") is False
                           and all(field in versioned and versioned[field] is None for field in ("r", "zone", "radiance", "sqm"))) else "mismatch"
    if bare_status != 200 or bare.get("h3") != cell or versioned.get("coverage") != "inside":
        return "mismatch"
    if row["kind"] == "absent":
        return "equal" if (bare.get("implicit") is True and bare.get("bortle") == 1
                           and bare.get("ratio") == 0 and bare.get("sqm") == 22
                           and versioned.get("implicit") is True and versioned.get("zone") == 1
                           and versioned.get("rUpperBound") == 0.32
                           and all(field in versioned and versioned[field] is None for field in ("r", "radiance", "sqm"))) else "mismatch"
    if versioned.get("implicit") is not False or "r" not in versioned or versioned["r"] is not None:
        return "mismatch"
    zone = int(row["kind"].split("-")[1])
    if bare.get("bortle") != zone or versioned.get("zone") != zone:
        return "mismatch"
    halfway = False
    for local_field, old_field, new_field, precision in (("radiance", "ratio", "radiance", 4), ("sqm", "sqm", "sqm", 2)):
        raw = row[local_field]
        expected = js_round(raw, 2)
        old_value, new_value = bare.get(old_field), versioned.get(new_field)
        if new_value != js_round(raw, precision):
            return "mismatch"
        if old_value == expected:
            continue
        centre = (math.floor(raw * 100) + 0.5) / 100
        neighbours = {math.floor(raw * 100) / 100, (math.floor(raw * 100) + 1) / 100}
        float32_ulp = abs(float(np.spacing(np.float32(raw))))
        if abs(centre - raw) <= float32_ulp / 2 and old_value in neighbours:
            halfway = True
        else:
            return "mismatch"
    return "halfway" if halfway else "equal"


def js_round(value, places):
    factor = 10 ** places
    return math.floor(value * factor + 0.5) / factor


def compare(session, base_url, rows, max_requests=MAX_REQUESTS, confirm=False):
    if not confirm:
        raise ValueError("Production comparison requires --confirm")
    if max_requests < 1 or max_requests > MAX_REQUESTS:
        raise ValueError("Request cap must be within 1–500")
    covered = sum(row["kind"] != "outside" for row in rows)
    if covered > MAX_COMPARE_COVERED or len(rows) * 2 > max_requests:
        raise ValueError("The sample exceeds the request cap")
    report = {"counts": {"workerRequests": 0, "classB": 0, "d1RowReadsUpperBound": 0},
              "mismatches": [], "halfway": [], "equal": 0}
    for row in rows:
        url = f"{base_url.rstrip('/')}/zone/{row['h3']}"
        try:
            report["counts"]["workerRequests"] += 1
            if row["kind"] != "outside":
                report["counts"]["d1RowReadsUpperBound"] += 1
            bare = session.get(url, timeout=15, allow_redirects=False)
            report["counts"]["workerRequests"] += 1
            if row["kind"] != "outside":
                report["counts"]["classB"] += 1
            versioned = session.get(url, params={"schema": "2", "release": RELEASE_ID},
                                    timeout=15, allow_redirects=False)
            first, second = bare.json(), versioned.json()
            if not isinstance(first, dict) or not isinstance(second, dict):
                raise ValueError("Invalid response shape")
            outcome = compare_pair(row, bare.status_code, first, versioned.status_code, second)
            if outcome == "equal":
                report["equal"] += 1
            else:
                report["halfway" if outcome == "halfway" else "mismatches"].append({
                    "h3": row["h3"], "bare": first, "schema2": second,
                    "status": [bare.status_code, versioned.status_code],
                })
        except (requests.RequestException, ValueError) as error:
            report["mismatches"].append({"h3": row["h3"], "error": type(error).__name__})
            break
    report["verdict"] = "identical" if report["equal"] == len(rows) else "different"
    return report


def spot_check(session, base_url, report, max_requests):
    if report["verdict"] != "identical" or "spotCheck" in report:
        raise ValueError("Spot check requires a successful comparison and can run once")
    if report["counts"]["workerRequests"] + SPOT_COUNT > max_requests:
        raise ValueError("Spot check would exceed the Worker request cap")
    if report["counts"]["classB"] + SPOT_COUNT + 2 > 226:
        raise ValueError("Spot check would exceed the R2 request cap")
    rng = random.Random(report["seed"])
    rows = rng.sample(report["sample"], min(SPOT_COUNT, len(report["sample"])))
    failures = []
    for row in rows:
        cell = row["h3"]
        expected_status = 200
        if row["kind"] == "outside":
            expected_status = 404
            expected = {"h3": cell, "reason": "outside_coverage"}
        elif row["kind"] == "absent":
            expected = {"h3": cell, "bortle": 1, "implicit": True, "ratio": 0, "sqm": 22}
        else:
            expected = {"h3": cell, "bortle": int(row["kind"].split("-")[1]),
                        "ratio": js_round(row["radiance"], 2), "sqm": js_round(row["sqm"], 2)}
        report["counts"]["workerRequests"] += 1
        report["counts"]["classB"] += row["kind"] != "outside"
        try:
            response = session.get(f"{base_url.rstrip('/')}/zone/{cell}", timeout=15, allow_redirects=False)
            if response.status_code != expected_status or response.json() != expected:
                failures.append(cell)
        except (requests.RequestException, ValueError):
            failures.append(cell)
            break
    report["spotCheck"] = {"status": "failed" if failures else "passed", "mismatches": failures}
    return report


def verify_object(s3, bucket, key, expected_size, expected_hash):
    metadata = s3.head_object(Bucket=bucket, Key=key)
    if metadata["ContentLength"] != expected_size:
        raise ValueError("Unexpected object size at HEAD")
    etag = metadata["ETag"]
    response = s3.get_object(Bucket=bucket, Key=key, IfMatch=etag)
    checksum = sha256()
    size = 0
    body = response["Body"]
    try:
        for chunk in body.iter_chunks(chunk_size=1024 * 1024):
            checksum.update(chunk)
            size += len(chunk)
            if size > expected_size:
                raise ValueError("Stream exceeded manifest size")
    finally:
        body.close()
    if response.get("ETag") != etag or size != expected_size or checksum.hexdigest() != expected_hash:
        raise ValueError("Object version, size or SHA-256 does not match the manifest")
    return etag.strip('"')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("sample", "compare", "verify-object", "record"))
    parser.add_argument("--sample", type=Path, default=ROOT / "data/zones/d1-r2-sample.json")
    parser.add_argument("--evidence", type=Path, default=EVIDENCE)
    parser.add_argument("--seed", type=int, default=14012)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--confirm", action="store_true")
    parser.add_argument("--spot", action="store_true")
    parser.add_argument("--base-url", default=BASE)
    parser.add_argument("--max-requests", type=int, default=MAX_REQUESTS)
    parser.add_argument("--worker-before")
    parser.add_argument("--worker-after")
    args = parser.parse_args()

    try:
        manifest = json.loads(MANIFEST.read_text())
        if args.command == "sample":
            if sha256_file(RELEASE) != manifest["sha256"]:
                raise ValueError("Legacy artifact hash mismatch")
            rows = strata_sample(open_records(RELEASE), manifest["coverage"], args.seed)
            write_json(args.sample, {"seed": args.seed, "sample": rows, "sha256": manifest["sha256"]})
        elif args.command == "verify-object":
            if not args.confirm or args.dry_run:
                raise ValueError("Object verification requires --confirm and sends two R2 requests")
            import boto3

            account, key, secret = (os.environ[name] for name in (
                "R2_ACCOUNT_ID", "R2_ACCESS_KEY_ID", "R2_SECRET_ACCESS_KEY",
            ))
            client = boto3.client(
                "s3", endpoint_url=f"https://{account}.r2.cloudflarestorage.com", region_name="auto",
                aws_access_key_id=key, aws_secret_access_key=secret,
            )
            print(verify_object(client, "astr-zones", "zones.db", manifest["byteSize"], manifest["sha256"]))
        elif args.command == "record":
            evidence = json.loads(args.evidence.read_text())
            if not args.worker_before:
                raise ValueError("Recording requires the previous Worker version ID")
            evidence["workerVersions"] = {"before": args.worker_before, "after": args.worker_after}
            write_json(args.evidence, evidence)
        else:
            sample = json.loads(args.sample.read_text())
            if sample["sha256"] != manifest["sha256"]:
                raise ValueError("Sample does not match the release")
            rows = sample["sample"]
            covered = sum(row["kind"] != "outside" for row in rows)
            if covered > MAX_COMPARE_COVERED or len(rows) * 2 > args.max_requests or args.max_requests > MAX_REQUESTS:
                raise ValueError("The sample exceeds the request cap")
            if len({row["h3"] for row in rows}) != len(rows) or not all(
                h3.is_valid_cell(row["h3"]) and h3.get_resolution(row["h3"]) == 8 for row in rows
            ):
                raise ValueError("Sample contains duplicate or invalid H3 cells")
            if args.dry_run:
                print(dict(sorted(Counter(row["kind"] for row in rows).items())))
                print(f"Planned {2 * len(rows)} Worker requests; at most {covered} comparison R2 reads")
                print(f"Cutover allowance: {SPOT_COUNT} spot requests and 2 object requests")
                return
            if args.spot:
                if not args.confirm:
                    raise ValueError("Spot checks require --confirm")
                report = json.loads(args.evidence.read_text())
                with requests.Session() as session:
                    report = spot_check(session, args.base_url, report, args.max_requests)
                write_json(args.evidence, report)
                if report["spotCheck"]["status"] != "passed":
                    raise SystemExit(1)
                print("Spot check passed")
                return
            with requests.Session() as session:
                report = compare(session, args.base_url, rows, args.max_requests, args.confirm)
            write_json(args.evidence, {**sample, **report, "recordedAt": datetime.now(timezone.utc).isoformat()})
            print(report["verdict"])
            if report["verdict"] != "identical":
                raise SystemExit(1)
    except (OSError, ValueError, KeyError) as error:
        parser.exit(2, f"{error}\n")


if __name__ == "__main__":
    main()
