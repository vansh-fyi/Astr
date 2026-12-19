#!/usr/bin/env python3
"""Catalogue release builder, local fake-bucket publisher and verifier (Phase 15; not a hosting tool).

A release is one immutable directory: a `manifest.json`, a keyed identity/detail block file with its
fence file (the core), an alias index (blocks plus fences) and any number of optional packs. The
format is described in docs/catalogue-pack-format.md. Nothing here talks to a network or to the
production bucket: `publish-local` writes only into a directory that carries the fake-bucket marker.
The synthetic fixture it builds is stamped `fixture` and `cleared: false`; it can enter the fake bucket
and nowhere else, and a source-built release enters it only after the rights guard in
scripts/catalogue_release_publish.py reads the source matrix itself.

Commands (run with --help):
  build-fixture   write the synthetic fixture release to --out and print a JSON summary (--created-at sets its time)
  publish-local   rights-check a verified release, copy it into a local fake bucket, then switch its pointer
  rollback-local  switch a fake bucket's pointer back to its previous known-good release
  bucket-status   print a fake bucket's pointer, build status (last attempted and last successful) and checks
  dry-run         measure scale from local samples or synthetic rows into the gitignored scratch root
  verify          check every inventory hash, length and block of a release directory
  run             run the restartable source pipeline from a JSON config into a work directory
  sources         report, per matrix source, rights eligibility, local presence, terms and owner adoption
  declare         write what a finished run observed as a declared-coverage proposal (never approved)
  propose-ids     mint stable IDs for objects the ledger lacks into a file outside the repository

Standard library only; reads no secrets and makes no network request.
"""
import argparse
import base64
import hashlib
import json
import os
import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LEDGER_PATH = ROOT / "docs/data/catalogue-id-ledger.jsonl"

MANIFEST_FORMAT = "astr-catalogue-release"
POINTER_FORMAT = "astr-catalogue-pointer"
FENCES_FORMAT = "astr-catalogue-fences"
SCHEMA_VERSION = 1
IDENTITY_VERSION = 1
NORMALISER_VERSION = "alias-1"
CLIENT_FORMAT = 1
ENCODING = "identity"
FAKE_BUCKET_MARKER = ".fake-bucket"

DEFAULT_RELEASE_ID = "fixture-2026-12-18.1"
DEFAULT_CREATED_AT = "2026-12-18T00:00:00Z"
FIXTURE_PACK_ID = "fixture-pack-1"
FIXTURE_SOURCE_ID = "synthetic-fixture"

DETAIL_ROWS_PER_BLOCK = 1
ALIAS_ROWS_PER_BLOCK = 2

# Roles an inventory entry may carry. `pack_*` roles name a pack through the entry's `pack` key.
CORE_ROLES = ("core_detail_blocks", "core_detail_fences", "alias_blocks", "alias_fences")
PACK_ROLES = ("pack_detail_blocks", "pack_detail_fences")
ROLES = CORE_ROLES + PACK_ROLES

MAX_MANIFEST_BYTES = 1024 * 1024
MAX_FILE_BYTES = 256 * 1024 * 1024
MAX_INVENTORY_FILES = 256
MAX_BLOCK_BYTES = 64 * 1024
MAX_PATH_BYTES = 160
MAX_PATH_SEGMENTS = 6

RELEASE_ID_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
SEGMENT_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
CREATED_AT_RE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")
TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{1,512}$")
CURSOR_VERSION = 1
ASCII_SPACE = " \t\n\r\f\v"


class ReleaseError(Exception):
    """A release could not be built, verified or published. `reason` is a stable code."""

    def __init__(self, reason, message=""):
        super().__init__(f"{reason}: {message}" if message else reason)
        self.reason = reason


# ----------------------------------------------------------------------------- encoding

def canonical_bytes(value):
    """Canonical UTF-8 JSON: sorted keys, compact separators, no ASCII escaping."""
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def sha256_hex(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 16), b""):
            digest.update(chunk)
    return digest.hexdigest()


# ----------------------------------------------------------------------------- alias keys

def _ascii_lower(text):
    return "".join(chr(ord(c) + 32) if "A" <= c <= "Z" else c for c in text)


def _ascii_upper(text):
    return "".join(chr(ord(c) - 32) if "a" <= c <= "z" else c for c in text)


def _collapse_space(text):
    """Runs of ASCII whitespace become one space, ends trimmed. Other code points are untouched."""
    words, word = [], []
    for char in text:
        if char in ASCII_SPACE:
            if word:
                words.append("".join(word))
                word = []
        else:
            word.append(char)
    if word:
        words.append("".join(word))
    return " ".join(words)


