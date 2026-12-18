#!/usr/bin/env python3
"""Restartable catalogue source pipeline: local snapshot to a reconciled release (Phase 15).

Stages run in a fixed order and each one writes sealed, hashed outputs under a work directory:

  fetch      copy the declared local input files into a snapshot and check their pins (no network)
  validate   parse every source row; each bad row is quarantined with a stable key and a reason
  normalise  classify rows as object, duplicate redirect, exclusion or quarantine; build designations
  resolve    attach a stable Astr ID from the ID ledger (or an explicit assignments file)
  build      write the immutable release directory with scripts/catalogue_release.py
  reconcile  compare observed rows, membership and counts with the approved declared coverage

A checkpoint is keyed by the stage's semantics and version, its relevant configuration, the output
digests of the stages it depends on and the pins, ledger and matrix hashes it reads. Its marker is
written after the outputs are sealed, and the outputs are hashed again before every reuse, so a
missing, edited or half-written checkpoint is rebuilt and never trusted. A rebuilt stage that
produces the same bytes lets the stages after it be reused. Timestamps only go to `run-log.jsonl`;
no payload byte depends on the wall clock. Standard library only; no network request, no secret.

Source adapters (`ADAPTERS`) own parsing for one source family. Families that are not cleared have no
adapter: only the contract below exists for them, and nothing from them can be built here.
"""
from __future__ import annotations

import csv
import dataclasses
import datetime
import hashlib
import json
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_core_probe as probe  # noqa: E402  (OpenNGC Dup resolution and coordinate parsing)
import catalogue_release as release  # noqa: E402
from catalogue_release import ReleaseError, canonical_bytes, sha256_file, sha256_hex  # noqa: E402

MATRIX_PATH = release.ROOT / "docs/data/catalogue-source-matrix.json"

PIPELINE_VERSION = 1
STAGES = ("fetch", "validate", "normalise", "resolve", "build", "reconcile")
# Bumping a version invalidates that stage's checkpoints; the stages after it rerun only if its bytes change.
STAGE_VERSIONS = {"fetch": 1, "validate": 1, "normalise": 1, "resolve": 1, "build": 1, "reconcile": 1}

CHECKPOINT_FORMAT = "astr-catalogue-checkpoint"
RECONCILIATION_FORMAT = "astr-catalogue-reconciliation"
DECLARED_FORMAT = "astr-catalogue-declared-coverage"
COUNT_KEYS = ("raw_rows", "accepted", "duplicate_redirects", "excluded", "quarantined")
MEMBERSHIP_KEYS = ("accepted", "duplicate_redirects", "excluded", "quarantined")
REPORT_LIMIT = 20
CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
DEEP_SKY_PACK = "openngc-deep-sky-1"


# ----------------------------------------------------------------------------- configuration

@dataclasses.dataclass
class SourceInput:
    """One source family's local input: where its files are, their pins and its declared coverage."""
    source: str
    inputs_dir: str
    declared_coverage: str
    pins: dict = dataclasses.field(default_factory=dict)
    run_kind: str = "fixture"  # "fixture" (synthetic or unpinned data) or "real" (pinned, cleared source)
    approved_fingerprint: str | None = None  # sha256 of the declared coverage the owner approved


@dataclasses.dataclass
class PipelineConfig:
    sources: list
    release_id: str = release.DEFAULT_RELEASE_ID
    created_at: str = release.DEFAULT_CREATED_AT
    ledger: str = str(release.LEDGER_PATH)
    assignments: str | None = None
    id_policy: str = "ledger"  # "ledger" quarantines unminted keys; "ledger-or-fixture" mints 1FXT test ids
    matrix: str = str(MATRIX_PATH)
    rows_per_block: dict = dataclasses.field(default_factory=lambda: {"detail": 32, "alias": 64})


