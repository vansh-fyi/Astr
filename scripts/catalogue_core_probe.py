#!/usr/bin/env python3
"""Prototype core builder and reproducibility check (prototype tooling; desktop only; not production).

Reads the owner-staged third-party files and writes counts, statistics and a prototype
SQLite core. It reads files only: it makes no network request, starts no other process and
never executes a command. The owner stages the inputs in the input directory (default
/tmp/astr-d0, or the ASTR_D0_INPUTS environment variable).

Nothing this script produces is shipped, adopted or a phone measurement. Timings are
desktop-not-phone. Third-party raw files are never copied into the repository; only
hashes, counts and statistics are committed (docs/data/catalogue-core-probe.json).

OpenNGC row counts are not object counts: Dup rows are alias redirects to another row and
NonEx rows are retired identities (source: OpenNGC, rows typed Dup and NonEx).

Bright stars (Hipparcos I/239, CC BY-NC 3.0 IGO, credit: ESA) are optional and owner-supplied
as bright-stars.csv with the exact header hip,ra_deg,dec_deg,vmag. Without the file the record
says bright stars were not included and nothing is substituted. A file that is present but
invalid fails the build and none of it is used.

Owner-run inputs (not executed by this script or by Claude)

These are bounded public data reads that the owner chooses to run from the owner's own shell.
They are not licensing requests and need no credentials. Nothing here runs them for you.

  A (stage the directory):
  mkdir -p "${ASTR_D0_INPUTS:-/tmp/astr-d0}"

  B (required OpenNGC files, from docs/catalogue-d0-report.md section 7):
  curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/NGC.csv' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/NGC.csv"
  curl -fL 'https://raw.githubusercontent.com/mattiaverga/OpenNGC/v20260501/database_files/addendum.csv' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/addendum.csv"

  C (optional, one read-only column check of the VizieR table I/239/hip_main):
  curl -fL --get 'https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync' --data-urlencode 'REQUEST=doQuery' --data-urlencode 'LANG=ADQL' --data-urlencode 'FORMAT=csv' --data-urlencode "QUERY=SELECT column_name, unit, description FROM TAP_SCHEMA.columns WHERE table_name = 'I/239/hip_main'"

  D (optional, one bounded query for V at most 6.5, the proposed depth in the D0 report):
  curl -fL --get 'https://tapvizier.cds.unistra.fr/TAPVizieR/tap/sync' --data-urlencode 'REQUEST=doQuery' --data-urlencode 'LANG=ADQL' --data-urlencode 'FORMAT=csv' --data-urlencode 'MAXREC=50000' --data-urlencode 'QUERY=SELECT HIP AS hip, RAICRS AS ra_deg, DEICRS AS dec_deg, Vmag AS vmag FROM "I/239/hip_main" WHERE Vmag <= 6.5' -o "${ASTR_D0_INPUTS:-/tmp/astr-d0}/bright-stars.csv"

  E (record the hash and the date):
  shasum -a 256 "${ASTR_D0_INPUTS:-/tmp/astr-d0}/bright-stars.csv"
  date +%F

The source column names HIP, RAICRS, DEICRS and Vmag in D are expected VizieR names that have
not been verified. C is how the owner confirms them: choose the columns that C describes as ICRS
right ascension and declination in degrees and the V magnitude, and keep the aliases after AS
exactly hip, ra_deg, dec_deg, vmag. A file with exactly 2000 data rows is rejected as a
truncated download. After supplying the file, re-run the build with --bright-stars and then
--check, for example:
  python3 scripts/catalogue_core_probe.py --inputs /tmp/astr-d0 --bright-stars /tmp/astr-d0/bright-stars.csv
  python3 scripts/catalogue_core_probe.py --check --inputs /tmp/astr-d0
"""
import argparse
import csv
import datetime
import gzip
import hashlib
import json
import math
import os
import platform
import random
import re
import sqlite3
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from astr_catalogue_paths import normalise  # noqa: E402  (designation grammar shared with the D0 prototypes)

