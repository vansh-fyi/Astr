#!/usr/bin/env python3
"""Upload, verify, activate and rehearse rollback of a zone release within a hard budget.

Step order (D-14, D-15):
    local preconditions and preflight tests
    upload -> verify the stored object -> write the etag into the bundle and manifest
    -> store the manifest -> register the bundle -> vitest
    -> deploy forward  -> verify
    -> deploy back     -> verify
    -> deploy forward  -> verify
    -> commit the pointer in wrangler.toml and write the evidence

Every production request is counted against caps before it is sent. Any failure
stops the run before the next deploy. If a deploy already happened, the Worker
is rolled back to the version recorded at the start, so the live pointer stays
on the last compatible release.

Only two URL shapes are ever built: /zone/<cell> lookups and headers-only
HEAD /download checks. The health and stats routes are never called.

    python zone_release_rehearsal.py --dry-run
    python zone_release_rehearsal.py --confirm
"""

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import random
import re
import statistics
import subprocess
import sys
import time

import h3
import numpy as np

from upload_to_r2 import (UploadInterrupted, UploadRefused, VerificationFailed, get_file_md5, get_file_sha256,
                          plan_upload, put_manifest, redact, release_keys, upload_release, verify_release)
from zone_release_format import lookup, open_records

ROOT = Path(__file__).resolve().parents[1]
BASE_URL = "https://astr-zones.astr-vansh-fyi.workers.dev"
BUCKET = "astr-zones"
RELEASE_ID = "zr-20261210-legacy-1"
PREVIOUS_ID = "legacy-unversioned"
SEED = 14017
PROPAGATION_WAIT = 150
LIST_POLLS = 8
LIST_POLL_WAIT = 20
PROBES_MAX = 5
PROBES_NEEDED = 3
PROBE_WAIT = 30
TIMEOUT = 20
STORED_ZONES = range(2, 10)
OUTSIDE_LONGITUDES = (-144, 0)
PROBE_LONGITUDES = (-72, 72, 144)
UUID = r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"


class RehearsalStopped(Exception):
    """A step failed. The run stopped without flipping further."""

    def __init__(self, step, reason):
        super().__init__(f"{step}: {reason}")
        self.step = step
        self.reason = reason


class BudgetExceeded(Exception):
    """A request would pass its cap. It was not sent."""


class Budget:
    """Counts production operations and refuses any that would pass a cap."""

    def __init__(self, caps):
        self.caps = dict(caps)
        self.used = {name: 0 for name in caps}

    def spend(self, **amounts):
        for name, amount in amounts.items():
            if self.used[name] + amount > self.caps[name]:
                raise BudgetExceeded(f"{name} would reach {self.used[name] + amount}, over the cap {self.caps[name]}")
        for name, amount in amounts.items():
            self.used[name] += amount