def load_config(path):
    """Read a JSON config file. Relative paths resolve against the file's directory."""
    path = Path(path)
    raw = json.loads(path.read_text(encoding="utf-8"))
    base = path.parent

    def resolve(value):
        return None if value is None else str((base / value).resolve())

    sources = [SourceInput(source=s["source"], inputs_dir=resolve(s["inputs_dir"]),
                           declared_coverage=resolve(s["declared_coverage"]), pins=s.get("pins", {}),
                           run_kind=s.get("run_kind", "fixture"),
                           approved_fingerprint=s.get("approved_fingerprint")) for s in raw["sources"]]
    config = PipelineConfig(sources=sources)
    for name in ("release_id", "created_at", "id_policy", "rows_per_block"):
        if name in raw:
            setattr(config, name, raw[name])
    for name in ("ledger", "assignments", "matrix"):
        if name in raw:
            setattr(config, name, resolve(raw[name]))
    return config


# ----------------------------------------------------------------------------- small helpers

def _read_jsonl(path):
    return [json.loads(line) for line in Path(path).read_text(encoding="utf-8").splitlines() if line]


def _write_jsonl(path, records):
    Path(path).write_bytes(b"".join(canonical_bytes(record) + b"\n" for record in records))


def _write_json(path, value):
    Path(path).write_bytes(canonical_bytes(value))


def _hash_tree(root):
    root = Path(root)
    return {p.relative_to(root).as_posix(): sha256_file(p) for p in sorted(root.rglob("*")) if p.is_file()}


def _remove(path):
    path = Path(path)
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    elif path.exists() or path.is_symlink():
        path.unlink()


def fixture_id(namespace, key):
    """Deterministic test id in the ledger's reserved `1FXT` range; the real ledger never mints it."""
    number = int.from_bytes(hashlib.sha256(f"{namespace}:{key}".encode("utf-8")).digest()[:6], "big")
    chars = []
    for _ in range(9):
        chars.append(CROCKFORD[number & 31])
        number >>= 5
    return "1FXT" + "".join(reversed(chars))


def read_matrix(path):
    matrix = json.loads(Path(path).read_text(encoding="utf-8"))
    return {row["id"]: row for row in matrix["sources"]}


# ----------------------------------------------------------------------------- source adapters

class SourceAdapter:
    """Contract every source family implements. An adapter only parses local files it is handed.

    files          input file names expected in the snapshot directory
    known_pins     file name -> sha256 approved for a `real` run (empty: the owner supplies the pin)
    version        part of the validate and normalise checkpoint keys; bump it when parsing changes
    validate(dir)  return one row dict per source row: key, file, line, data, status, reason
    normalise(rows) return one record dict per accepted row (see `_record`)
    """
    source_id = ""
    version = 1
    files: tuple = ()
    known_pins: dict = {}

    def validate(self, snapshot_dir):
        raise NotImplementedError

    def normalise(self, rows):
        raise NotImplementedError


def _row(key, file, line, data, reason=None):
    return {"key": key, "file": file, "line": line, "data": data,
            "status": "quarantined" if reason else "accepted", "reason": reason}


def _record(row, status, reason=None, **fields):
    return {"key": row["key"], "file": row["file"], "line": row["line"], "status": status, "reason": reason, **fields}


OPENNGC_COLUMNS = ("Name", "Type", "RA", "Dec", "Const", "V-Mag", "M", "NGC", "IC", "Identifiers", "Common names")
OPENNGC_TYPES = {"*", "**", "*Ass", "OCl", "GCl", "Cl+N", "G", "GPair", "GTrpl", "GGroup", "PN", "HII",
                 "DrkN", "EmN", "Neb", "RfN", "SNR", "Nova", "NonEx", "Dup", "Other"}


def display_designation(name):
    return re.sub(r"^(NGC|IC)\s*0*(?=\d)", lambda m: m.group(1) + " ", name.strip())


def designation_alias(text):
    """(namespace, display text) for one designation string; anything unrecognised is a plain name."""
    match = re.fullmatch(r"(NGC|IC|PGC|M)\s*0*(\d+)([A-Za-z]{0,2})", text.strip())
    if match:
        prefix, number, suffix = match.groups()
        namespace = {"NGC": "ngc", "IC": "ic", "PGC": "pgc", "M": "messier"}[prefix]
        return namespace, f"{prefix}{'' if prefix == 'M' else ' '}{number}{suffix}"
    return "name", text.strip()


