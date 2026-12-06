#!/usr/bin/env python3
"""Prototype core builder and reproducibility check (prototype tooling; desktop only; not production).

Reads the owner-staged third-party files and writes counts, statistics and (in later
steps) a prototype SQLite core. It reads files only: it makes no network request, starts
no other process and never executes a command. The owner stages the inputs in the input
directory (default /tmp/astr-d0, or the ASTR_D0_INPUTS environment variable).

Nothing this script produces is shipped, adopted or a phone measurement. Timings are
desktop-not-phone. Third-party raw files are never copied into the repository; only
hashes, counts and statistics are committed (docs/data/catalogue-core-probe.json).

OpenNGC row counts are not object counts: Dup rows are alias redirects to another row and
NonEx rows are retired identities (source: OpenNGC, rows typed Dup and NonEx).
"""
import argparse
import csv
import hashlib
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from astr_catalogue_paths import normalise  # noqa: E402  (designation grammar shared with the D0 prototypes)

REPO = Path(__file__).resolve().parent.parent
DEFAULT_RECORD = REPO / "docs/data/catalogue-core-probe.json"
DEFAULT_INPUTS = "/tmp/astr-d0"
LABEL = "prototype core inputs and counts; desktop; not a phone measurement; not shipped"
OPENNGC_TAG = "v20260501"
PINS = {
    "NGC.csv": "840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e",
    "addendum.csv": "1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983",
}
STAGING_HINT = "the owner stages it with the commands of docs/catalogue-d0-report.md section 7"


class ProbeError(Exception):
    """A failure that stops the run with a clear message; `code` is the exit status."""

    def __init__(self, message, code=1):
        super().__init__(message)
        self.code = code


# ----------------------------------------------------------------------------- inputs

def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_pins(inputs):
    """Both OpenNGC files must exist and match their pins before any byte is parsed."""
    pins = {"openngc_tag": OPENNGC_TAG}
    for name, pin in PINS.items():
        path = inputs / name
        if not path.is_file():
            raise ProbeError(f"missing input {path}: {STAGING_HINT}; this probe never downloads it", 2)
        actual = sha256_file(path)
        if actual != pin:
            raise ProbeError(f"{name} does not match its pin: expected {pin}, found {actual}", 1)
        pins[name] = {"sha256": actual, "bytes": path.stat().st_size}
    return pins


def read_openngc(inputs):
    """Returns (rows, per-file row counts). Each row is a dict keyed by the file header."""
    rows, per_file = [], {}
    for name in PINS:
        with (inputs / name).open(newline="", encoding="utf-8") as stream:
            part = list(csv.DictReader(stream, delimiter=";"))
        per_file[name] = len(part)
        rows.extend(part)
    names = [row["Name"] for row in rows]
    if len(set(names)) != len(names):
        raise ProbeError("OpenNGC Name values are not unique across NGC.csv and addendum.csv", 1)
    return rows, per_file


# ----------------------------------------------------------------------------- Dup and NonEx

def is_real(row):
    return row["Type"] not in ("Dup", "NonEx")


def resolve_dups(rows):
    """Resolve every Dup row to the non-Dup, non-NonEx row it duplicates.

    Candidates come from the NGC, IC and M columns. NGC and IC values are zero-padded
    numbers with an optional component suffix ("3058 NED02"). An M value targets the
    real row whose M column equals it. A candidate that is itself a Dup or NonEx row is
    ignored when another candidate is a real object (three source rows carry both an NGC
    and an IC value); it is never followed. Returns (targets, summary).
    """
    by_name = {row["Name"]: row for row in rows}
    by_m = {}
    for row in rows:
        if is_real(row) and row["M"].strip():
            by_m.setdefault(row["M"].strip().lstrip("0"), []).append(row["Name"])
    targets, kinds, details, ignored = {}, {"ngc_ic": 0, "suffix": 0, "m": 0}, [], []
    for row in rows:
        if row["Type"] != "Dup":
            continue
        candidates = []  # (column, target name, state)
        for column, prefix in (("NGC", "NGC"), ("IC", "IC")):
            value = row[column].strip()
            if value:
                name = prefix + value
                other = by_name.get(name)
                candidates.append((column, name, "real" if other and is_real(other) else
                                   (other["Type"].lower() if other else "missing")))
        m_value = row["M"].strip().lstrip("0")
        if m_value:
            found = by_m.get(m_value, [])
            candidates.extend(("M", name, "real") for name in found)
            if not found:
                candidates.append(("M", "M" + m_value, "missing"))
        real = sorted({name for _, name, state in candidates if state == "real"})
        if len(real) != 1:
            details.append({"name": row["Name"], "candidates": [list(c) for c in candidates],
                            "reason": "no real target" if not real else "ambiguous real targets"})
            continue
        target = real[0]
        skipped = [c for c in candidates if c[2] != "real"]
        if skipped:
            ignored.append({"name": row["Name"], "target": target,
                            "ignored_candidates": [list(c) for c in skipped]})
        column = next(c for c, name, state in candidates if state == "real" and name == target)
        kinds["m" if column == "M" else "suffix" if " " in target else "ngc_ic"] += 1
        targets[row["Name"]] = target
    summary = {"resolved_by_ngc_ic": kinds["ngc_ic"],
               "resolved_with_component_suffix": kinds["suffix"],
               "resolved_by_m_column": kinds["m"],
               "unresolved": len(details),
               "resolved_ignoring_a_dup_candidate": len(ignored),
               "details": details,
               "ignored_candidates": ignored}
    return targets, summary


