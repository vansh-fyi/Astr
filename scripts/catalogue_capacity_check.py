#!/usr/bin/env python3
"""Prototype check tooling for catalogue capacity evidence (not production code).

This script validates device-measurement files and checks the published-byte and
read-exposure arithmetic. It is prototype check tooling, standard library only,
and has no network access.

Device results (--measurements): a figure counts only when it comes from a
physical iOS or Android phone running a profile or release build. Emulator,
simulator, desktop and debug-build timings are rejected. The desktop SQLite
timing test (test/core/engine/database/performance_test.dart) and the plan
12-03 desktop timings of the prototype core are NOT phone figures and must never
be pasted into a results file. When no low-end reference phone was run, the file
must say low_end_class "not-measured"; nothing is substituted.

Run with --help. --check runs embedded in-memory fixtures only.
"""
import argparse
import copy
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VECTORS = ROOT / "docs/data/catalogue-identity-vectors.json"

SCHEMA_VERSION = 1
BUILD_MODES = ("profile", "release")
PLATFORMS = ("ios", "android")
QUERY_KEYS = ("exact_cold_ms", "exact_warm_ms", "prefix_cold_ms", "prefix_warm_ms")
LOW_END_CLASS = "low-end-reference"


def shared_recents_cap():
    """The shared recents limit, read from the identity vectors (never hard-coded)."""
    return json.loads(VECTORS.read_text())["limits"]["recents_cap"]


def is_number(value):
    """A finite JSON number that is not a boolean."""
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def non_empty_str(value):
    return isinstance(value, str) and value.strip() != ""


def check_number(problems, path, value):
    if not is_number(value):
        problems.append(f"{path} must be a number, got {value!r}")
    elif value < 0:
        problems.append(f"{path} must be greater than or equal to 0, got {value!r}")


def validate_run(run, index, recents_cap):
    """Return the list of problems for one run; an empty list means a valid physical run."""
    problems = []
    base = f"runs[{index}]"
    if not isinstance(run, dict):
        return [f"{base} must be an object"]

    device = run.get("device")
    if not isinstance(device, dict):
        problems.append(f"{base}.device must be an object")
    else:
        for key in ("model", "os_version", "class", "soc", "storage_type"):
            if not non_empty_str(device.get(key)):
                problems.append(f"{base}.device.{key} must be a non-empty string")
        if device.get("platform") not in PLATFORMS:
            problems.append(f"{base}.device.platform must be one of {list(PLATFORMS)}, got {device.get('platform')!r}")
        # Strictly the JSON boolean true: the string "true" or 1 is not accepted.
        if device.get("is_physical_device") is not True:
            problems.append(
                f"{base}.device.is_physical_device must be the JSON boolean true "
                f"(emulator and simulator runs are rejected), got {device.get('is_physical_device')!r}")
        check_number(problems, f"{base}.device.ram_mb", device.get("ram_mb"))
        check_number(problems, f"{base}.device.free_bytes", device.get("free_bytes"))

    if run.get("build_mode") not in BUILD_MODES:
        problems.append(f"{base}.build_mode must be one of {list(BUILD_MODES)} (debug timings are rejected), "
                        f"got {run.get('build_mode')!r}")

    network = run.get("network")
    if not isinstance(network, dict) or not non_empty_str(network.get("kind")) or not isinstance(network.get("note"), str):
        problems.append(f"{base}.network must be an object with a non-empty kind and a string note")

    thermal = run.get("thermal_battery")
    if not (non_empty_str(thermal) or (isinstance(thermal, dict) and thermal)):
        problems.append(f"{base}.thermal_battery must be a non-empty string or object")

    core = run.get("core")
    if not isinstance(core, dict):
        problems.append(f"{base}.core must be an object")
    else:
        for key in ("download_bytes", "download_ms", "installed_bytes", "sqlite_open_ms"):
            check_number(problems, f"{base}.core.{key}", core.get(key))

    queries = run.get("queries")
    if not isinstance(queries, dict):
        problems.append(f"{base}.queries must be an object")
    else:
        for key in QUERY_KEYS:
            stats = queries.get(key)
            if not isinstance(stats, dict):
                problems.append(f"{base}.queries.{key} must be an object with p50, p95 and max")
                continue
            for field in ("p50", "p95", "max"):
                check_number(problems, f"{base}.queries.{key}.{field}", stats.get(field))
            values = [stats.get(f) for f in ("p50", "p95", "max")]
            if all(is_number(v) for v in values) and not (values[0] <= values[1] <= values[2]):
                problems.append(f"{base}.queries.{key} must satisfy p50 <= p95 <= max, got {values!r}")

    check_number(problems, f"{base}.peak_rss_bytes", run.get("peak_rss_bytes"))

    cap = run.get("recents_cap_assumed")
    if isinstance(cap, bool) or cap != recents_cap:
        problems.append(f"{base}.recents_cap_assumed must equal the shared recents limit {recents_cap}, got {cap!r}")
    return problems