_OWNER_HEADING = "Owner-run inputs (not executed by this script or by Claude)"
DESCRIPTION = __doc__[:__doc__.index(_OWNER_HEADING)].rstrip()
EPILOG = __doc__[__doc__.index(_OWNER_HEADING):]

REPO = Path(__file__).resolve().parent.parent
DEFAULT_RECORD = REPO / "docs/data/catalogue-core-probe.json"
DEFAULT_INPUTS = "/tmp/astr-d0"
LABEL = "prototype core inputs and counts; desktop; not a phone measurement; not shipped"
OPENNGC_TAG = "v20260501"
PINS = {
    "NGC.csv": "840fe0c9ee1332e551b2e722a0e92726cd7b157914a3d2177602832aadd3aa9e",
    "addendum.csv": "1d8f0914e643ada325a5a94d88d8fefad6a4937a2f77cc34f21483af22b11983",
}
SQLITE_MAGIC = b"SQLite format 3\x00"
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
        stars = record.get("bright_stars", {})
        star_rows = stars.get("rows", 0) if stars.get("included") else 0
        if rc.get("bright_stars") != star_rows:
            problems.append("core.row_counts.bright_stars is not bright_stars.rows")
        if rc.get("aliases") != record.get("aliases", {}).get("alias_object_pairs", 0) + star_rows:
            problems.append("core.row_counts.aliases is not aliases.alias_object_pairs plus the bright-star aliases")
    stars = record.get("bright_stars")
    if stars is not None:
        if stars.get("included"):
            if not (stars.get("rows", 0) >= 1 and len(stars.get("sha256", "")) == 64):
                problems.append("bright_stars is included without rows and a 64-character sha256")
        elif not stars.get("reason"):
            problems.append("bright_stars is not included and states no reason")
    return problems


# ----------------------------------------------------------------------------- core

def refuse_shipped_path(path):
    """The prototype core must live outside the repository and may only replace a SQLite file (T-12-06).

    A denylist of source trees missed the ledger, docs and scripts, and `write_core` unlinks the
    destination first, so the guard is inverted: nothing inside the repository, and nothing that
    already exists and is not a SQLite database.
    """
    resolved = Path(path).expanduser().resolve()
    if resolved == REPO or REPO in resolved.parents:
        raise ProbeError(f"the prototype core must live outside the repository: {resolved}", 2)
    if resolved.is_dir():
        raise ProbeError(f"refusing to replace a directory with the prototype core: {resolved}", 2)
    if resolved.exists() and resolved.stat().st_size > 0:  # an empty file loses nothing
        with resolved.open("rb") as handle:
            magic = handle.read(len(SQLITE_MAGIC))
        if magic != SQLITE_MAGIC:
            raise ProbeError(f"refusing to replace a file that is not a SQLite database: {resolved}", 2)


