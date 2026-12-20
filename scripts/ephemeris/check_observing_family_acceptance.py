#!/usr/bin/env python3
"""Offline CAT-07 acceptance audit for Phase 16 observing support.

Reads the evidence map inside docs/session-handoff.md and checks it against the
input ledger, the source matrix, the pinned reference files, NOTICE and the
product's own limits. A family is supported only when nothing is missing, and
CAT-07 stays open while any family is blocked. The audit does not run the
reference tests: it checks what was recorded about them. Standard library only;
it reads local files and makes no network request.

  --self-test  confirm that a complete synthetic set passes and that known gaps are refused
  --check      audit the recorded evidence; exit 1 while any family is blocked
"""
import argparse
import copy
import datetime
import hashlib
import json
import math
import re
import sys

import check_observing_reference_inputs as inputs

ROOT = inputs.ROOT
DOC = ROOT / "docs/session-handoff.md"
BEGIN = "<!-- observing-acceptance:json:begin -->"
END = "<!-- observing-acceptance:json:end -->"

# What each family must hold. The list lives here, so the evidence map cannot drop
# a family or a gate by leaving it out.
SMALL_BODY = {"live": "sbdb", "window": True}
SATELLITE = {"live": "celestrak", "window": True, "satellite": True, "notice": "2006-6753"}
SATELLITE_GATES = [("celestrak-live", "runtime_input"), ("vallado-sgp4-code", "runtime_input"),
                   ("matched-gp-windows", "local_reference")]
FAMILIES = {
    "star": {"gates": [("hipparcos-i239-listed-stars", "runtime_input"), ("sofa-c", "local_reference")]},
    "deep-sky": {"notice": "OpenNGC by Mattia Verga",
                 "gates": [("openngc-listed-deep-sky", "runtime_input"), ("sofa-c", "local_reference")]},
    "planet": {"gates": [("phase11-position-reference", "local_reference")]},
    # Listed with its position declared unsupported (D-01): no computed claim.
    "natural-satellite": {"listing": True, "notice": "Solar System Dynamics",
                          "gates": [("jpl-satellite-identity", "identity_distribution")]},
    "asteroid": {**SMALL_BODY, "gates": [("sbdb-live", "runtime_input"), ("horizons-asteroid", "local_reference")]},
    "comet": {**SMALL_BODY, "gates": [("sbdb-live", "runtime_input"), ("horizons-comet", "local_reference")]},
    "near-parabolic": {**SMALL_BODY, "gates": [("sbdb-live", "runtime_input"),
                                               ("horizons-near-parabolic", "local_reference")]},
    "hyperbolic": {**SMALL_BODY, "gates": [("sbdb-live", "runtime_input"), ("horizons-hyperbolic", "local_reference")]},
    "satellite-near-earth": {**SATELLITE, "gates": SATELLITE_GATES + [("ilrs-precise-orbits", "local_reference")]},
    "satellite-deep-space": {**SATELLITE, "gates": SATELLITE_GATES + [("igs-final-orbits", "local_reference")]},
}
# Live provider to its row in the source matrix.
PROVIDERS = {"sbdb": "jpl-sbdb", "celestrak": "celestrak"}


def load(text):
    if text.count(BEGIN) != 1 or text.count(END) != 1 or text.index(BEGIN) > text.index(END):
        raise ValueError("expected exactly one observing-acceptance block")
    body = text[text.index(BEGIN) + len(BEGIN):text.index(END)].strip("\n")
    if not body.startswith("```json\n") or not body.endswith("\n```"):
        raise ValueError("the observing-acceptance block must be one fenced json block")
    return json.loads(body[len("```json\n"):-len("\n```")])


def _date(value):
    try:
        return datetime.date.fromisoformat(value)
    except (TypeError, ValueError):
        return None


