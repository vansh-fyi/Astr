#!/usr/bin/env python3
"""Astr object identity ledger tool (build tooling, not app code).

The ledger (docs/data/catalogue-id-ledger.jsonl) is irreplaceable state. It is append-only:
Astr object IDs are opaque random values minted once and never derived from a source key, so
saved references, packs and index files can embed them. Merges, splits and retirements are
appended as ledger lines; the permanent redirect table is a projection of the ledger.

Each line is canonical JSON (sorted keys, compact separators, UTF-8) and carries `prev`, the
hex SHA-256 of the previous line's bytes (without the newline), so edited history or a
re-assigned ID is detected. Kinds: mint, bind, merge, split, retire.

Flags:
  --propose OUT           write a genesis proposal OUTSIDE the repository (idempotent: existing
                          (ns, key) to ID assignments in OUT are kept, only new keys are minted)
  --table                 print the proposal / ledger as an owner-readable markdown table
  --check                 verify a ledger (chain, uniqueness, repository inventory, fixtures)
  --commit-proposal OUT   copy an approved, checked proposal into the repository ledger and
                          write the decision record (never rewrites; append-only prefix rule)
  --ledger PATH           ledger to read for --check / --table (default: the repository ledger)
  --emit-dart PATH        write the legacy-ID table data (a generated Dart file) from the ledger
  --check-dart PATH       exit non-zero when PATH differs from freshly generated Dart table data

Standard library only; reads no secrets and makes no network request.
"""
import argparse
import hashlib
import json
import re
import secrets
import sqlite3
import sys
from datetime import date
from pathlib import Path

from catalogue_identity_check import LIMITS, NAMESPACES, encode_object_id, parse_object_id

ROOT = Path(__file__).resolve().parent.parent
LEDGER_PATH = ROOT / "docs/data/catalogue-id-ledger.jsonl"
DECISIONS_PATH = ROOT / "docs/data/catalogue-id-decisions.json"
VECTORS_PATH = ROOT / "docs/data/catalogue-identity-vectors.json"
SEED_PATH = ROOT / "lib/features/catalog/data/repositories/catalog_repository_impl.dart"
BODY_PATH = ROOT / "lib/features/astronomy/domain/entities/celestial_body.dart"
DB_PATH = ROOT / "assets/db/astr.db"

MINTED_IN = "genesis-2026-12"
FIXTURE_PREFIX = "1FXT"
KINDS = {"mint", "bind", "merge", "split", "retire"}
FAMILIES = {"solarSystem", "star", "constellation", "deepSky", "artificialSatellite"}
ID_SHAPE = "13 Crockford Base32 characters; 62 random bits plus scope bit; first character 0-3 hosted, 4-7 device"
SCOPE_MODELS = {"two-scope", "hosted-only"}
GROWTH_PATH = ROOT / "docs/data/catalogue-growth-2026-12.json"
GROWTH_MINTED_IN = "growth-2026-12"
GENESIS_FIELDS ={"seq", "id", "ns", "key", "kind", "minted_in", "target", "fixture", "prev"}

# Family of every legacy seed slug. A new seed slug without an entry here is an error, so a
# person has to decide its family; nothing is guessed.
SEED_FAMILY = {
    **dict.fromkeys(
        ["sun", "moon", "mercury", "venus", "mars", "jupiter", "saturn", "uranus", "neptune", "pluto"],
        "solarSystem"),
    **dict.fromkeys(
        ["sirius", "canopus", "arcturus", "vega", "capella", "rigel", "procyon", "betelgeuse",
         "altair", "aldebaran"], "star"),
    **dict.fromkeys(
        ["orion", "ursa-major", "cassiopeia", "crux", "scorpius", "leo", "gemini", "andromeda",
         "cygnus", "lyra"], "constellation"),
    **dict.fromkeys(["andromeda-galaxy", "orion-nebula", "pleiades"], "deepSky"),
}

# Objects added after genesis are listed in one reviewable data file (name, family, centre, alias binds). Their
# families are decided there by a person, exactly as above.
if GROWTH_PATH.exists():
    SEED_FAMILY.update({entry["slug"]: entry["family"] for entry in json.loads(GROWTH_PATH.read_text(encoding="utf-8"))["entries"]})