def refuse_record_path(path, core_out):
    """The record is JSON written over an earlier record only, never over another file."""
    resolved = Path(path).expanduser().resolve()
    if resolved.suffix != ".json":
        raise ProbeError(f"the record path must end in .json: {resolved}", 2)
    if resolved == Path(core_out).expanduser().resolve():
        raise ProbeError("the record and the prototype core cannot be the same file", 2)
    if resolved.is_dir():
        raise ProbeError(f"the record path is a directory: {resolved}", 2)
    if resolved.exists():
        try:
            earlier = json.loads(resolved.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            earlier = None
        if not isinstance(earlier, dict) or earlier.get("label") != LABEL:
            raise ProbeError(f"refusing to overwrite a file that is not a core probe record: {resolved}", 2)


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
CREATE TABLE bright_stars (hip INTEGER PRIMARY KEY, ra_deg REAL, dec_deg REAL, vmag REAL);
"""
OPENNGC_DUMP = (("objects", "SELECT * FROM objects"),
                ("aliases", "SELECT * FROM aliases WHERE object_key LIKE 'openngc:%'"),
                ("redirects", "SELECT * FROM redirects"))
BRIGHT_DUMP = (("aliases_hip", "SELECT * FROM aliases WHERE object_key LIKE 'hip:%'"),
               ("bright_stars", "SELECT * FROM bright_stars"))
BRIGHT_HEADER = ["hip", "ra_deg", "dec_deg", "vmag"]
BRIGHT_MAX_VMAG = 6.5
BRIGHT_TRUNCATED_ROWS = 2000  # a bounded query's default cap: exactly this many rows means a truncated download
BRIGHT_SOURCE = "Hipparcos main catalogue I/239 (CDS VizieR)"
BRIGHT_ABSENT_REASON = "no owner-supplied bright-star file; bright stars not included; nothing substituted"


def alias_strings(row):
    names = [row["Name"]]
    if row["M"].strip():
        names.append("M" + row["M"].strip())
    names += row["Identifiers"].split(",") + row["Common names"].split(",")
    return [name.strip() for name in names if name.strip()]


def nearest_rank(sorted_values, fraction):
    return sorted_values[max(0, math.ceil(fraction * len(sorted_values)) - 1)]


def build_core(db, rows, targets, stars=()):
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
    db.executemany("INSERT INTO bright_stars VALUES (?,?,?,?)", stars)
    # Provisional hip:<n> keys; the HIP aliases are kept out of the OpenNGC alias statistics.
    db.executemany("INSERT INTO aliases VALUES (?,?)", sorted((normalise(f"HIP {hip}"), f"hip:{hip}") for hip, *_ in stars))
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


def content_digest(db, dump):
    """SHA-256 over the sorted dump of the given (label, SQL) selections, independent of SQLite file bytes."""
    digest = hashlib.sha256()
    for label, sql in dump:
        digest.update(f"table {label}\n".encode())
        for line in sorted(json.dumps(list(row), ensure_ascii=False) for row in db.execute(sql)):
            digest.update(line.encode("utf-8") + b"\n")
    return digest.hexdigest()


def row_counts(db):
    return {table: db.execute(f"SELECT count(*) FROM {table}").fetchone()[0]
            for table in ("objects", "aliases", "redirects", "bright_stars")}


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


def write_core(path, rows, targets, stars=()):
    """Write the prototype core file; returns the record's aliases, core and desktop_timing sections."""
    path = Path(path).expanduser()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    raw_strings, pairs, all_row_pairs = build_core(db, rows, targets, stars)
    db.commit()
    section = core_section(db, bool(stars))
    db.execute("VACUUM")
    db.close()
    data = path.read_bytes()
    section["sqlite_bytes"] = len(data)
    section["gzip_bytes"] = len(gzip.compress(data, 9, mtime=0))
    return alias_statistics(raw_strings, pairs, all_row_pairs), section, desktop_timing(path)


def core_section(db, with_stars):
    """content_sha256 covers the whole core (bright stars only when included); openngc_content_sha256 never does."""
    dump = OPENNGC_DUMP + (BRIGHT_DUMP if with_stars else ())
    return {"key_scheme": "provisional openngc:<Name> and hip:<n>; no ObjectId is minted in Phase 12 (hosted minting is the Phase 15 build)",
            "location": "outside the repository; never shipped; not under assets/",
            "row_counts": row_counts(db), "content_sha256": content_digest(db, dump),
            "openngc_content_sha256": content_digest(db, OPENNGC_DUMP)}


def derive_core(rows, targets, stars=()):
    """The deterministic core fields, built in memory (used by --check)."""
    db = sqlite3.connect(":memory:")
    raw_strings, pairs, all_row_pairs = build_core(db, rows, targets, stars)
    stats, section = alias_statistics(raw_strings, pairs, all_row_pairs), core_section(db, bool(stars))
    db.close()
    return stats, section


# ----------------------------------------------------------------------------- bright stars

def read_bright_stars(path):
    """Strictly validate the owner-supplied file. Returns (rows, sha256); any problem raises and none of it is used."""
    path = Path(path)
    if not path.is_file():
        raise ProbeError(f"bright-star file not found: {path}; the owner supplies it (see --help), nothing is substituted", 2)
    digest = sha256_file(path)
    rows, seen = [], set()
    with path.open(newline="", encoding="utf-8") as stream:
        reader = csv.reader(stream)
        header = next(reader, None)
        if header != BRIGHT_HEADER:
            raise ProbeError(f"{path.name}: header must be exactly {','.join(BRIGHT_HEADER)}, found {header}", 1)
        for fields in reader:
            where = f"{path.name} line {reader.line_num}"
            if len(fields) != 4:
                raise ProbeError(f"{where}: expected 4 fields, found {len(fields)}", 1)
            try:
                hip = int(fields[0])
                ra, dec, vmag = (float(value) for value in fields[1:])
            except ValueError:
                raise ProbeError(f"{where}: hip must be an integer and ra_deg, dec_deg, vmag numbers: {fields}", 1)
            if hip <= 0:
                raise ProbeError(f"{where}: hip must be positive, found {hip}", 1)
            if hip in seen:
                raise ProbeError(f"{where}: duplicate hip {hip}", 1)
            if not 0 <= ra < 360:
                raise ProbeError(f"{where}: ra_deg must be at least 0 and below 360, found {fields[1]}", 1)
            if not -90 <= dec <= 90:
                raise ProbeError(f"{where}: dec_deg must be between -90 and 90, found {fields[2]}", 1)
            if not vmag <= BRIGHT_MAX_VMAG:
                raise ProbeError(f"{where}: vmag must be a number at most {BRIGHT_MAX_VMAG}, found {fields[3]}", 1)
            seen.add(hip)
            rows.append((hip, ra, dec, vmag))
    if not rows:
        raise ProbeError(f"{path.name}: no data rows", 1)
    if len(rows) == BRIGHT_TRUNCATED_ROWS:
        raise ProbeError(f"{path.name}: exactly {BRIGHT_TRUNCATED_ROWS} data rows; rejected as a truncated download", 1)
    return sorted(rows), digest


def bright_record(rows, digest, path, retrieved):
    if retrieved:
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", retrieved):
            raise ProbeError(f"--bright-stars-retrieved must be YYYY-MM-DD, found {retrieved!r}", 2)
        try:
            datetime.date.fromisoformat(retrieved)
        except ValueError:
            raise ProbeError(f"--bright-stars-retrieved is not a real date: {retrieved}", 2)
        basis = "owner-stated"
    else:
        modified = datetime.datetime.fromtimestamp(Path(path).stat().st_mtime, datetime.timezone.utc)
        retrieved, basis = modified.date().isoformat(), "file modification time"
    return {"included": True, "supplied_by": "owner", "rows": len(rows), "source": BRIGHT_SOURCE,
            "licence": "CC BY-NC 3.0 IGO", "attribution": "Credit: ESA", "retrieved": retrieved,
            "retrieved_basis": basis, "sha256": digest, "selection": "vmag <= 6.5",
            "note": "measured row count; replaces the unverified 118,000 assumption for this selection"}


# ----------------------------------------------------------------------------- modes

def write_record(path, record):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")


def inputs_dir(args):
    return args.inputs or os.environ.get("ASTR_D0_INPUTS") or DEFAULT_INPUTS


def bright_input(args):
    return Path(inputs_dir(args)) / "bright-stars.csv"


def run_build(args):
    core_out = Path(args.core_out) if args.core_out else Path(inputs_dir(args)) / "astr-core-prototype.db"
    refuse_shipped_path(core_out)  # before any read or write
    refuse_record_path(args.record, core_out)
    derived, rows, targets = derive(Path(inputs_dir(args)))
    stars, bright = (), {"included": False, "reason": BRIGHT_ABSENT_REASON}
    if args.bright_stars:  # validated in full before anything is written; an invalid file is never partly used
        stars, digest = read_bright_stars(args.bright_stars)
        bright = bright_record(stars, digest, args.bright_stars, args.bright_stars_retrieved)
    elif args.bright_stars_retrieved:
        raise ProbeError("--bright-stars-retrieved needs --bright-stars", 2)
    aliases, core, timing = write_core(core_out, rows, targets, stars)
    record = {**derived, "aliases": aliases, "core": core, "desktop_timing": timing, "bright_stars": bright}
    write_record(args.record, record)
    c = derived["counts"]
    print(f"rows {c['rows']}  dup {c['dup']}  nonex {c['nonex']}  objects {c['objects']}")
    print(f"aliases: {aliases['distinct_alias_strings']} distinct strings, {aliases['alias_object_pairs']} alias-object pairs")
    print(f"core: {core['sqlite_bytes']} bytes, {core['gzip_bytes']} gzip bytes (desktop-not-phone timings recorded)")
    if bright["included"]:
        print(f"bright stars: included, {bright['rows']} rows, sha256 {bright['sha256']}")
    else:
        print("bright stars: not included (no --bright-stars file supplied)")
        if bright_input(args).is_file():
            print(f"note: {bright_input(args)} is present; re-run the build with --bright-stars to include it")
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
    recorded_stars = record.get("bright_stars", {"included": False})
    bright_path = bright_input(args)
    stars, star_lines = (), []
    if recorded_stars.get("included"):
        if bright_path.is_file():
            stars, digest = read_bright_stars(bright_path)  # invalid file: FAIL, never partly used
            if len(stars) != recorded_stars.get("rows") or digest != recorded_stars.get("sha256"):
                print("FAIL bright_stars rows or sha256 differ from the committed record")
                return 1
            star_lines.append("bright stars: verified")
        else:
            star_lines.append("bright stars: not verified (input absent)")
    elif bright_path.is_file():
        star_lines.append("note: bright-stars.csv is present but the record says not included; "
                          "re-run the build with --bright-stars")
    else:
        star_lines.append("bright stars: not included (record); input absent")
    derived, rows, targets = derive(Path(args.inputs))
    aliases, core = derive_core(rows, targets, stars)
    derived["aliases"] = aliases
    got_core = {"row_counts": core["row_counts"], "content_sha256": core["content_sha256"],
                "openngc_content_sha256": core["openngc_content_sha256"]}
    want_core = {key: record.get("core", {}).get(key) for key in got_core}
    if recorded_stars.get("included") and not stars:
        # Without the star file the whole-core hash and the star-dependent counts cannot be re-derived;
        # the OpenNGC part still is.
        got_core = {"openngc_content_sha256": core["openngc_content_sha256"]}
        want_core = {"openngc_content_sha256": record.get("core", {}).get("openngc_content_sha256")}
    derived["core"] = got_core
    recorded = {**record, "core": want_core}
    failed = False
    # Byte sizes and timings are measurements, never part of the comparison; neither are retrieved or retrieved_basis.
    for key in ("pins", "counts", "dup_targets", "aliases", "core"):
        if derived[key] != recorded.get(key):
            print(f"FAIL {key} differs from the committed record")
            failed = True
    if failed:
        return 1
    for line in star_lines:
        print(line)
    print("ok   prototype core record reproduces")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=DESCRIPTION, epilog=EPILOG, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--inputs", help="directory with the owner-staged inputs (default ${ASTR_D0_INPUTS:-/tmp/astr-d0})")
    parser.add_argument("--check", action="store_true", help="re-derive the deterministic fields and compare with the record")
    parser.add_argument("--core-out", help="prototype core path (default <inputs>/astr-core-prototype.db); refused inside the repository or over any file that is not a SQLite database")
    parser.add_argument("--record", type=Path, default=DEFAULT_RECORD, help="record path (default docs/data/catalogue-core-probe.json)")
    parser.add_argument("--bright-stars", help="owner-supplied bright-stars.csv (header hip,ra_deg,dec_deg,vmag); validated strictly, never partly used")
    parser.add_argument("--bright-stars-retrieved", help="YYYY-MM-DD the owner retrieved the file (default: the file's modification date, recorded as such)")
    args = parser.parse_args(argv)
    try:
        return run_check(args) if args.check else run_build(args) or 0
    except ProbeError as error:
        print(f"FAIL {error}", file=sys.stderr)
        return error.code


if __name__ == "__main__":
    raise SystemExit(main())