def _number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _sha(relative):
    path = ROOT / relative
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def repository_facts():
    ledger, found = inputs.audit_document()
    if found:
        raise ValueError("the input ledger fails its own audit: " + found[0])
    matrix = json.loads((ROOT / "docs/data/catalogue-source-matrix.json").read_text())
    phase11 = json.loads((ROOT / "docs/data/astronomy-phase-11-qualification.json").read_text())
    satellite = (ROOT / "lib/features/catalog/data/services/satellite_observing.dart").read_text()
    declared = re.search(r"qualifiedElementAge = <[^=]*>\{(.*?)\};", satellite, re.S)
    return {
        "gates": {(row["id"], operation): value["disposition"]
                  for row in ledger["inputs"] for operation, value in row["operations"].items()},
        "routes": {row["id"]: row.get("route") for row in matrix["sources"]},
        "coverage_end": _date(phase11["earthRotation"]["candidateEndExclusiveUtc"][:10]),
        "satellite_window": bool(declared and declared.group(1).strip()),
        "notice": (ROOT / "NOTICE").read_text(),
        "sha": _sha,
        "exists": lambda relative: (ROOT / relative).is_file(),
    }


def _domain_errors(rule, domain, facts):
    if rule.get("listing"):
        return [] if _date(domain.get("snapshot")) else ["empty launch domain: no dated listing"]
    found = []
    start, end = _date(domain.get("from")), _date(domain.get("until_exclusive"))
    if set(domain) - {"from", "until_exclusive", "element_window_days"} or end is None:
        found.append("unsupported future dates are not excluded: state until_exclusive and no other end")
    if start is None or (end is not None and start >= end):
        found.append("empty launch domain: no start before the end")
    if end is not None and end > facts["coverage_end"]:
        found.append("the date span passes the verified Earth-rotation coverage")
    if rule.get("window"):
        days = domain.get("element_window_days")
        if not (_number(days) and days > 0):
            found.append("empty launch domain: no qualified element-age window")
        elif rule.get("satellite") and not facts["satellite_window"]:
            found.append("the product code holds no satellite element-age window")
    return found


def _reference_errors(rule, claim, facts):
    reference = claim.get("reference") or {}
    run = reference.get("run") or {}
    found = []
    if run.get("outcome") != "passed" or _date(run.get("date")) is None or not reference.get("command"):
        found.append("no passed reference execution")
    if not all(reference.get(key) and facts["exists"](reference[key]) for key in ("test", "record")):
        found.append("reference test or record missing")
    files = reference.get("files") or {}
    if not files or any(facts["sha"](path) != digest for path, digest in files.items()):
        found.append("pinned reference file missing or changed")
    if not rule.get("listing") and reference.get("inputs") not in ("real", "observed"):
        found.append("synthetic inputs do not substantiate a launch claim")
    basis = claim.get("basis")
    if basis not in ("model-agreement", "physical"):
        found.append("the basis of the claim is not stated")
    elif basis == "physical" and reference.get("inputs") != "observed":
        found.append("synthetic or model comparison recorded as a physical claim")
    if not rule.get("listing"):
        calibration = claim.get("calibration") or {}
        limit, measured = calibration.get("limit"), calibration.get("measured")
        if not (_number(limit) and _number(measured) and calibration.get("unit")):
            found.append("calibration evidence absent")
        elif not 0 <= measured <= limit:
            found.append("measured error exceeds its limit")
    return found


def _live_errors(provider, smoke, facts):
    found = []
    record = smoke.get(provider) or {}
    approval, run = record.get("approval") or {}, record.get("run")
    if set(approval) - {"status", "date"}:
        found.append(f"{provider}: an approval record holds only its status and date")
    approved = approval.get("status") == "approved" and _date(approval.get("date")) is not None
    if not approved:
        found.append(f"{provider}: native smoke call not approved")
    if not run:
        found.append(f"{provider}: no native live run")
    else:
        if not approved:
            found.append(f"{provider}: a run is recorded without approval")
        if (run.get("kind") != "native-live" or run.get("outcome") != "passed" or _date(run.get("date")) is None
                or not run.get("environment") or not run.get("policy")):
            found.append(f"{provider}: the run is not dated, passing native live evidence with its policy record")
    if facts["routes"].get(PROVIDERS[provider]) != "live-only":
        found.append(f"{provider}: the source matrix does not hold it as live-only")
    return found