class OpenNgcAdapter(SourceAdapter):
    """OpenNGC NGC.csv plus addendum.csv (semicolon separated). Dup rows redirect, NonEx rows are excluded."""
    source_id = "openngc"
    files = ("NGC.csv", "addendum.csv")
    known_pins = dict(probe.PINS)

    def validate(self, snapshot_dir):
        rows = []
        for name in self.files:
            with (Path(snapshot_dir) / name).open(newline="", encoding="utf-8") as stream:
                reader = csv.DictReader(stream, delimiter=";")
                missing = [c for c in OPENNGC_COLUMNS if c not in (reader.fieldnames or [])]
                if missing:
                    raise ReleaseError("bad_header", f"{name} lacks {missing}")
                for fields in reader:
                    data = {column: (fields.get(column) or "").strip() for column in OPENNGC_COLUMNS}
                    key = f"openngc:{data['Name']}" if data["Name"] else f"line:{name}:{reader.line_num}"
                    reason = None
                    for column in ("Name", "Type"):
                        if not data[column]:
                            reason = f"missing_required:{column}"
                            break
                    rows.append(_row(key, name, reader.line_num, data, reason))
        return rows

    def normalise(self, rows):
        data_rows = [row["data"] for row in rows]
        targets, summary = probe.resolve_dups(data_rows)
        unresolved = {d["name"]: d["reason"] for d in summary["details"]}
        records = []
        for row in rows:
            data = row["data"]
            if data["Type"] == "Dup":
                if data["Name"] in unresolved:
                    records.append(_record(row, "quarantined", f"dup_target_unresolved:{unresolved[data['Name']]}"))
                else:
                    records.append(_record(row, "duplicate_redirect", target=f"openngc:{targets[data['Name']]}",
                                           designation=display_designation(data["Name"])))
            elif data["Type"] == "NonEx":
                records.append(_record(row, "excluded", "nonexistent_in_source"))
            else:
                records.append(self._object(row))
        return records

    def _object(self, row):
        data = row["data"]
        key = probe.normalise(data["Name"])
        match = re.match(r"(NGC|IC)\d", key)
        namespace = match.group(1).lower() if match else "unknown"
        commons = [c.strip() for c in data["Common names"].split(",") if c.strip()]
        aliases = [{"ns": namespace, "text": display_designation(data["Name"])}]
        if data["M"]:
            aliases.append({"ns": "messier", "text": f"M{data['M'].lstrip('0') or '0'}"})
        for text in [t for t in data["Identifiers"].split(",") if t.strip()]:
            ns, shown = designation_alias(text)
            aliases.append({"ns": ns, "text": shown})
        aliases += [{"ns": "name", "text": text} for text in commons]
        name = commons[0] if commons else display_designation(data["Name"])
        aliases.append({"ns": "name", "text": name})
        magnitude = None
        if data["V-Mag"]:
            try:
                magnitude = float(data["V-Mag"])
            except ValueError:
                magnitude = None
        detail = {"type": data["Type"], "magnitude": magnitude, "ra": probe.sexagesimal(data["RA"], True),
                  "dec": probe.sexagesimal(data["Dec"], False), "const": data["Const"] or None}
        return _record(row, "object", ident={"ns": namespace, "key": key}, family="deepSky", name=name,
                       aliases=aliases, detail=detail, tier="core" if data["M"] else DEEP_SKY_PACK)


ADAPTERS = {OpenNgcAdapter.source_id: OpenNgcAdapter}


def get_adapter(source_id):
    if source_id not in ADAPTERS:
        raise ReleaseError("unknown_source", source_id)
    return ADAPTERS[source_id]()


# ----------------------------------------------------------------------------- identities

def load_ledger(path):
    """(ns, key) -> id for every mint and bind line, id -> mint name, id -> redirect kind.

    The hash chain is verified by `catalogue_id_ledger.py --check`; this reader only follows the lines.
    """
    ids, names, redirected = {}, {}, {}
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        record = json.loads(line)
        if record["kind"] in ("mint", "bind"):
            ids[(record["ns"], record["key"])] = record["id"]
        if record["kind"] == "mint":
            names[record["id"]] = record["name"]
        if record["kind"] in ("merge", "split", "retire"):
            redirected[record["id"]] = record["kind"]
    return ids, names, redirected