# ----------------------------------------------------------------------------- derivation

def derive(inputs):
    """Every deterministic field of the record, derived from the pinned inputs."""
    pins = verify_pins(inputs)
    rows, per_file = read_openngc(inputs)
    dup = sum(1 for row in rows if row["Type"] == "Dup")
    nonex = sum(1 for row in rows if row["Type"] == "NonEx")
    targets, dup_summary = resolve_dups(rows)
    if dup_summary["unresolved"]:
        lines = [f"  {d['name']}: {d['reason']} {d['candidates']}" for d in dup_summary["details"]]
        raise ProbeError("unresolved Dup targets (evidence for gate G2; nothing written):\n" + "\n".join(lines), 3)
    counts = {"rows": len(rows), "dup": dup, "nonex": nonex, "objects": len(rows) - dup - nonex,
              "ngc_rows": per_file["NGC.csv"], "addendum_rows": per_file["addendum.csv"]}
    return {"label": LABEL, "pins": pins, "counts": counts, "dup_targets": dup_summary}, rows, targets


def arithmetic_problems(record):
    problems = []
    counts = record.get("counts", {})
    if counts.get("objects") != counts.get("rows", 0) - counts.get("dup", 0) - counts.get("nonex", 0):
        problems.append("counts.objects is not rows minus dup minus nonex")
    if counts.get("rows") != counts.get("ngc_rows", 0) + counts.get("addendum_rows", 0):
        problems.append("counts.rows is not ngc_rows plus addendum_rows")
    targets = record.get("dup_targets", {})
    resolved = sum(targets.get(k, 0) for k in ("resolved_by_ngc_ic", "resolved_with_component_suffix",
                                               "resolved_by_m_column"))
    if resolved + targets.get("unresolved", 0) != counts.get("dup"):
        problems.append("dup_targets do not account for every Dup row")
    return problems


# ----------------------------------------------------------------------------- modes

def write_record(path, record):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


def run_build(args):
    inputs = Path(args.inputs or os.environ.get("ASTR_D0_INPUTS") or DEFAULT_INPUTS)
    derived, _rows, _targets = derive(inputs)
    write_record(args.record, derived)
    c = derived["counts"]
    print(f"rows {c['rows']}  dup {c['dup']}  nonex {c['nonex']}  objects {c['objects']}")
    print(f"wrote {args.record}")


def run_check(args):
    record = json.loads(args.record.read_text(encoding="utf-8"))
    problems = arithmetic_problems(record)
    if problems:
        for problem in problems:
            print(f"FAIL {problem}")
        return 1
    if not args.inputs:
        print("ok   prototype core record arithmetic is consistent (no --inputs: not reproduced from the pinned inputs)")
        return 0
    derived, _rows, _targets = derive(Path(args.inputs))
    failed = False
    for key in ("pins", "counts", "dup_targets"):
        if derived[key] != record.get(key):
            print(f"FAIL {key} differs from the committed record")
            failed = True
    if failed:
        return 1
    print("ok   prototype core record reproduces")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--inputs", help="directory with the owner-staged inputs (default ${ASTR_D0_INPUTS:-/tmp/astr-d0})")
    parser.add_argument("--check", action="store_true", help="re-derive the deterministic fields and compare with the record")
    parser.add_argument("--record", type=Path, default=DEFAULT_RECORD, help="record path (default docs/data/catalogue-core-probe.json)")
    args = parser.parse_args(argv)
    try:
        return run_check(args) if args.check else run_build(args) or 0
    except ProbeError as error:
        print(f"FAIL {error}", file=sys.stderr)
        return error.code


if __name__ == "__main__":
    raise SystemExit(main())