def _strip_whitespace(text):
    return "".join(c for c in text if c not in ASCII_SPACE)


def normalise_alias_key(namespace, text):
    """Normaliser `alias-1`: the key a lookup compares inside one namespace.

    Names fold ASCII case and ASCII whitespace runs only; every other code point is kept exactly,
    so no Unicode folding is claimed (that is a named later version). Designations also drop ASCII
    whitespace, upper-case ASCII, and strip leading zeros from a number that follows a letter prefix.
    The `legacy_*` namespaces hold keys of retired tables that are matched byte for byte, so their
    text is kept exactly.
    """
    if namespace.startswith("legacy_"):
        return text
    if namespace == "name":
        return _ascii_lower(_collapse_space(text))
    key = _ascii_upper(_strip_whitespace(text))
    match = re.fullmatch(r"([A-Z]*)([0-9]+)([A-Z]*)", key)
    if match:
        prefix, digits, suffix = match.groups()
        return f"{prefix}{digits.lstrip('0') or '0'}{suffix}"
    return key


def utf8_key(*parts):
    """Sort key: UTF-8 bytes, so every language orders keys the same way."""
    return tuple(part.encode("utf-8") for part in parts)


# ----------------------------------------------------------------------------- manifest rules

def is_valid_release_path(path):
    """A relative path of plain ASCII segments: no empty, dot, dotdot, backslash or absolute form."""
    if not isinstance(path, str) or not path or len(path.encode("utf-8")) > MAX_PATH_BYTES:
        return False
    segments = path.split("/")
    if len(segments) > MAX_PATH_SEGMENTS:
        return False
    return all(SEGMENT_RE.fullmatch(segment) for segment in segments)


def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _is_count(value):
    return _is_int(value) and value >= 0


def _is_text(value):
    return isinstance(value, str) and value != ""


def _pack_cycle(requires):
    """True when the pack dependency graph (pack id -> pack ids it requires) has a cycle."""
    state = {}

    def visit(node):
        if state.get(node) == "done":
            return False
        if state.get(node) == "open":
            return True
        state[node] = "open"
        if any(visit(need) for need in requires[node]):
            return True
        state[node] = "done"
        return False

    return any(visit(node) for node in requires)


def _coverage_ok(coverage, packs):
    if not isinstance(coverage, dict) or not _is_text(coverage.get("scope")) or not isinstance(coverage.get("complete"), bool):
        return False
    if not all(_is_count(coverage.get(k)) for k in ("objects", "aliases", "with_detail_in_core")):
        return False
    gaps = coverage.get("known_gaps")
    if not isinstance(gaps, list) or not all(_is_text(g) for g in gaps):
        return False
    listed = coverage.get("packs")
    if not isinstance(listed, list) or not all(isinstance(p, dict) for p in listed):
        return False
    # Dart requires every listed count to be an int (not a bool or a float) and refuses a repeated id.
    if not all(isinstance(p.get("pack_id"), str) and _is_count(p.get("objects")) for p in listed):
        return False
    declared = {p["pack_id"]: p["objects"] for p in packs}
    return {p["pack_id"]: p["objects"] for p in listed} == declared and len(listed) == len(declared)


def _sources_ok(sources):
    if not isinstance(sources, list) or not sources:
        return False
    for source in sources:
        if not isinstance(source, dict):
            return False
        if not all(_is_text(source.get(k)) for k in ("id", "release", "licence", "attribution")):
            return False
        if not all(isinstance(source.get(k), bool) for k in ("cleared", "fixture", "dry_run")):
            return False
    return True


