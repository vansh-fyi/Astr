#!/usr/bin/env python3
"""Catalogue name-index portions and the exact identifier route (Phase 18, plan 08; not a hosting tool).

A prefix release is one immutable directory built from one verified core release (Phase 15). It holds
what a phone can fetch on demand, a few small files at a time, instead of the whole alias index:

  name/<hex>-<page>.json         `name` aliases sharded by the first `name_width` characters of the key
  typo/<hex>-<page>.json         the same aliases for one-edit recovery: a name sits in the shard of every one-deletion
                                 neighbour's first `typo_width` characters (at most three shards for width 2)
  identifiers/<ns>.index.json    sorted, fenced identifier keys for M, NGC, IC and any PGC aliases the
  identifiers/<ns>.blocks        source actually carries: one index read and one block read per designation
  directory.json                 every shard page with its length and SHA-256 (the cached root, with the manifest)
  manifest.json                  versions, bounds, coverage per namespace and declared query mode, sources

Everything is keyed by the release id, so nothing is ever replaced: a new release is a new directory and
the fake bucket's pointer moves last. Nothing here talks to a network or to the production bucket:
`publish-local` writes only into a directory that carries the fake-bucket marker.

Limits. At most 3 reads and 100 KB of delivered bytes for one search, at most 50 rows, and a shard page of
at most 24 KiB. All of them are provisional implementation limits, none is measured on a phone, and none
is a budget until Phase 20 locks one. Bytes are counted as delivered (the encoding is `identity`); no HTTP
compression is assumed. The width experiment reports gzip sizes for information only.

Rights. The builder reads the source release's own manifest and the source matrix independently of it (the
Phase 15 rights guard). A source-built release also needs the pipeline's acknowledged reconciliation. The
synthetic fixture registry can only ever land in the fake bucket. AT-HYG is a candidate that is not adopted:
the format is exercised with synthetic rows only and a release that names it is refused. PGC2003 is never
read; the `pgc` namespace holds exactly the PGC cross-identifiers the cleared source itself lists and is
declared `alias_only`, so a miss there is never a confirmed absence.

Commands (run with --help):
  build           build a prefix release from a verified core release directory
  build-fixture   build the synthetic fixture (core release and prefix release) for tests and rehearsal
  verify          check every file, hash, page, fence and count of a prefix release
  experiment      print the shard-width experiment for a core release (sizes, pages, worst-case reads)
  publish-local   rights-check a verified prefix release, copy it into a local fake bucket, switch its pointer
  rollback-local  switch a fake bucket's prefix pointer back to the previous release
  query           run the reference reader (prefix, typo or identifier) against a prefix release

Standard library only; reads no secrets and makes no network request.
"""
from __future__ import annotations

import argparse
import gzip
import json
import os
import re
import shutil
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalogue_release as release  # noqa: E402
import catalogue_release_pipeline as pipeline  # noqa: E402
import catalogue_release_publish as publication  # noqa: E402
from catalogue_release import ReleaseError, canonical_bytes, sha256_file, sha256_hex, utf8_key  # noqa: E402

PREFIX_FORMAT = "astr-catalogue-prefix-release"
DIRECTORY_FORMAT = "astr-catalogue-prefix-directory"
SHARD_FORMAT = "astr-catalogue-prefix-shard"
IDENTIFIER_FENCES_FORMAT = "astr-catalogue-identifier-fences"
POINTER_FORMAT = "astr-catalogue-prefix-pointer"
SCHEMA_VERSION = 1
CLIENT_FORMAT = 1
ENCODING = "identity"
BUCKET_DIR = "prefix"  # the folder of a bucket that holds prefix releases and their pointer
POINTER_FILE = f"{BUCKET_DIR}/pointer.json"
DIRECTORY_FILE = "directory.json"
MANIFEST_FILE = "manifest.json"

# Provisional implementation limits (unmeasured proposals; docs/catalogue-search-feasibility.md).
SEARCH_READS = 3
SEARCH_BYTES = 100 * 1024
MAX_ROWS = 50
SHARD_MAX_BYTES = 24 * 1024
IDENTIFIER_BLOCK_MAX_BYTES = 8 * 1024
IDENTIFIER_ROWS_PER_BLOCK = 48
MIN_NAME_WIDTH, MAX_NAME_WIDTH = 2, 4
TYPO_WIDTH_CAP = 2  # a deleted character moves a key to another shard: width w needs up to w+1 reads
MIN_TYPO_TERM, MAX_TYPO_TERM = 4, 40
MAX_SOURCE_ALIAS_ROWS = 400_000
MAX_SOURCE_BLOCK_BYTES = 64 * 1024 * 1024
MAX_RELEASE_BYTES = 32 * 1024 * 1024
MAX_SHARD_PAGES = 20_000
ALIAS_KEY_MAX_BYTES = 128
ALIAS_TEXT_MAX_BYTES = 128
IDENTIFIER_NAMESPACES = ("messier", "ngc", "ic", "pgc")
# Which cleared source a namespace's rows come from. The first entry that the core release lists is used.
NAMESPACE_SOURCES = {"messier": "openngc", "ngc": "openngc", "ic": "openngc", "pgc": "openngc"}
# What a source may declare complete for a namespace. Everything else is `alias_only`: a hit is real, a miss proves nothing.
COMPLETE_ALLOWED = {"openngc": {"messier", "ngc", "ic"}, release.FIXTURE_SOURCE_ID: {"messier", "ngc", "ic"}}

ROLES = ("directory", "identifier_index", "identifier_blocks")
RESERVED = {MANIFEST_FILE}
RELEASE_ID_RE = release.RELEASE_ID_RE
DEFAULT_RELEASE_ID = "prefix-fixture-2026-12-26.1"
DEFAULT_CREATED_AT = "2026-12-26T00:00:00Z"


# ----------------------------------------------------------------------------- keys and shards

def key_prefix(key, width):
    """The shard prefix of a key: its first `width` code points, or the whole key when shorter."""
    return key[:width]


def prefix_hex(prefix):
    return prefix.encode("utf-8").hex()


def shard_path(kind, prefix, page):
    return f"{kind}/{prefix_hex(prefix)}-{page}.json"


def deletion_keys(key):
    """The key and every key with one code point removed: the one-edit deletion neighbourhood."""
    found = {key}
    for index in range(len(key)):
        shorter = key[:index] + key[index + 1:]
        if shorter:
            found.add(shorter)
    return found


def within_one_edit(a, b):
    """True when `a` and `b` differ by one insertion, deletion, substitution or adjacent transposition."""
    if a == b:
        return False
    la, lb = len(a), len(b)
    if abs(la - lb) > 1:
        return False
    if la == lb:
        diff = [i for i in range(la) if a[i] != b[i]]
        if len(diff) == 1:
            return True
        return len(diff) == 2 and diff[1] == diff[0] + 1 and a[diff[0]] == b[diff[1]] and a[diff[1]] == b[diff[0]]
    longer, shorter = (a, b) if la > lb else (b, a)
    for index in range(len(longer)):
        if longer[:index] + longer[index + 1:] == shorter:
            return True
    return False


def _fence_order(*parts):
    return utf8_key(*parts)


def _pages(rows, row_key, base_size, row_size, limit=SHARD_MAX_BYTES):
    """Split sorted `rows` into pages whose canonical size stays within `limit` (at most SHARD_MAX_BYTES).

    `row_size(row, seen_ids)` returns the bytes the row adds (it may add an object entry too); `base_size`
    is the size of an empty page. A row that cannot fit an empty page is a refusal, never silently cut.
    """
    pages, current, seen, size = [], [], set(), base_size
    for row in rows:
        add = row_size(row, seen)
        if current and size + add > limit:
            pages.append(current)
            current, seen, size = [], set(), base_size
            add = row_size(row, seen)
        if size + add > limit:
            raise ReleaseError("row_too_large", f"{row_key(row)!r}")
        current.append(row)
        seen.add(row[1])
        size += add
    if current:
        pages.append(current)
    return pages