class LedgerError(Exception):
    """A ledger rule was broken; the message names the line and the rule."""


# ----------------------------------------------------------------------------- inventory

def read_inventory():
    """Read the legacy object inventory from the repository (read-only, no coordinates).

    Returns a dict with `seeds` (list of (slug, display name) in file order), `bodies`
    (CelestialBody names), `stars` (id, hip_id, name) and `dsos` (id, messier_id, ngc_id, name).
    """
    seed_text = SEED_PATH.read_text(encoding="utf-8")
    seeds = re.findall(r"id:\s*'([^']+)',\s*name:\s*'([^']+)'", seed_text)
    body_text = BODY_PATH.read_text(encoding="utf-8")
    match = re.search(r"enum\s+CelestialBody\s*\{(.*?);", body_text, re.S)
    if not match:
        raise LedgerError("cannot read the CelestialBody enum")
    bodies = [part.strip() for part in match.group(1).split(",") if part.strip()]
    connection = sqlite3.connect(f"{DB_PATH.as_uri()}?mode=ro", uri=True)
    try:
        stars = connection.execute("SELECT id, hip_id, name FROM stars ORDER BY id").fetchall()
        dsos = connection.execute("SELECT id, messier_id, ngc_id, name FROM dso ORDER BY id").fetchall()
    finally:
        connection.close()
    return {"seeds": seeds, "bodies": bodies, "stars": stars, "dsos": dsos}


# ----------------------------------------------------------------------------- proposal

def title_case(slug):
    return " ".join(part.capitalize() for part in slug.split("-"))


def genesis_specs(inventory):
    """Build the ordered genesis line specs (without ids, seq or prev).

    Joins use the stated name plus the stated catalogue number only, never position or
    coordinates: a SQLite star joins a seed star of the same name; a SQLite DSO joins a seed
    object whose name starts with the row's name and carries the row's Messier number.
    """
    mints, binds = [], []
    seed_by_slug = {slug: name for slug, name in inventory["seeds"]}
    for slug, name in inventory["seeds"]:
        if slug not in SEED_FAMILY:
            raise LedgerError(f"seed slug {slug!r} has no family rule; decide its family first")
        mints.append({"ns": "legacy_seed", "key": slug, "name": name, "family": SEED_FAMILY[slug]})
    for body in inventory["bodies"]:
        if body not in seed_by_slug:
            # The dashboard passes CelestialBody names as object IDs, so these need an identity too.
            mints.append({"ns": "legacy_seed", "key": body, "name": title_case(body), "family": "solarSystem"})
    seed_stars = {name.lower(): slug for slug, name in inventory["seeds"] if SEED_FAMILY[slug] == "star"}
    for row_id, hip_id, name in inventory["stars"]:
        target = seed_stars.get(name.lower())
        if target is not None:
            binds.append({"ns": "legacy_sqlite_star", "key": str(row_id), "of": ("legacy_seed", target)})
            binds.append({"ns": "hip", "key": str(hip_id), "of": ("legacy_seed", target)})
        else:
            mints.append({"ns": "hip", "key": str(hip_id), "name": name, "family": "star"})
            binds.append({"ns": "legacy_sqlite_star", "key": str(row_id), "of": ("hip", str(hip_id))})
    seed_deep = [(slug, name) for slug, name in inventory["seeds"] if SEED_FAMILY[slug] == "deepSky"]
    for row_id, messier_id, ngc_id, name in inventory["dsos"]:
        targets = [slug for slug, seed_name in seed_deep
                   if seed_name.lower().startswith(name.lower()) and f"({messier_id})" in seed_name]
        if len(targets) != 1:
            raise LedgerError(f"DSO {row_id} {name!r}: expected one seed match by name and {messier_id}, got {targets}")
        of = ("legacy_seed", targets[0])
        binds.append({"ns": "legacy_sqlite_dso", "key": str(row_id), "of": of})
        binds.append({"ns": "messier", "key": messier_id, "of": of})
        if ngc_id:
            binds.append({"ns": "ngc", "key": ngc_id, "of": of})
    return mints, binds


