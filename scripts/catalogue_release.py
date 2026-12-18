#!/usr/bin/env python3
"""Catalogue release builder, local fake-bucket publisher and verifier (Phase 15; not a hosting tool).

A release is one immutable directory: a `manifest.json`, a keyed identity/detail block file with its
fence file (the core), an alias index (blocks plus fences) and any number of optional packs. The
format is described in docs/catalogue-pack-format.md. Nothing here talks to a network or to the
production bucket: `publish-local` writes only into a directory that carries the fake-bucket marker.
The synthetic fixture it builds is stamped `fixture` and `cleared: false`, so no hosting step can
accept it.

Commands (run with --help):
  build-fixture   write the synthetic fixture release to --out and print a JSON summary
  publish-local   copy a verified release into a local fake bucket, then switch its pointer
  verify          check every inventory hash, length and block of a release directory

Standard library only; reads no secrets and makes no network request.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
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
MAX_PATH_BYTES = 160
MAX_PATH_SEGMENTS = 6

RELEASE_ID_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
SEGMENT_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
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
    """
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


def validate_manifest(manifest, client_format=CLIENT_FORMAT):
    """Return the first reason code this manifest is refused for, or None when it is acceptable.

    Order matters, and the Dart decoder applies the same order: shape, format, schema, release id,
    then the inventory entry by entry, then the roles.
    """
    if not isinstance(manifest, dict):
        return "malformed"
    if manifest.get("format") != MANIFEST_FORMAT:
        return "wrong_format"
    if manifest.get("schema_version") != SCHEMA_VERSION or not _is_int(manifest.get("schema_version")):
        return "unsupported_schema"
    release_id = manifest.get("release_id")
    if not isinstance(release_id, str) or not RELEASE_ID_RE.fullmatch(release_id):
        return "malformed"
    client = manifest.get("supported_client")
    if not isinstance(client, dict) or not _is_int(client.get("min")) or not _is_int(client.get("max")):
        return "malformed"
    if client["min"] > client["max"] or not client["min"] <= client_format <= client["max"]:
        return "client_incompatible"
    inventory = manifest.get("inventory")
    if not isinstance(inventory, list) or not inventory or len(inventory) > MAX_INVENTORY_FILES:
        return "malformed"
    roles = set()
    for entry in inventory:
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
            return "malformed"
        roles.add((entry["role"], entry.get("pack")))
    if any((role, None) not in roles for role in CORE_ROLES):
        return "missing_role"
    return None


# ----------------------------------------------------------------------------- blocks

def encode_blocks(rows, rows_per_block):
    """Return (data_bytes, fence_blocks) for `rows`, a list of (fence_key, record) already sorted."""
    data = bytearray()
    blocks = []
    for start in range(0, len(rows), rows_per_block):
        chunk = rows[start:start + rows_per_block]
        body = b"".join(canonical_bytes(record) + b"\n" for _, record in chunk)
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


def build_release(out_dir, objects, release_id=DEFAULT_RELEASE_ID, created_at=DEFAULT_CREATED_AT):
    """Write one immutable release directory for `objects` and return its manifest dict."""
    out_dir = Path(out_dir)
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

    emit("detail", "core_detail_blocks", "core_detail_fences", "core/detail", core_rows, DETAIL_ROWS_PER_BLOCK)
    emit("alias", "alias_blocks", "alias_fences", "index/alias", alias_keyed, ALIAS_ROWS_PER_BLOCK)
    packs = []
    for pack_id in sorted(pack_rows):
        emit("detail", "pack_detail_blocks", "pack_detail_fences", f"packs/{pack_id}/detail",
             pack_rows[pack_id], DETAIL_ROWS_PER_BLOCK, pack_id)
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
            "scope": "fixture", "complete": False, "objects": len(ordered),
            "aliases": len(alias_rows),
            "with_detail_in_core": sum(1 for o in ordered if o["pack"] is None),
            "packs": [{"pack_id": p["pack_id"], "objects": p["objects"]} for p in packs],
            "known_gaps": ["synthetic fixture: not a catalogue and never complete"],
        },
        "sizes": {"stored_bytes": sum(e["length"] for e in inventory),
                  "installed_bytes": sum(e["installed_length"] for e in inventory)},
        "inventory": inventory,
        "packs": packs,
        "sources": [{"id": FIXTURE_SOURCE_ID, "release": "fixture-1", "cleared": False, "fixture": True,
                     "dry_run": False, "licence": "none: synthetic data written by the test builder",
                     "attribution": "Astr test fixture"}],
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
            fences = json.loads(path.read_bytes())
            data = blocks_path.read_bytes()
            for block in fences["blocks"]:
                body = data[block["offset"]:block["offset"] + block["length"]]
                if len(body) != block["length"] or sha256_hex(body) != block["sha256"]:
                    raise ReleaseError("block_mismatch", entry["path"])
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


def publish_local(release_dir, bucket_dir, create=False):
    """Copy a verified release into a fake bucket and switch the bucket pointer last.

    Only a directory carrying the fake-bucket marker is accepted, and a release whose manifest is
    not `publishable` can go nowhere else. Returns the pointer dict.
    """
    release_dir, bucket = Path(release_dir), Path(bucket_dir)
    manifest = verify_release(release_dir)
    marker = bucket / FAKE_BUCKET_MARKER
    if create and not bucket.exists():
        bucket.mkdir(parents=True)
        marker.write_text("local fake bucket for tests; never a hosting target\n", encoding="utf-8")
    if not marker.is_file():
        raise ReleaseError("not_a_fake_bucket", str(bucket))
    release_id = manifest["release_id"]
    target = bucket / "releases" / release_id
    if target.exists():
        raise ReleaseError("release_exists", release_id)
    staging = bucket / "releases" / f".{release_id}.partial"
    if staging.exists():
        shutil.rmtree(staging)
    shutil.copytree(release_dir, staging)
    os.replace(staging, target)
    manifest_bytes = (target / "manifest.json").read_bytes()
    pointer = {"format": POINTER_FORMAT, "schema_version": SCHEMA_VERSION, "release_id": release_id,
               "manifest_path": f"releases/{release_id}/manifest.json",
               "manifest_sha256": sha256_hex(manifest_bytes)}
    _atomic_write(bucket / "pointer.json", canonical_bytes(pointer))
    return pointer


# ----------------------------------------------------------------------------- command line

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build-fixture", help="write the synthetic fixture release")
    build.add_argument("--out", required=True)
    build.add_argument("--release-id", default=DEFAULT_RELEASE_ID)
    publish = commands.add_parser("publish-local", help="copy a release into a local fake bucket")
    publish.add_argument("--release", required=True)
    publish.add_argument("--bucket", required=True)
    publish.add_argument("--create-fake-bucket", action="store_true")
    check = commands.add_parser("verify", help="verify a release directory")
    check.add_argument("--release", required=True)
    args = parser.parse_args(argv)
    try:
        if args.command == "build-fixture":
            build_fixture(args.out, args.release_id)
            print(json.dumps(summary(args.out), indent=2, sort_keys=True))
        elif args.command == "publish-local":
            print(json.dumps(publish_local(args.release, args.bucket, args.create_fake_bucket), sort_keys=True))
        else:
            verify_release(args.release)
            print("ok")
    except ReleaseError as error:
        print(f"refused: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