def load_assignments(path):
    if path is None:
        return {}
    document = json.loads(Path(path).read_text(encoding="utf-8"))
    return {(a["ns"], a["key"]): a["id"] for a in document["assignments"]}


# ----------------------------------------------------------------------------- pipeline

class PipelineResult:
    def __init__(self, stages, reconciled, release_dir, report):
        self.stages = stages            # stage -> {"action": "built" | "reused", "why": str}
        self.reconciled = reconciled    # True only when every check passed and the release is acknowledged
        self.release_dir = release_dir  # the release directory when reconciled, else None
        self.report = report            # the reconciliation report

    @property
    def actions(self):
        return {stage: info["action"] for stage, info in self.stages.items()}


class Pipeline:
    def __init__(self, config, work_dir, on_event=None):
        self.config = config
        self.work = Path(work_dir)
        self.on_event = on_event
        self.stages = {}
        self.digests = {}

    # ------------------------------------------------------------------ checkpoints

    def _emit(self, event, stage):
        with open(self.work / "run-log.jsonl", "a", encoding="utf-8") as log:
            stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            log.write(json.dumps({"at": stamp, "event": event, "stage": stage}) + "\n")
        if self.on_event:
            self.on_event(event, stage)

    def out(self, stage):
        return self.work / "checkpoints" / stage / "out"

    def _why_not_reusable(self, stage, key):
        base = self.work / "checkpoints" / stage
        try:
            marker = json.loads((base / "marker.json").read_bytes())
        except (OSError, ValueError):
            return "no_marker"
        if marker.get("format") != CHECKPOINT_FORMAT or marker.get("stage") != stage:
            return "bad_marker"
        if marker.get("key") != key:
            return "key_changed"
        out = base / "out"
        if not out.is_dir() or _hash_tree(out) != marker.get("outputs"):
            return "outputs_changed"
        return None

    def _stage(self, stage, material, build):
        key = sha256_hex(canonical_bytes({"pipeline": PIPELINE_VERSION, "stage": stage,
                                          "version": STAGE_VERSIONS[stage], "material": material}))
        base = self.work / "checkpoints" / stage
        why = self._why_not_reusable(stage, key)
        if why is None:
            self.stages[stage] = {"action": "reused", "why": "valid_checkpoint"}
            self._emit("reused", stage)
        else:
            self._emit("start", stage)
            _remove(base / "marker.json")  # nothing trusts a half-replaced checkpoint
            partial = base / "partial"
            _remove(partial)
            partial.mkdir(parents=True)
            build(partial)
            self._emit("built", stage)
            outputs = _hash_tree(partial)
            _remove(base / "out")
            os.replace(partial, base / "out")
            release._atomic_write(base / "marker.json", canonical_bytes(
                {"format": CHECKPOINT_FORMAT, "stage": stage, "key": key, "outputs": outputs}))
            self.stages[stage] = {"action": "built", "why": why}
            self._emit("sealed", stage)
        self.digests[stage] = sha256_hex(canonical_bytes(json.loads((base / "marker.json").read_bytes())["outputs"]))
        return self.out(stage)

    # ------------------------------------------------------------------ run

    def run(self, stop_after=None):
        self.work.mkdir(parents=True, exist_ok=True)
        adapters = {s.source: get_adapter(s.source) for s in self.config.sources}
        for name in STAGES:
            getattr(self, f"_stage_{name}")(adapters)
            if stop_after == name:
                return PipelineResult(dict(self.stages), False, None, None)
        report = json.loads((self.out("reconcile") / "reconciliation.json").read_bytes())
        reconciled = report["acknowledged"]
        release_dir = self.out("build") / "release" if reconciled else None
        return PipelineResult(dict(self.stages), reconciled, release_dir, report)

    # ------------------------------------------------------------------ stages

    def _stage_fetch(self, adapters):
        material = []
        for source in self.config.sources:
            files = {}
            for name in adapters[source.source].files:
                path = Path(source.inputs_dir) / name
                files[name] = sha256_file(path) if path.is_file() else None
            material.append({"source": source.source, "files": files, "pins": source.pins})

        def build(out):
            snapshot = {}
            for source in self.config.sources:
                adapter = adapters[source.source]
                target = out / "snapshot" / source.source
                target.mkdir(parents=True)
                snapshot[source.source] = {}
                for name in adapter.files:
                    path = Path(source.inputs_dir) / name
                    if not path.is_file():
                        raise ReleaseError("input_missing", f"{source.source}:{name}; this pipeline never downloads it")
                    digest = sha256_file(path)
                    pin = source.pins.get(name)
                    if pin is not None and pin != digest:
                        raise ReleaseError("pin_mismatch", f"{source.source}:{name} expected {pin}, found {digest}")
                    shutil.copyfile(path, target / name)
                    snapshot[source.source][name] = {"sha256": digest, "bytes": path.stat().st_size,
                                                     "pinned": pin is not None}
            _write_json(out / "snapshot.json", snapshot)

        self._stage("fetch", material, build)

    def _stage_validate(self, adapters):
        material = {"fetch": self.digests["fetch"],
                    "adapters": {s.source: adapters[s.source].version for s in self.config.sources}}

        def build(out):
            rows, summary = [], {}
            for source in self.config.sources:
                found = adapters[source.source].validate(self.out("fetch") / "snapshot" / source.source)
                for row in found:
                    rows.append({"source": source.source, **row})
                summary[source.source] = {"raw_rows": len(found),
                                          "quarantined": sum(1 for r in found if r["status"] == "quarantined")}
            _write_jsonl(out / "rows.jsonl", rows)
            _write_json(out / "validation.json", summary)

        self._stage("validate", material, build)

    def _stage_normalise(self, adapters):
        material = {"validate": self.digests["validate"],
                    "adapters": {s.source: adapters[s.source].version for s in self.config.sources}}

        def build(out):
            rows = _read_jsonl(self.out("validate") / "rows.jsonl")
            records = []
            for source in self.config.sources:
                mine = [r for r in rows if r["source"] == source.source]
                accepted = [r for r in mine if r["status"] == "accepted"]
                normalised = iter(adapters[source.source].normalise(accepted))
                for row in mine:
                    if row["status"] == "accepted":
                        records.append({"source": source.source, **next(normalised)})
                    else:
                        records.append({"source": source.source, "key": row["key"], "file": row["file"],
                                        "line": row["line"], "status": "quarantined", "reason": row["reason"]})
            _write_jsonl(out / "records.jsonl", records)

        self._stage("normalise", material, build)

    def _stage_resolve(self, adapters):
        ledger_hash = sha256_file(self.config.ledger)
        assignments_hash = sha256_file(self.config.assignments) if self.config.assignments else None
        material = {"normalise": self.digests["normalise"], "ledger": ledger_hash,
                    "assignments": assignments_hash, "policy": self.config.id_policy}

        def build(out):
            ledger_ids, names, redirected = load_ledger(self.config.ledger)
            assigned = load_assignments(self.config.assignments)
            records = _read_jsonl(self.out("normalise") / "records.jsonl")
            taken = {}
            for record in records:
                if record["status"] != "object":
                    continue
                pair = (record["ident"]["ns"], record["ident"]["key"])
                object_id = ledger_ids.get(pair) or assigned.get(pair)
                if object_id is None and self.config.id_policy == "ledger-or-fixture":
                    object_id = fixture_id(*pair)
                if object_id is None:
                    self._quarantine(record, "no_stable_id")
                elif object_id in redirected:
                    self._quarantine(record, f"identity_{redirected[object_id]}")
                elif object_id in taken:
                    self._quarantine(record, "id_collision")
                else:
                    taken[object_id] = record["key"]
                    record["id"] = object_id
                    if object_id in names:  # the ledger's name is the authoritative display name
                        record["aliases"] += [{"ns": "name", "text": record["name"]},
                                              {"ns": "name", "text": names[object_id]}]
                        record["name"] = names[object_id]
            by_key = {(r["source"], r["key"]): r for r in records}
            for record in records:
                if record["status"] == "duplicate_redirect":
                    target = by_key.get((record["source"], record["target"]))
                    if target is None or target["status"] != "object":
                        self._quarantine(record, "redirect_target_unavailable")
                    else:
                        record["target_id"] = target["id"]
            _write_jsonl(out / "resolved.jsonl", records)

        self._stage("resolve", material, build)

    @staticmethod
    def _quarantine(record, reason):
        for field in ("ident", "family", "name", "aliases", "detail", "tier", "target", "designation"):
            record.pop(field, None)
        record["status"], record["reason"] = "quarantined", reason

    def _stage_build(self, adapters):
        matrix = read_matrix(self.config.matrix)
        used = {s.source: matrix.get(s.source) for s in self.config.sources}
        material = {"resolve": self.digests["resolve"], "matrix": used,
                    "release_id": self.config.release_id, "created_at": self.config.created_at,
                    "rows_per_block": self.config.rows_per_block,
                    "kinds": {s.source: s.run_kind for s in self.config.sources}}

        def build(out):
            records = _read_jsonl(self.out("resolve") / "resolved.jsonl")
            objects = {}
            for record in records:
                if record["status"] == "object":
                    objects[record["id"]] = {
                        "id": record["id"], "family": record["family"], "name": record["name"],
                        "pack": None if record["tier"] == "core" else record["tier"],
                        "aliases": list(record["aliases"]), "detail": record["detail"], "source": record["source"]}
            for record in records:
                if record["status"] == "duplicate_redirect":
                    objects[record["target_id"]]["aliases"].append({"ns": "name", "text": record["designation"]})
            if not objects:
                raise ReleaseError("no_objects", "nothing was accepted, so there is no release to build")
            built, counts = [], {}
            for obj in objects.values():
                seen, aliases = set(), []
                for alias in obj["aliases"]:
                    full = {"ns": alias["ns"], "text": alias["text"],
                            "key": release.normalise_alias_key(alias["ns"], alias["text"])}
                    if (full["ns"], full["key"]) not in seen:
                        seen.add((full["ns"], full["key"]))
                        aliases.append(full)
                source = obj.pop("source")
                counts.setdefault(source, {"objects": 0, "aliases": 0})
                counts[source]["objects"] += 1
                counts[source]["aliases"] += len(aliases)
                built.append({**obj, "aliases": aliases})
            sources = []
            for source in self.config.sources:
                row = used[source.source]
                if row is None:
                    raise ReleaseError("source_not_in_matrix", source.source)
                sources.append({"id": source.source, "release": row["release"],
                                "cleared": release_cleared(row) and source.run_kind == "real",
                                "fixture": source.run_kind != "real", "dry_run": False,
                                "licence": row["stated_licence"], "attribution": row["attribution_text"]})
            scope = "+".join(s.source for s in self.config.sources)
            release.build_release(out / "release", built, self.config.release_id, self.config.created_at,
                                  sources=sources, scope=scope, rows_per_block=self.config.rows_per_block,
                                  known_gaps=[f"incomplete by policy: only the listed sources ({scope}) are covered"])
            _write_json(out / "build-summary.json", counts)

        self._stage("build", material, build)

    def _stage_reconcile(self, adapters):
        declared = {}
        for source in self.config.sources:
            path = Path(source.declared_coverage)
            declared[source.source] = sha256_file(path) if path.is_file() else None
        material = {"build": self.digests["build"], "resolve": self.digests["resolve"], "declared": declared,
                    "approved": {s.source: s.approved_fingerprint for s in self.config.sources}}

        def build(out):
            records = _read_jsonl(self.out("resolve") / "resolved.jsonl")
            summary = json.loads((self.out("build") / "build-summary.json").read_bytes())
            manifest = release.verify_release(self.out("build") / "release")
            problems, sources = [], {}
            for source in self.config.sources:
                observed = observe(records, summary, source.source)
                sources[source.source] = {"observed": {"counts": observed["counts"], "aliases": observed["aliases"]}}
                problems += compare_declared(source, observed, sources[source.source])
            report = {"format": RECONCILIATION_FORMAT, "schema_version": 1, "release_id": manifest["release_id"],
                      "manifest_sha256": sha256_file(self.out("build") / "release/manifest.json"),
                      "acknowledged": not problems, "problems": problems, "sources": sources}
            _write_json(out / "reconciliation.json", report)

        self._stage("reconcile", material, build)