# ----------------------------------------------------------------------------- reading the source release

def read_source(source_dir):
    """Verify a core release and return (manifest, identities by id, alias rows). Refuses what cannot be indexed."""
    source_dir = Path(source_dir)
    manifest = release.verify_release(source_dir)
    if manifest["normaliser_version"] != release.NORMALISER_VERSION:
        raise ReleaseError("incompatible_source", "normaliser")
    client = manifest["supported_client"]
    if not client["min"] <= CLIENT_FORMAT <= client["max"]:
        raise ReleaseError("incompatible_source", "client format")
    files = {(e["role"]): e for e in manifest["inventory"] if e.get("pack") is None}
    for role in ("alias_blocks", "core_detail_blocks"):
        if files[role]["length"] > MAX_SOURCE_BLOCK_BYTES:
            raise ReleaseError("oversized_source", role)

    def lines(role):
        for line in (source_dir / files[role]["path"]).read_text(encoding="utf-8").split("\n"):
            if line:
                yield json.loads(line)

    identities = {}
    for record in lines("core_detail_blocks"):
        identities[record["id"]] = {"name": record["name"], "family": record["family"]}
    aliases = []
    for row in lines("alias_blocks"):
        if len(aliases) >= MAX_SOURCE_ALIAS_ROWS:
            raise ReleaseError("oversized_source", "alias rows")
        if row["id"] not in identities:
            raise ReleaseError("orphan_alias", row["id"])
        if (len(row["key"].encode("utf-8")) > ALIAS_KEY_MAX_BYTES or len(row["text"].encode("utf-8")) > ALIAS_TEXT_MAX_BYTES
                or not row["key"]):
            raise ReleaseError("alias_out_of_bounds", row["id"])
        aliases.append({"ns": row["ns"], "key": row["key"], "id": row["id"], "text": row["text"]})
    return manifest, identities, aliases


def _source_label(source):
    return f"{source['id']}-{source['release']}"


def _namespace_source(manifest, namespace):
    """The source stamp the rows of `namespace` belong to, or None when the core release names none of them."""
    wanted = NAMESPACE_SOURCES[namespace]
    for source in manifest["sources"]:
        if source["id"] == wanted:
            return source
    if len(manifest["sources"]) == 1 and manifest["sources"][0]["fixture"]:
        return manifest["sources"][0]
    return None


# ----------------------------------------------------------------------------- shard width experiment

def name_keys(aliases):
    return sorted({(a["key"], a["id"], a["text"]) for a in aliases if a["ns"] == "name"},
                  key=lambda r: utf8_key(r[0], r[1], r[2]))


DESIGNATION_NAME_RE = re.compile(r"^(ngc|ic|m|pgc) ?[0-9]+[a-z]{0,2}$")
DESIGNATION_NAMESPACE = {"ngc": "ngc", "ic": "ic", "m": "messier", "pgc": "pgc"}


def indexable_names(aliases):
    """(rows, excluded): the name aliases the shards hold, and how many were left out. A name that is only a
    designation (`ngc 224`) is left out when the identifier route carries that namespace: a person who types it
    is routed to the designation, and a million of them would crowd every shard that starts with the letters."""
    routed = {a["ns"] for a in aliases if a["ns"] in IDENTIFIER_NAMESPACES}
    rows, excluded = [], 0
    for row in name_keys(aliases):
        match = DESIGNATION_NAME_RE.match(row[0])
        if match and DESIGNATION_NAMESPACE[match.group(1)] in routed:
            excluded += 1
        else:
            rows.append(row)
    return rows, excluded


def _shard_sizes(rows, width, key_of):
    sizes = {}
    for row in rows:
        prefix = key_prefix(key_of(row), width)
        sizes[prefix] = sizes.get(prefix, 0) + len(canonical_bytes(list(row))) + 1
    return sizes


def typo_membership(rows, width):
    """({shard prefix: rows}, exclusions): a name goes to the shard of every prefix its one-deletion neighbourhood
    reaches, so a query finds it by reading the shards of its own neighbourhood. Names outside the length bounds
    are excluded and counted."""
    shards, excluded = {}, {"too_short": 0, "too_long": 0}
    for row in rows:
        key = row[0]
        if len(key) < MIN_TYPO_TERM:
            excluded["too_short"] += 1
            continue
        if len(key) > MAX_TYPO_TERM:
            excluded["too_long"] += 1
            continue
        for prefix in sorted({key_prefix(dk, width) for dk in deletion_keys(key)}, key=lambda p: utf8_key(p)):
            shards.setdefault(prefix, []).append(row)
    return shards, excluded


def choose_name_width(rows):
    """The smallest width (2 to 4) whose largest shard fits one page; 4 when none does (pages take the rest)."""
    for width in range(MIN_NAME_WIDTH, MAX_NAME_WIDTH + 1):
        if max(_shard_sizes(rows, width, lambda r: r[0]).values(), default=0) <= SHARD_MAX_BYTES:
            return width
    return MAX_NAME_WIDTH


def experiment(aliases):
    """The width experiment: for each width, shard count, largest shard, gzip total and the worst reads of a typo."""
    rows, left_out = indexable_names(aliases)
    report = {"name_aliases": len(rows), "designation_names_left_out": left_out, "widths": []}
    for width in range(1, MAX_NAME_WIDTH + 1):
        name_sizes = _shard_sizes(rows, width, lambda r: r[0])
        shards, excluded = typo_membership(rows, width)
        typo_sizes = {prefix: sum(len(canonical_bytes(list(row))) + 1 for row in found) for prefix, found in shards.items()}
        report["typo_excluded"] = excluded
        report["widths"].append({
            "width": width, "name_shards": len(name_sizes), "name_largest_bytes": max(name_sizes.values(), default=0),
            "typo_shards": len(typo_sizes), "typo_largest_bytes": max(typo_sizes.values(), default=0),
            # one edit inside the first `width` characters moves a neighbour to another shard: width + 1 prefixes
            "typo_worst_reads": width + 1,
            "name_gzip_bytes": sum(len(gzip.compress(canonical_bytes([list(r) for r in rows if key_prefix(r[0], width) == p])))
                                   for p in name_sizes),
            "fits_one_page": max(name_sizes.values(), default=0) <= SHARD_MAX_BYTES,
        })
    chosen = choose_name_width(rows)
    report["chosen"] = {"name_width": chosen, "typo_width": min(chosen, TYPO_WIDTH_CAP)}
    return report


# ----------------------------------------------------------------------------- building

def _pages_by_prefix(by_prefix, kind, release_id, identities):
    out = {}
    for prefix in sorted(by_prefix, key=lambda p: utf8_key(p)):
        base = len(canonical_bytes({"format": SHARD_FORMAT, "schema_version": SCHEMA_VERSION, "kind": kind,
                                     "release_id": release_id, "prefix": prefix, "page": 0, "pages": 0,
                                     "objects": {}, "rows": []}))

        def row_size(row, seen):
            add = len(canonical_bytes(list(row))) + 1
            if row[1] not in seen:
                add += len(canonical_bytes([row[1], identities[row[1]]["name"], identities[row[1]]["family"]])) + 1
            return add

        out[prefix] = _pages(by_prefix[prefix], lambda r: r[0], base, row_size)
    return out


def _write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