def evaluate(manifest, facts):
    """Family to the list of reasons it is blocked. An empty list means supported."""
    claims = manifest.get("claims") or []
    names = [claim.get("family") for claim in claims]
    if manifest.get("schema") != 1 or len(names) != len(set(names)) or set(names) - set(FAMILIES):
        raise ValueError("the evidence map needs schema 1 and at most one claim per known family")
    by_family = {claim["family"]: claim for claim in claims}
    smoke = {record.get("provider"): record for record in manifest.get("native_smoke") or []}
    result = {}
    for family, rule in FAMILIES.items():
        claim = by_family.get(family)
        if claim is None:
            result[family] = ["empty launch domain: no claim"]
            continue
        found = _domain_errors(rule, claim.get("domain") or {}, facts) + _reference_errors(rule, claim, facts)
        for gate in rule["gates"]:
            disposition = facts["gates"].get(gate, "absent")
            if disposition != "eligible":
                found.append(f"source gate not passed: {gate[0]} {gate[1]} is {disposition}")
        if "notice" in rule and rule["notice"] not in facts["notice"]:
            found.append(f"required credit missing from NOTICE: {rule['notice']}")
        if "live" in rule:
            found += _live_errors(rule["live"], smoke, facts)
        result[family] = found
    return result


def _synthetic_set():
    """A complete made-up evidence map and made-up repository facts that satisfy it."""
    digest = "0" * 64
    reference = {"inputs": "real", "command": "run", "test": "test", "record": "record",
                 "files": {"fixture": digest}, "run": {"date": "2000-01-02", "outcome": "passed"}}
    claims = []
    for family, rule in FAMILIES.items():
        claim = {"family": family, "basis": "model-agreement", "reference": copy.deepcopy(reference)}
        if rule.get("listing"):
            claim["domain"] = {"snapshot": "2000-01-01"}
        else:
            claim["domain"] = {"from": "2000-01-01", "until_exclusive": "2001-01-01"}
            claim["calibration"] = {"limit": 1.0, "measured": 0.5, "unit": "arcsec"}
            if rule.get("window"):
                claim["domain"]["element_window_days"] = 1
        claims.append(claim)
    smoke = [{"provider": provider, "approval": {"status": "approved", "date": "2000-01-02"},
              "run": {"kind": "native-live", "outcome": "passed", "date": "2000-01-03",
                      "environment": "made-up device", "policy": "one request each"}}
             for provider in PROVIDERS]
    facts = {
        "gates": {gate: "eligible" for rule in FAMILIES.values() for gate in rule["gates"]},
        "routes": {row: "live-only" for row in PROVIDERS.values()},
        "coverage_end": _date("2001-01-01"),
        "satellite_window": True,
        "notice": "2006-6753 Solar System Dynamics OpenNGC by Mattia Verga",
        "sha": lambda path: digest,
        "exists": lambda path: True,
    }
    return {"schema": 1, "claims": claims, "native_smoke": smoke}, facts


