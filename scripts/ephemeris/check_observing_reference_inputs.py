#!/usr/bin/env python3
"""Offline validator for the reference and identity input ledger (CAT-07, ISS-04).

Reads the JSON ledger inside docs/observing-reference-inputs.md and audits it. Every
input records one disposition for each of four operations. An operation is eligible only
when it cites evidence that names that input, that version and that operation, so one
approval can never be reused for a different use. Standard library only; it reads local
files and makes no network request.

  --self-test     audit the ledger, then confirm that known violations are rejected
  --check-ledger  audit the ledger and print each input's dispositions
  --write-table   regenerate the summary table in the document from the ledger
"""
import argparse
import copy
import datetime
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs/observing-reference-inputs.md"

OPERATIONS = ("local_reference", "runtime_input", "identity_distribution", "public_fixture")
DISPOSITIONS = ("eligible", "pending", "declined", "not-sought")
EVIDENCE_KINDS = ("source-terms", "existing-decision", "repository-record", "owner-approval")

# Each role must be filled by exactly one input.
REQUIRED_ROLES = (
    "control-eligible", "control-blocked",
    "fixed-sky-star-records", "fixed-sky-star-parallax", "fixed-sky-deep-sky-records",
    "sofa-reference", "earth-orientation",
    "horizons-asteroid", "horizons-comet", "horizons-near-parabolic", "horizons-hyperbolic",
    "horizons-perturbed", "cspice-conics",
    "live-sbdb", "live-celestrak",
    "sgp4-implementation", "vallado-vectors", "pass-reference",
    "ilrs-orbits", "igs-orbits", "matched-gp-windows",
    "natural-satellite-identity",
    "iss-gp-capture", "iss-reference-oem",
)
CONIC_CASES = ("elliptic", "near-parabolic-below", "near-parabolic-above", "parabolic", "hyperbolic")
ROW_FIELDS = ("id", "role", "source", "version", "provenance", "relevance", "terms",
              "operations", "disposition_date", "affects", "blocked")
SHA256 = re.compile(r"^[0-9a-f]{64}$")
PLAN_ID = re.compile(r"^(16-0[1-9]|17-(0[1-9]|10))$")


def markers(name):
    return f"<!-- observing-ledger:{name}:begin -->", f"<!-- observing-ledger:{name}:end -->"


def block(text, name):
    begin, end = markers(name)
    if text.count(begin) != 1 or text.count(end) != 1 or text.index(begin) > text.index(end):
        raise ValueError(f"{DOC.name}: expected exactly one {name} block")
    return text[text.index(begin) + len(begin):text.index(end)].strip("\n")


def load(text):
    body = block(text, "json")
    if not body.startswith("```json\n") or not body.endswith("\n```"):
        raise ValueError(f"{DOC.name}: the ledger block must be one fenced json block")
    return json.loads(body[len("```json\n"):-len("\n```")])


def _text(value):
    return isinstance(value, str) and bool(value.strip())


def _date(value):
    try:
        datetime.date.fromisoformat(value)
        return True
    except (TypeError, ValueError):
        return False


def _file_sha(relative):
    path = ROOT / relative
    return hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None


def _provenance_errors(row):
    """One form only: a tracked file, off-tree file hashes, a live source, or a named gap."""
    where, value = row["id"], row["provenance"]
    if not isinstance(value, dict):
        return [f"{where}: provenance must be an object"]
    keys = set(value)
    if keys == {"path", "sha256"}:
        if _file_sha(value["path"]) != value["sha256"]:
            return [f"{where}: {value['path']} is missing or does not match the pinned hash"]
    elif keys == {"files"}:
        files = value["files"]
        if not files or not all(SHA256.match(str(sha)) for sha in files.values()):
            return [f"{where}: every listed file needs a SHA-256"]
    elif keys == {"live"}:
        if not row["role"].startswith("live-") or not _text(value["live"]):
            return [f"{where}: only a live source may record per-fetch provenance"]
    elif keys != {"missing"} or not _text(value["missing"]):
        return [f"{where}: provenance must be path+sha256, files, live or missing"]
    return []


def _covers(evidence, row, operation):
    cover = evidence.get("covers", {}).get(row["id"])
    return bool(cover) and cover.get("version") == row["version"] and operation in cover.get("operations", [])