def validate_results(doc, recents_cap=None):
    """Return a list of problems; an empty list means every run is a valid physical profile or release run."""
    if recents_cap is None:
        recents_cap = shared_recents_cap()
    if not isinstance(doc, dict):
        return ["document must be a JSON object"]
    problems = []
    if doc.get("schema") != SCHEMA_VERSION or isinstance(doc.get("schema"), bool):
        problems.append(f"schema must equal {SCHEMA_VERSION}, got {doc.get('schema')!r}")
    runs = doc.get("runs")
    if not isinstance(runs, list):
        problems.append("runs must be a list")
        runs = []
    for index, run in enumerate(runs):
        problems.extend(validate_run(run, index, recents_cap))

    has_low_end = any(
        isinstance(r, dict) and isinstance(r.get("device"), dict) and r["device"].get("class") == LOW_END_CLASS
        for r in runs)
    low_end = doc.get("low_end_class")
    if low_end not in ("measured", "not-measured"):
        problems.append(f"low_end_class must be 'measured' or 'not-measured', got {low_end!r}")
    elif low_end == "measured" and not has_low_end:
        problems.append(f"low_end_class is 'measured' but no run has device.class {LOW_END_CLASS!r}")
    elif low_end == "not-measured" and has_low_end:
        problems.append(f"low_end_class is 'not-measured' but a run has device.class {LOW_END_CLASS!r}")
    return problems


def classify(doc, recents_cap=None):
    """Return (state, problems): measured, partial, not-measured or invalid."""
    problems = validate_results(doc, recents_cap)
    if problems:
        return "invalid", problems
    platforms = {run["device"]["platform"] for run in doc["runs"]}
    if not platforms:
        return "not-measured", []
    missing = [p for p in PLATFORMS if p not in platforms]
    if missing:
        return "partial", [f"missing a valid physical {p} run" for p in missing]
    return "measured", []


# ---- embedded fixtures (in memory only; never written to disk, never real data) ----

def fixture_run(platform, build_mode, device_class):
    return {
        "device": {"model": "FIXTURE-" + platform, "platform": platform, "os_version": "fixture",
                   "is_physical_device": True, "class": device_class, "soc": "fixture-soc", "ram_mb": 4096,
                   "storage_type": "flash", "free_bytes": 1000000000},
        "build_mode": build_mode,
        "network": {"kind": "wifi", "note": "fixture"},
        "thermal_battery": "fixture",
        "core": {"download_bytes": 1000, "download_ms": 100, "installed_bytes": 2000, "sqlite_open_ms": 10},
        "queries": {key: {"p50": 1, "p95": 2, "max": 3} for key in QUERY_KEYS},
        "peak_rss_bytes": 1000000,
        "recents_cap_assumed": shared_recents_cap(),
    }


def fixture_doc(runs, low_end):
    return {"schema": SCHEMA_VERSION, "runs": runs, "low_end_class": low_end}


def run_checks():
    """Run the positive and negative fixtures; raise AssertionError on any surprise."""
    positives = {
        "physical iOS profile run": (fixture_doc([fixture_run("ios", "profile", "mainstream")], "not-measured"), "partial"),
        "physical Android release run with low-end reference":
            (fixture_doc([fixture_run("android", "release", LOW_END_CLASS)], "measured"), "partial"),
        "iOS and Android together": (fixture_doc(
            [fixture_run("ios", "profile", "mainstream"), fixture_run("android", "release", LOW_END_CLASS)],
            "measured"), "measured"),
        "no runs recorded": (fixture_doc([], "not-measured"), "not-measured"),
    }
    for name, (doc, expected) in positives.items():
        state, problems = classify(doc)
        assert state == expected, f"positive fixture '{name}' classified {state} ({problems}), expected {expected}"
        print(f"accept {name}: {state}")

    def negative(mutate, field_name):
        doc = fixture_doc([fixture_run("ios", "profile", "mainstream")], "not-measured")
        mutate(doc)
        return doc, field_name

    def set_emulator(doc):
        doc["runs"][0]["device"]["is_physical_device"] = False

    def set_debug(doc):
        doc["runs"][0]["build_mode"] = "debug"

    def set_string_true(doc):
        doc["runs"][0]["device"]["is_physical_device"] = "true"

    def set_cap(doc):
        doc["runs"][0]["recents_cap_assumed"] = 20

    def set_negative(doc):
        doc["runs"][0]["queries"]["exact_cold_ms"]["p50"] = -1

    def set_low_end(doc):
        doc["low_end_class"] = "measured"

    negatives = {
        "emulator run (is_physical_device false)": negative(set_emulator, "is_physical_device"),
        "debug build": negative(set_debug, "build_mode"),
        'string "true" for the physical flag': negative(set_string_true, "is_physical_device"),
        "recents_cap_assumed of 20": negative(set_cap, "recents_cap_assumed"),
        "negative timing": negative(set_negative, "exact_cold_ms.p50"),
        "low_end_class measured without a low-end run": negative(set_low_end, "low_end_class"),
    }
    for name, (doc, field_name) in negatives.items():
        state, problems = classify(copy.deepcopy(doc))
        assert state == "invalid", f"negative fixture '{name}' was not rejected (state {state})"
        named = [p for p in problems if field_name in p]
        assert named, f"negative fixture '{name}' rejected without naming {field_name}: {problems}"
        print(f"reject {name}: {named[0]}")
    print("ok   capacity validator (fixtures)")