def validate_manifest(manifest, client_format=CLIENT_FORMAT):
    """Return the first reason code this manifest is refused for, or None when it is acceptable.

    The order is part of the format and the Dart decoder applies the same one: shape, format,
    schema, release id, identity and normaliser versions, client bounds, encoding, creation time,
    then each inventory entry, repeated paths and roles, missing core roles, the pack list and its
    dependencies and sizes, the release sizes, coverage, sources and the publishable claim.
    """
    if not isinstance(manifest, dict):
        return "malformed"
    if manifest.get("format") != MANIFEST_FORMAT:
        return "wrong_format"
    if not _is_int(manifest.get("schema_version")) or manifest["schema_version"] != SCHEMA_VERSION:
        return "unsupported_schema"
    release_id = manifest.get("release_id")
    if not isinstance(release_id, str) or not RELEASE_ID_RE.fullmatch(release_id):
        return "bad_release_id"
    if not _is_int(manifest.get("identity_version")):
        return "malformed"
    if manifest["identity_version"] != IDENTITY_VERSION:
        return "unsupported_identity_version"
    if not isinstance(manifest.get("normaliser_version"), str):
        return "malformed"
    if manifest["normaliser_version"] != NORMALISER_VERSION:
        return "unsupported_normaliser"
    client = manifest.get("supported_client")
    if not isinstance(client, dict) or not _is_int(client.get("min")) or not _is_int(client.get("max")):
        return "malformed"
    if client["min"] > client["max"]:
        return "bad_client_bounds"
    if not client["min"] <= client_format <= client["max"]:
        return "client_incompatible"
    if not isinstance(manifest.get("encoding"), str):
        return "malformed"
    if manifest["encoding"] != ENCODING:
        return "unsupported_encoding"
    created_at = manifest.get("created_at")
    if not isinstance(created_at, str) or not CREATED_AT_RE.fullmatch(created_at):
        return "malformed"
    inventory = manifest.get("inventory")
    if not isinstance(inventory, list) or not inventory or len(inventory) > MAX_INVENTORY_FILES:
        return "malformed"
    for entry in inventory:
        reason = _entry_reason(entry)
        if reason is not None:
            return reason
    paths = [entry["path"] for entry in inventory]
    if len(set(paths)) != len(paths):
        return "duplicate_path"
    roles = [(entry["role"], entry.get("pack")) for entry in inventory]
    if len(set(roles)) != len(roles):
        return "duplicate_role"
    if any((role, None) not in roles for role in CORE_ROLES):
        return "missing_role"
    packs = manifest.get("packs")
    if not isinstance(packs, list):
        return "malformed"
    reason = _packs_reason(packs, inventory)
    if reason is not None:
        return reason
    sizes = manifest.get("sizes")
    if not isinstance(sizes, dict) or not _is_count(sizes.get("stored_bytes")) or not _is_count(sizes.get("installed_bytes")):
        return "malformed"
    if sizes["stored_bytes"] != sum(e["length"] for e in inventory) or sizes["installed_bytes"] != sum(e["installed_length"] for e in inventory):
        return "size_mismatch"
    if not _coverage_ok(manifest.get("coverage"), packs):
        return "bad_coverage"
    if not _sources_ok(manifest.get("sources")):
        return "bad_source"
    if not isinstance(manifest.get("publishable"), bool):
        return "malformed"
    if manifest["publishable"] and any(not s["cleared"] or s["fixture"] or s["dry_run"] for s in manifest["sources"]):
        return "uncleared_publishable"
    return None


def _entry_reason(entry):
    if not isinstance(entry, dict):
        return "malformed"
    if not is_valid_release_path(entry.get("path")):
        return "bad_path"
    sha = entry.get("sha256")
    if not isinstance(sha, str) or not SHA256_RE.fullmatch(sha):
        return "bad_hash"
    for key in ("length", "installed_length"):
        value = entry.get(key)
        if not _is_int(value) or value < 0 or value > MAX_FILE_BYTES:
            return "bad_length"
    if entry.get("role") not in ROLES:
        return "unknown_role"
    pack = entry.get("pack")
    if pack is not None and (not isinstance(pack, str) or not RELEASE_ID_RE.fullmatch(pack)):
        return "malformed"
    if (entry["role"] in PACK_ROLES) != (pack is not None):
        return "malformed"
    return None


def _packs_reason(packs, inventory):
    declared = {}
    for pack in packs:
        if not isinstance(pack, dict) or not isinstance(pack.get("pack_id"), str) or not RELEASE_ID_RE.fullmatch(pack["pack_id"]):
            return "malformed"
        if pack["pack_id"] in declared or not isinstance(pack.get("optional"), bool):
            return "malformed"
        requires = pack.get("requires")
        if not isinstance(requires, list) or not all(isinstance(r, str) for r in requires):
            return "malformed"
        if not all(_is_count(pack.get(k)) for k in ("objects", "stored_bytes", "installed_bytes")):
            return "malformed"
        declared[pack["pack_id"]] = pack
    if any(e.get("pack") is not None and e["pack"] not in declared for e in inventory):
        return "unknown_pack"
    for pack_id in declared:
        roles = sorted(e["role"] for e in inventory if e.get("pack") == pack_id)
        if roles != sorted(PACK_ROLES):
            return "pack_without_files"
    for pack in declared.values():
        if any(need != "core" and need not in declared for need in pack["requires"]):
            return "dependency_missing"
    if _pack_cycle({pid: [n for n in p["requires"] if n != "core"] for pid, p in declared.items()}):
        return "dependency_cycle"
    for pid, pack in declared.items():
        files = [e for e in inventory if e.get("pack") == pid]
        if pack["stored_bytes"] != sum(e["length"] for e in files) or pack["installed_bytes"] != sum(e["installed_length"] for e in files):
            return "size_mismatch"
    return None