def release_cleared(row):
    return row["rights_status"].startswith("cleared")


# ----------------------------------------------------------------------------- reconciliation

def observe(records, summary, source):
    """Counts and membership as the pipeline saw them. Aliases are counted separately from objects."""
    mine = [r for r in records if r["source"] == source]
    membership = {
        "accepted": sorted(r["key"] for r in mine if r["status"] == "object"),
        "duplicate_redirects": {r["key"]: r["target"] for r in mine if r["status"] == "duplicate_redirect"},
        "excluded": {r["key"]: r["reason"] for r in mine if r["status"] == "excluded"},
        "quarantined": {r["key"]: r["reason"] for r in mine if r["status"] == "quarantined"},
    }
    counts = {"raw_rows": len(mine), **{k: len(v) for k, v in membership.items()}}
    return {"counts": counts, "membership": membership, "aliases": summary.get(source, {}).get("aliases", 0)}


def _diff(declared, observed):
    if isinstance(observed, dict):
        missing = sorted(k for k in declared if k not in observed or declared[k] != observed[k])
        unexpected = sorted(k for k in observed if k not in declared or declared[k] != observed[k])
    else:
        missing, unexpected = sorted(set(declared) - set(observed)), sorted(set(observed) - set(declared))
    return {"declared_only": missing[:REPORT_LIMIT], "observed_only": unexpected[:REPORT_LIMIT],
            "declared_only_total": len(missing), "observed_only_total": len(unexpected)}