def errors(ledger):
    """Every reason the ledger cannot be relied on. An empty list means it is valid."""
    found = []
    if ledger.get("schema") != 1 or not _date(ledger.get("as_of")):
        found.append("ledger needs schema 1 and an as_of date")
    evidence = ledger.get("evidence", {})
    for name, item in evidence.items():
        if item.get("kind") not in EVIDENCE_KINDS:
            found.append(f"evidence {name}: unknown kind")
        if not (_text(item.get("ref")) and _text(item.get("says")) and _date(item.get("date"))):
            found.append(f"evidence {name}: needs ref, says and date")

    rows = {}
    for row in ledger.get("inputs", []):
        missing = [field for field in ROW_FIELDS if not row.get(field)]
        if missing:
            found.append(f"{row.get('id', '?')}: missing {', '.join(missing)}")
            continue
        where = row["id"]
        if where in rows:
            found.append(f"{where}: duplicate input id")
        rows[where] = row
        found += _provenance_errors(row)
        relevance = row["relevance"]
        if not all(_text(relevance.get(key)) for key in ("frame", "time", "site")):
            found.append(f"{where}: relevance needs frame, time and site")
        if not _date(row["disposition_date"]):
            found.append(f"{where}: disposition_date is not a date")
        if not all(PLAN_ID.match(str(plan)) for plan in row["affects"]):
            found.append(f"{where}: affects must name Phase 16 or 17 plans")
        if set(row["operations"]) != set(OPERATIONS):
            found.append(f"{where}: operations must be exactly {', '.join(OPERATIONS)}")
            continue
        for operation, entry in row["operations"].items():
            label = f"{where}.{operation}"
            disposition = entry.get("disposition")
            if disposition not in DISPOSITIONS:
                found.append(f"{label}: unknown disposition {disposition!r}")
            elif disposition == "eligible":
                cited = entry.get("evidence", [])
                if not cited:
                    found.append(f"{label}: eligible without evidence")
                for name in cited:
                    if name not in evidence:
                        found.append(f"{label}: unknown evidence {name}")
                    elif not _covers(evidence[name], row, operation):
                        found.append(f"{label}: evidence {name} does not cover this input, version and use")
            elif disposition in ("pending", "declined") and not _text(entry.get("reason")):
                found.append(f"{label}: {disposition} needs a reason")

    for name, item in evidence.items():
        for target, cover in item.get("covers", {}).items():
            row = rows.get(target)
            if row is None:
                found.append(f"evidence {name}: covers unknown input {target}")
                continue
            if cover.get("version") != row["version"]:
                found.append(f"evidence {name}: covers another version of {target}")
            for operation in cover.get("operations", []):
                if row["operations"].get(operation, {}).get("disposition") != "eligible":
                    found.append(f"evidence {name}: covers {target}.{operation}, which is not eligible")

    roles = [row["role"] for row in rows.values()]
    for role in REQUIRED_ROLES:
        if roles.count(role) != 1:
            found.append(f"role {role}: expected exactly one input, found {roles.count(role)}")
    for row in rows.values():
        if row["role"] == "control-blocked" and any(
                entry.get("disposition") == "eligible" for entry in row["operations"].values()):
            found.append(f"{row['id']}: the blocked control must have no eligible use")
        if row["role"] == "cspice-conics" and not set(CONIC_CASES) <= set(row.get("cases", [])):
            found.append(f"{row['id']}: conic cases must include {', '.join(CONIC_CASES)}")
        if row["role"] == "control-eligible":
            found += _manifest_errors(row)
    return found


def _manifest_errors(row):
    """The eligible control is traced from the manifest that pinned it."""
    manifest = row.get("manifest", "")
    if not _text(manifest) or not (ROOT / manifest).is_file():
        return [f"{row['id']}: the control needs a pinned manifest"]
    pinned = json.loads((ROOT / manifest).read_text()).get("fixture", {})
    provenance = row["provenance"]
    if (pinned.get("path"), pinned.get("sha256")) != (provenance.get("path"), provenance.get("sha256")):
        return [f"{row['id']}: provenance differs from the manifest {manifest}"]
    return []


def may_acquire(ledger, input_id, version, operation):
    """True only for this exact input, version and use, on a ledger that passes the audit."""
    if errors(ledger):
        return False
    return any(row["id"] == input_id and row["version"] == version
               and row["operations"].get(operation, {}).get("disposition") == "eligible"
               for row in ledger["inputs"])


def may_consume(ledger, input_id, version, operation):
    """Consumption also needs the bytes pinned: a right to fetch is not a pinned input."""
    return may_acquire(ledger, input_id, version, operation) and any(
        row["id"] == input_id and "missing" not in row["provenance"] for row in ledger["inputs"])


def render_table(ledger):
    head = ("Input", "Local reference", "Runtime input", "Identity distribution",
            "Public fixture", "Pinned", "Plans")
    lines = ["| " + " | ".join(head) + " |", "| " + " | ".join("---" for _ in head) + " |"]
    for row in ledger["inputs"]:
        cells = [f"`{row['id']}`"]
        cells += [row["operations"][operation]["disposition"] for operation in OPERATIONS]
        cells.append("no" if "missing" in row["provenance"] else "per fetch" if "live" in row["provenance"] else "yes")
        cells.append(", ".join(row["affects"]))
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