# ----------------------------------------------------------------------------- lookup cursors

def encode_cursor(release_id, normaliser_version, namespace, key, block, row):
    """A resumable-page token. It names the release, the normaliser and the (namespace, key) scope it
    was issued for, so a reader can refuse it anywhere else."""
    payload = {"v": CURSOR_VERSION, "release": release_id, "normaliser": normaliser_version,
               "ns": namespace, "key": key, "block": block, "row": row}
    return base64.urlsafe_b64encode(canonical_bytes(payload)).decode("ascii").rstrip("=")


def decode_cursor(token, release_id, normaliser_version, namespace, key):
    """Return (block, row), or raise ReleaseError with `malformed`, `wrong_release`,
    `wrong_normaliser` or `wrong_scope`, checked in that order."""
    if not isinstance(token, str) or not TOKEN_RE.fullmatch(token):
        raise ReleaseError("malformed", "cursor text")
    try:
        raw = base64.urlsafe_b64decode(token + "=" * (-len(token) % 4))
        payload = json.loads(raw.decode("utf-8"))
    except (ValueError, UnicodeDecodeError) as error:
        raise ReleaseError("malformed", "cursor body") from error
    if base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=") != token:
        raise ReleaseError("malformed", "cursor is not canonical")
    if not isinstance(payload, dict) or payload.get("v") != CURSOR_VERSION or not _is_int(payload.get("v")):
        raise ReleaseError("malformed", "cursor version")
    if not all(isinstance(payload.get(k), str) for k in ("release", "normaliser", "ns", "key")):
        raise ReleaseError("malformed", "cursor fields")
    if not _is_count(payload.get("block")) or not _is_count(payload.get("row")):
        raise ReleaseError("malformed", "cursor position")
    if payload["release"] != release_id:
        raise ReleaseError("wrong_release")
    if payload["normaliser"] != normaliser_version:
        raise ReleaseError("wrong_normaliser")
    if payload["ns"] != namespace or payload["key"] != key:
        raise ReleaseError("wrong_scope")
    return payload["block"], payload["row"]


# ----------------------------------------------------------------------------- blocks

def encode_blocks(rows, rows_per_block):
    """Return (data_bytes, fence_blocks) for `rows`, a list of (fence_key, record) already sorted."""
    data = bytearray()
    blocks = []
    for start in range(0, len(rows), rows_per_block):
        chunk = rows[start:start + rows_per_block]
        body = b"".join(canonical_bytes(record) + b"\n" for _, record in chunk)
        if len(body) > MAX_BLOCK_BYTES:
            raise ReleaseError("block_too_large", f"{len(body)} bytes")
        blocks.append({"first": chunk[0][0], "offset": len(data), "length": len(body),
                       "rows": len(chunk), "sha256": sha256_hex(body)})
        data += body
    return bytes(data), blocks


def fences_document(kind, blocks, rows_per_block):
    return {"format": FENCES_FORMAT, "schema_version": SCHEMA_VERSION, "kind": kind,
            "rows_per_block": rows_per_block, "blocks": blocks}


# ----------------------------------------------------------------------------- fixture content

def ledger_entry(key, namespace="legacy_seed"):
    """The genesis ledger's id and family for one seed key (Sirius is minted there)."""
    with open(LEDGER_PATH, encoding="utf-8") as handle:
        for line in handle:
            record = json.loads(line)
            if record["kind"] == "mint" and record["ns"] == namespace and record["key"] == key:
                return record
    raise ReleaseError("ledger_entry_missing", f"{namespace}:{key}")


def ledger_ids():
    with open(LEDGER_PATH, encoding="utf-8") as handle:
        return {json.loads(line)["id"] for line in handle}


def _aliases(pairs):
    return [{"ns": ns, "text": text, "key": normalise_alias_key(ns, text)} for ns, text in pairs]


