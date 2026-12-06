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
import gzip
import hashlib
import json
import math
import os
import platform
import random
import sqlite3
import sys
import time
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
FORBIDDEN_OUTPUT_DIRS = ("assets", "lib", "test", "website")  # the shipped or tracked source trees
TIMING_SEED = 20261206
TIMING_QUERIES = 2000
PAIR_NOTE = ("distinct_alias_strings counts distinct raw alias strings; alias_object_pairs counts (alias key, object) "
             "rows. They are different quantities. The D0 report's 65,764 figure is a pair count over all 14,033 "
             "source rows, so it is comparable only with alias_object_pairs_if_dup_and_nonex_rows_were_indexed, "
             "not with the 13,371-object alias_object_pairs.")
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
    rc = record.get("core", {}).get("row_counts")
    if rc:
        if rc.get("objects") != counts.get("objects"):
            problems.append("core.row_counts.objects is not counts.objects")
        if rc.get("redirects") != counts.get("dup", 0) + counts.get("nonex", 0):
            problems.append("core.row_counts.redirects is not dup plus nonex")
        if rc.get("aliases") != record.get("aliases", {}).get("alias_object_pairs"):
            problems.append("core.row_counts.aliases is not aliases.alias_object_pairs")
    return problems


# ----------------------------------------------------------------------------- core

def refuse_shipped_path(path):
    """The prototype core must never be written into a shipped or tracked source tree (T-12-06)."""
    resolved = Path(path).expanduser().resolve()
    for name in FORBIDDEN_OUTPUT_DIRS:
        root = (REPO / name).resolve()
        if resolved == root or root in resolved.parents:
            raise ProbeError(f"refusing to write the prototype core under {name}/: {resolved}", 2)


def sexagesimal(text, hours):
    """'hh:mm:ss.ss' (hours) or '+dd:mm:ss.s' (degrees) to degrees, rounded to 6 places; empty is None."""
    text = text.strip()
    if not text:
        return None
    sign = -1.0 if text.startswith("-") else 1.0
    a, b, c = text.lstrip("+-").split(":")
    value = sign * (int(a) + int(b) / 60 + float(c) / 3600)
    return round(value * 15 if hours else value, 6)


SCHEMA = """
CREATE TABLE objects (object_key TEXT PRIMARY KEY, name TEXT, type TEXT, ra_deg REAL, dec_deg REAL,
                      const TEXT, family TEXT);
CREATE TABLE aliases (alias_key TEXT, object_key TEXT, PRIMARY KEY (alias_key, object_key)) WITHOUT ROWID;
CREATE TABLE redirects (from_key TEXT PRIMARY KEY, kind TEXT, to_key TEXT, reason TEXT);
"""
CORE_TABLES = ("objects", "aliases", "redirects")


def alias_strings(row):
    names = [row["Name"]]
    if row["M"].strip():
        names.append("M" + row["M"].strip())
    names += row["Identifiers"].split(",") + row["Common names"].split(",")
    return [name.strip() for name in names if name.strip()]


def nearest_rank(sorted_values, fraction):
    return sorted_values[max(0, math.ceil(fraction * len(sorted_values)) - 1)]


def build_core(db, rows, targets):
    """Populate objects, aliases and redirects. Keys are provisional openngc:<Name>; no ObjectId is minted."""
    db.executescript(SCHEMA)
    raw_strings, pairs, all_row_pairs = set(), set(), set()
    objects, redirects = [], []
    for row in rows:
        key = "openngc:" + row["Name"]
        # Reconciliation figure only: the D0 benchmark indexed every source row, Dup and NonEx included.
        all_row_pairs.update((normalise(text), key) for text in alias_strings(row))
        if row["Type"] == "Dup":
            redirects.append((key, "merged", "openngc:" + targets[row["Name"]],
                              "source type Dup; target read from the NGC, IC or M column"))
        elif row["Type"] == "NonEx":
            redirects.append((key, "retired", None, "source states: does not exist"))
        else:
            objects.append((key, row["Name"], row["Type"], sexagesimal(row["RA"], True),
                            sexagesimal(row["Dec"], False), row["Const"].strip() or None, "deep_sky"))
            for text in alias_strings(row):
                raw_strings.add(text)
                pairs.add((normalise(text), key))
    db.executemany("INSERT INTO objects VALUES (?,?,?,?,?,?,?)", objects)
    db.executemany("INSERT INTO aliases VALUES (?,?)", sorted(pairs))
    db.executemany("INSERT INTO redirects VALUES (?,?,?,?)", redirects)
    return raw_strings, pairs, len(all_row_pairs)


def alias_statistics(raw_strings, pairs, all_row_pairs):
    fan_out, per_object = {}, {}
    for alias_key, object_key in pairs:
        fan_out[alias_key] = fan_out.get(alias_key, 0) + 1
        per_object[object_key] = per_object.get(object_key, 0) + 1
    counts = sorted(fan_out.values())
    return {"distinct_alias_strings": len(raw_strings), "distinct_alias_keys": len(fan_out),
            "alias_object_pairs": len(pairs),
            "alias_object_pairs_if_dup_and_nonex_rows_were_indexed": all_row_pairs, "max_fan_out": counts[-1],
            "p99_fan_out": nearest_rank(counts, 0.99), "mean_fan_out": round(sum(counts) / len(counts), 4),
            "longest_alias_bytes": max(len(text.encode("utf-8")) for text in raw_strings),
            "max_aliases_per_object": max(per_object.values()), "note": PAIR_NOTE}