def _emit_shards(out_dir, kind, pages_by_prefix, release_id, identities):
    """Write every page and return the directory section for `kind`."""
    entries = []
    for prefix, pages in pages_by_prefix.items():
        for number, rows in enumerate(pages):
            ids = sorted({row[1] for row in rows}, key=lambda i: utf8_key(i))
            document = {"format": SHARD_FORMAT, "schema_version": SCHEMA_VERSION, "kind": kind, "release_id": release_id,
                        "prefix": prefix, "page": number, "pages": len(pages),
                        "objects": {i: [identities[i]["name"], identities[i]["family"]] for i in ids},
                        "rows": [list(row) for row in rows]}
            data = canonical_bytes(document)
            if len(data) > SHARD_MAX_BYTES:
                raise ReleaseError("shard_too_large", shard_path(kind, prefix, number))
            _write(out_dir / shard_path(kind, prefix, number), data)
            entries.append({"prefix": prefix, "page": number, "first": rows[0][0], "rows": len(rows),
                            "length": len(data), "sha256": sha256_hex(data)})
    if len(entries) > MAX_SHARD_PAGES:
        raise ReleaseError("too_many_shards", kind)
    return entries


def _identifier_rows(aliases, identities, namespace):
    rows = {}
    for alias in aliases:
        if alias["ns"] != namespace:
            continue
        identity = identities[alias["id"]]
        rows[(alias["key"], alias["id"])] = {"key": alias["key"], "id": alias["id"], "text": alias["text"],
                                             "name": identity["name"], "family": identity["family"]}
    return [rows[k] for k in sorted(rows, key=lambda k: utf8_key(*k))]


def _emit_identifiers(out_dir, aliases, identities, scopes, manifest_in, release_id):
    """Write the fenced identifier files of every namespace the source carries rows for. Returns (inventory, coverage)."""
    inventory, coverage = [], []
    for namespace in IDENTIFIER_NAMESPACES:
        rows = _identifier_rows(aliases, identities, namespace)
        source = _namespace_source(manifest_in, namespace)
        requested = scopes.get(namespace)
        if requested is None and not rows:
            continue
        if source is None:
            if rows:
                raise ReleaseError("namespace_source_missing", namespace)
            continue
        if requested == "complete" and namespace not in COMPLETE_ALLOWED.get(source["id"], set()):
            raise ReleaseError("scope_not_allowed", f"{namespace} cannot be declared complete from {source['id']}")
        status = "covered" if requested == "complete" else "alias_only"
        if not rows:
            if requested == "complete":
                raise ReleaseError("scope_without_rows", namespace)
            continue  # nothing to read and nothing claimed: the namespace stays uncovered
        data, blocks = release.encode_blocks([(r["key"], r) for r in rows], IDENTIFIER_ROWS_PER_BLOCK)
        for block in blocks:
            if block["length"] > IDENTIFIER_BLOCK_MAX_BYTES:
                raise ReleaseError("block_too_large", namespace)
        fences = canonical_bytes({"format": IDENTIFIER_FENCES_FORMAT, "schema_version": SCHEMA_VERSION, "namespace": namespace,
                                  "release_id": release_id, "rows_per_block": IDENTIFIER_ROWS_PER_BLOCK, "blocks": blocks})
        base = f"identifiers/{namespace}"
        _write(out_dir / f"{base}.blocks", data)
        _write(out_dir / f"{base}.index.json", fences)
        for role, path, body in (("identifier_blocks", f"{base}.blocks", data), ("identifier_index", f"{base}.index.json", fences)):
            inventory.append({"role": role, "path": path, "length": len(body), "installed_length": len(body),
                              "sha256": sha256_hex(body), "namespace": namespace})
        coverage.append({"ns": namespace, "status": status, "complete": status == "covered",
                         "upstream": _source_label(source), "rows": len(rows),
                         "first": rows[0]["key"], "last": rows[-1]["key"]})
    return inventory, coverage


def parse_scopes(values):
    """`ngc=complete` style flags into {namespace: scope}. Anything but complete or alias_only is refused."""
    scopes = {}
    for value in values or []:
        namespace, _, scope = value.partition("=")
        if namespace not in IDENTIFIER_NAMESPACES or scope not in ("complete", "alias_only"):
            raise ReleaseError("bad_scope", value)
        scopes[namespace] = scope
    return scopes


def check_rights(source_dir, source_manifest, matrix=None, reconciliation=None):
    """Refuse a source the matrix does not clear; return "fixture" or "release". A source-built release also
    needs the pipeline's acknowledged reconciliation for exactly this core release."""
    rows = matrix if matrix is not None else pipeline.read_matrix(pipeline.MATRIX_PATH)
    kind = publication.require_rights(source_manifest, rows)
    publication.refuse_scratch_location(source_dir)
    if kind == "release":
        publication.require_reconciliation(source_dir, source_manifest, reconciliation)
    return kind


def build_prefix_release(source_dir, out_dir, release_id=DEFAULT_RELEASE_ID, created_at=DEFAULT_CREATED_AT, *,
                         scopes=None, matrix=None, reconciliation=None, name_width=None):
    """Write one immutable prefix release directory for the core release in `source_dir`; return its manifest."""
    source_dir, out_dir = Path(source_dir), Path(out_dir)
    if not RELEASE_ID_RE.fullmatch(release_id):
        raise ReleaseError("bad_release_id", release_id)
    if not release.CREATED_AT_RE.fullmatch(created_at):
        raise ReleaseError("bad_created_at", created_at)
    if out_dir.exists() and any(out_dir.iterdir()):
        raise ReleaseError("output_exists", str(out_dir))
    source_manifest, identities, aliases = read_source(source_dir)
    kind = check_rights(source_dir, source_manifest, matrix, reconciliation)
    rows, left_out = indexable_names(aliases)
    width = name_width or choose_name_width(rows)
    if not MIN_NAME_WIDTH <= width <= MAX_NAME_WIDTH:
        raise ReleaseError("bad_width", str(width))
    typo_width = min(width, TYPO_WIDTH_CAP)
    typo_shards, excluded = typo_membership(rows, typo_width)
    by_name = {}
    for row in rows:
        by_name.setdefault(key_prefix(row[0], width), []).append(row)
    name_pages = _pages_by_prefix(by_name, "name", release_id, identities)
    typo_pages = _pages_by_prefix(typo_shards, "typo", release_id, identities)
    out_dir.mkdir(parents=True, exist_ok=True)
    name_entries = _emit_shards(out_dir, "name", name_pages, release_id, identities)
    typo_entries = _emit_shards(out_dir, "typo", typo_pages, release_id, identities)
    identifier_inventory, namespaces = _emit_identifiers(out_dir, aliases, identities, scopes or {}, source_manifest, release_id)

    directory = canonical_bytes({"format": DIRECTORY_FORMAT, "schema_version": SCHEMA_VERSION, "release_id": release_id,
                                 "name": {"width": width, "pages": name_entries},
                                 "typo": {"width": typo_width, "pages": typo_entries}})
    _write(out_dir / DIRECTORY_FILE, directory)
    inventory = [{"role": "directory", "path": DIRECTORY_FILE, "length": len(directory), "installed_length": len(directory),
                  "sha256": sha256_hex(directory)}] + identifier_inventory
    inventory.sort(key=lambda e: e["path"])
    shard_bytes = sum(e["length"] for e in name_entries) + sum(e["length"] for e in typo_entries)
    stored = sum(e["length"] for e in inventory) + shard_bytes
    if stored > MAX_RELEASE_BYTES:
        shutil.rmtree(out_dir, ignore_errors=True)
        raise ReleaseError("oversized_release", f"{stored} bytes")

    matrix_rows = matrix if matrix is not None else pipeline.read_matrix(pipeline.MATRIX_PATH)
    obligations = sorted({o for s in source_manifest["sources"] if s["id"] in matrix_rows for o in matrix_rows[s["id"]]["obligations"]})
    typo_keys = sum(1 for r in rows if MIN_TYPO_TERM <= len(r[0]) <= MAX_TYPO_TERM)
    manifest = {
        "format": PREFIX_FORMAT, "schema_version": SCHEMA_VERSION, "release_id": release_id,
        "normaliser_version": release.NORMALISER_VERSION,
        "supported_client": {"min": CLIENT_FORMAT, "max": CLIENT_FORMAT}, "encoding": ENCODING, "created_at": created_at,
        "source_release": {"release_id": source_manifest["release_id"],
                           "manifest_sha256": sha256_file(source_dir / MANIFEST_FILE)},
        "limits": {"search_reads": SEARCH_READS, "search_bytes": SEARCH_BYTES, "max_rows": MAX_ROWS,
                   "shard_max_bytes": SHARD_MAX_BYTES, "identifier_block_max_bytes": IDENTIFIER_BLOCK_MAX_BYTES,
                   "status": "provisional, unmeasured on a phone"},
        "layout": {"name_width": width, "typo_width": typo_width, "typo_min_term": MIN_TYPO_TERM,
                   "typo_max_term": MAX_TYPO_TERM, "max_edit": 1},
        "coverage": {
            "scope": "name aliases and identifiers of the sources named below; not a complete catalogue",
            "complete": False,
            "name_aliases": {"source": len(rows) + left_out, "indexed": sum(e["rows"] for e in name_entries), "excluded": left_out,
                             "excluded_reason": "a designation-only name, carried by the identifier route"},
            "typo": {"keys": typo_keys, "excluded": excluded, "rows": sum(e["rows"] for e in typo_entries)},
            "namespaces": namespaces,
            "modes": _modes(namespaces),
            "known_gaps": ["PGC2003 is not read: pgc holds only the cross-identifiers the cleared source itself lists",
                           "names of sources other than those named below are not indexed",
                           "a name or typo answer is never complete, so it never confirms that an object is absent"],
        },
        "sizes": {"stored_bytes": stored, "installed_bytes": stored,
                  "shard_pages": len(name_entries) + len(typo_entries), "shard_bytes": shard_bytes},
        "inventory": inventory,
        "sources": [dict(s) for s in source_manifest["sources"]],
        "obligations": obligations,
        "source_reconciled": kind == "release",
        "publishable": False,
    }
    reason = validate_manifest(manifest)
    if reason is not None:
        shutil.rmtree(out_dir, ignore_errors=True)
        raise ReleaseError(reason, "builder produced a manifest it refuses")
    _write(out_dir / MANIFEST_FILE, canonical_bytes(manifest))
    verify_prefix_release(out_dir)
    return manifest