def fixture_objects():
    """Two identities: Sirius (a minted ledger identity the bundled seed also holds) and a
    synthetic pack-only object. The pack object's id uses the ledger's reserved fixture prefix,
    which the real ledger never mints."""
    sirius = ledger_entry("sirius")
    pack_id = "1FXTPACK00001"
    if pack_id in ledger_ids():
        raise ReleaseError("fixture_id_collision", pack_id)
    return [
        {"id": sirius["id"], "family": sirius["family"], "name": sirius["name"], "pack": None,
         "aliases": _aliases([("name", "Sirius"), ("legacy_seed", "sirius")]),
         "detail": {"type": "star", "magnitude": -1.46, "ra": 101.287, "dec": -16.716}},
        {"id": pack_id, "family": "deepSky", "name": "Fixture Pack Object", "pack": FIXTURE_PACK_ID,
         "aliases": _aliases([("name", "Fixture Pack Object"), ("ngc", "NGC 99999")]),
         "detail": {"type": "galaxy", "magnitude": 11.5, "ra": 12.5, "dec": 41.0}},
    ]


# ----------------------------------------------------------------------------- build

def _write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def _inventory_entry(role, path, data, pack=None):
    entry = {"role": role, "path": path, "length": len(data), "installed_length": len(data),
             "sha256": sha256_hex(data)}
    if pack is not None:
        entry["pack"] = pack
    return entry


FIXTURE_SOURCES = [{"id": FIXTURE_SOURCE_ID, "release": "fixture-1", "cleared": False, "fixture": True,
                    "dry_run": False, "licence": "none: synthetic data written by the test builder",
                    "attribution": "Astr test fixture"}]
FIXTURE_GAPS = ["synthetic fixture: not a catalogue and never complete"]


def build_release(out_dir, objects, release_id=DEFAULT_RELEASE_ID, created_at=DEFAULT_CREATED_AT, *,
                  sources=None, scope="fixture", known_gaps=None, rows_per_block=None):
    """Write one immutable release directory for `objects` and return its manifest dict.

    The defaults describe the synthetic fixture. The source pipeline passes its own `sources`,
    `scope`, `known_gaps` and block sizes; a release is never marked complete or publishable here.
    """
    out_dir = Path(out_dir)
    detail_rows = (rows_per_block or {}).get("detail", DETAIL_ROWS_PER_BLOCK)
    alias_rows_per_block = (rows_per_block or {}).get("alias", ALIAS_ROWS_PER_BLOCK)
    if not RELEASE_ID_RE.fullmatch(release_id):
        raise ReleaseError("bad_release_id", release_id)
    ordered = sorted(objects, key=lambda o: utf8_key(o["id"]))
    inventory = []

    core_rows, pack_rows, alias_rows = [], {}, []
    for obj in ordered:
        record = {"id": obj["id"], "family": obj["family"], "name": obj["name"], "record_version": 1,
                  "aliases": obj["aliases"], "pack": obj["pack"]}
        if obj["pack"] is None:
            record["detail"] = obj["detail"]
        else:
            pack_rows.setdefault(obj["pack"], []).append((obj["id"], {"id": obj["id"], "detail": obj["detail"]}))
        core_rows.append((obj["id"], record))
        for alias in obj["aliases"]:
            alias_rows.append({"ns": alias["ns"], "key": alias["key"], "id": obj["id"], "text": alias["text"]})
    alias_rows.sort(key=lambda a: utf8_key(a["ns"], a["key"], a["id"]))
    alias_keyed = [([a["ns"], a["key"]], a) for a in alias_rows]

    def emit(kind, blocks_role, fences_role, base, rows, per_block, pack=None):
        data, blocks = encode_blocks(rows, per_block)
        fences = canonical_bytes(fences_document(kind, blocks, per_block))
        _write(out_dir / f"{base}.blocks", data)
        _write(out_dir / f"{base}.fences.json", fences)
        inventory.append(_inventory_entry(blocks_role, f"{base}.blocks", data, pack))
        inventory.append(_inventory_entry(fences_role, f"{base}.fences.json", fences, pack))

    emit("detail", "core_detail_blocks", "core_detail_fences", "core/detail", core_rows, detail_rows)
    emit("alias", "alias_blocks", "alias_fences", "index/alias", alias_keyed, alias_rows_per_block)
    packs = []
    for pack_id in sorted(pack_rows):
        emit("detail", "pack_detail_blocks", "pack_detail_fences", f"packs/{pack_id}/detail",
             pack_rows[pack_id], detail_rows, pack_id)
        files = [e for e in inventory if e.get("pack") == pack_id]
        packs.append({"pack_id": pack_id, "optional": True, "requires": ["core"],
                      "objects": len(pack_rows[pack_id]),
                      "stored_bytes": sum(e["length"] for e in files),
                      "installed_bytes": sum(e["installed_length"] for e in files)})
    inventory.sort(key=lambda e: e["path"])

    manifest = {
        "format": MANIFEST_FORMAT,
        "schema_version": SCHEMA_VERSION,
        "release_id": release_id,
        "identity_version": IDENTITY_VERSION,
        "normaliser_version": NORMALISER_VERSION,
        "supported_client": {"min": CLIENT_FORMAT, "max": CLIENT_FORMAT},
        "encoding": ENCODING,
        "created_at": created_at,
        "content": {"objects": len(ordered), "aliases": len(alias_rows), "packs": len(packs)},
        "coverage": {
            "scope": scope, "complete": False, "objects": len(ordered),
            "aliases": len(alias_rows),
            "with_detail_in_core": sum(1 for o in ordered if o["pack"] is None),
            "packs": [{"pack_id": p["pack_id"], "objects": p["objects"]} for p in packs],
            "known_gaps": list(FIXTURE_GAPS if known_gaps is None else known_gaps),
        },
        "sizes": {"stored_bytes": sum(e["length"] for e in inventory),
                  "installed_bytes": sum(e["installed_length"] for e in inventory)},
        "inventory": inventory,
        "packs": packs,
        "sources": [dict(source) for source in (FIXTURE_SOURCES if sources is None else sources)],
        "publishable": False,
    }
    reason = validate_manifest(manifest)
    if reason is not None:
        raise ReleaseError(reason, "builder produced a manifest it refuses")
    _write(out_dir / "manifest.json", canonical_bytes(manifest))
    return manifest