def self_test():
    manifest, facts = _synthetic_set()
    failures = [f"valid control refused: {family}: {found}" for family, found in evaluate(manifest, facts).items() if found]
    ledger, found = inputs.audit_document()
    if found:
        return failures + found
    closed = next(row for row in ledger["inputs"] if row["role"] == "control-blocked")
    closed_disposition = closed["operations"]["local_reference"]["disposition"]

    def claim(m, family):
        return next(item for item in m["claims"] if item["family"] == family)

    def smoke(m):
        return m["native_smoke"][0]

    # name, family that must be blocked, expected reason, change to the evidence map or the facts
    cases = [
        ("missing reference execution", "planet", "no passed reference execution",
         lambda m, f: claim(m, "planet")["reference"].pop("run")),
        ("closed-gate fixture", "planet", "source gate not passed",
         lambda m, f: f["gates"].update({("phase11-position-reference", "local_reference"): closed_disposition})),
        ("missing family", "hyperbolic", "empty launch domain",
         lambda m, f: m["claims"].remove(claim(m, "hyperbolic"))),
        ("empty satellite window", "satellite-near-earth", "no qualified element-age window",
         lambda m, f: claim(m, "satellite-near-earth")["domain"].pop("element_window_days")),
        ("window the product does not hold", "satellite-deep-space", "product code holds no",
         lambda m, f: f.update(satellite_window=False)),
        ("absent calibration", "satellite-deep-space", "calibration evidence absent",
         lambda m, f: claim(m, "satellite-deep-space").pop("calibration")),
        ("error over its limit", "comet", "exceeds its limit",
         lambda m, f: claim(m, "comet")["calibration"].update(measured=2.0)),
        ("inclusive end date", "star", "future dates are not excluded",
         lambda m, f: claim(m, "star").update(domain={"from": "2000-01-01", "until": "2001-01-01"})),
        ("span past coverage", "star", "passes the verified",
         lambda m, f: claim(m, "star")["domain"].update(until_exclusive="2002-01-01")),
        ("synthetic as physical", "asteroid", "recorded as a physical claim",
         lambda m, f: claim(m, "asteroid").update(basis="physical")),
        ("synthetic launch evidence", "asteroid", "do not substantiate",
         lambda m, f: claim(m, "asteroid")["reference"].update(inputs="synthetic")),
        ("changed reference file", "deep-sky", "missing or changed",
         lambda m, f: f.update(sha=lambda path: None)),
        ("inferred approval", "asteroid", "not approved",
         lambda m, f: smoke(m).update(approval={"status": "approved"})),
        ("eligible ledger without an opt-in", "asteroid", "not approved",
         lambda m, f: smoke(m).update(approval={"status": "pending"}, run=None)),
        ("run without approval", "asteroid", "without approval",
         lambda m, f: smoke(m).update(approval={"status": "declined", "date": "2000-01-02"})),
        ("fixture run as live", "asteroid", "not dated, passing native live",
         lambda m, f: smoke(m)["run"].update(kind="fixture")),
        ("contact kept in the record", "asteroid", "only its status and date",
         lambda m, f: smoke(m)["approval"].update(contact="made-up")),
        ("missing credit", "natural-satellite", "missing from NOTICE",
         lambda m, f: f.update(notice="")),
        ("missing share-alike credit", "deep-sky", "missing from NOTICE",
         lambda m, f: f.update(notice="")),
    ]
    for name, family, reason, change in cases:
        bad, bad_facts = copy.deepcopy(manifest), {**facts, "gates": dict(facts["gates"])}
        change(bad, bad_facts)
        if not any(reason in item for item in evaluate(bad, bad_facts)[family]):
            failures.append(f"accepted: {name}")
    if not failures:
        print(f"ok   complete synthetic set accepted; {len(cases)} incomplete or unsupported sets refused")
    return failures


def check():
    result = evaluate(load(DOC.read_text()), repository_facts())
    for family, found in result.items():
        print(f"{'BLOCKED  ' if found else 'SUPPORTED'} {family}")
        for reason in found:
            print(f"            {reason}")
    blocked = sum(1 for found in result.values() if found)
    if blocked:
        print(f"CAT-07 OPEN: {blocked} of {len(result)} families blocked")
    else:
        print(f"CAT-07 evidence complete: {len(result)} families supported")
    return 1 if blocked else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--self-test", action="store_true")
    mode.add_argument("--check", action="store_true")
    arguments = parser.parse_args()
    try:
        if arguments.check:
            return check()
        failures = self_test()
    except (ValueError, KeyError, OSError) as error:
        failures = [str(error)]
    for failure in failures:
        print(f"FAIL {failure}", file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