def content_digest(db, tables):
    """SHA-256 over the sorted dump of the tables, independent of SQLite file bytes."""
    digest = hashlib.sha256()
    for table in tables:
        digest.update(f"table {table}\n".encode())
        for line in sorted(json.dumps(list(row), ensure_ascii=False) for row in db.execute(f"SELECT * FROM {table}")):
            digest.update(line.encode("utf-8") + b"\n")
    return digest.hexdigest()


def row_counts(db, tables):
    return {table: db.execute(f"SELECT count(*) FROM {table}").fetchone()[0] for table in tables}


def summarise_ms(values):
    values = sorted(values)
    return {"n": len(values), "p50_ms": round(nearest_rank(values, 0.5), 4),
            "p95_ms": round(nearest_rank(values, 0.95), 4), "max_ms": round(values[-1], 4)}


def desktop_timing(path):
    """2,000 exact and 2,000 prefix lookups against the written file; labelled desktop-not-phone."""
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    keys = [row[0] for row in db.execute("SELECT DISTINCT alias_key FROM aliases ORDER BY alias_key")]
    rng = random.Random(TIMING_SEED)
    exact, prefix = [], []
    for _ in range(TIMING_QUERIES):
        key = rng.choice(keys)
        start = time.perf_counter()
        db.execute("SELECT object_key FROM aliases WHERE alias_key=?", (key,)).fetchall()
        exact.append((time.perf_counter() - start) * 1000)
    for _ in range(TIMING_QUERIES):
        key = rng.choice(keys)
        stem = key[:rng.randint(2, min(len(key), 6))]
        start = time.perf_counter()
        db.execute("SELECT alias_key, object_key FROM aliases WHERE alias_key>=? AND alias_key<? "
                   "ORDER BY alias_key LIMIT 50", (stem, stem + "\U0010ffff")).fetchall()
        prefix.append((time.perf_counter() - start) * 1000)
    db.close()
    return {"label": "desktop-not-phone", "seed": TIMING_SEED, "exact": summarise_ms(exact),
            "prefix_limit_50": summarise_ms(prefix),
            "environment": {"python": platform.python_version(), "sqlite": sqlite3.sqlite_version,
                            "platform": platform.platform()}}


def write_core(path, rows, targets):
    """Write the prototype core file; returns the record's aliases, core and desktop_timing sections."""
    path = Path(path).expanduser()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    raw_strings, pairs, all_row_pairs = build_core(db, rows, targets)
    db.commit()
    section = core_section(db)
    db.execute("VACUUM")
    db.close()
    data = path.read_bytes()
    section["sqlite_bytes"] = len(data)
    section["gzip_bytes"] = len(gzip.compress(data, 9, mtime=0))
    return alias_statistics(raw_strings, pairs, all_row_pairs), section, desktop_timing(path)


def core_section(db):
    return {"key_scheme": "provisional openngc:<Name>; no ObjectId is minted in Phase 12 (hosted minting is the Phase 15 build)",
            "location": "outside the repository; never shipped; not under assets/",
            "row_counts": row_counts(db, CORE_TABLES), "content_sha256": content_digest(db, CORE_TABLES)}


def derive_core(rows, targets):
    """The deterministic core fields, built in memory (used by --check)."""
    db = sqlite3.connect(":memory:")
    raw_strings, pairs, all_row_pairs = build_core(db, rows, targets)
    stats, section = alias_statistics(raw_strings, pairs, all_row_pairs), core_section(db)
    db.close()
    return stats, section


# ----------------------------------------------------------------------------- modes

def write_record(path, record):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


def run_build(args):
    core_out = Path(args.core_out) if args.core_out else Path(inputs_dir(args)) / "astr-core-prototype.db"
    refuse_shipped_path(core_out)  # before any read or write
    derived, rows, targets = derive(Path(inputs_dir(args)))
    aliases, core, timing = write_core(core_out, rows, targets)
    record = {**derived, "aliases": aliases, "core": core, "desktop_timing": timing}
    write_record(args.record, record)
    c = derived["counts"]
    print(f"rows {c['rows']}  dup {c['dup']}  nonex {c['nonex']}  objects {c['objects']}")
    print(f"aliases: {aliases['distinct_alias_strings']} distinct strings, {aliases['alias_object_pairs']} alias-object pairs")
    print(f"core: {core['sqlite_bytes']} bytes, {core['gzip_bytes']} gzip bytes (desktop-not-phone timings recorded)")
    print(f"wrote {args.record}")


def inputs_dir(args):
    return args.inputs or os.environ.get("ASTR_D0_INPUTS") or DEFAULT_INPUTS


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
    derived, rows, targets = derive(Path(args.inputs))
    aliases, core = derive_core(rows, targets)
    derived["aliases"] = aliases
    derived["core"] = {"row_counts": core["row_counts"], "content_sha256": core["content_sha256"]}
    recorded = dict(record)
    recorded["core"] = {key: record.get("core", {}).get(key) for key in ("row_counts", "content_sha256")}
    failed = False
    # Byte sizes and timings are measurements, never part of the comparison.
    for key in ("pins", "counts", "dup_targets", "aliases", "core"):
        if derived[key] != recorded.get(key):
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
    parser.add_argument("--core-out", help="prototype core path (default <inputs>/astr-core-prototype.db); refused under assets/, lib/, test/ and website/")
    parser.add_argument("--record", type=Path, default=DEFAULT_RECORD, help="record path (default docs/data/catalogue-core-probe.json)")
    args = parser.parse_args(argv)
    try:
        return run_check(args) if args.check else run_build(args) or 0
    except ProbeError as error:
        print(f"FAIL {error}", file=sys.stderr)
        return error.code


if __name__ == "__main__":
    raise SystemExit(main())