def build_fixture(out_dir, release_id=DEFAULT_RELEASE_ID, created_at=DEFAULT_CREATED_AT):
    return build_release(out_dir, fixture_objects(), release_id, created_at)


def summary(release_dir):
    """What an independent reader must see after decoding the manifest."""
    raw = (Path(release_dir) / "manifest.json").read_bytes()
    manifest = json.loads(raw)
    return {
        "release_id": manifest["release_id"],
        "manifest_sha256": sha256_hex(raw),
        "schema_version": manifest["schema_version"],
        "identity_version": manifest["identity_version"],
        "normaliser_version": manifest["normaliser_version"],
        "identities": sorted(o["id"] for o in fixture_objects()),
        "coverage": manifest["coverage"],
        "sizes": manifest["sizes"],
        "inventory": [{"role": e["role"], "path": e["path"], "length": e["length"], "sha256": e["sha256"],
                       "pack": e.get("pack")} for e in manifest["inventory"]],
    }


# ----------------------------------------------------------------------------- verify

def _check_fences(entry, document):
    """The rules the Dart reader enforces when it loads a fence file: format, kind, contiguous
    ranges from offset 0, a block-size cap, at least one row per block, a sha256 per block and
    first keys in order (strictly for detail, non-decreasing for the alias index). Returns the
    blocks and the end offset of the last one."""
    alias = entry["role"] == "alias_fences"

    def refuse(what):
        raise ReleaseError("bad_fences", f"{entry['path']}: {what}")

    if not isinstance(document, dict) or document.get("format") != FENCES_FORMAT or document.get("schema_version") != SCHEMA_VERSION:
        refuse("not a fence file")
    if document.get("kind") != ("alias" if alias else "detail"):
        refuse("wrong fence kind")
    blocks = document.get("blocks")
    if not isinstance(blocks, list):
        refuse("blocks")
    expected = 0
    last = None
    for block in blocks:
        if not isinstance(block, dict):
            refuse("block")
        first, offset, length, rows, digest = (block.get(k) for k in ("first", "offset", "length", "rows", "sha256"))
        if alias:
            if not (isinstance(first, list) and len(first) == 2 and all(isinstance(p, str) for p in first)):
                refuse("alias fence key")
            parts = tuple(first)
        else:
            if not isinstance(first, str):
                refuse("detail fence key")
            parts = (first,)
        if not (_is_int(offset) and _is_int(length) and _is_int(rows)) or not isinstance(digest, str):
            refuse("a field has the wrong type")
        if offset != expected or length < 0 or length > MAX_BLOCK_BYTES or rows < 1 or len(digest) != 64:
            refuse("block range")
        key = utf8_key(*parts)
        if last is not None and (key < last if alias else key <= last):
            refuse("fences are not sorted")
        last = key
        expected = offset + length
    return {"blocks": blocks, "end": expected}