def compare_declared(source, observed, section):
    """Return the problems found comparing one source's observation with its approved declaration."""
    name = source.source
    try:
        declared = json.loads(Path(source.declared_coverage).read_bytes())
    except (OSError, ValueError):
        return [{"source": name, "code": "declared_unreadable", "detail": source.declared_coverage}]
    if not isinstance(declared, dict) or declared.get("format") != DECLARED_FORMAT or declared.get("source") != name:
        return [{"source": name, "code": "declared_unreadable", "detail": "not a declared coverage document"}]
    fingerprint = sha256_hex(canonical_bytes(declared))
    section["declared_fingerprint"] = fingerprint
    problems = []
    if source.approved_fingerprint is not None and source.approved_fingerprint != fingerprint:
        problems.append({"source": name, "code": "declared_changed",
                         "detail": f"approved {source.approved_fingerprint}, found {fingerprint}"})
    if declared.get("counts") != observed["counts"] or declared.get("aliases") != observed["aliases"]:
        problems.append({"source": name, "code": "count_mismatch",
                         "detail": {"declared": {"counts": declared.get("counts"), "aliases": declared.get("aliases")},
                                    "observed": {"counts": observed["counts"], "aliases": observed["aliases"]}}})
    membership = declared.get("membership", {})
    for kind in MEMBERSHIP_KEYS:
        want = membership.get(kind, [] if kind == "accepted" else {})
        if kind == "accepted" and isinstance(want, list):
            want = sorted(want)
        if want != observed["membership"][kind]:
            problems.append({"source": name, "code": "membership_mismatch",
                             "detail": {"set": kind, **_diff(want, observed["membership"][kind])}})
    return problems


# ----------------------------------------------------------------------------- command line

def run_command(config_path, work_dir, stop_after=None):
    result = Pipeline(load_config(config_path), work_dir).run(stop_after)
    document = {"stages": result.stages, "reconciled": result.reconciled,
                "release_dir": str(result.release_dir) if result.release_dir else None,
                "problems": result.report["problems"] if result.report else []}
    return result, document