def audit_document():
    text = DOC.read_text()
    ledger = load(text)
    found = errors(ledger)
    if not found and block(text, "table") != render_table(ledger):
        found.append("the summary table differs from the ledger; run --write-table")
    return ledger, found


def self_test():
    ledger, found = audit_document()
    if found:
        return found
    failures = []

    def expect(condition, message):
        if not condition:
            failures.append(message)

    by_role = {row["role"]: row for row in ledger["inputs"]}
    good = by_role["control-eligible"]
    bad = by_role["control-blocked"]
    natural = by_role["natural-satellite-identity"]

    # The two controls go through the same audit.
    for operation in OPERATIONS:
        allowed = operation in ("local_reference", "public_fixture")
        for check in (may_acquire, may_consume):
            expect(check(ledger, good["id"], good["version"], operation) is allowed,
                   f"eligible control: {check.__name__} {operation} should be {allowed}")
            expect(not check(ledger, bad["id"], bad["version"], operation),
                   f"blocked control: {check.__name__} admitted {operation}")
    expect(not may_acquire(ledger, good["id"], "another-version", "local_reference"),
           "an approval carried over to another version")
    for row in ledger["inputs"]:
        for operation, entry in row["operations"].items():
            if entry["disposition"] != "eligible":
                expect(not may_acquire(ledger, row["id"], row["version"], operation),
                       f"{row['id']}.{operation} is {entry['disposition']} but was admitted")
        if "missing" in row["provenance"]:
            expect(not any(may_consume(ledger, row["id"], row["version"], op) for op in OPERATIONS),
                   f"{row['id']} has no pinned bytes but may be consumed")

    def rejected(label, mutate):
        changed = copy.deepcopy(ledger)
        mutate(changed, {row["id"]: row for row in changed["inputs"]})
        expect(bool(errors(changed)), f"not rejected: {label}")

    def claim(input_id, operation, cited):
        def mutate(_, rows):
            rows[input_id]["operations"][operation] = {"disposition": "eligible", "evidence": cited}
        return mutate

    good_evidence = good["operations"]["local_reference"]["evidence"]
    for operation in OPERATIONS:
        rejected(f"unresolved source admitted for {operation} without evidence",
                 claim(bad["id"], operation, []))
    rejected("another input's approval reused", claim(bad["id"], "local_reference", good_evidence))
    rejected("an approval reused for a distinct use", claim(good["id"], "runtime_input", good_evidence))
    rejected("planetary kernel terms reused for satellite identity",
             claim(natural["id"], "identity_distribution", good_evidence))
    rejected("unknown disposition",
             lambda _, rows: rows[bad["id"]]["operations"]["local_reference"].update(disposition="assumed"))
    rejected("changed version keeps its approval",
             lambda _, rows: rows[good["id"]].update(version="another-version"))
    rejected("control hash that differs from its manifest",
             lambda _, rows: rows[good["id"]]["provenance"].update(sha256="0" * 64))
    rejected("missing site relevance", lambda _, rows: rows[good["id"]]["relevance"].pop("site"))
    rejected("missing conic case",
             lambda _, rows: rows[by_role["cspice-conics"]["id"]].update(cases=["elliptic"]))
    for role in REQUIRED_ROLES:
        rejected(f"absent role {role}", lambda changed, _, role=role: changed.update(
            inputs=[row for row in changed["inputs"] if row["role"] != role]))
    return failures


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--self-test", action="store_true")
    action.add_argument("--check-ledger", action="store_true")
    action.add_argument("--write-table", action="store_true")
    args = parser.parse_args()
    try:
        if args.write_table:
            text = DOC.read_text()
            block(text, "table")
            begin, end = markers("table")
            head, tail = text[:text.index(begin) + len(begin)], text[text.index(end):]
            DOC.write_text(f"{head}\n{render_table(load(text))}\n{tail}")
            print("ok   summary table written")
            return 0
        if args.self_test:
            found = self_test()
            summary = "ok   controls traced and known violations rejected"
        else:
            ledger, found = audit_document()
            summary = None
            if not found:
                counts = {name: 0 for name in DISPOSITIONS}
                for row in ledger["inputs"]:
                    states = [f"{op}={row['operations'][op]['disposition']}" for op in OPERATIONS]
                    for op in OPERATIONS:
                        counts[row["operations"][op]["disposition"]] += 1
                    print(f"{row['id']}: {' '.join(states)}")
                summary = (f"ok   ledger valid: {len(ledger['inputs'])} inputs; uses "
                           + ", ".join(f"{count} {name}" for name, count in counts.items()))
    except (OSError, ValueError, KeyError) as problem:
        found = [str(problem)]
    if found:
        for problem in found:
            print(f"FAIL {problem}", file=sys.stderr)
        return 1
    print(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