def _row_count(body, path):
    """Non-empty JSON-object lines in a block, as the Dart reader counts them."""
    rows = 0
    try:
        for line in re.split(r"\r\n|\r|\n", body.decode("utf-8")):
            if not line:
                continue
            if not isinstance(json.loads(line), dict):
                raise ValueError("row is not an object")
            rows += 1
    except ValueError as error:
        raise ReleaseError("bad_fences", f"{path}: block does not decode: {error}") from error
    return rows


def verify_release(release_dir):
    """Raise ReleaseError unless every inventory file exists with its declared length and hash,
    its blocks match their fences, and nothing undeclared sits beside them."""
    release_dir = Path(release_dir)
    raw = (release_dir / "manifest.json").read_bytes()
    if len(raw) > MAX_MANIFEST_BYTES:
        raise ReleaseError("manifest_too_large")
    manifest = json.loads(raw)
    reason = validate_manifest(manifest)
    if reason is not None:
        raise ReleaseError(reason, "manifest")
    declared = {"manifest.json"}
    for entry in manifest["inventory"]:
        path = release_dir / entry["path"]
        declared.add(entry["path"])
        if not path.is_file() or path.is_symlink():
            raise ReleaseError("missing_file", entry["path"])
        if path.stat().st_size != entry["length"]:
            raise ReleaseError("length_mismatch", entry["path"])
        if sha256_file(path) != entry["sha256"]:
            raise ReleaseError("hash_mismatch", entry["path"])
        if entry["role"].endswith("_fences"):
            blocks_path = path.with_name(path.name.replace(".fences.json", ".blocks"))
            fences = _check_fences(entry, json.loads(path.read_bytes()))
            data = blocks_path.read_bytes()
            if fences["end"] != len(data):
                raise ReleaseError("bad_fences", f"{entry['path']}: blocks do not cover the file")
            for block in fences["blocks"]:
                body = data[block["offset"]:block["offset"] + block["length"]]
                if len(body) != block["length"] or sha256_hex(body) != block["sha256"]:
                    raise ReleaseError("block_mismatch", entry["path"])
                if _row_count(body, entry["path"]) != block["rows"]:
                    raise ReleaseError("bad_fences", f"{entry['path']}: block row count differs from its fence")
    found = {p.relative_to(release_dir).as_posix() for p in release_dir.rglob("*") if p.is_file()}
    if found != declared:
        raise ReleaseError("undeclared_file", ",".join(sorted(found ^ declared)))
    return manifest


# ----------------------------------------------------------------------------- local fake bucket

def _atomic_write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, temp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    try:
        with os.fdopen(handle, "wb") as out:
            out.write(data)
            out.flush()
            os.fsync(out.fileno())
        os.replace(temp, path)
    except BaseException:
        if os.path.exists(temp):
            os.unlink(temp)
        raise


def publish_local(release_dir, bucket_dir, create=False, **options):
    """Publish a verified, rights-cleared release into a local fake bucket and switch its pointer last.

    The work lives in scripts/catalogue_release_publish.py (rights guard, writer lock, recovery,
    rollback); this is the long-standing entry point. Options: `reconciliation`, `matrix`, `on_seam`.
    Returns the pointer dict.
    """
    import catalogue_release_publish as publication
    return publication.publish_local(release_dir, bucket_dir, create, **options)