def _modes(namespaces):
    covered = [n["ns"] for n in namespaces if n["status"] == "covered"]
    alias_only = [n["ns"] for n in namespaces if n["status"] == "alias_only"]
    return {
        "exact": {"served": bool(namespaces), "via": "identifier_route", "covered": covered, "alias_only": alias_only},
        "name": {"served": True, "via": "name_shards", "complete": False},
        "alias": {"served": True, "via": "name_shards and identifier_route", "complete": False},
        "prefix": {"served": True, "via": "name_shards", "complete": False},
        "typo": {"served": True, "via": "typo_shards", "max_edit": 1, "complete": False},
    }


# ----------------------------------------------------------------------------- the manifest rules

def _is_int(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _is_count(value):
    return _is_int(value) and value >= 0


def validate_manifest(manifest):
    """The first reason code this prefix manifest is refused for, or None. Shape, versions, bounds, entries, coverage."""
    if not isinstance(manifest, dict):
        return "malformed"
    if manifest.get("format") != PREFIX_FORMAT:
        return "wrong_format"
    if not _is_int(manifest.get("schema_version")) or manifest["schema_version"] != SCHEMA_VERSION:
        return "unsupported_schema"
    rid = manifest.get("release_id")
    if not isinstance(rid, str) or not RELEASE_ID_RE.fullmatch(rid):
        return "bad_release_id"
    if manifest.get("normaliser_version") != release.NORMALISER_VERSION:
        return "unsupported_normaliser"
    client = manifest.get("supported_client")
    if not isinstance(client, dict) or not _is_int(client.get("min")) or not _is_int(client.get("max")):
        return "malformed"
    if client["min"] > client["max"]:
        return "bad_client_bounds"
    if not client["min"] <= CLIENT_FORMAT <= client["max"]:
        return "client_incompatible"
    if manifest.get("encoding") != ENCODING:
        return "unsupported_encoding"
    if not isinstance(manifest.get("created_at"), str) or not release.CREATED_AT_RE.fullmatch(manifest["created_at"]):
        return "malformed"
    source = manifest.get("source_release")
    if (not isinstance(source, dict) or not isinstance(source.get("release_id"), str)
            or not release.SHA256_RE.fullmatch(str(source.get("manifest_sha256")))):
        return "malformed"
    limits = manifest.get("limits")
    if not isinstance(limits, dict):
        return "malformed"
    for key, ceiling in (("search_reads", 8), ("search_bytes", 1024 * 1024), ("max_rows", 200),
                         ("shard_max_bytes", 64 * 1024), ("identifier_block_max_bytes", 64 * 1024)):
        if not _is_int(limits.get(key)) or not 1 <= limits[key] <= ceiling:
            return "bad_limits"
    layout = manifest.get("layout")
    if (not isinstance(layout, dict) or not _is_int(layout.get("name_width")) or not _is_int(layout.get("typo_width"))
            or not MIN_NAME_WIDTH <= layout["name_width"] <= MAX_NAME_WIDTH
            or not 1 <= layout["typo_width"] <= min(layout["name_width"], TYPO_WIDTH_CAP) or layout.get("max_edit") != 1):
        return "bad_layout"
    inventory = manifest.get("inventory")
    if not isinstance(inventory, list) or not inventory or len(inventory) > 64:
        return "malformed"
    for entry in inventory:
        if not isinstance(entry, dict) or not release.is_valid_release_path(entry.get("path")):
            return "bad_path"
        if entry["path"] in RESERVED:
            return "bad_path"
        if not isinstance(entry.get("sha256"), str) or not release.SHA256_RE.fullmatch(entry["sha256"]):
            return "bad_hash"
        for key in ("length", "installed_length"):
            if not _is_count(entry.get(key)) or entry[key] > release.MAX_FILE_BYTES:
                return "bad_length"
        if entry.get("role") not in ROLES:
            return "unknown_role"
        if (entry["role"] == "directory") != (entry["path"] == DIRECTORY_FILE):
            return "malformed"
        if entry["role"] != "directory" and not isinstance(entry.get("namespace"), str):
            return "malformed"
    paths = [e["path"] for e in inventory]
    if len(set(paths)) != len(paths):
        return "duplicate_path"
    roles = [(e["role"], e.get("namespace")) for e in inventory]
    if len(set(roles)) != len(roles) or ("directory", None) not in roles:
        return "duplicate_role"
    coverage = manifest.get("coverage")
    if not isinstance(coverage, dict) or coverage.get("complete") is not False or not isinstance(coverage.get("scope"), str):
        return "bad_coverage"
    namespaces = coverage.get("namespaces")
    if not isinstance(namespaces, list):
        return "bad_coverage"
    seen = set()
    for item in namespaces:
        if (not isinstance(item, dict) or item.get("ns") not in IDENTIFIER_NAMESPACES or item["ns"] in seen
                or item.get("status") not in ("covered", "alias_only") or item.get("complete") != (item.get("status") == "covered")
                or not isinstance(item.get("upstream"), str) or not item["upstream"] or not _is_count(item.get("rows"))):
            return "bad_coverage"
        seen.add(item["ns"])
        have = {e["role"] for e in inventory if e.get("namespace") == item["ns"]}
        if have != {"identifier_index", "identifier_blocks"}:
            return "bad_coverage"
    if {e["namespace"] for e in inventory if "namespace" in e} != seen:
        return "bad_coverage"
    for key in ("name_aliases", "typo", "modes"):
        if not isinstance(coverage.get(key), dict):
            return "bad_coverage"
    sizes = manifest.get("sizes")
    if not isinstance(sizes, dict) or not all(_is_count(sizes.get(k)) for k in ("stored_bytes", "installed_bytes", "shard_pages", "shard_bytes")):
        return "malformed"
    if sizes["stored_bytes"] != sum(e["length"] for e in inventory) + sizes["shard_bytes"]:
        return "size_mismatch"
    if sizes["stored_bytes"] > MAX_RELEASE_BYTES:
        return "oversized_release"
    sources = manifest.get("sources")
    if not isinstance(sources, list) or not sources:
        return "bad_source"
    for item in sources:
        if (not isinstance(item, dict) or not all(isinstance(item.get(k), str) and item[k] for k in ("id", "release", "licence", "attribution"))
                or not all(isinstance(item.get(k), bool) for k in ("cleared", "fixture", "dry_run"))):
            return "bad_source"
    if not isinstance(manifest.get("obligations"), list) or not isinstance(manifest.get("source_reconciled"), bool):
        return "malformed"
    if manifest.get("publishable") is not False:
        return "malformed"
    return None


# ----------------------------------------------------------------------------- verification

def _read_json(path, what):
    try:
        return json.loads(path.read_bytes())
    except (OSError, ValueError) as error:
        raise ReleaseError("unreadable", what) from error


def _check_directory(document, manifest):
    rid = manifest["release_id"]
    if (not isinstance(document, dict) or document.get("format") != DIRECTORY_FORMAT or document.get("schema_version") != SCHEMA_VERSION
            or document.get("release_id") != rid):
        raise ReleaseError("bad_directory", "format")
    for kind in ("name", "typo"):
        section = document.get(kind)
        width = manifest["layout"][f"{kind}_width"]
        if not isinstance(section, dict) or section.get("width") != width or not isinstance(section.get("pages"), list):
            raise ReleaseError("bad_directory", kind)
        last = None
        count = {}
        for entry in section["pages"]:
            if (not isinstance(entry, dict) or not isinstance(entry.get("prefix"), str) or not entry["prefix"]
                    or len(entry["prefix"]) > width or not _is_count(entry.get("page")) or not isinstance(entry.get("first"), str)
                    or not _is_count(entry.get("rows")) or entry["rows"] < 1 or not _is_count(entry.get("length"))
                    or entry["length"] > SHARD_MAX_BYTES or not release.SHA256_RE.fullmatch(str(entry.get("sha256")))):
                raise ReleaseError("bad_directory", f"{kind} entry")
            order = (utf8_key(entry["prefix"]), entry["page"])
            if last is not None and order <= last:
                raise ReleaseError("bad_directory", f"{kind} entries are not sorted")
            last = order
            if entry["page"] != count.get(entry["prefix"], 0):
                raise ReleaseError("bad_directory", f"{kind} pages of {entry['prefix']!r} are not contiguous")
            count[entry["prefix"]] = entry["page"] + 1
            if not release.is_valid_release_path(shard_path(kind, entry["prefix"], entry["page"])):
                raise ReleaseError("bad_path", entry["prefix"])
    return document


def _check_shard(kind, entry, data, manifest):
    document = json.loads(data)
    if (document.get("format") != SHARD_FORMAT or document.get("schema_version") != SCHEMA_VERSION or document.get("kind") != kind
            or document.get("release_id") != manifest["release_id"] or document.get("prefix") != entry["prefix"]
            or document.get("page") != entry["page"]):
        raise ReleaseError("bad_shard", f"{kind}/{entry['prefix']}")
    rows, objects = document.get("rows"), document.get("objects")
    if not isinstance(rows, list) or len(rows) != entry["rows"] or not isinstance(objects, dict):
        raise ReleaseError("bad_shard", "rows")
    last = None
    for row in rows:
        if not isinstance(row, list) or len(row) != 3 or not all(isinstance(v, str) for v in row):
            raise ReleaseError("bad_shard", "row shape")
        if row[1] not in objects:
            raise ReleaseError("bad_shard", "row names an object the shard does not list")
        if kind == "name" and not row[0].startswith(entry["prefix"]):
            raise ReleaseError("bad_shard", "row outside its prefix")
        if kind == "typo" and not any(key_prefix(dk, len(entry["prefix"])) == entry["prefix"] for dk in deletion_keys(row[0])):
            raise ReleaseError("bad_shard", "row outside its neighbourhood")
        order = utf8_key(*row)
        if last is not None and order < last:
            raise ReleaseError("bad_shard", "rows are not sorted")
        last = order
    if rows and rows[0][0] != entry["first"]:
        raise ReleaseError("bad_shard", "first key")
    return document


def verify_prefix_release(release_dir):
    """Raise ReleaseError unless every file exists with its declared length and hash, every shard page matches the
    directory, every identifier block matches its fence, counts reconcile and nothing undeclared sits beside them."""
    release_dir = Path(release_dir)
    raw = (release_dir / MANIFEST_FILE).read_bytes()
    if len(raw) > release.MAX_MANIFEST_BYTES:
        raise ReleaseError("manifest_too_large")
    try:
        manifest = json.loads(raw)
    except ValueError as error:
        raise ReleaseError("malformed", "manifest") from error
    reason = validate_manifest(manifest)
    if reason is not None:
        raise ReleaseError(reason, "manifest")
    declared = {MANIFEST_FILE}
    total = 0
    for entry in manifest["inventory"]:
        path = release_dir / entry["path"]
        declared.add(entry["path"])
        if not path.is_file() or path.is_symlink():
            raise ReleaseError("missing_file", entry["path"])
        if path.stat().st_size != entry["length"]:
            raise ReleaseError("length_mismatch", entry["path"])
        if sha256_file(path) != entry["sha256"]:
            raise ReleaseError("hash_mismatch", entry["path"])
        total += entry["length"]
    directory = _check_directory(_read_json(release_dir / DIRECTORY_FILE, DIRECTORY_FILE), manifest)
    indexed = {"name": 0, "typo": 0}
    shard_bytes = 0
    for kind in ("name", "typo"):
        for entry in directory[kind]["pages"]:
            relative = shard_path(kind, entry["prefix"], entry["page"])
            declared.add(relative)
            path = release_dir / relative
            if not path.is_file() or path.is_symlink():
                raise ReleaseError("missing_file", relative)
            data = path.read_bytes()
            if len(data) != entry["length"]:
                raise ReleaseError("length_mismatch", relative)
            if sha256_hex(data) != entry["sha256"]:
                raise ReleaseError("hash_mismatch", relative)
            document = _check_shard(kind, entry, data, manifest)
            pages = [e for e in directory[kind]["pages"] if e["prefix"] == entry["prefix"]]
            if document["pages"] != len(pages):
                raise ReleaseError("bad_shard", "page count")
            indexed[kind] += entry["rows"]
            shard_bytes += len(data)
    if shard_bytes != manifest["sizes"]["shard_bytes"] or len(directory["name"]["pages"]) + len(directory["typo"]["pages"]) != manifest["sizes"]["shard_pages"]:
        raise ReleaseError("size_mismatch", "shards")
    coverage = manifest["coverage"]
    if indexed["name"] != coverage["name_aliases"]["indexed"] or indexed["typo"] != coverage["typo"]["rows"]:
        raise ReleaseError("bad_coverage", "indexed counts differ from the shards")
    if coverage["name_aliases"]["source"] != coverage["name_aliases"]["indexed"] + coverage["name_aliases"]["excluded"]:
        raise ReleaseError("bad_coverage", "name aliases do not reconcile")
    for item in coverage["namespaces"]:
        index_entry = next(e for e in manifest["inventory"] if e.get("namespace") == item["ns"] and e["role"] == "identifier_index")
        blocks_entry = next(e for e in manifest["inventory"] if e.get("namespace") == item["ns"] and e["role"] == "identifier_blocks")
        fences = json.loads((release_dir / index_entry["path"]).read_bytes())
        _check_identifier_fences(fences, item, manifest, blocks_entry, (release_dir / blocks_entry["path"]).read_bytes())
    found = {p.relative_to(release_dir).as_posix() for p in release_dir.rglob("*") if p.is_file()}
    if found != declared:
        raise ReleaseError("undeclared_file", ",".join(sorted(found ^ declared)))
    return manifest


def _check_identifier_fences(fences, item, manifest, blocks_entry, data):
    def refuse(what):
        raise ReleaseError("bad_fences", f"{item['ns']}: {what}")

    if (not isinstance(fences, dict) or fences.get("format") != IDENTIFIER_FENCES_FORMAT or fences.get("schema_version") != SCHEMA_VERSION
            or fences.get("namespace") != item["ns"] or fences.get("release_id") != manifest["release_id"]
            or fences.get("rows_per_block") != IDENTIFIER_ROWS_PER_BLOCK or not isinstance(fences.get("blocks"), list)):
        refuse("not a fence file for this namespace and release")
    expected, last, rows = 0, None, 0
    for block in fences["blocks"]:
        first, offset, length, count, digest = (block.get(k) for k in ("first", "offset", "length", "rows", "sha256"))
        if not isinstance(first, str) or not all(_is_int(v) for v in (offset, length, count)) or not isinstance(digest, str):
            refuse("a field has the wrong type")
        if offset != expected or length < 1 or length > IDENTIFIER_BLOCK_MAX_BYTES or count < 1 or len(digest) != 64:
            refuse("block range")
        if last is not None and utf8_key(first) <= last:
            refuse("fences are not sorted")
        last = utf8_key(first)
        body = data[offset:offset + length]
        if len(body) != length or sha256_hex(body) != digest:
            raise ReleaseError("block_mismatch", item["ns"])
        lines = [json.loads(line) for line in body.decode("utf-8").split("\n") if line]
        if len(lines) != count or lines[0]["key"] != first:
            refuse("block rows differ from the fence")
        if any(line["key"] != release.normalise_alias_key(item["ns"], line["text"]) for line in lines):
            refuse("a key is not its text's alias-1 key")
        expected += length
        rows += count
    if expected != len(data) or expected != blocks_entry["length"]:
        refuse("blocks do not cover the file")
    if rows != item["rows"]:
        refuse("row count differs from the coverage")


# ----------------------------------------------------------------------------- the reference reader

class ReadBudget:
    """Reads and bytes one search may still spend. A read that would pass either is refused before it is made."""

    def __init__(self, reads=SEARCH_READS, bytes_=SEARCH_BYTES, used_bytes=0):
        self.reads_left, self.bytes_left = reads, bytes_ - used_bytes
        self.reads, self.bytes = 0, 0

    def take(self, length):
        if self.reads_left < 1 or length > self.bytes_left:
            return False
        self.reads_left -= 1
        self.bytes_left -= length
        self.reads += 1
        self.bytes += length
        return True


class Reader:
    """Reads one verified prefix release the way the app does: manifest and directory are the cached root, every
    shard page or identifier file is one counted read whose bytes are checked against the directory."""

    def __init__(self, release_dir):
        self.dir = Path(release_dir)
        self.manifest = json.loads((self.dir / MANIFEST_FILE).read_bytes())
        self.directory = json.loads((self.dir / DIRECTORY_FILE).read_bytes())
        self.release_id = self.manifest["release_id"]

    def pages(self, kind, prefix):
        return [e for e in self.directory[kind]["pages"] if e["prefix"] == prefix]

    def page(self, kind, entry):
        data = (self.dir / shard_path(kind, entry["prefix"], entry["page"])).read_bytes()
        if len(data) != entry["length"] or sha256_hex(data) != entry["sha256"]:
            raise ReleaseError("hash_mismatch", f"{kind}/{entry['prefix']}")
        return json.loads(data)


def query_prefix(reader, key, budget, *, cursor=None, limit=MAX_ROWS):
    """Name rows whose key starts with `key`. Returns {"rows", "truncated", "cursor", "complete"}; never complete."""
    width = reader.manifest["layout"]["name_width"]
    if len(key) < width:
        return {"rows": [], "truncated": False, "cursor": None, "complete": False, "unsupported": True}
    prefix = key_prefix(key, width)
    pages = reader.pages("name", prefix)
    if not pages:
        return {"rows": [], "truncated": False, "cursor": None, "complete": False}
    page_number, row_skip = 0, 0
    if cursor is not None:
        page_number, row_skip = release.decode_cursor(cursor, reader.release_id, release.NORMALISER_VERSION, "name", key)
    else:
        for index, entry in enumerate(pages):
            if utf8_key(entry["first"]) <= utf8_key(key):
                page_number = index
    rows, truncated, next_cursor = [], False, None
    while page_number < len(pages):
        entry = pages[page_number]
        if not budget.take(entry["length"]):
            truncated = True
            next_cursor = release.encode_cursor(reader.release_id, release.NORMALISER_VERSION, "name", key, page_number, row_skip)
            break
        document = reader.page("name", entry)
        for index in range(row_skip, len(document["rows"])):
            row_key, ident, text = document["rows"][index]
            if not row_key.startswith(key):
                continue
            if len(rows) >= limit:
                truncated = True
                next_cursor = release.encode_cursor(reader.release_id, release.NORMALISER_VERSION, "name", key, page_number, index)
                break
            name, family = document["objects"][ident]
            rows.append({"key": row_key, "id": ident, "text": text, "name": name, "family": family})
        if truncated:
            break
        row_skip = 0
        page_number += 1
        if page_number < len(pages) and not pages[page_number]["first"].startswith(key):
            break
    return {"rows": rows, "truncated": truncated, "cursor": next_cursor, "complete": False}


def query_typo(reader, key, budget):
    """Names within one edit of `key` (never `key` itself). The shards of its deletion neighbourhood are read in a
    fixed order, every page of each; when the read or byte limit stops the work the answer is truncated, never complete."""
    layout = reader.manifest["layout"]
    if not layout["typo_min_term"] <= len(key) <= layout["typo_max_term"]:
        return {"rows": [], "truncated": False, "complete": False, "unsupported": True}
    width = layout["typo_width"]
    order = []
    for dk in [key] + sorted(deletion_keys(key) - {key}, key=lambda d: utf8_key(d)):
        prefix = key_prefix(dk, width)
        if prefix not in order:
            order.append(prefix)
    found, truncated = {}, False
    for prefix in order:
        for entry in reader.pages("typo", prefix):
            if not budget.take(entry["length"]):
                truncated = True
                break
            document = reader.page("typo", entry)
            for row_key, ident, text in document["rows"]:
                if row_key != key and within_one_edit(key, row_key):
                    name, family = document["objects"][ident]
                    found[(row_key, ident)] = {"key": row_key, "id": ident, "text": text, "name": name, "family": family}
        if truncated:
            break
    rows = [found[k] for k in sorted(found, key=lambda k: utf8_key(*k))][:MAX_ROWS]
    return {"rows": rows, "truncated": truncated or len(found) > MAX_ROWS, "complete": False}


def query_identifier(reader, namespace, key, budget):
    """One designation: the namespace's fence index, then at most one block. Returns a dict with `state`:
    unsupported (uncovered), match, noMatch (with `complete` true only for a covered namespace), or truncated."""
    item = next((n for n in reader.manifest["coverage"]["namespaces"] if n["ns"] == namespace), None)
    if item is None:
        return {"state": "unsupported", "rows": [], "complete": False}
    index_entry = next(e for e in reader.manifest["inventory"] if e.get("namespace") == namespace and e["role"] == "identifier_index")
    blocks_entry = next(e for e in reader.manifest["inventory"] if e.get("namespace") == namespace and e["role"] == "identifier_blocks")
    if not budget.take(index_entry["length"]):
        return {"state": "truncated", "rows": [], "complete": False}
    index_data = (reader.dir / index_entry["path"]).read_bytes()
    if sha256_hex(index_data) != index_entry["sha256"]:
        raise ReleaseError("hash_mismatch", index_entry["path"])
    blocks = json.loads(index_data)["blocks"]
    target = None
    for block in blocks:
        if utf8_key(block["first"]) <= utf8_key(key):
            target = block
    outcome = {"upstream": item["upstream"], "complete": item["complete"]}
    if target is None:
        return {**outcome, "state": "noMatch", "rows": []}
    if not budget.take(target["length"]):
        return {"state": "truncated", "rows": [], "complete": False}
    body = (reader.dir / blocks_entry["path"]).read_bytes()[target["offset"]:target["offset"] + target["length"]]
    if sha256_hex(body) != target["sha256"]:
        raise ReleaseError("block_mismatch", namespace)
    rows = [json.loads(line) for line in body.decode("utf-8").split("\n") if line]
    hits = [r for r in rows if r["key"] == key]
    return {**outcome, "state": "match" if hits else "noMatch", "rows": hits}


# ----------------------------------------------------------------------------- the synthetic fixture

FIXTURE_WORDS = ("Alder", "Boreal", "Cinder", "Dusk", "Ember", "Fjord", "Garnet", "Harbor", "Indigo", "Juniper", "Kestrel",
                 "Lumen", "Maple", "Nimbus", "Onyx", "Pebble", "Quartz", "Russet", "Sable", "Thistle", "Umber", "Vesper",
                 "Willow", "Xenon", "Yarrow", "Zephyr")
FIXTURE_KINDS = ("Cluster", "Nebula", "Galaxy", "Group", "Ring")


def fixture_prefix_objects(count=240, pgc=True):
    """Deterministic synthetic deep-sky objects with NGC, IC and M aliases, a PGC cross-identifier on a few of them
    and name aliases built from the word list. Nothing here is real catalogue data."""
    objects = []
    for index in range(count):
        first, second = FIXTURE_WORDS[index % len(FIXTURE_WORDS)], FIXTURE_WORDS[(index * 7 + 3) % len(FIXTURE_WORDS)]
        kind = FIXTURE_KINDS[index % len(FIXTURE_KINDS)]
        name = f"{first} {second} {kind}"
        ident = pipeline.fixture_id("prefix-fixture", str(index))
        pairs = [("name", name), ("name", f"{first} {kind} {index + 1}")]
        if index < 90:
            pairs.append(("ngc", f"NGC {1000 + index}"))
        elif index < 130:
            pairs.append(("ic", f"IC {200 + index}"))
        else:
            pairs.append(("name", f"{second} {first} Object"))
        if index < 12:
            pairs.append(("messier", f"M{index + 1}"))
        if pgc and index % 25 == 0:
            pairs.append(("pgc", f"PGC {50000 + index}"))
        objects.append({"id": ident, "family": "deepSky", "name": name, "pack": None,
                        "aliases": release._aliases(pairs), "detail": {"type": "galaxy", "magnitude": 10.0 + index % 5,
                                                                         "ra": float(index % 360), "dec": float(index % 80)}})
    return objects


def build_fixture(out_dir, release_id=DEFAULT_RELEASE_ID, created_at=DEFAULT_CREATED_AT, *, count=240, name_width=None,
                  scopes=None, source_out=None, pgc=True):
    """Build the synthetic core release and the prefix release made from it. Returns the prefix manifest."""
    out_dir = Path(out_dir)
    with tempfile.TemporaryDirectory() as scratch:
        source = Path(source_out) if source_out else Path(scratch) / "core"
        release.build_release(source, fixture_prefix_objects(count, pgc), "fixture-prefix-core-1", created_at,
                              rows_per_block={"detail": 32, "alias": 64})
        return build_prefix_release(source, out_dir, release_id, created_at, name_width=name_width,
                                    scopes=scopes if scopes is not None else {"messier": "complete", "ngc": "complete",
                                                                              "ic": "complete", "pgc": "alias_only"})


# ----------------------------------------------------------------------------- the local fake bucket

def _marker_required(bucket):
    publication._marker_required(bucket)


def _pointer_document(entry, previous):
    return {"format": POINTER_FORMAT, "schema_version": SCHEMA_VERSION, "release_id": entry["release_id"],
            "manifest_path": f"{BUCKET_DIR}/releases/{entry['release_id']}/manifest.json",
            "manifest_sha256": entry["manifest_sha256"], "previous": previous}


def _read_pointer(bucket):
    path = bucket / POINTER_FILE
    if not path.exists():
        return None
    try:
        pointer = json.loads(path.read_bytes())
    except ValueError as error:
        raise ReleaseError("pointer_unreadable", POINTER_FILE) from error
    if (not isinstance(pointer, dict) or pointer.get("format") != POINTER_FORMAT or pointer.get("schema_version") != SCHEMA_VERSION
            or not isinstance(pointer.get("release_id"), str) or not RELEASE_ID_RE.fullmatch(pointer["release_id"])
            or not release.SHA256_RE.fullmatch(str(pointer.get("manifest_sha256")))):
        raise ReleaseError("pointer_unreadable", POINTER_FILE)
    return pointer


def _entry_of(pointer):
    return {"release_id": pointer["release_id"], "manifest_sha256": pointer["manifest_sha256"]}


def _verified_in_bucket(bucket, entry):
    target = bucket / BUCKET_DIR / "releases" / entry["release_id"]
    manifest = verify_prefix_release(target)
    if sha256_file(target / MANIFEST_FILE) != entry["manifest_sha256"]:
        raise ReleaseError("manifest_changed", entry["release_id"])
    return manifest


def require_publishable(manifest, matrix=None):
    """The rights guard for a prefix release: the matrix is read independently of the stamps, a release built from a
    real source must say its source was reconciled, and only the synthetic fixture registry is a fixture."""
    rows = matrix if matrix is not None else pipeline.read_matrix(pipeline.MATRIX_PATH)
    kind = publication.require_rights({"sources": manifest["sources"]}, rows)
    if kind == "release" and manifest.get("source_reconciled") is not True:
        raise ReleaseError("reconciliation_missing", "the source release was not reconciled when this release was built")
    return kind


def publish_local(release_dir, bucket_dir, create=False, *, matrix=None, on_seam=None):
    """Publish a verified, rights-cleared prefix release into a fake bucket and switch the prefix pointer last.

    The old pointer keeps serving until the new release is staged, verified and placed. A release is never
    replaced: an id that is already there is refused. Returns the pointer."""
    release_dir, bucket = Path(release_dir), Path(bucket_dir)
    manifest = verify_prefix_release(release_dir)
    publication.refuse_scratch_location(release_dir)
    require_publishable(manifest, matrix)
    if create and not bucket.exists():
        bucket.mkdir(parents=True)
        (bucket / release.FAKE_BUCKET_MARKER).write_text("local fake bucket for tests; never a hosting target\n", encoding="utf-8")
    _marker_required(bucket)
    incoming = {"release_id": manifest["release_id"], "manifest_sha256": sha256_file(release_dir / MANIFEST_FILE)}
    releases = bucket / BUCKET_DIR / "releases"
    target, staging = releases / incoming["release_id"], releases / f".{incoming['release_id']}.partial"
    (bucket / BUCKET_DIR).mkdir(parents=True, exist_ok=True)
    with publication._WriterLock(bucket):
        publication._seam(on_seam, "locked")
        if releases.is_dir():
            for partial in releases.glob(".*.partial"):
                shutil.rmtree(partial, ignore_errors=True)
        current = _read_pointer(bucket)
        held = {entry["release_id"] for entry in (_entry_of(current), current.get("previous")) if entry} if current else set()
        reuse = False
        if target.exists():
            # an identical, unreferenced leftover of an interrupted publication is reused; anything else is refused
            try:
                _verified_in_bucket(bucket, incoming)
                reuse = incoming["release_id"] not in held
            except (ReleaseError, OSError, ValueError):
                reuse = False
            if not reuse:
                raise ReleaseError("release_exists", incoming["release_id"])
        releases.mkdir(parents=True, exist_ok=True)
        if not reuse:
            try:
                shutil.copytree(release_dir, staging)
                publication._seam(on_seam, "staged")
                verify_prefix_release(staging)
                if sha256_file(staging / MANIFEST_FILE) != incoming["manifest_sha256"]:
                    raise ReleaseError("staged_manifest_changed", incoming["release_id"])
                publication._seam(on_seam, "staged_verified")
                os.replace(staging, target)
                publication._fsync_dir(releases)
            except BaseException:
                shutil.rmtree(staging, ignore_errors=True)
                raise
        publication._seam(on_seam, "release_placed")
        previous = _entry_of(current) if current else None
        document = _pointer_document(incoming, previous)
        publication._durable_write(bucket / POINTER_FILE, canonical_bytes(document))
        publication._seam(on_seam, "pointer_replaced")
        return document


def rollback_local(bucket_dir, *, on_seam=None):
    """Switch the prefix pointer back to the previous release, which must still verify whole. The release switched away
    from becomes the new previous one, so a rollback can itself be undone."""
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    with publication._WriterLock(bucket):
        publication._seam(on_seam, "locked")
        current = _read_pointer(bucket)
        if current is None or not current.get("previous"):
            raise ReleaseError("no_rollback_target", "the bucket has no previous prefix release")
        target = current["previous"]
        try:
            _verified_in_bucket(bucket, target)
        except (ReleaseError, OSError, ValueError) as error:
            raise ReleaseError("rollback_target_unverified", target["release_id"]) from error
        document = _pointer_document(target, _entry_of(current))
        publication._durable_write(bucket / POINTER_FILE, canonical_bytes(document))
        publication._seam(on_seam, "pointer_replaced")
        return document


def bucket_state(bucket_dir):
    """Read-only: the pointer and whether the served release still verifies whole."""
    bucket = Path(bucket_dir)
    _marker_required(bucket)
    pointer = _read_pointer(bucket)
    verified = False
    if pointer is not None:
        try:
            _verified_in_bucket(bucket, _entry_of(pointer))
            verified = True
        except (ReleaseError, OSError, ValueError):
            verified = False
    return {"pointer": pointer, "active_verified": verified}


# ----------------------------------------------------------------------------- command line

def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build", help="build a prefix release from a verified core release")
    build.add_argument("--source", required=True, help="a core release directory")
    build.add_argument("--out", required=True, help="a new, empty directory")
    build.add_argument("--release-id", default=DEFAULT_RELEASE_ID)
    build.add_argument("--created-at", default=DEFAULT_CREATED_AT)
    build.add_argument("--scope", action="append", help="namespace=complete or namespace=alias_only (messier, ngc, ic, pgc)")
    build.add_argument("--reconciliation", help="the pipeline's reconciliation.json; required unless the source is the synthetic fixture")
    build.add_argument("--name-width", type=int)
    fixture = commands.add_parser("build-fixture", help="build the synthetic fixture prefix release")
    fixture.add_argument("--out", required=True)
    fixture.add_argument("--release-id", default=DEFAULT_RELEASE_ID)
    fixture.add_argument("--created-at", default=DEFAULT_CREATED_AT)
    fixture.add_argument("--count", type=int, default=240)
    fixture.add_argument("--name-width", type=int)
    fixture.add_argument("--source-out", help="also keep the synthetic core release here")
    fixture.add_argument("--no-pgc", action="store_true", help="leave the PGC cross-identifiers out, so the release does not list pgc")
    check = commands.add_parser("verify", help="verify a prefix release directory")
    check.add_argument("--release", required=True)
    exp = commands.add_parser("experiment", help="print the shard-width experiment for a core release")
    exp.add_argument("--source", required=True)
    publish = commands.add_parser("publish-local", help="copy a prefix release into a local fake bucket")
    publish.add_argument("--release", required=True)
    publish.add_argument("--bucket", required=True)
    publish.add_argument("--create-fake-bucket", action="store_true")
    rollback = commands.add_parser("rollback-local", help="switch a fake bucket's prefix pointer to the previous release")
    rollback.add_argument("--bucket", required=True)
    state = commands.add_parser("bucket-status", help="print a fake bucket's prefix pointer")
    state.add_argument("--bucket", required=True)
    ask = commands.add_parser("query", help="run the reference reader against a prefix release")
    ask.add_argument("--release", required=True)
    ask.add_argument("--mode", choices=["prefix", "typo", "identifier"], required=True)
    ask.add_argument("--key", required=True, help="the normalised key (alias-1)")
    ask.add_argument("--namespace", default="ngc")
    args = parser.parse_args(argv)
    try:
        if args.command == "build":
            manifest = build_prefix_release(args.source, args.out, args.release_id, args.created_at,
                                            scopes=parse_scopes(args.scope), reconciliation=args.reconciliation,
                                            name_width=args.name_width)
            print(json.dumps({"release_id": manifest["release_id"], "sizes": manifest["sizes"],
                              "layout": manifest["layout"]}, indent=2, sort_keys=True))
        elif args.command == "build-fixture":
            manifest = build_fixture(args.out, args.release_id, args.created_at, count=args.count, name_width=args.name_width,
                                     source_out=args.source_out, pgc=not args.no_pgc,
                                     scopes={"messier": "complete", "ngc": "complete", "ic": "complete"} if args.no_pgc else None)
            print(json.dumps({"release_id": manifest["release_id"], "sizes": manifest["sizes"],
                              "layout": manifest["layout"]}, indent=2, sort_keys=True))
        elif args.command == "verify":
            verify_prefix_release(args.release)
            print("ok")
        elif args.command == "experiment":
            _, _, aliases = read_source(args.source)
            print(json.dumps(experiment(aliases), indent=2, sort_keys=True))
        elif args.command == "publish-local":
            print(json.dumps(publish_local(args.release, args.bucket, args.create_fake_bucket), sort_keys=True))
        elif args.command == "rollback-local":
            print(json.dumps(rollback_local(args.bucket), sort_keys=True))
        elif args.command == "bucket-status":
            print(json.dumps(bucket_state(args.bucket), indent=2, sort_keys=True))
        else:
            reader, budget = Reader(args.release), ReadBudget()
            if args.mode == "prefix":
                result = query_prefix(reader, args.key, budget)
            elif args.mode == "typo":
                result = query_typo(reader, args.key, budget)
            else:
                result = query_identifier(reader, args.namespace, args.key, budget)
            print(json.dumps({**result, "reads": budget.reads, "bytes": budget.bytes}, indent=2, sort_keys=True))
    except (ReleaseError, OSError) as error:
        print(f"refused: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    import catalogue_prefix_build as _module
    sys.exit(_module.main())