def canonical_bytes(record):
    return json.dumps(record, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def read_ledger_bytes(path):
    """Return the raw line byte strings of a ledger file (strict: no blank lines, final newline)."""
    data = Path(path).read_bytes()
    if not data:
        return []
    if not data.endswith(b"\n"):
        raise LedgerError("ledger must end with a newline")
    lines = data[:-1].split(b"\n")
    if any(not line for line in lines):
        raise LedgerError("ledger contains a blank line")
    return lines


def fixture_ids():
    vectors = json.loads(VECTORS_PATH.read_text(encoding="utf-8"))
    return {o["id"] for o in vectors["lookup"]["objects"]}


def mint_id(taken):
    """Mint a scope-0 ID from the OS secure random source; reject zero, fixtures and duplicates."""
    while True:
        random62 = secrets.randbits(62)
        if random62 == 0:
            continue
        candidate = encode_object_id(0, random62)
        if candidate.startswith(FIXTURE_PREFIX) or candidate in taken:
            continue
        return candidate


def existing_assignments(path):
    """(ns, key) -> id for every mint and bind line already in OUT, so a rerun never reshuffles IDs."""
    assignments = {}
    if not Path(path).exists():
        return assignments
    try:
        for line in read_ledger_bytes(path):
            record = json.loads(line)
            assignments.setdefault((record["ns"], record["key"]), record["id"])
    except (LedgerError, ValueError, KeyError) as error:
        # Never fall back to "no assignments": the next --propose would mint a whole new random ID set
        # over a proposal the owner may already have reviewed by ID.
        raise LedgerError(f"existing proposal {path} is unreadable ({error!r}); fix it or move it aside") from error
    return assignments


def build_proposal(inventory, previous):
    """Return the proposal as a list of line bytes. `previous` is the (ns, key) -> id map to keep."""
    mints, binds = genesis_specs(inventory)
    taken = set(previous.values()) | fixture_ids()
    ids = {}
    records = []
    for spec in mints:
        object_id = previous.get((spec["ns"], spec["key"])) or mint_id(taken)
        taken.add(object_id)
        ids[(spec["ns"], spec["key"])] = object_id
        records.append({"id": object_id, "ns": spec["ns"], "key": spec["key"], "kind": "mint",
                        "name": spec["name"], "family": spec["family"]})
    for spec in binds:
        records.append({"id": ids[spec["of"]], "ns": spec["ns"], "key": spec["key"], "kind": "bind"})
    lines, prev = [], ""
    for seq, record in enumerate(records, start=1):
        record.update({"seq": seq, "minted_in": MINTED_IN, "target": [], "fixture": False, "prev": prev})
        line = canonical_bytes(record)
        lines.append(line)
        prev = hashlib.sha256(line).hexdigest()
    return lines


def outside_repository(path):
    resolved = Path(path).expanduser().resolve()
    return resolved != ROOT and ROOT not in resolved.parents


# ----------------------------------------------------------------------------- check

def check_ledger(path):
    """Verify a ledger file; returns the number of lines or raises LedgerError."""
    raw = read_ledger_bytes(path)
    if not raw:
        raise LedgerError("ledger is empty")
    known_fixtures = fixture_ids()
    minted, keyed, seen_keys = set(), {}, set()
    redirected, merge_edges = {}, {}
    prev = ""
    for index, line in enumerate(raw, start=1):
        where = f"line {index}"
        record = json.loads(line)
        if canonical_bytes(record) != line:
            raise LedgerError(f"{where}: not canonical JSON")
        missing = GENESIS_FIELDS - set(record)
        if missing:
            raise LedgerError(f"{where}: missing fields {sorted(missing)}")
        if record["seq"] != index:
            raise LedgerError(f"{where}: seq {record['seq']} is not contiguous")
        if record["prev"] != prev:
            raise LedgerError(f"{where}: hash chain broken")
        prev = hashlib.sha256(line).hexdigest()
        kind, object_id = record["kind"], record["id"]
        if kind not in KINDS:
            raise LedgerError(f"{where}: unknown kind {kind!r}")
        if record["fixture"] is not False or object_id.startswith(FIXTURE_PREFIX) or object_id in known_fixtures:
            raise LedgerError(f"{where}: fixture flag or fixture id")
        if parse_object_id(object_id) is None:
            raise LedgerError(f"{where}: id {object_id!r} is not a canonical ObjectId")
        if kind in ("mint", "bind"):
            if record["ns"] not in NAMESPACES:
                raise LedgerError(f"{where}: unknown namespace {record['ns']!r}")
            pair = (record["ns"], record["key"])
            if not record["key"] or pair in seen_keys:
                raise LedgerError(f"{where}: empty or duplicate (ns, key) {pair}")
            seen_keys.add(pair)
            keyed[pair] = object_id
        if kind == "mint":
            if parse_object_id(object_id) != "hosted":
                raise LedgerError(f"{where}: genesis mint must be hosted scope")
            if object_id in minted:
                raise LedgerError(f"{where}: id {object_id} minted twice")
            if not record.get("name") or record.get("family") not in FAMILIES:
                raise LedgerError(f"{where}: mint needs a name and a known family")
            minted.add(object_id)
        elif kind == "bind":
            if object_id not in minted:
                raise LedgerError(f"{where}: bind refers to an id that was not minted earlier")
        else:
            check_redirect_line(where, record, minted, redirected, merge_edges)
    check_redirect_graph(merge_edges)
    check_inventory(keyed)
    if Path(path).resolve() == LEDGER_PATH.resolve():
        check_head_against_decisions(raw, DECISIONS_PATH)
    return len(raw)


def check_head_against_decisions(raw, decisions_path):
    """The repository ledger may only grow: the decision record's head hash must still be on it.

    The hash chain alone cannot tell a re-chained or regenerated ledger from the approved one, so the
    owner-approved line count and head hash in the decision record anchor the genesis lines.
    """
    if not Path(decisions_path).exists():
        return
    record = json.loads(Path(decisions_path).read_text(encoding="utf-8"))
    lines, head = record.get("lines"), record.get("ledger_head_sha256")
    if not isinstance(lines, int) or lines < 1 or not isinstance(head, str):
        raise LedgerError("decision record has no usable lines / ledger_head_sha256")
    if len(raw) < lines:
        raise LedgerError(f"ledger has {len(raw)} lines but the decision record approved {lines}: it only grows")
    if hashlib.sha256(raw[lines - 1]).hexdigest() != head:
        raise LedgerError(f"ledger line {lines} does not match the approved head hash in the decision record")


def check_redirect_line(where, record, minted, redirected, merge_edges):
    """Shape rules for one merge, split or retire line (these lines can never be removed later).

    merge: exactly one target, not the id itself. split: at least two distinct targets, none the id
    itself. retire: no target and a non-empty reason. Every id and target must have been minted, and
    an id carries at most one redirect line.
    """
    kind, object_id, target = record["kind"], record["id"], record["target"]
    if not isinstance(target, list) or not all(isinstance(t, str) for t in target):
        raise LedgerError(f"{where}: {kind} target must be a list of ids")
    if object_id not in minted or any(t not in minted for t in target):
        raise LedgerError(f"{where}: {kind} refers to an unminted id")
    if object_id in redirected:
        raise LedgerError(f"{where}: id {object_id} already has a {redirected[object_id]} line")
    redirected[object_id] = kind
    if kind == "merge":
        if len(target) != 1:
            raise LedgerError(f"{where}: a merge needs exactly one target, got {len(target)}")
        if target[0] == object_id:
            raise LedgerError(f"{where}: an id cannot merge into itself")
        merge_edges[object_id] = target[0]
    elif kind == "split":
        if len(target) < 2 or len(set(target)) != len(target):
            raise LedgerError(f"{where}: a split needs at least two distinct targets")
        if object_id in target:
            raise LedgerError(f"{where}: a split cannot list its own id as a target")
    else:
        if target:
            raise LedgerError(f"{where}: a retire line has no target")
        reason = record.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            raise LedgerError(f"{where}: a retire line needs a non-empty reason")


def check_redirect_graph(merge_edges):
    """Reject merge cycles and merge chains longer than the redirect depth cap (8 allowed, 9 fail)."""
    cap = LIMITS["redirect_max_depth"]
    for start in merge_edges:
        seen, current, hops = {start}, start, 0
        while current in merge_edges:
            current = merge_edges[current]
            hops += 1
            if current in seen:
                raise LedgerError(f"merge cycle through {start}")
            seen.add(current)
            if hops > cap:
                raise LedgerError(f"merge chain from {start} is longer than {cap} hops")


def check_inventory(keyed):
    """Every legacy object in the repository must have a key in the ledger."""
    inventory = read_inventory()
    required = [("legacy_seed", slug) for slug, _ in inventory["seeds"]]
    required += [("legacy_seed", body) for body in inventory["bodies"]]
    required += [("legacy_sqlite_star", str(row[0])) for row in inventory["stars"]]
    required += [("legacy_sqlite_dso", str(row[0])) for row in inventory["dsos"]]
    absent = [pair for pair in required if pair not in keyed]
    if absent:
        raise LedgerError(f"repository inventory has objects with no ledger key: {absent}")


# ----------------------------------------------------------------------------- table

def render_table(path):
    """Owner-readable markdown: one row per canonical object with every key it carries."""
    objects = {}
    for line in read_ledger_bytes(path):
        record = json.loads(line)
        entry = objects.setdefault(record["id"], {"name": "", "family": "", "keys": []})
        if record["kind"] == "mint":
            entry["name"], entry["family"] = record["name"], record["family"]
        if record["kind"] in ("mint", "bind"):
            entry["keys"].append(f"{record['ns']}:{record['key']}")
    rows = ["| # | Name | Family | Astr ID | Keys |", "|---|------|--------|---------|------|"]
    for number, (object_id, entry) in enumerate(objects.items(), start=1):
        rows.append(f"| {number} | {entry['name']} | {entry['family']} | {object_id} | {', '.join(entry['keys'])} |")
    return "\n".join(rows), len(objects)


# ----------------------------------------------------------------------------- dart table

DART_HEADER = """\
// GENERATED by scripts/catalogue_id_ledger.py --emit-dart from docs/data/catalogue-id-ledger.jsonl; do not edit.
// To change it, append a line to the ledger and regenerate. A test compares this data with the
// ledger, so a hand edit fails.
//
// Each entry is one canonical Astr object with every legacy key the ledger binds to it, in ledger
// order. Joins come from stated namespace keys (HIP and Messier numbers), never from position or name.

/// One legacy key (a namespace wire string and the key inside it) as the ledger states it.
final class LegacyKeyData {
  const LegacyKeyData(this.namespace, this.key);

  final String namespace;
  final String key;
}

/// One canonical object as the ledger mints it, with every key bound to it.
final class LegacyIdEntryData {
  const LegacyIdEntryData({required this.idText, required this.name, required this.family, required this.keys});

  final String idText;
  final String name;
  final String family;
  final List<LegacyKeyData> keys;
}

"""


def dart_string(text):
    """A single-quoted Dart string literal (escapes backslash, quote and the interpolation dollar)."""
    escaped = text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
    return f"'{escaped}'"


def render_dart(path):
    """Generate the Dart table data from a checked ledger (mint and bind lines only).

    Merge, split and retire lines are redirects, applied by the redirect layer, not legacy keys.
    """
    check_ledger(path)
    entries = {}
    for line in read_ledger_bytes(path):
        record = json.loads(line)
        if record["kind"] == "mint":
            entries[record["id"]] = {"name": record["name"], "family": record["family"], "keys": []}
        if record["kind"] in ("mint", "bind"):
            entries[record["id"]]["keys"].append((record["ns"], record["key"]))
    out = [DART_HEADER, "const List<LegacyIdEntryData> legacyGenesisData = <LegacyIdEntryData>[\n"]
    for object_id, entry in entries.items():
        out.append("  LegacyIdEntryData(\n")
        out.append(f"    idText: {dart_string(object_id)},\n")
        out.append(f"    name: {dart_string(entry['name'])},\n")
        out.append(f"    family: {dart_string(entry['family'])},\n")
        out.append("    keys: <LegacyKeyData>[\n")
        for namespace, key in entry["keys"]:
            out.append(f"      LegacyKeyData({dart_string(namespace)}, {dart_string(key)}),\n")
        out.append("    ],\n  ),\n")
    out.append("];\n")
    return "".join(out), len(entries)


def emit_dart(target, source):
    text, count = render_dart(source)
    Path(target).write_text(text, encoding="utf-8")
    print(f"wrote {count} legacy id entries to {target}")


def check_dart(target, source):
    """Fail unless the file at `target` equals a fresh generation from the ledger."""
    text, count = render_dart(source)
    if not Path(target).exists():
        raise LedgerError(f"{target} does not exist; run --emit-dart")
    if Path(target).read_text(encoding="utf-8") != text:
        raise LedgerError(f"{target} differs from the ledger projection; run --emit-dart (never hand edit it)")
    print(f"ok   legacy id table data ({count} entries)")


# ----------------------------------------------------------------------------- append

def append_growth():
    """Append the objects of the growth file that the ledger does not hold yet.

    The ledger only grows: existing lines are never read back into a new file, they are left exactly as they
    are and new lines are added after the last one, chained from its hash. Each new object is one `mint` of its
    seed slug followed by its alias `bind` lines. The decision record (the owner's genesis approval) is not
    touched: `check_head_against_decisions` already allows the ledger to be longer than the approved head.
    """
    growth = json.loads(GROWTH_PATH.read_text(encoding="utf-8"))["entries"]
    check_ledger_without_inventory(LEDGER_PATH)
    raw = read_ledger_bytes(LEDGER_PATH)
    records = [json.loads(line) for line in raw]
    have = {(record["ns"], record["key"]) for record in records if record["kind"] in ("mint", "bind")}
    taken = {record["id"] for record in records} | fixture_ids()
    prev = hashlib.sha256(raw[-1]).hexdigest()
    seq = len(raw)
    new_lines = []
    for entry in growth:
        if ("legacy_seed", entry["slug"]) in have:
            continue
        object_id = mint_id(taken)
        taken.add(object_id)
        lines = [{"id": object_id, "ns": "legacy_seed", "key": entry["slug"], "kind": "mint",
                  "name": entry["name"], "family": entry["family"]}]
        for bind in entry["binds"]:
            if (bind["ns"], bind["key"]) in have:
                raise LedgerError(f"alias {bind['ns']}:{bind['key']} of {entry['slug']} is already bound")
            have.add((bind["ns"], bind["key"]))
            lines.append({"id": object_id, "ns": bind["ns"], "key": bind["key"], "kind": "bind"})
        for record in lines:
            seq += 1
            record.update({"seq": seq, "minted_in": GROWTH_MINTED_IN, "target": [], "fixture": False, "prev": prev})
            line = canonical_bytes(record)
            new_lines.append(line)
            prev = hashlib.sha256(line).hexdigest()
    if not new_lines:
        print("nothing to append")
        return 0
    with LEDGER_PATH.open("ab") as handle:
        handle.write(b"\n".join(new_lines) + b"\n")
    print(f"appended {len(new_lines)} lines ({seq} in all)")
    return 0


def check_ledger_without_inventory(path):
    """The chain, uniqueness and anchor checks of `check_ledger`, before the seed file lists the new objects."""
    saved = globals()["check_inventory"]
    globals()["check_inventory"] = lambda keyed: None
    try:
        return check_ledger(path)
    finally:
        globals()["check_inventory"] = saved


# ----------------------------------------------------------------------------- main

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--append-growth", action="store_true", help="append the growth file's new objects to the ledger")
    parser.add_argument("--propose", metavar="OUT", help="write a genesis proposal outside the repository")
    parser.add_argument("--table", action="store_true", help="print the owner-readable table")
    parser.add_argument("--check", action="store_true", help="verify a ledger")
    parser.add_argument("--commit-proposal", metavar="OUT", help="commit an approved proposal as the ledger")
    parser.add_argument("--ledger", metavar="PATH", help="ledger to read (default: the repository ledger)")
    parser.add_argument("--emit-dart", metavar="PATH", help="write the generated Dart legacy-ID table data")
    parser.add_argument("--check-dart", metavar="PATH", help="verify the Dart table data equals the ledger projection")
    parser.add_argument("--scope-model", choices=sorted(SCOPE_MODELS), default="two-scope",
                        help="owner's scope decision recorded by --commit-proposal (default: two-scope)")
    parser.add_argument("--approved-on", metavar="YYYY-MM-DD", help="approval date (default: today)")
    args = parser.parse_args()
    if args.append_growth:
        try:
            return append_growth()
        except (LedgerError, ValueError, OSError) as error:
            print(f"FAIL id ledger: {error}", file=sys.stderr)
            return 1
    if not (args.propose or args.table or args.check or args.commit_proposal or args.emit_dart or args.check_dart):
        parser.error("one of --propose, --table, --check, --commit-proposal, --emit-dart, --check-dart is required")
    try:
        if args.emit_dart or args.check_dart:
            dart_source = args.ledger or LEDGER_PATH
            if args.emit_dart:
                emit_dart(args.emit_dart, dart_source)
            if args.check_dart:
                check_dart(args.check_dart, dart_source)
            return 0
        if args.propose:
            if not outside_repository(args.propose):
                print(f"FAIL id ledger: refusing to write a proposal inside the repository ({args.propose})",
                      file=sys.stderr)
                return 2
            out = Path(args.propose).expanduser()
            lines = build_proposal(read_inventory(), existing_assignments(out))
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(b"\n".join(lines) + b"\n")
            print(f"wrote {len(lines)} proposal lines to {out}")
        if args.commit_proposal:
            return commit_proposal(Path(args.commit_proposal).expanduser(), args.scope_model,
                                   args.approved_on or date.today().isoformat())
        source = args.ledger or args.propose
        if args.table:
            if not source:
                parser.error("--table needs --ledger PATH or --propose OUT")
            table, count = render_table(source)
            print(table)
            print(f"\n{count} canonical objects")
        if args.check:
            path = args.ledger or (args.propose if args.propose else LEDGER_PATH)
            print(f"ok   id ledger ({check_ledger(path)} lines)")
    except (LedgerError, ValueError, OSError) as error:
        print(f"FAIL id ledger: {error}", file=sys.stderr)
        return 1
    return 0


def commit_proposal(out, scope_model, approved_on):
    """Copy an approved, checked proposal into the repository ledger and write the decision record.

    Refuses when the proposal fails --check, and refuses when the destination ledger already has
    lines that are not a byte-for-byte prefix of the proposal, so appending is the only legal change.
    """
    if scope_model not in SCOPE_MODELS:
        raise LedgerError(f"--scope-model must be one of {sorted(SCOPE_MODELS)} (the owner's decision)")
    if not outside_repository(out):
        raise LedgerError(f"proposal must live outside the repository ({out})")
    check_ledger(out)
    proposal = Path(out).read_bytes()
    existing = LEDGER_PATH.read_bytes() if LEDGER_PATH.exists() else b""
    if existing and not proposal.startswith(existing):
        raise LedgerError("refusing to commit: the repository ledger is not a byte prefix of this proposal "
                          "(the ledger is append-only and is never rewritten)")
    record = {}
    if DECISIONS_PATH.exists():
        record = json.loads(DECISIONS_PATH.read_text(encoding="utf-8"))
        if record.get("scope_model") != scope_model:
            raise LedgerError(f"refusing to change the recorded scope model {record.get('scope_model')!r}")
    lines = read_ledger_bytes(out)
    record.update({
        "scope_model": scope_model,
        "approved_by": record.get("approved_by", "owner"),
        "approved_on": record.get("approved_on", approved_on),
        "lines": len(lines),
        "ledger_head_sha256": hashlib.sha256(lines[-1]).hexdigest(),
        "id_shape": ID_SHAPE,
    })
    LEDGER_PATH.parent.mkdir(parents=True, exist_ok=True)
    LEDGER_PATH.write_bytes(proposal)
    DECISIONS_PATH.write_text(json.dumps(record, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"committed {len(lines)} ledger lines; head {record['ledger_head_sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