# ----------------------------------------------------------------------------- command line

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build-fixture", help="write the synthetic fixture release")
    build.add_argument("--out", required=True)
    build.add_argument("--release-id", default=DEFAULT_RELEASE_ID)
    build.add_argument("--created-at", default=DEFAULT_CREATED_AT, help="the manifest created_at, YYYY-MM-DDTHH:MM:SSZ")
    publish = commands.add_parser("publish-local", help="copy a release into a local fake bucket")
    publish.add_argument("--release", required=True)
    publish.add_argument("--bucket", required=True)
    publish.add_argument("--create-fake-bucket", action="store_true")
    publish.add_argument("--reconciliation", help="the pipeline's reconciliation.json; required unless the release is the synthetic fixture")
    rollback = commands.add_parser("rollback-local", help="switch a fake bucket back to its previous release")
    rollback.add_argument("--bucket", required=True)
    state = commands.add_parser("bucket-status", help="print a fake bucket's pointer and build status")
    state.add_argument("--bucket", required=True)
    dry = commands.add_parser("dry-run", help="scale measurement into the gitignored scratch root; never publishable")
    dry.add_argument("--name", required=True, help="one directory name below .catalogue-scratch")
    dry.add_argument("--samples", help="a local CSV: key,name,family,ra_deg,dec_deg,magnitude")
    dry.add_argument("--synthetic-rows", type=int, help="generate this many deterministic synthetic rows instead")
    dry.add_argument("--replace", action="store_true", help="replace an earlier dry run of this name")
    check = commands.add_parser("verify", help="verify a release directory")
    check.add_argument("--release", required=True)
    run = commands.add_parser("run", help="run the restartable source pipeline (docs/catalogue-build-reproduction.md)")
    run.add_argument("--config", required=True, help="JSON pipeline config (see the reproduction document)")
    run.add_argument("--work", required=True, help="work directory holding the checkpoints; rerun it to resume")
    run.add_argument("--stop-after", choices=["fetch", "validate", "normalise", "resolve", "build", "reconcile"],
                     help="stop once this stage is sealed, as an interrupted run would")
    sources = commands.add_parser("sources", help="report matrix eligibility, presence, terms and adoption")
    sources.add_argument("--inputs", required=True, help="directory the owner staged the input files in")
    declare = commands.add_parser("declare", help="write a declared-coverage proposal from a finished run")
    declare.add_argument("--work", required=True)
    declare.add_argument("--source", required=True)
    declare.add_argument("--out", required=True, help="a new file; an existing file is never overwritten")
    ids = commands.add_parser("propose-ids", help="mint IDs for objects the ledger lacks (idempotent)")
    ids.add_argument("--work", required=True, help="a work directory whose normalise stage is sealed")
    ids.add_argument("--out", required=True, help="a file outside the repository; an existing one is extended")
    args = parser.parse_args(argv)
    try:
        if args.command == "build-fixture":
            build_fixture(args.out, args.release_id, args.created_at)
            print(json.dumps(summary(args.out), indent=2, sort_keys=True))
        elif args.command == "publish-local":
            print(json.dumps(publish_local(args.release, args.bucket, args.create_fake_bucket,
                                           reconciliation=args.reconciliation), sort_keys=True))
        elif args.command in ("rollback-local", "bucket-status", "dry-run"):
            import catalogue_release_publish as publication
            if args.command == "rollback-local":
                print(json.dumps(publication.rollback_local(args.bucket), sort_keys=True))
            elif args.command == "bucket-status":
                print(json.dumps(publication.bucket_state(args.bucket), indent=2, sort_keys=True))
            else:
                print(json.dumps(publication.dry_run(args.name, samples=args.samples, synthetic_rows=args.synthetic_rows,
                                                     replace=args.replace), indent=2, sort_keys=True))
        elif args.command == "run":
            import catalogue_release_pipeline as pipeline
            result, document = pipeline.run_command(args.config, args.work, args.stop_after)
            print(json.dumps(document, indent=2, sort_keys=True))
            if args.stop_after is None and not result.reconciled:
                print("refused: the release did not reconcile with its declared coverage", file=sys.stderr)
                return 1
        elif args.command == "sources":
            import catalogue_release_pipeline as pipeline
            print(json.dumps(pipeline.eligibility_report(args.inputs), indent=2, sort_keys=True))
        elif args.command == "declare":
            import catalogue_release_pipeline as pipeline
            out = Path(args.out)
            if out.exists():
                raise ReleaseError("output_exists", str(out))
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(canonical_bytes(pipeline.propose_declaration(args.work, args.source)))
            print(f"wrote {out}: status proposed; a person must review it and set status to approved")
        elif args.command == "propose-ids":
            import catalogue_id_ledger
            import catalogue_release_pipeline as pipeline
            out = Path(args.out)
            if not catalogue_id_ledger.outside_repository(out):
                raise ReleaseError("inside_repository", f"{out}: proposed ids stay outside the repository")
            existing = json.loads(out.read_text(encoding="utf-8")) if out.exists() else None
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(canonical_bytes(pipeline.propose_assignments(args.work, existing)))
            print(f"wrote {out}")
        else:
            verify_release(args.release)
            print("ok")
    except ReleaseError as error:
        print(f"refused: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    # Run the imported module, not `__main__`: the pipeline and publisher import this file by name, and
    # a second copy would make their ReleaseError a different class that `main` could not catch.
    import catalogue_release as _module
    sys.exit(_module.main())