def emit_measurements(path, allow_missing):
    """Validate a results file and print one JSON line; return the exit code."""
    file = Path(path)
    if not file.exists():
        if allow_missing:
            print(json.dumps({"state": "not-measured", "problems": [f"{path} does not exist"]}))
            return 0
        print(json.dumps({"state": "invalid", "problems": [f"{path} does not exist"]}))
        return 1
    try:
        doc = json.loads(file.read_text())
    except ValueError as err:
        print(json.dumps({"state": "invalid", "problems": [f"{path} is not valid JSON: {err}"]}))
        return 1
    state, problems = classify(doc)
    print(json.dumps({"state": state, "problems": problems}))
    return 1 if state == "invalid" else 0


CEILING_LIMIT_BYTES = 5_000_000_000
ASSUMED_SUFFIX = "(assumed model; not measured)"


def budget_problems(model, recents_cap):
    """Return the list of rule violations for a budget model; empty means it passes."""
    problems = []
    published = model["published"]
    ceiling = published["catalogue_ceiling_bytes"]
    if ceiling > CEILING_LIMIT_BYTES:
        problems.append(f"published.catalogue_ceiling_bytes {ceiling} exceeds the {CEILING_LIMIT_BYTES} byte working ceiling")
    for key in ("planned_core_bytes", "planned_index_bytes"):
        value = published.get(key)
        if value is not None and value > ceiling:
            problems.append(f"published.{key} {value} exceeds published.catalogue_ceiling_bytes {ceiling}")
    free_bytes = model["r2_free"]["storage_gb_month"] * model["units"]["bytes_per_gb"]
    total = ceiling + published["zone_release_bytes"] * published["zone_releases_retained"]
    if total > free_bytes:
        problems.append(f"total published bytes {total} exceed the free storage allowance {free_bytes}")
    if model["recents"]["cap"] != recents_cap:
        problems.append(f"recents.cap {model['recents']['cap']!r} differs from the shared limit {recents_cap}")
    if model["recents"]["per_object_bytes"] is None and model["recents"].get("per_object_bytes_status") != "not-measured":
        problems.append("recents.per_object_bytes is null so per_object_bytes_status must be 'not-measured'")
    for block in ("units", "client_read_model"):
        if model[block].get("assumed") is not True:
            problems.append(f"{block} is an assumed input and must carry \"assumed\": true")
    return problems


def run_budget(path):
    """Print the budget arithmetic and exposure figures; return the exit code."""
    model = json.loads(Path(path).read_text())
    problems = budget_problems(model, shared_recents_cap())
    for problem in problems:
        print(f"FAIL {problem}")
    if problems:
        return 1

    published, read_model = model["published"], model["client_read_model"]
    free_reads = model["r2_free"]["class_b"]
    price_b = model["r2_prices_usd"]["class_b_per_million"]
    free_bytes = model["r2_free"]["storage_gb_month"] * model["units"]["bytes_per_gb"]
    total = published["catalogue_ceiling_bytes"] + published["zone_release_bytes"] * published["zone_releases_retained"]
    reads_per_install = read_model["reads_per_lookup"] * read_model["lookups_per_day"] * read_model["days"]

    print(f"total_published_bytes={total} (catalogue ceiling plus retained zone releases; GB unit assumed)")
    print(f"headroom_bytes={free_bytes - total} (against the free storage allowance; GB unit assumed)")
    print(f"reads_per_install_month={reads_per_install} {ASSUMED_SUFFIX}")
    print(f"installs_covered_by_free_reads={free_reads // reads_per_install} {ASSUMED_SUFFIX}")
    for installs in model["install_scenarios"]:
        reads = installs * reads_per_install
        overage = max(0, reads - free_reads) * price_b / 1_000_000
        print(f"scenario installs={installs} monthly_reads={reads} overage_usd={overage:.2f} {ASSUMED_SUFFIX}")
    print("note: design-bounded exposure with a documented kill switch; usage alerts are not a spending cap; "
          "the kill switch limits further exposure and cannot refund charges already billed")
    print("ok   budget model (assumed inputs flagged)")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run the embedded fixtures (no files, no network)")
    parser.add_argument("--measurements", metavar="FILE", help="validate a device results file (schema version 1)")
    parser.add_argument("--allow-missing", action="store_true",
                        help="with --measurements: a missing file is state not-measured, exit 0")
    parser.add_argument("--budget", metavar="FILE", help="check the published-byte ceiling and read exposure model")
    args = parser.parse_args(argv)
    if not (args.check or args.measurements or args.budget):
        parser.error("give --check, --measurements FILE or --budget FILE")
    code = 0
    if args.check:
        run_checks()
    if args.measurements:
        code = max(code, emit_measurements(args.measurements, args.allow_missing))
    if args.budget:
        code = max(code, run_budget(args.budget))
    return code


if __name__ == "__main__":
    sys.exit(main())