@dataclass
class Paths:
    root: Path
    release_id: str = RELEASE_ID
    previous_id: str = PREVIOUS_ID

    def _r(self, relative):
        return self.root / relative

    @property
    def manifest(self):
        return self._r(f"docs/data/zones/releases/{self.release_id}.json")

    @property
    def binary(self):
        return self._r(f"data/zones/releases/{self.release_id}/zones.bin")

    @property
    def bundle(self):
        return self._r(f"cloudflare/releases/{self.release_id}")

    @property
    def previous_manifest(self):
        return self._r(f"docs/data/zones/releases/{self.previous_id}.json")

    @property
    def previous_binary(self):
        if self.previous_id == "legacy-unversioned":
            return self._r("data/zones/zones.db")
        return self._r(f"data/zones/releases/{self.previous_id}/zones.bin")

    @property
    def previous_bundle(self):
        return self._r(f"cloudflare/releases/{self.previous_id}")

    cloudflare = property(lambda self: self._r("cloudflare"))
    index_js = property(lambda self: self._r("cloudflare/releases/index.js"))
    wrangler_toml = property(lambda self: self._r("cloudflare/wrangler.toml"))
    evidence = property(lambda self: self._r("docs/data/zones/rehearsal.json"))
    budget = property(lambda self: self._r("docs/data/zones/free-tier-budget.json"))
    contract = property(lambda self: self._r("docs/data/zones/schema-2-contract.json"))
    pilot = property(lambda self: self._r("docs/data/zones/build-pilot.json"))
    calibration_report = property(lambda self: self._r("docs/data/zones/calibration-report.json"))


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def write_json(path, document):
    temporary = Path(str(path) + ".tmp")
    temporary.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def sha256_bytes(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def default_caps(paths):
    budget = read_json(paths.budget)["stepBudgets"]
    rehearsal, upload = budget["activationRehearsal"], budget["uploadAndVerify"]
    return {"workerRequests": rehearsal["workerRequests"], "classB": rehearsal["classB"],
            "deploys": rehearsal["deploys"], "classA": upload["classA"], "classBObject": upload["classB"]}


# ---------------------------------------------------------------------------
# Preconditions (local only)
# ---------------------------------------------------------------------------

def check_preconditions(paths, caps, *, hash_binaries=True):
    """Approved pilot, immutable selected profile and matching hashes before any upload."""
    failures = []

    def require(condition, message):
        if not condition:
            failures.append(message)

    manifest = read_json(paths.manifest)
    pilot = read_json(paths.pilot)
    contract = read_json(paths.contract)
    report = read_json(paths.calibration_report)
    bundle = read_json(paths.bundle / "release.json")
    previous_manifest = read_json(paths.previous_manifest)
    previous_bundle = read_json(paths.previous_bundle / "release.json")
    budget = default_caps(paths)
    model = manifest["modelVersion"]
    profile = contract["models"].get(model)
    scale = manifest["zoneScale"]
    checks = manifest["checks"]

    require(manifest["releaseId"] == paths.release_id, "manifest release id")
    require(manifest["r2Key"] == release_keys(paths.release_id)[0], "manifest R2 key")
    require(re.fullmatch(contract["releaseIdPattern"], paths.release_id) is not None, "release id pattern")
    require(checks.get("ok") is True and all(c.get("passed") is True for c in checks["checks"].values()),
            "every release check passed")
    require(pilot.get("status") == "pilot-passed", "pilot status pilot-passed")
    require(sha256_bytes(paths.pilot) == manifest["build"]["pilotSha256"], "pilot SHA-256 equals the manifest")
    require(pilot.get("fingerprint") == manifest["build"]["fingerprint"], "pilot fingerprint")
    require(pilot.get("checkSourceSha256") == manifest["build"]["checkSourceSha256"], "pilot check source")
    require(pilot.get("selectedProfile") == scale["id"] and pilot.get("modelVersion") == model,
            "pilot selected profile and model")
    require(sha256_bytes(paths.calibration_report) == manifest["calibration"]["calibrationReportSha256"],
            "calibration report SHA-256 equals the manifest")
    adoption = report.get("adoption", {})
    require(adoption.get("chain") == manifest["calibration"]["chain"]
            and adoption.get("modelVersion") == model, "calibration chain and model")
    dark = checks.get("verifiedDarkCells")
    if dark:
        require(sha256_bytes(paths.root / dark["listPath"]) == dark["listSha256"], "verified-dark list SHA-256")
    require(profile is not None and profile["id"] == scale["id"] and profile["edges"] == scale["edges"]
            and profile["maxZone"] == scale["maxZone"] and profile["encodingVersion"] == manifest["format"]["version"],
            "selected profile equals the immutable contract profile")
    require(scale["maxZone"] == 9, "nine-zone profile selected (ten-zone sparse-bound rehearsal not required)")
    for field, manifest_field in (("id", "releaseId"), ("key", "r2Key"), ("count", "recordCount"),
                                  ("byteSize", "byteSize"), ("sha256", "sha256"), ("indexSha256", "indexSha256"),
                                  ("crcSha256", "crcSha256"), ("modelVersion", "modelVersion"),
                                  ("schemaVersion", "schemaVersion"), ("blockRecords", "blockRecords")):
        require(bundle.get(field) == manifest.get(manifest_field), f"bundle {field} equals the manifest")
    require(bundle.get("etag") == manifest.get("r2Etag"), "bundle etag equals the manifest r2Etag")
    require(sha256_bytes(paths.bundle / "index.bin") == manifest["indexSha256"], "index.bin SHA-256")
    require(sha256_bytes(paths.bundle / "crc.bin") == manifest["crcSha256"], "crc.bin SHA-256")
    require(previous_bundle.get("etag") and previous_bundle["etag"] == previous_manifest.get("r2Etag"),
            "previous release verified etag")
    require(contract["download"]["legacyRelease"] == paths.previous_id, "legacy download stays pinned")
    for name in ("workerRequests", "classB", "deploys", "classA", "classBObject"):
        require(caps[name] <= budget[name], f"cap {name} within the budget file")
    if hash_binaries:
        require(paths.binary.is_file() and paths.binary.stat().st_size == manifest["byteSize"]
                and get_file_sha256(paths.binary) == manifest["sha256"], "release file size and SHA-256")
        require(paths.previous_binary.is_file()
                and get_file_sha256(paths.previous_binary) == previous_manifest["sha256"],
                "previous release file SHA-256")
    if failures:
        raise RehearsalStopped("preconditions", "; ".join(failures))
    return {"passed": True, "selectedProfile": scale["id"], "modelVersion": model,
            "chain": manifest["calibration"]["chain"], "pilotSha256": manifest["build"]["pilotSha256"],
            "calibrationReportSha256": manifest["calibration"]["calibrationReportSha256"],
            "binariesHashed": hash_binaries}


# ---------------------------------------------------------------------------
# Local releases and expected answers
# ---------------------------------------------------------------------------

class LocalRelease:
    """A release's local bytes and bundled metadata, read through zone_release_format.lookup."""

    def __init__(self, release_id, binary, meta, profile):
        self.id = release_id
        self.binary = Path(binary)
        self.meta = meta
        self.profile = profile

    def inside(self, cell):
        latitude, _ = h3.cell_to_latlng(cell)
        coverage = self.meta["coverage"]
        return coverage["latMin"] <= latitude <= coverage["latMax"]

    def record(self, cell):
        if not self.inside(cell):
            return {"kind": "outside"}
        row = lookup(self.binary, int(cell, 16))
        if row is None:
            return {"kind": "absent"}
        value = float(row["r"] if self.meta["version"] == 2 else row["sqm"])
        return {"kind": "stored", "zone": int(row["zone"]), "radiance": float(row["radiance"]), "value": value}


def js_round(value, places):
    """JavaScript Math.round(value * 10**places) / 10**places (ties toward +infinity)."""
    factor = 10 ** places
    scaled = value * factor
    whole = math.floor(scaled)
    if scaled - whole >= 0.5:
        whole += 1
    return whole / factor


def raw_sqm(release, record):
    if release.meta["version"] == 2:
        return 22 - 2.5 * math.log10(1 + record["value"])
    return record["value"]


def expected_schema2(release, cell, record):
    identity = {"h3": cell, "release": release.id, "schemaVersion": 2, "modelVersion": release.meta["modelVersion"]}
    if record["kind"] == "outside":
        return 200, {**identity, "coverage": "outside", "zone": None, "implicit": False,
                     "radiance": None, "r": None, "sqm": None}
    if record["kind"] == "absent":
        return 200, {**identity, "coverage": "inside", "zone": 1, "implicit": True, "radiance": None,
                     "r": None, "sqm": None, "rUpperBound": release.profile["implicitUpperBound"]}
    return 200, {**identity, "coverage": "inside", "zone": record["zone"], "implicit": False,
                 "radiance": js_round(record["radiance"], 4),
                 "r": record["value"] if release.meta["version"] == 2 else None,
                 "sqm": js_round(raw_sqm(release, record), 2)}


def expected_legacy(release, cell, record):
    implicit = {"bortle": 1, "ratio": 0, "sqm": 22, "h3": cell, "implicit": True}
    if record["kind"] == "outside":
        return 404, {"reason": "outside_coverage", "h3": cell}
    if record["kind"] == "absent":
        return 200, implicit
    zone = record["zone"]
    bortle = max(1, zone - 1) if release.profile["maxZone"] == 10 else zone
    if release.profile["maxZone"] == 10 and bortle == 1:
        return 200, implicit
    return 200, {"bortle": bortle, "ratio": js_round(record["radiance"], 2),
                 "sqm": js_round(raw_sqm(release, record), 2), "h3": cell}


def _same(a, b):
    if isinstance(a, bool) or isinstance(b, bool) or a is None or b is None:
        return a is b
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return a == b
    return a == b


def classify(expected_status, expected, status, body, sqm=None):
    """equal, halfway (an sqm rounding tie between two log10 implementations) or mismatch."""
    if status != expected_status or not isinstance(body, dict) or set(body) != set(expected):
        return "mismatch"
    differing = [key for key in expected if not _same(body[key], expected[key])]
    if not differing:
        return "equal"
    if differing == ["sqm"] and sqm is not None and isinstance(body["sqm"], (int, float)):
        scaled = sqm * 100
        centre = math.floor(scaled) + 0.5
        if abs(scaled - centre) < 1e-6 and body["sqm"] in (math.floor(scaled) / 100, (math.floor(scaled) + 1) / 100):
            return "halfway"
    return "mismatch"


# ---------------------------------------------------------------------------
# Sample and request plan
# ---------------------------------------------------------------------------

def choose_sample(release, seed=SEED):
    """Deterministic cells from the local release: two stored per zone, absent inside, outside."""
    records = open_records(release.binary)
    zones = np.asarray(records["zone"])
    rng = random.Random(seed)
    stored = []
    for zone in STORED_ZONES:
        candidates = np.flatnonzero(zones == zone)
        if len(candidates) < 2:
            raise RehearsalStopped("sample", f"fewer than two stored cells in zone {zone}")
        for i in sorted(rng.sample(range(len(candidates)), 2)):
            stored.append({"h3": format(int(records["h3"][candidates[i]]), "x"), "kind": f"stored-{zone}"})
    seen = {row["h3"] for row in stored}
    absent = []
    anchors = [row["h3"] for row in stored]
    for index in rng.sample(range(len(records)), min(2000, len(records))):
        anchors.append(format(int(records["h3"][index]), "x"))
    for anchor in anchors:
        for cell in sorted(h3.grid_ring(anchor, 1)):
            if cell in seen or not release.inside(cell):
                continue
            seen.add(cell)
            if lookup(release.binary, int(cell, 16)) is None:
                absent.append({"h3": cell, "kind": "absent"})
            if len(absent) == 3:
                break
        if len(absent) == 3:
            break
    if len(absent) != 3:
        raise RehearsalStopped("sample", "could not find three absent cells inside coverage")
    outside = []
    for longitude in OUTSIDE_LONGITUDES:
        cell = h3.latlng_to_cell(-85, longitude, 8)
        if release.inside(cell):
            raise RehearsalStopped("sample", "outside test cell falls inside coverage")
        outside.append({"h3": cell, "kind": "outside"})
    return stored + absent + outside


def probe_cells(release):
    cells = [h3.latlng_to_cell(-85, longitude, 8) for longitude in PROBE_LONGITUDES]
    if any(release.inside(cell) for cell in cells):
        raise RehearsalStopped("sample", "probe cell falls inside coverage")
    return cells


def repeat_subset(sample):
    """One stored cell per zone, one absent and one outside: repeat reads of cells from the first flip."""
    chosen, kinds = [], set()
    for row in sample:
        if row["kind"] not in kinds:
            kinds.add(row["kind"])
            chosen.append(row)
    return chosen


def pinned_subset(sample, count):
    stored = [row for row in sample if row["kind"].startswith("stored-")]
    picks = [stored[2], stored[10], next(r for r in sample if r["kind"] == "absent"),
             next(r for r in sample if r["kind"] == "outside")]
    return picks[:count]


def build_phase(name, base_url, active, pinned, sample, pinned_rows, releases, legacy_download, new_release):
    """All requests one verification phase sends, with expected answers and Class B upper bounds."""
    requests_ = []
    zone_url = lambda cell: f"{base_url}/zone/{cell}"
    for row in sample:
        cell = row["h3"]
        record = releases[active].record(cell)
        reads = 0 if record["kind"] == "outside" else 1
        sqm = raw_sqm(releases[active], record) if record["kind"] == "stored" else None
        status, body = expected_schema2(releases[active], cell, record)
        requests_.append({"phase": name, "route": "schema2-active", "release": active, "h3": cell, "kind": row["kind"],
                          "method": "GET", "url": zone_url(cell), "params": {"schema": "2"},
                          "expect": (status, body), "sqm": sqm, "classB": reads})
        status, body = expected_legacy(releases[active], cell, record)
        requests_.append({"phase": name, "route": "legacy", "release": active, "h3": cell, "kind": row["kind"],
                          "method": "GET", "url": zone_url(cell), "params": None,
                          "expect": (status, body), "sqm": sqm, "classB": reads})
    for row in pinned_rows:
        cell = row["h3"]
        record = releases[pinned].record(cell)
        sqm = raw_sqm(releases[pinned], record) if record["kind"] == "stored" else None
        status, body = expected_schema2(releases[pinned], cell, record)
        requests_.append({"phase": name, "route": "schema2-pinned", "release": pinned, "h3": cell, "kind": row["kind"],
                          "method": "GET", "url": zone_url(cell), "params": {"schema": "2", "release": pinned},
                          "expect": (status, body), "sqm": sqm,
                          "classB": 0 if record["kind"] == "outside" else 1})
    # Headers-only: the legacy download stays pinned to its compatible release; the new one is asked for by id.
    for release_id, params in ((legacy_download, None), (new_release, {"schema": "2", "release": new_release})):
        meta = releases[release_id].meta
        requests_.append({"phase": name, "route": "download-legacy" if params is None else "download-pinned",
                          "release": release_id, "h3": None, "kind": "download", "method": "HEAD",
                          "url": f"{base_url}/download", "params": params,
                          "expect": (200, {"X-Astr-Release": release_id, "X-Astr-Sha256": meta["sha256"],
                                           "Content-Length": str(meta["byteSize"])}),
                          "sqm": None, "classB": 1})
    return requests_


def build_plan(paths, base_url=BASE_URL, seed=SEED):
    contract = read_json(paths.contract)
    metas = {paths.release_id: read_json(paths.bundle / "release.json"),
             paths.previous_id: read_json(paths.previous_bundle / "release.json")}
    releases = {
        paths.release_id: LocalRelease(paths.release_id, paths.binary, metas[paths.release_id],
                                       contract["models"][metas[paths.release_id]["modelVersion"]]),
        paths.previous_id: LocalRelease(paths.previous_id, paths.previous_binary, metas[paths.previous_id],
                                        contract["models"][metas[paths.previous_id]["modelVersion"]]),
    }
    new, old = paths.release_id, paths.previous_id
    sample = choose_sample(releases[new], seed)
    repeat = repeat_subset(sample)
    legacy_download = contract["download"]["legacyRelease"]
    repeat_pinned = pinned_subset(sample, 1) + [next(r for r in sample if r["kind"] == "absent")]
    phases = [
        {"name": "forward-1", "active": new,
         "requests": build_phase("forward-1", base_url, new, old, sample, pinned_subset(sample, 4), releases,
                                 legacy_download, new)},
        {"name": "back", "active": old,
         "requests": build_phase("back", base_url, old, new, sample, pinned_subset(sample, 4), releases,
                                 legacy_download, new)},
        {"name": "forward-2", "active": new,
         "requests": build_phase("forward-2", base_url, new, old, repeat, repeat_pinned, releases,
                                 legacy_download, new)},
    ]
    planned = {
        "deploys": len(phases),
        "probesMax": PROBES_MAX * len(phases),
        "lookupWorkerRequests": sum(len(phase["requests"]) for phase in phases),
        "lookupClassB": sum(r["classB"] for phase in phases for r in phase["requests"]),
    }
    planned["workerRequests"] = planned["lookupWorkerRequests"] + planned["probesMax"]
    return {"releases": releases, "sample": sample, "repeat": repeat, "probes": probe_cells(releases[new]),
            "phases": phases, "planned": planned}


# ---------------------------------------------------------------------------
# Wrangler
# ---------------------------------------------------------------------------

def run_command(args, cwd, timeout=1800):
    result = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return result.returncode, re.sub(r"\x1b\[[0-9;]*m", "", result.stdout + result.stderr)


class Wrangler:
    def __init__(self, run, cwd):
        self.run = run
        self.cwd = cwd

    def _call(self, step, args):
        code, output = self.run(["npx", "wrangler", *args], self.cwd)
        if code != 0:
            tail = "\n".join(redact(output).strip().splitlines()[-5:])
            raise RehearsalStopped(step, f"wrangler {' '.join(args[:2])} exited {code}: {tail}")
        return output

    def latest(self):
        output = self._call("deployments", ["deployments", "list", "--json"])
        start = re.search(r"(?m)^\[", output)
        if not start:
            raise RehearsalStopped("deployments", "no JSON list in the wrangler output")
        deployments = json.loads(output[start.start():output.rfind("]") + 1])
        if not deployments:
            raise RehearsalStopped("deployments", "no deployments listed")
        latest = max(deployments, key=lambda d: d["created_on"])
        return {"id": latest.get("id"), "createdOn": latest["created_on"],
                "versions": [(v["version_id"], v["percentage"]) for v in latest["versions"]]}

    def deploy(self, active):
        output = self._call("deploy", ["deploy", "--var", f"ACTIVE_RELEASE:{active}"])
        match = re.search(rf"Current Version ID:\s*({UUID})", output)
        if not match:
            raise RehearsalStopped("deploy", "no version id in the deploy output")
        return match.group(1)

    def rollback(self, version, message):
        self._call("rollback", ["rollback", version, "-y", "-m", message])

    def dry_run_size(self):
        output = self._call("bundle", ["deploy", "--dry-run"])
        match = re.search(r"Total Upload:\s*([\d.]+)\s*KiB", output)
        if not match:
            raise RehearsalStopped("bundle", "no Total Upload in the dry-run output")
        return float(match.group(1))


# ---------------------------------------------------------------------------
# Local file edits
# ---------------------------------------------------------------------------

def write_etag(paths, etag):
    """Replace the null etag in the bundle and the null r2Etag in the manifest, byte for byte elsewhere."""
    for path, field in ((paths.bundle / "release.json", "etag"), (paths.manifest, "r2Etag")):
        text = path.read_text(encoding="utf-8")
        current = json.loads(text)[field]
        if current == etag:
            continue
        if current is not None:
            raise RehearsalStopped("etag", f"{path.name} already holds a different etag")
        updated, count = re.subn(rf'"{field}": null', f'"{field}": {json.dumps(etag)}', text)
        if count != 1 or json.loads(updated)[field] != etag:
            raise RehearsalStopped("etag", f"could not write the etag into {path.name}")
        path.write_text(updated, encoding="utf-8")


def _prefix(release_id):
    if release_id == "legacy-unversioned":
        return "legacy"
    head, *rest = re.split(r"[^0-9A-Za-z]+", release_id)
    return head + "".join(part[:1].upper() + part[1:] for part in rest)


def render_index(release_ids):
    imports, entries = [], []
    for release_id in release_ids:
        name = _prefix(release_id)
        imports += [f"import {name}Index from './{release_id}/index.bin';",
                    f"import {name}Crc from './{release_id}/crc.bin';",
                    f"import {name}Meta from './{release_id}/release.json' with {{ type: 'json' }};"]
        entries.append(f"        [{name}Meta.id]: loadRelease({name}Meta, {name}Index, {name}Crc),")
    return "\n".join(imports) + "\n\nexport function buildBundledReleases(loadRelease) {\n    return {\n" \
        + "\n".join(entries) + "\n    };\n}\n"


def registered_ids(index_js):
    return re.findall(r"from '\./([^/]+)/release\.json'", Path(index_js).read_text(encoding="utf-8"))


def register_release(paths):
    meta = read_json(paths.bundle / "release.json")
    if not meta.get("etag"):
        raise RehearsalStopped("register", "a release is registered only after its etag is verified")
    ids = registered_ids(paths.index_js)
    if paths.previous_id not in ids:
        raise RehearsalStopped("register", "the rollback release is not registered")
    if paths.release_id not in ids:
        ids.append(paths.release_id)
        paths.index_js.write_text(render_index(ids), encoding="utf-8")
    return ids


def set_active_release(paths, release_id):
    text = paths.wrangler_toml.read_text(encoding="utf-8")
    updated, count = re.subn(r'^ACTIVE_RELEASE = "[^"]*"$', f'ACTIVE_RELEASE = "{release_id}"', text, flags=re.M)
    if count != 1:
        raise RehearsalStopped("pointer", "ACTIVE_RELEASE not found once in wrangler.toml")
    paths.wrangler_toml.write_text(updated, encoding="utf-8")


def active_release_in_toml(paths):
    match = re.search(r'^ACTIVE_RELEASE = "([^"]*)"$', paths.wrangler_toml.read_text(encoding="utf-8"), re.M)
    return match.group(1) if match else None


# ---------------------------------------------------------------------------
# Runner
# ---------------------------------------------------------------------------

def summarise(latencies):
    if not latencies:
        return {"n": 0, "medianMs": None, "p95Ms": None}
    ordered = sorted(latencies)
    p95 = ordered[min(len(ordered) - 1, math.ceil(0.95 * len(ordered)) - 1)]
    return {"n": len(ordered), "medianMs": round(statistics.median(ordered), 1), "p95Ms": round(p95, 1)}


class Rehearsal:
    def __init__(self, paths, *, caps, s3_factory, session, run, sleep=time.sleep, clock=time.perf_counter,
                 base_url=BASE_URL, bucket=BUCKET, part_bytes=None, approval=None, log=print,
                 propagation_wait=PROPAGATION_WAIT, preflight=True, expected_current=None):
        self.paths = paths
        self.budget = Budget(caps)
        self.s3_factory = s3_factory
        self.session = session
        self.run = run
        self.sleep = sleep
        self.clock = clock
        self.base_url = base_url.rstrip("/")
        self.bucket = bucket
        self.part_bytes = part_bytes
        self.approval = approval
        self.log = log
        self.propagation_wait = propagation_wait
        self.preflight = preflight
        self.expected_current = expected_current
        self.wrangler = Wrangler(run, paths.cloudflare)
        self.evidence = {"releaseId": paths.release_id, "previousRelease": paths.previous_id, "status": "running",
                         "steps": [], "workerVersions": {}, "approval": approval}
        self.deployed = False
        self.rollback_target = None

    # -- bookkeeping ------------------------------------------------------
    def step(self, name, **detail):
        entry = {"step": name, "at": datetime.now(timezone.utc).isoformat(timespec="seconds"), **detail}
        self.evidence["steps"].append(entry)
        self.log(f"[rehearsal] {name}: {', '.join(f'{k}={v}' for k, v in detail.items() if not isinstance(v, (list, dict)))}")
        return entry

    def plan_counts(self, plan):
        upload = plan_upload(read_json(self.paths.manifest)["byteSize"], self.part_bytes)
        planned = {**plan["planned"], "classA": upload["classA"], "classBObject": upload["classB"],
                   "uploadParts": upload["parts"]}
        over = [name for name, cap_name in (("workerRequests", "workerRequests"), ("lookupClassB", "classB"),
                                            ("deploys", "deploys"), ("classA", "classA"),
                                            ("classBObject", "classBObject"))
                if planned[name] > self.budget.caps[cap_name]]
        return planned, over

    def spend_object(self, **amounts):
        """The stored-object HEAD and GET have their own approved Class B allowance."""
        self.budget.spend(classBObject=amounts.get("classB", 0))

    # -- production steps --------------------------------------------------
    def request(self, spec):
        self.budget.spend(workerRequests=1, classB=spec["classB"])
        started = self.clock()
        if spec["method"] == "HEAD":
            response = self.session.head(spec["url"], params=spec["params"], timeout=TIMEOUT, allow_redirects=False)
        else:
            response = self.session.get(spec["url"], params=spec["params"], timeout=TIMEOUT, allow_redirects=False)
        return response, (self.clock() - started) * 1000

    def check(self, spec, response):
        status, expected = spec["expect"]
        if spec["method"] == "HEAD":
            # A 200 already means the Worker matched the stored size and etag; the identity headers
            # say which release it pinned. Content-Length is recorded only, since an edge may drop it on HEAD.
            headers = response.headers
            length = headers.get("Content-Length")
            ok = (response.status_code == status and headers.get("X-Astr-Release") == expected["X-Astr-Release"]
                  and headers.get("X-Astr-Sha256") == expected["X-Astr-Sha256"])
            return ("equal" if ok else "mismatch"), {"status": response.status_code,
                                                     "release": headers.get("X-Astr-Release"),
                                                     "contentLength": length,
                                                     "contentLengthMatches": length == expected["Content-Length"]}
        try:
            body = response.json()
        except ValueError:
            body = None
        return classify(status, expected, response.status_code, body, spec["sqm"]), body

    def verify_phase(self, phase, results):
        """Send the phase's requests in order; stop at the first mismatch. Rows go into `results`."""
        for spec in phase["requests"]:
            response, elapsed = self.request(spec)
            outcome, body = self.check(spec, response)
            row = {"route": spec["route"], "release": spec["release"], "h3": spec["h3"], "kind": spec["kind"],
                   "status": response.status_code, "outcome": outcome, "ms": round(elapsed, 1)}
            if spec["route"] == "legacy" and isinstance(body, dict) and "bortle" in body:
                row["bortle"] = body["bortle"]
            if spec["method"] == "HEAD":
                row["headers"] = body
            if outcome == "mismatch":
                row["received"] = body
                row["expected"] = spec["expect"][1]
            results.append(row)
            if outcome == "mismatch":
                raise RehearsalStopped(f"verify {phase['name']}",
                                       f"{spec['route']} {spec['h3'] or spec['release']} returned "
                                       f"{response.status_code} and differs from the local release")
        return results

    def probe(self, cells, expected_release, sent):
        """Schema-2 lookups outside coverage (no R2 read) until three in a row name the expected release."""
        passed = 0
        for attempt in range(PROBES_MAX):
            cell = cells[attempt % len(cells)]
            spec = {"method": "GET", "url": f"{self.base_url}/zone/{cell}", "params": {"schema": "2"}, "classB": 0}
            response, elapsed = self.request(spec)
            try:
                body = response.json()
            except ValueError:
                body = None
            body = body if isinstance(body, dict) else {}
            good = response.status_code == 200 and body.get("release") == expected_release \
                and body.get("coverage") == "outside"
            sent.append({"h3": cell, "status": response.status_code, "release": body.get("release"),
                         "ms": round(elapsed, 1)})
            passed = passed + 1 if good else 0
            if passed == PROBES_NEEDED:
                return sent
            if not good:
                self.sleep(PROBE_WAIT)
        raise RehearsalStopped("probe", f"{expected_release} not answering after {len(sent)} probes")

    def wait_for(self, version):
        self.sleep(self.propagation_wait)
        waited = self.propagation_wait
        for _ in range(LIST_POLLS):
            latest = self.wrangler.latest()
            if latest["versions"] == [(version, 100)]:
                return waited
            self.sleep(LIST_POLL_WAIT)
            waited += LIST_POLL_WAIT
        raise RehearsalStopped("propagation", f"{version} not at 100% after {waited} s")

    def flip(self, phase, probes):
        self.budget.spend(deploys=1)
        version = self.wrangler.deploy(phase["active"])
        self.deployed = True
        self.evidence["workerVersions"][phase["name"]] = version
        entry = self.step(f"deploy {phase['name']}", active=phase["active"], version=version)
        entry["propagationSeconds"] = self.wait_for(version)
        entry["probes"] = []
        self.probe(probes, phase["active"], entry["probes"])
        entry["lookups"] = []
        self.verify_phase(phase, entry["lookups"])
        entry["verified"] = True
        return entry

    def rollback(self, reason):
        if not self.deployed or not self.rollback_target:
            return None
        self.wrangler.rollback(self.rollback_target, f"14-17 rehearsal stopped ({reason[:80]}); restoring the pre-run version")
        self.sleep(self.propagation_wait)
        latest = self.wrangler.latest()
        restored = latest["versions"] == [(self.rollback_target, 100)]
        self.step("rollback", version=self.rollback_target, restored=restored)
        return restored

    def finish(self):
        counts = {"workerRequests": self.budget.used["workerRequests"],
                  "classB": self.budget.used["classB"] + self.budget.used["classBObject"],
                  "classBLookups": self.budget.used["classB"], "classBObject": self.budget.used["classBObject"],
                  "classA": self.budget.used["classA"], "deploys": self.budget.used["deploys"],
                  "caps": self.budget.caps}
        self.evidence["counts"] = counts
        return counts

    def execute(self):
        paths = self.paths
        plan = build_plan(paths, self.base_url)
        planned, over = self.plan_counts(plan)
        self.evidence["planned"] = planned
        if over:
            raise RehearsalStopped("budget", f"planned {', '.join(over)} over the cap")
        pointer_before = active_release_in_toml(paths)
        try:
            self.evidence["preconditions"] = check_preconditions(paths, self.budget.caps)
            if self.preflight:
                self.evidence["preflight"] = self.run_preflight()
            current = self.wrangler.latest()
            if len(current["versions"]) != 1 or current["versions"][0][1] != 100:
                raise RehearsalStopped("deployments", "the live Worker is not a single version at 100%")
            self.rollback_target = current["versions"][0][0]
            if self.expected_current and self.rollback_target != self.expected_current:
                raise RehearsalStopped("deployments", f"live version {self.rollback_target} is not the expected one")
            self.evidence["workerVersions"]["before"] = self.rollback_target
            self.step("record rollback target", version=self.rollback_target)

            manifest = read_json(paths.manifest)
            s3 = self.s3_factory()
            if manifest.get("r2Etag"):
                etag = verify_release(s3, self.bucket, manifest, spend=self.spend_object)
                if etag != manifest["r2Etag"]:
                    raise RehearsalStopped("verify", "stored etag differs from the recorded one")
                self.step("resume: stored object verified", etag=etag)
            else:
                upload = upload_release(s3, self.bucket, paths.release_id, manifest, paths.binary,
                                        part_bytes=self.part_bytes, spend=self.budget.spend)
                self.step("upload", key=upload["key"], parts=upload["parts"])
                etag = verify_release(s3, self.bucket, manifest, spend=self.spend_object)
                md5 = get_file_md5(paths.binary) if not upload["parts"] else None
                if upload["etag"] and upload["etag"] != etag:
                    raise RehearsalStopped("verify", "etag at verification differs from the upload's")
                # The full SHA-256 read above is the authority; the MD5 comparison is recorded only.
                self.step("verify object", etag=etag, size=manifest["byteSize"], sha256=manifest["sha256"],
                          localMd5Matches=md5 == etag if md5 else None)
                write_etag(paths, etag)
                manifest_key = put_manifest(s3, self.bucket, paths.release_id, paths.manifest.read_bytes(),
                                            spend=self.budget.spend)
                self.step("store manifest", key=manifest_key)
            write_etag(paths, etag)
            self.evidence["upload"] = {"key": manifest["r2Key"], "etag": etag, "byteSize": manifest["byteSize"],
                                       "sha256": manifest["sha256"], "manifestKey": release_keys(paths.release_id)[1],
                                       "singlePut": not self.part_bytes}
            registered = register_release(paths)
            self.step("register", releases=", ".join(registered))
            code, output = self.run(["npx", "vitest", "run"], paths.cloudflare)
            summary = next((line.strip() for line in output.splitlines() if "Tests" in line and "passed" in line), "")
            self.evidence["vitest"] = {"passed": code == 0, "summary": summary}
            if code != 0:
                raise RehearsalStopped("vitest", "the Worker test suite failed")
            size = self.wrangler.dry_run_size()
            self.evidence["bundleKiB"] = size
            if size * 1024 > read_json(paths.budget)["limits"]["workersUncompressedBytes"]["value"]:
                raise RehearsalStopped("bundle", "Worker bundle is over the uncompressed size limit")
            self.step("vitest and bundle", vitest=summary, totalUploadKiB=size)

            for phase in plan["phases"]:
                self.flip(phase, plan["probes"])

            set_active_release(paths, paths.release_id)
            self.evidence["status"] = "passed"
            self.evidence["finalActiveRelease"] = paths.release_id
        except (RehearsalStopped, BudgetExceeded, UploadRefused, UploadInterrupted, VerificationFailed,
                OSError, ValueError, KeyError) as error:
            reason = redact(error)
            self.evidence["status"] = "stopped"
            self.evidence["failure"] = {"type": type(error).__name__, "step": getattr(error, "step", None),
                                        "reason": reason}
            try:
                restored = self.rollback(reason)
            except RehearsalStopped as rollback_error:
                restored = False
                self.evidence["rollbackError"] = redact(rollback_error)
            self.evidence["rolledBack"] = restored
            if active_release_in_toml(paths) != pointer_before:
                set_active_release(paths, pointer_before)
            self.evidence["finalActiveRelease"] = pointer_before
            self.finish()
            self.write_evidence(plan)
            raise RehearsalStopped(getattr(error, "step", type(error).__name__), reason) from None
        self.finish()
        self.write_evidence(plan)
        return self.evidence

    def run_preflight(self):
        results = {}
        commands = {
            "runnerTests": ([sys.executable, "scripts/test_zone_release_rehearsal.py"], self.paths.root),
            "appHarness": (["flutter", "test", "--no-pub", "test/features/data_layer/zone_release_rehearsal_test.dart"],
                           self.paths.root),
            "wranglerWhoami": (["npx", "wrangler", "whoami"], self.paths.cloudflare),
        }
        for name, (args, cwd) in commands.items():
            code, output = self.run(args, cwd)
            lines = [line.strip() for line in redact(output).splitlines() if line.strip()]
            summary = "" if name == "wranglerWhoami" else (lines[-1] if lines else "")
            results[name] = {"passed": code == 0, "summary": summary[:200]}
            if code != 0:
                raise RehearsalStopped("preflight", f"{name} failed")
        self.step("preflight", **{name: result["passed"] for name, result in results.items()})
        return results

    def write_evidence(self, plan):
        evidence = self.evidence
        evidence["recordedAt"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
        evidence["baseUrl"] = self.base_url
        evidence["sample"] = plan["sample"]
        evidence["probeCells"] = plan["probes"]
        flips = {step["step"].split(" ", 1)[1]: step for step in evidence["steps"] if step["step"].startswith("deploy ")}
        lookups = {name: [row for row in step.get("lookups", []) if row["kind"] != "download"]
                   for name, step in flips.items()}
        evidence["latency"] = {
            "firstReads": summarise([row["ms"] for row in lookups.get("forward-1", []) if row["kind"] != "outside"]),
            "repeatReads": summarise([row["ms"] for row in lookups.get("forward-2", []) if row["kind"] != "outside"]),
            "backReads": summarise([row["ms"] for row in lookups.get("back", []) if row["kind"] != "outside"]),
            "note": "Wall time per request from this machine, inside coverage only (each is one ranged R2 read). "
                    "First reads are the first flip; repeat reads are the same cells on the second forward flip.",
        }
        all_rows = [row for step in flips.values() for row in step.get("lookups", [])]
        legacy_bortles = [row["bortle"] for row in all_rows if "bortle" in row]
        verified = evidence["status"] == "passed" and set(flips) == {"forward-1", "back", "forward-2"}
        counts = evidence.get("counts", {})
        caps = self.budget.caps
        within = bool(counts) and counts["workerRequests"] <= caps["workerRequests"] \
            and counts["classBLookups"] <= caps["classB"] and counts["classBObject"] <= caps["classBObject"] \
            and counts["classA"] <= caps["classA"] and counts["deploys"] <= caps["deploys"]
        preflight = evidence.get("preflight", {})
        evidence["priorClient"] = {
            "legacyRouteBortleRange": [min(legacy_bortles), max(legacy_bortles)] if legacy_bortles else None,
            "nineZoneVocabulary": bool(legacy_bortles) and all(1 <= b <= 9 for b in legacy_bortles),
            "legacyDownloadRelease": read_json(self.paths.contract)["download"]["legacyRelease"],
            "legacyDownloadVerified": verified and all(row["outcome"] == "equal" for row in all_rows
                                                       if row["route"] == "download-legacy"),
        }
        evidence["d15"] = {
            "a": {"passed": verified and all(row["outcome"] != "mismatch" for row in all_rows),
                  "detail": "forward, back and forward flips each verified against the local release files "
                            "(active lookups, legacy projection, explicitly pinned lookups and downloads)"},
            "b": {"passed": preflight.get("runnerTests", {}).get("passed", False)
                  and preflight.get("appHarness", {}).get("passed", False),
                  "detail": "runner fail-closed tests (interrupted upload, hash and size mismatch, etag mismatch at "
                            "lookup, verification mismatch, budget cap) plus the app harness"},
            "c": {"passed": preflight.get("appHarness", {}).get("passed", False),
                  "detail": "test/features/data_layer/zone_release_rehearsal_test.dart",
                  "summary": preflight.get("appHarness", {}).get("summary")},
            "d": {"passed": within, "detail": "every count within the approved caps and the free tier"},
        }
        evidence["halfway"] = [row for row in all_rows if row["outcome"] == "halfway"]
        write_json(self.paths.evidence, evidence)


def dry_run(paths, caps, part_bytes, log=print):
    plan = build_plan(paths)
    upload = plan_upload(read_json(paths.manifest)["byteSize"], part_bytes)
    preconditions = check_preconditions(paths, caps)
    log(f"Preconditions passed: profile {preconditions['selectedProfile']}, model {preconditions['modelVersion']}, "
        f"chain {preconditions['chain']}")
    log("Planned steps (nothing is sent in a dry run):")
    method = "one PUT" if not part_bytes else "{} parts".format(upload["parts"])
    log(f"  1. upload releases/{paths.release_id}/zones.bin as {method}, then manifest.json: "
        f"{upload['classA']} Class A")
    log("  2. verify the stored object: 1 HEAD and 1 streamed GET (2 Class B)")
    log("  3. write the etag into the bundle and manifest, register the release, run vitest")
    for number, phase in enumerate(plan["phases"], start=4):
        requests_ = phase["requests"]
        log(f"  {number}. deploy ACTIVE_RELEASE={phase['active']}, wait for 100%, up to {PROBES_MAX} probes, "
            f"then {len(requests_)} verified requests ({sum(r['classB'] for r in requests_)} Class B at most)")
    planned = plan["planned"]
    log(f"Planned totals: {planned['workerRequests']} Worker requests at most (cap {caps['workerRequests']}), "
        f"{planned['lookupClassB']} Class B for lookups (cap {caps['classB']}), 2 Class B for the object "
        f"(cap {caps['classBObject']}), {upload['classA']} Class A (cap {caps['classA']}), "
        f"{planned['deploys']} deploys (cap {caps['deploys']})")
    over = [name for name, value, cap in (("workerRequests", planned["workerRequests"], caps["workerRequests"]),
                                          ("classB", planned["lookupClassB"], caps["classB"]),
                                          ("classA", upload["classA"], caps["classA"]),
                                          ("deploys", planned["deploys"], caps["deploys"])) if value > cap]
    if over:
        log(f"Over the cap: {', '.join(over)}")
        return 1
    log("Within every cap. Dry run complete; no request or deploy was sent.")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--release-id", default=RELEASE_ID)
    parser.add_argument("--previous-id", default=PREVIOUS_ID)
    parser.add_argument("--confirm", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--max-worker-requests", type=int)
    parser.add_argument("--max-class-b", type=int)
    parser.add_argument("--max-class-a", type=int)
    parser.add_argument("--max-deploys", type=int)
    parser.add_argument("--part-mib", type=int, default=0, help="0 sends the release in one PUT")
    parser.add_argument("--expect-current-version")
    parser.add_argument("--approval", help="Owner reply and date, recorded in the evidence")
    parser.add_argument("--base-url", default=BASE_URL)
    args = parser.parse_args(argv)

    paths = Paths(ROOT, args.release_id, args.previous_id)
    caps = default_caps(paths)
    for name, value in (("workerRequests", args.max_worker_requests), ("classB", args.max_class_b),
                        ("classA", args.max_class_a), ("deploys", args.max_deploys)):
        if value is not None:
            caps[name] = value
    part_bytes = args.part_mib * 1024 * 1024 if args.part_mib else None
    try:
        if args.dry_run:
            return dry_run(paths, caps, part_bytes)
        if not args.confirm:
            raise RehearsalStopped("confirm", "production steps require --confirm")
        import requests
        from upload_to_r2 import r2_client

        with requests.Session() as session:
            rehearsal = Rehearsal(paths, caps=caps, s3_factory=r2_client, session=session, run=run_command,
                                  base_url=args.base_url, part_bytes=part_bytes, expected_current=args.expect_current_version,
                                  approval=args.approval)
            evidence = rehearsal.execute()
        counts = evidence["counts"]
        print(f"Rehearsal passed: {counts['workerRequests']} Worker requests, {counts['classB']} Class B, "
              f"{counts['classA']} Class A, {counts['deploys']} deploys; active {evidence['finalActiveRelease']}")
        return 0
    except (RehearsalStopped, BudgetExceeded, OSError, KeyError, ValueError) as error:
        print(f"Stopped: {redact(error)}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
