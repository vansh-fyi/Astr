#!/usr/bin/env python3
"""Prototype check tooling for the Phase 12 catalogue identity contract (not production code).

Reads docs/data/catalogue-identity-vectors.json, the same file that
test/features/catalog/domain/identity/*_test.dart reads, and applies the same rules
as lib/features/catalog/domain/identity/. If the two languages drift, one of them fails.
Standard library only; reads no secrets and makes no network request.
Run with --check.
"""
import argparse
import json
import re
from pathlib import Path

from astr_catalogue_paths import normalise



class CheckFailure(AssertionError):
    """A check failed. Raised by require(), never by a bare assert, so `python -O` cannot disable it."""


def require(condition, message="check failed"):
    """Fail loudly when `condition` is false. Unlike `assert` it also runs under `python -O`."""
    if not condition:
        raise CheckFailure(message)


ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
OBJECT_ID_LENGTH = 13
FIRST_CHAR_MAX_INDEX = 7
DEVICE_FIRST_INDEX = 4
RANDOM_BITS = 62
VECTORS_PATH = Path(__file__).resolve().parent.parent / "docs/data/catalogue-identity-vectors.json"
LEDGER_PATH = Path(__file__).resolve().parent.parent / "docs/data/catalogue-id-ledger.jsonl"


# ----------------------------------------------------------------------------- object ids

def parse_object_id(text):
    """Return "hosted", "device" or None. Strict: length 13, canonical alphabet, first char <= 7."""
    if not isinstance(text, str) or len(text) != OBJECT_ID_LENGTH:
        return None
    for position, char in enumerate(text):
        index = ALPHABET.find(char)
        if index < 0:
            return None
        if position == 0 and index > FIRST_CHAR_MAX_INDEX:
            return None
    return "hosted" if ALPHABET.index(text[0]) < DEVICE_FIRST_INDEX else "device"


def decode_object_id(text):
    """Return (scope_bit, random62) for valid text; raises ValueError otherwise."""
    if parse_object_id(text) is None:
        raise ValueError("not a canonical ObjectId")
    value = 0
    for char in text:
        value = (value << 5) | ALPHABET.index(char)
    return value >> RANDOM_BITS, value & ((1 << RANDOM_BITS) - 1)


def encode_object_id(scope, random62):
    """Encode scope bit (0 hosted, 1 device) and a 62-bit integer as 13 canonical characters."""
    if scope not in (0, 1):
        raise ValueError("scope must be 0 or 1")
    if not 0 <= random62 < (1 << RANDOM_BITS):
        raise ValueError("random62 must fit in 62 bits")
    value = (scope << RANDOM_BITS) | random62
    chars = []
    for _ in range(OBJECT_ID_LENGTH):
        chars.append(ALPHABET[value & 31])
        value >>= 5
    return "".join(reversed(chars))


def resolve_input(raw):
    """Vectors write long inputs as {"repeat": char, "count": n}."""
    if isinstance(raw, dict):
        return raw["repeat"] * raw["count"]
    return raw


def check_object_ids(cases):
    require(len(cases) >= 18, "object_ids needs at least 18 cases")
    for case in cases:
        text = resolve_input(case["input"])
        scope = parse_object_id(text)
        if case["valid"]:
            require(scope == case["scope"], f"{text!r}: expected {case['scope']}, got {scope}")
            scope_bit, random62 = decode_object_id(text)
            require(encode_object_id(scope_bit, random62) == text, f"{text!r}: encode round trip failed")
        else:
            require(scope is None, f"{text!r}: expected rejection, got {scope}")
            require(case.get("reason"), f"{text!r}: invalid cases need a reason")
    require(any(resolve_input(c["input"]) == "3ZZZZZZZZZZZZ" for c in cases), 'check failed: any(resolve_input(c["input"]) == "3ZZZZZZZZZZZZ" for c in cases)')
    require(any(resolve_input(c["input"]) == "8000000000000" for c in cases), 'check failed: any(resolve_input(c["input"]) == "8000000000000" for c in cases)')


# ----------------------------------------------------------------------------- aliases

NAMESPACES = {
    "name", "messier", "ngc", "ic", "pgc", "hip", "gaia_dr3", "sbdb", "norad", "satcat",
    "legacy_seed", "legacy_sqlite_star", "legacy_sqlite_dso", "unknown",
}
ALIAS_TEXT_MAX_BYTES = 128
ALIAS_KEY_MAX_BYTES = 128


def alias_is_valid(namespace, text, key, normaliser_version):
    """Same bounds as NamespacedAlias.tryCreate: non-empty parts, text and key at most 128 UTF-8 bytes."""
    if not namespace or not text or not key or not normaliser_version:
        return False
    return len(text.encode("utf-8")) <= ALIAS_TEXT_MAX_BYTES and len(key.encode("utf-8")) <= ALIAS_KEY_MAX_BYTES


def check_aliases(cases):
    require(len(NAMESPACES) == 14, 'check failed: len(NAMESPACES) == 14')
    for case in cases:
        text = resolve_input(case["text"])
        key = resolve_input(case["key"])
        valid = alias_is_valid(case["namespace"], text, key, case["normaliser_version"])
        require(valid == case["valid"], f"alias {case['namespace']!r} {text[:20]!r}: expected valid={case['valid']}")
        if valid:
            require((case["namespace"] in NAMESPACES) == case["namespace_known"], f"namespace_known for {case['namespace']!r}")
        else:
            require(case.get("reason"), "invalid alias cases need a reason")
    require(any(c["valid"] and not c["namespace_known"] for c in cases), "need an unknown-namespace case")


def check_known_gaps(gaps):
    require(gaps, "known_gaps must not be empty")
    for gap in gaps:
        require(gap.get("input") and gap.get("observed") and gap.get("note"), "known_gaps entries need input, observed and note")
    require(any(g["input"] == "3I/ATLAS" for g in gaps), 'check failed: any(g["input"] == "3I/ATLAS" for g in gaps)')


# ----------------------------------------------------------------------------- limits

# Must equal lib/features/catalog/domain/identity/catalogue_limits.dart.
LIMITS = {
    "recents_cap": 40,
    "identity_record_max_bytes": 512,
    "identity_record_max_aliases": 8,
    "identity_record_alias_max_bytes": 48,
    "identity_record_name_max_bytes": 64,
    "identity_record_container_cap": 1000,
    "redirect_max_depth": 8,
    "lookup_candidate_cap": 50,
    "alias_text_max_bytes": ALIAS_TEXT_MAX_BYTES,
    "alias_key_max_bytes": ALIAS_KEY_MAX_BYTES,
}


def check_limits(limits):
    require(limits == LIMITS, f"limits drifted: vectors {limits} != script {LIMITS}")


# ----------------------------------------------------------------------------- capabilities

# Must equal the enums in lib/features/catalog/domain/identity/capability.dart.
CAPABILITIES = ["position", "riseSet", "orbit", "photometry", "observingWindow"]
ABSENCE_REASONS = [
    "noEphemeris", "noPosition", "noPhotometry", "noOrbitSolution", "notModelledYet", "familyUnsupported",
    "sourceLacksField",
]
VALIDITY_KEYS = {"valid_from", "valid_until", "frame", "epoch", "note"}


def check_capability_profiles(suite):
    """Every profile states all five capabilities; unsupported needs a named reason, supported a validity."""
    require(suite["capabilities"] == CAPABILITIES, "capability names drifted from capability.dart")
    require(suite["absence_reasons"] == ABSENCE_REASONS, "absence reasons drifted from capability.dart")
    require("not scientific claims" in suite["label"], "capability profiles must be labelled illustrative")
    profiles = suite["profiles"]
    require({"fixed_direction", "fixed_direction_centre_point", "identity_only"} <= set(profiles), "missing profile")
    for name, profile in profiles.items():
        require(set(profile) == set(CAPABILITIES), f"profile {name}: must declare exactly {CAPABILITIES}")
        for capability, status in profile.items():
            label = f"profile {name} {capability}"
            if status["status"] == "supported":
                validity = status.get("validity")
                require(isinstance(validity, dict) and validity, f"{label}: supported needs a validity object")
                require(set(validity) <= VALIDITY_KEYS, f"{label}: unknown validity key")
                require(any(validity.get(key) for key in VALIDITY_KEYS), f"{label}: validity states nothing")
            else:
                require(status["status"] == "unsupported", f"{label}: status must be supported or unsupported")
                require(status.get("reason") in ABSENCE_REASONS, f"{label}: unsupported needs a reason from the enum")
    centre = profiles["fixed_direction_centre_point"]["position"]
    require(centre["validity"]["note"] == "centre point only", "centre point profile must say centre point only")


# ----------------------------------------------------------------------------- source records

MATRIX_PATH = Path(__file__).resolve().parent.parent / "docs/data/catalogue-source-matrix.json"
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
# Matrix rights statuses that must never be the attribution of a fixture.
UNCLEARED_STATUSES = ("candidate-not-adopted", "live-only-uncleared")


def licence_token(text):
    """Lower-case and strip non-alphanumerics, so CC-BY-SA-4.0 matches 'CC-BY-SA-4.0 license'."""
    return re.sub(r"[^a-z0-9]", "", text.lower())


def source_record_is_valid(record):
    """Same rules as SourceRecord.tryCreate: no empty licence, attribution, release or upstream id; 64 lowercase hex."""
    for key in ("upstream_id", "release", "licence_ref", "attribution_ref"):
        if not isinstance(record.get(key), str) or not record[key].strip():
            return False
    return bool(SHA256_RE.match(record.get("sha256", "")))


def check_source_records(objects, matrix):
    """Each fixture source record must agree with the cleared rights-matrix row it cites (D-14)."""
    rows = {source["id"]: source for source in matrix["sources"]}
    seen = 0
    for o in objects:
        records = o.get("source_records")
        require(isinstance(records, list), f"{o['id']}: source_records must be a list (empty when there is no upstream record)")
        if not records:
            require(o.get("provenance_note"), f"{o['id']}: no source records needs a provenance_note")
        for record in records:
            label = f"{o['id']} source record {record.get('upstream_id')!r}"
            require(source_record_is_valid(record), f"{label}: empty licence, attribution, release, upstream id or bad sha256")
            require(record["namespace"] in NAMESPACES, f"{label}: unknown namespace")
            require(record["retrieved_at"].endswith("Z"), f"{label}: retrieved_at must be UTC")
            ref = record["attribution_ref"]
            require(ref in rows, f"{label}: attribution_ref {ref!r} is not a rights-matrix source id")
            row = rows[ref]
            require(not row["rights_status"].startswith(UNCLEARED_STATUSES), f"{label}: {ref} is {row['rights_status']}, never a fixture attribution")
            require(row["rights_status"].startswith("cleared"), f"{label}: {ref} is not cleared ({row['rights_status']})")
            require(record["release"] == row["release"], f"{label}: release {record['release']!r} != matrix {row['release']!r}")
            pins = row.get("pins", {})
            require(pins.get(record.get("file")) == record["sha256"], f"{label}: sha256 does not equal the matrix pin for {record.get('file')!r}")
            require(licence_token(record["licence_ref"]) in licence_token(row["stated_licence"]), f"{label}: licence_ref {record['licence_ref']!r} is not the licence the matrix states")
            seen += 1
    require(seen >= 2, "the M31 and M45 cleared fixtures must carry source records")


# ----------------------------------------------------------------------------- lookup

FIXTURE_PREFIX = "1FXT"
KEYED_NAMESPACES = {"name", "messier", "ngc", "ic", "pgc", "sbdb"}  # key must equal prototype normalise(text)
FORBIDDEN_ORBIT_TERMS = ("eccentricity", "semi_major", "perihelion")
REQUIRED_CASES = {
    "m31_messier", "m31_ngc", "m31_pgc", "m31_name", "m45_messier", "m45_name", "ambiguous_eagle",
    "ambiguous_antennae", "ambiguous_panstarrs", "panstarrs_distinct_key", "bare_number", "r3_designation",
    "r3_lowercase", "r3_no_slash", "r3_zero_padded", "r3_fragment_a", "r3_fragment_b", "miss_complete",
    "miss_incomplete", "miss_truncated", "miss_typo", "outage_offline", "outage_timeout",
    "outage_rate_limited", "outage_provider_unavailable", "outage_malformed_response",
}
OUTAGE_REASONS = {"offline", "timeout", "rateLimited", "providerUnavailable", "malformedResponse"}
MODES = {"exact", "name", "alias", "prefix", "typo"}
DEFAULT_MISS_SCOPE = {"source_releases": ["bundled-seed"], "mode": "exact", "complete": False, "truncated": False}


def scope_is_valid(scope):
    """Same invariants as CoverageScope: a complete scope names a release, typo is never complete."""
    if scope["mode"] not in MODES:
        return False
    if scope["complete"] and not scope["source_releases"]:
        return False
    return not (scope["mode"] == "typo" and scope["complete"])


def resolve_case(objects, case):
    """Replicates VectorCatalogLookup: returns the outcome dict the Dart double would produce."""
    query = case["query"]
    if "bare_number" in query:
        # A bare number names no namespace: a choice of namespaces, never an object.
        return {"outcome": "ambiguous", "reason": "bareNumber", "candidates": [],
                "namespace_choices": list(case["namespace_choices"]), "truncated": False}
    if "simulate" in case:
        return {"outcome": "unavailable", "reason": case["simulate"]}
    matches = [o["id"] for o in objects
               if any(a["namespace"] == query["namespace"] and a["key"] == query["key"] for a in o["aliases"])]
    if len(matches) == 1:
        return {"outcome": "resolved", "object": matches[0]}
    if len(matches) > 1:
        cap = LIMITS["lookup_candidate_cap"]
        return {"outcome": "ambiguous", "candidates": matches[:cap], "truncated": len(matches) > cap,
                "reason": "sharedCommonName" if query["namespace"] == "name" else "aliasCollision"}
    scope = case.get("scope", DEFAULT_MISS_SCOPE)
    return {"outcome": "not_found", "scope": scope, "confirmed_miss": scope["complete"] and not scope["truncated"]}


def check_lookup(lookup, profile_names=frozenset()):
    objects, cases = lookup["objects"], lookup["cases"]
    ids = [o["id"] for o in objects]
    require(len(ids) == len(set(ids)), "lookup object ids must be unique")
    ledger_text = LEDGER_PATH.read_text(encoding="utf-8") if LEDGER_PATH.exists() else ""
    for object_id in ids:
        require(parse_object_id(object_id) == "hosted", f"{object_id}: fixture ids must parse as hosted")
        require(object_id.startswith(FIXTURE_PREFIX), f"{object_id}: fixture ids must start with {FIXTURE_PREFIX}")
        require(object_id not in ledger_text, f"{object_id}: fixture id appears in the shipped id ledger")
    for o in objects:
        for a in o["aliases"]:
            if a["namespace"] in KEYED_NAMESPACES:
                require(a["key"] == normalise(a["text"]), f"{o['id']} alias {a['text']!r}: key is not normalise(text)")
            require(alias_is_valid(a["namespace"], a["text"], a["key"], a["normaliser_version"]), 'check failed: alias_is_valid(a["namespace"], a["text"], a["key"], a["normaliser_version"])')
        require(o.get("profile") in profile_names, f"{o['id']}: names no defined capability profile")
        if o["family"] == "constellation":
            require(o.get("synthetic") is True, f"{o['id']}: a constellation fixture must be labelled synthetic")
        if o["family"] == "smallBody":
            require(o.get("synthetic") is True or o.get("recorded_identity") is True, f"{o['id']}: comet fixture needs a provenance flag")
    case_ids = [c["id"] for c in cases]
    require(len(case_ids) == len(set(case_ids)), "lookup case ids must be unique")
    require(REQUIRED_CASES <= set(case_ids), f"missing lookup cases: {sorted(REQUIRED_CASES - set(case_ids))}")
    for case in cases:
        label = case["id"]
        query = case["query"]
        if "namespace" in query and query["namespace"] in KEYED_NAMESPACES:
            require(query["key"] == normalise(query["text"]), f"{label}: query key is not normalise(text)")
        if "scope" in case:
            require(scope_is_valid(case["scope"]), f"{label}: invalid scope")
        if "simulate" in case:
            require(case["expect"] == "unavailable", f"{label}: a simulated failure must expect unavailable")
        got = resolve_case(objects, case)
        require(got["outcome"] == case["expect"], f"{label}: expected {case['expect']}, got {got['outcome']}")
        if case["expect"] == "resolved":
            require(got["object"] == case["object"], f"{label}: wrong object")
        elif case["expect"] == "ambiguous":
            require(got["reason"] == case["reason"], f"{label}: wrong ambiguity reason")
            require(got["candidates"] == case["candidates"], f"{label}: wrong candidates")
            if case["reason"] == "bareNumber":
                require(len(got["namespace_choices"]) >= 2, f"{label}: a bare number needs two namespace choices")
            else:
                require(len(got["candidates"]) >= 2, f"{label}: ambiguity needs two candidates")
            require(len(got["candidates"]) <= LIMITS["lookup_candidate_cap"], f"{label}: candidate cap exceeded")
        elif case["expect"] == "not_found":
            require(got["scope"] == case["scope"], f"{label}: wrong scope")
            require(got["confirmed_miss"] == case["confirmed_miss"], f"{label}: wrong confirmed_miss")
        else:
            require(got["reason"] == case["reason"], f"{label}: wrong failure reason")
    simulated = {c["simulate"] for c in cases if "simulate" in c}
    require(simulated == OUTAGE_REASONS, f"outage cases must cover exactly {sorted(OUTAGE_REASONS)}")
    text = json.dumps(lookup).lower()
    for term in FORBIDDEN_ORBIT_TERMS:
        require(term not in text, f"lookup fixtures must not carry orbital data ({term})")


# ----------------------------------------------------------------------------- redirects

def build_redirect_table(entries):
    """Map from-id to its link: ("merged", to), ("split", [to]) or ("retired", reason). Rejects duplicates."""
    table = {}
    for entry in entries:
        require(parse_object_id(entry["from"]) == "hosted", f"{entry['from']}: redirect source must parse as hosted")
        require(entry["from"] not in table, f"{entry['from']}: duplicate redirect entry")
        if entry["kind"] == "merged":
            require(parse_object_id(entry["to"]), f"{entry['from']}: merge target is not an ObjectId")
            table[entry["from"]] = ("merged", entry["to"])
        elif entry["kind"] == "split":
            require(len(entry["to"]) >= 2, f"{entry['from']}: a split needs at least two targets")
            require(all(parse_object_id(t) for t in entry["to"]), f"{entry['from']}: split target is not an ObjectId")
            table[entry["from"]] = ("split", list(entry["to"]))
        else:
            require(entry["kind"] == "retired" and entry.get("reason"), f"{entry['from']}: retired needs a reason")
            table[entry["from"]] = ("retired", entry["reason"])
    return table


def resolve_redirect(table, start, max_depth=None):
    """Same rules as IdentityRedirectResolver: follow merges, at most max_depth hops, repeat is a cycle."""
    if max_depth is None:
        max_depth = LIMITS["redirect_max_depth"]
    path = [start]
    visited = {start}
    current = start
    while True:
        link = table.get(current)
        if link is None:
            return {"kind": "final", "id": current, "path": path}
        if link[0] == "retired":
            return {"kind": "retired", "id": current, "reason": link[1]}
        if link[0] == "split":
            return {"kind": "split", "from": current, "targets": link[1]}
        target = link[1]
        if target in visited:
            return {"kind": "invalid", "fault": "cycle", "at": target}
        if len(path) - 1 >= max_depth:
            return {"kind": "invalid", "fault": "depthExceeded", "at": current}
        visited.add(target)
        path.append(target)
        current = target


def redirect_answer(objects, table, case):
    """Replicates RedirectingCatalogLookup over the fixture objects: the outcome dict the Dart decorator would produce."""
    by_id = {o["id"]: o for o in objects}

    def inner_id(object_id):
        return {"outcome": "resolved", "object": object_id, "status": by_id[object_id]["status"]} if object_id in by_id \
            else {"outcome": "not_found", "confirmed_miss": False}

    def follow(object_id, split_depth=0):
        resolution = resolve_redirect(table, object_id)
        if resolution["kind"] == "final":
            answer = inner_id(resolution["id"])
            if answer["outcome"] == "resolved":
                answer["hops"] = len(resolution["path"]) - 1
            return answer
        if resolution["kind"] == "split":
            # Every target is followed through the redirects (a merged or re-split target is not left
            # stale); candidates carry the identity each target resolved to, deduplicated in order.
            if split_depth + 1 > LIMITS["redirect_max_depth"]:
                return {"outcome": "unavailable", "reason": "malformedResponse", "fault": "depthExceeded"}
            found = []
            for target in resolution["targets"]:
                answer = follow(target, split_depth + 1)
                if answer["outcome"] == "unavailable":
                    return answer
                if answer["outcome"] == "resolved":
                    found.append(answer["object"])
                elif answer["outcome"] == "ambiguous" and answer.get("reason") == "splitIdentity":
                    found.extend(answer["candidates"])
            found = list(dict.fromkeys(found))
            if len(found) < 2:
                return {"outcome": "unavailable", "reason": "malformedResponse"}
            return {"outcome": "ambiguous", "reason": "splitIdentity", "candidates": found}
        if resolution["kind"] == "retired":
            # Retirement is a stated fact: only a resolved retired record answers it. A missing record
            # or a non-retired one means the table and the catalogue disagree, never a plain miss.
            answer = inner_id(resolution["id"])
            if answer["outcome"] == "resolved" and answer["status"] == "retired":
                return answer
            return {"outcome": "unavailable", "reason": "malformedResponse"}
        return {"outcome": "unavailable", "reason": "malformedResponse", "fault": resolution["fault"]}

    if case["call"] == "resolve_id":
        return follow(case["input"])
    query = case["query"]
    matches = [o["id"] for o in objects
               if any(a["namespace"] == query["namespace"] and a["key"] == query["key"] for a in o["aliases"])]
    if len(matches) != 1:
        return {"outcome": "not_found", "confirmed_miss": False} if not matches else {"outcome": "ambiguous"}
    resolution = resolve_redirect(table, matches[0])
    if resolution["kind"] == "final" and resolution["id"] == matches[0]:
        return inner_id(matches[0])
    return follow(matches[0])


REQUIRED_REDIRECT_CASES = {
    "merge_ic0011", "retired_ic0067", "split_sprt0", "cycle_two_nodes", "chain_8_hops", "chain_9_hops", "merged_messier_alias",
}


def check_redirects(suite, profile_names=frozenset()):
    objects, table_entries, cases = suite["objects"], suite["table"], suite["cases"]
    ledger_text = LEDGER_PATH.read_text(encoding="utf-8") if LEDGER_PATH.exists() else ""
    ids = [o["id"] for o in objects]
    require(len(ids) == len(set(ids)), "redirect object ids must be unique")
    for object_id in ids + [e["from"] for e in table_entries]:
        require(parse_object_id(object_id) == "hosted", f"{object_id}: fixture ids must parse as hosted")
        require(object_id.startswith(FIXTURE_PREFIX), f"{object_id}: fixture ids must start with {FIXTURE_PREFIX}")
        require(object_id not in ledger_text, f"{object_id}: fixture id appears in the shipped id ledger")
    for o in objects:
        for a in o["aliases"]:
            if a["namespace"] in KEYED_NAMESPACES:
                require(a["key"] == normalise(a["text"]), f"{o['id']} alias {a['text']!r}: key is not normalise(text)")
            require(alias_is_valid(a["namespace"], a["text"], a["key"], a["normaliser_version"]), 'check failed: alias_is_valid(a["namespace"], a["text"], a["key"], a["normaliser_version"])')
        require(o.get("profile") in profile_names, f"{o['id']}: names no defined capability profile")
        require(o["status"] in {"active", "merged", "retired"}, f"{o['id']}: unknown status")
    for entry in table_entries:
        if not entry.get("synthetic"):
            require(entry["from"] in ids, f"{entry['from']}: a non-synthetic redirect must have a fixture object")
    table = build_redirect_table(table_entries)
    case_ids = [c["id"] for c in cases]
    require(len(case_ids) == len(set(case_ids)), "redirect case ids must be unique")
    require(REQUIRED_REDIRECT_CASES <= set(case_ids), f"missing redirect cases: {sorted(REQUIRED_REDIRECT_CASES - set(case_ids))}")
    for case in cases:
        label = case["id"]
        got = redirect_answer(objects, table, case)
        require(got["outcome"] == case["expect"], f"{label}: expected {case['expect']}, got {got['outcome']}")
        if case["expect"] == "resolved":
            require(got["object"] == case["object"], f"{label}: wrong object")
            if "status" in case:
                require(got["status"] == case["status"], f"{label}: wrong status")
            if "hops" in case:
                require(got["hops"] == case["hops"], f"{label}: expected {case['hops']} hops, got {got['hops']}")
        elif case["expect"] == "ambiguous":
            require(got["reason"] == case["reason"], f"{label}: wrong ambiguity reason")
            require(got["candidates"] == case["candidates"], f"{label}: wrong candidates")
        elif case["expect"] == "unavailable":
            require(got["reason"] == case["reason"], f"{label}: wrong failure reason")
            require(got.get("fault") == case.get("fault"), f"{label}: wrong fault")
        else:
            require(got["outcome"] == "not_found" and got["confirmed_miss"] == case["confirmed_miss"], f"{label}: wrong miss")
    # Boundary: a split or cycle or overflow is never a miss, and 8 hops pass while 9 fail.
    hops = {c["id"]: c for c in cases}
    require(hops["chain_8_hops"]["hops"] == LIMITS["redirect_max_depth"], "chain_8_hops must sit exactly on the cap")
    require(hops["chain_9_hops"]["expect"] == "unavailable", "chain_9_hops must be one hop over the cap")
    require(not any(c["expect"] == "not_found" and "fault" in c for c in cases), "a malformed chain is never a miss")


# ----------------------------------------------------------------------------- identity records

RECORD_KEYS = {"v", "id", "family", "name", "aliases"}
ALIAS_KEYS = {"ns", "text"}
FAMILIES = {"star", "deepSky", "solarSystem", "smallBody", "artificialSatellite", "constellation"}
PROVIDER_NAMESPACES = {"sbdb", "gaia_dr3", "norad", "satcat"}


def record_size(record):
    """UTF-8 length of the compact serialisation; key order does not change the size."""
    return len(json.dumps(record, separators=(",", ":"), sort_keys=True, ensure_ascii=False).encode("utf-8"))


def record_alias_fits(ns, text):
    return bool(ns) and bool(text) and max(len(ns.encode("utf-8")), len(text.encode("utf-8"))) <= LIMITS["identity_record_alias_max_bytes"]


def validate_record(object_id, family, name, aliases):
    """Same rules as IdentityRecord._validated. Returns (record dict, None) or (None, reason)."""
    if not name:
        return None, "name_empty"
    if len(name.encode("utf-8")) > LIMITS["identity_record_name_max_bytes"]:
        return None, "name_too_long"
    if len(aliases) > LIMITS["identity_record_max_aliases"]:
        return None, "too_many_aliases"
    if parse_object_id(object_id) == "device" and not any(a["ns"] in PROVIDER_NAMESPACES for a in aliases):
        return None, "device_needs_provider_alias"
    record = {"v": 1, "id": object_id, "family": family, "name": name, "aliases": aliases}
    if record_size(record) > LIMITS["identity_record_max_bytes"]:
        return None, "record_too_large"
    return record, None


def create_record(object_id, family, name, aliases):
    """Same rules as IdentityRecord.tryCreate: drop unfit and repeated aliases, keep the first 8, then validate."""
    if parse_object_id(object_id) is None:
        return None, "bad_id"
    kept = []
    for alias in aliases:
        if len(kept) >= LIMITS["identity_record_max_aliases"]:
            break
        if not record_alias_fits(alias["ns"], alias["text"]) or alias in kept:
            continue
        kept.append({"ns": alias["ns"], "text": alias["text"]})
    return validate_record(object_id, family, name, kept)


def record_from_json(raw):
    """Same rules as IdentityRecord.fromJson: strict, never repairs. Returns (record dict, None) or (None, reason)."""
    if not isinstance(raw, dict):
        return None, "wrong_type"
    if set(raw) != RECORD_KEYS:
        return None, "unknown_key" if set(raw) > RECORD_KEYS else "missing_key"
    if not isinstance(raw["id"], str) or not isinstance(raw["family"], str) or not isinstance(raw["name"], str) or not isinstance(raw["aliases"], list):
        return None, "wrong_type"
    if raw["v"] != 1 or isinstance(raw["v"], bool):
        return None, "bad_version"
    if parse_object_id(raw["id"]) is None:
        return None, "bad_id"
    if raw["family"] not in FAMILIES:
        return None, "bad_family"
    if len(raw["aliases"]) > LIMITS["identity_record_max_aliases"]:
        return None, "too_many_aliases"
    aliases = []
    for alias in raw["aliases"]:
        if not isinstance(alias, dict):
            return None, "wrong_type"
        if set(alias) != ALIAS_KEYS:
            return None, "unknown_key" if set(alias) > ALIAS_KEYS else "missing_key"
        if not isinstance(alias["ns"], str) or not isinstance(alias["text"], str):
            return None, "wrong_type"
        if not record_alias_fits(alias["ns"], alias["text"]):
            return None, "alias_too_long"
        if alias in aliases:
            return None, "duplicate_alias"
        aliases.append(alias)
    return validate_record(raw["id"], raw["family"], raw["name"], aliases)


def read_record(table, record, survivor=None):
    """Same rules as IdentityRecordResolver.read, over the redirects table."""
    resolution = resolve_redirect(table, record["id"])
    if resolution["kind"] == "final":
        if resolution["id"] == record["id"]:
            return {"outcome": "current"}
        other = survivor if survivor is not None and survivor["id"] == resolution["id"] else None
        rewritten, _ = create_record(
            resolution["id"], (other or record)["family"], (other or record)["name"],
            (other["aliases"] if other else []) + record["aliases"])
        if rewritten is None:
            return {"outcome": "unreadable", "fault": None}
        return {"outcome": "rewritten", "record_id": rewritten["id"], "name": rewritten["name"], "aliases": rewritten["aliases"]}
    if resolution["kind"] == "split":
        return {"outcome": "split", "targets": resolution["targets"]}
    if resolution["kind"] == "retired":
        return {"outcome": "retired", "name": record["name"], "reason": resolution["reason"]}
    return {"outcome": "unreadable", "fault": resolution["fault"]}


def case_record(spec):
    """Vector record input to a record dict (long text is {"repeat", "count"})."""
    return {"id": spec["id"], "family": spec["family"], "name": resolve_input(spec["name"]),
            "aliases": [{"ns": a["ns"], "text": resolve_input(a["text"])} for a in spec["aliases"]]}


def check_identity_records(suite, redirects_suite):
    limits = suite["limits"]
    require(limits == {"max_bytes": LIMITS["identity_record_max_bytes"], "max_aliases": LIMITS["identity_record_max_aliases"],
                      "alias_max_bytes": LIMITS["identity_record_alias_max_bytes"], "name_max_bytes": LIMITS["identity_record_name_max_bytes"]}, "identity_records limits drifted from the shared limits")
    require(set(suite["provider_namespaces"]) == PROVIDER_NAMESPACES, "provider namespaces drifted")
    ids = set()
    for case in suite["create_cases"]:
        label = case["id"]
        require(label not in ids, f"{label}: duplicate case id")
        ids.add(label)
        spec = case_record(case["input"])
        require(spec["id"] == "sirius" or spec["id"][1:4] == "FXT", f"{label}: fixture ids carry FXT in positions 2-4")
        record, reason = create_record(spec["id"], spec["family"], spec["name"], spec["aliases"])
        if case["expect"] == "rejected":
            require(record is None, f"{label}: expected rejection, got a record")
            require(reason == case["reason"], f"{label}: expected {case['reason']}, got {reason}")
            if "size" in case:
                full = {"v": 1, "id": spec["id"], "family": spec["family"], "name": spec["name"], "aliases": spec["aliases"][:8]}
                require(record_size(full) == case["size"], f"{label}: unbounded size is {record_size(full)}, vector says {case['size']}")
            continue
        require(record is not None, f"{label}: expected a record, rejected as {reason}")
        require(len(record["aliases"]) == case["alias_count"], f"{label}: expected {case['alias_count']} aliases, got {len(record['aliases'])}")
        require(set(record) == RECORD_KEYS, f"{label}: a record carries exactly five keys")
        if "json" in case:
            require(record == case["json"], f"{label}: serialised form differs")
        if "size" in case:
            require(record_size(record) == case["size"], f"{label}: size {record_size(record)} != {case['size']}")
        if "max_size" in case:
            require(record_size(record) <= case["max_size"], f"{label}: size over {case['max_size']}")
        require(record_size(record) <= LIMITS["identity_record_max_bytes"], f"{label}: over the record cap")
        if "first_alias" in case:
            require(record["aliases"][0]["text"] == case["first_alias"], f"{label}: wrong first alias")
        if "last_alias" in case:
            require(record["aliases"][-1]["text"] == case["last_alias"], f"{label}: wrong last alias")
    for case in suite["json_cases"]:
        label = case["id"]
        record, reason = record_from_json(case["json"])
        if case["expect"] == "accepted":
            require(record is not None, f"{label}: expected acceptance, rejected as {reason}")
        else:
            require(record is None, f"{label}: expected rejection")
            require(reason == case["reason"], f"{label}: expected {case['reason']}, got {reason}")
    table = build_redirect_table(redirects_suite["table"])
    for case in suite["read_cases"]:
        label = case["id"]
        record, reason = create_record(**{k: v for k, v in case_record(case["record"]).items() if k != "id"}, object_id=case["record"]["id"])
        require(record is not None, f"{label}: fixture record rejected ({reason})")
        survivor = None
        if "survivor" in case:
            survivor, reason = create_record(**{k: v for k, v in case_record(case["survivor"]).items() if k != "id"}, object_id=case["survivor"]["id"])
            require(survivor is not None, f"{label}: survivor rejected ({reason})")
        got = read_record(table, record, survivor)
        require(got["outcome"] == case["expect"], f"{label}: expected {case['expect']}, got {got['outcome']}")
        if case["expect"] == "rewritten":
            require(got["record_id"] == case["record_id"] and got["name"] == case["name"], f"{label}: wrong rewrite")
            require(got["aliases"] == case["aliases"], f"{label}: wrong aliases")
        elif case["expect"] == "split":
            require(got["targets"] == case["targets"], f"{label}: wrong targets")
        elif case["expect"] == "retired":
            require(got["name"] == case["name"] and got["reason"] == case["reason"], f"{label}: wrong retired answer")
        elif case["expect"] == "unreadable":
            require(got["fault"] == case["fault"], f"{label}: wrong fault")
    needed = {"hosted_valid", "worst_case_openngc", "name_65_bytes_rejected", "alias_49_bytes_dropped",
              "device_without_provider_rejected", "device_with_provider_accepted"}
    require(needed <= ids, f"missing identity record cases: {sorted(needed - ids)}")
    require({c["id"] for c in suite["json_cases"]} >= {"json_unknown_key", "json_wrong_type_name", "json_bad_id", "json_nine_aliases"}, 'check failed: {c["id"] for c in suite["json_cases"]} >= {"json_unknown_key", "json_wrong_type_')


def check_vectors(vectors):
    require(vectors["schema"] == 1, 'check failed: vectors["schema"] == 1')
    check_object_ids(vectors["object_ids"])
    check_aliases(vectors["aliases"])
    check_limits(vectors["limits"])
    check_known_gaps(vectors["known_gaps"])
    check_capability_profiles(vectors["capability_profiles"])
    check_lookup(vectors["lookup"], frozenset(vectors["capability_profiles"]["profiles"]))
    check_source_records(vectors["lookup"]["objects"], json.loads(MATRIX_PATH.read_text(encoding="utf-8")))
    check_redirects(vectors["redirects"], frozenset(vectors["capability_profiles"]["profiles"]))
    check_identity_records(vectors["identity_records"], vectors["redirects"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run the offline identity vector checks")
    args = parser.parse_args()
    if not args.check:
        parser.error("--check is required")
    try:
        check_vectors(json.loads(VECTORS_PATH.read_text(encoding="utf-8")))
    except CheckFailure as error:
        raise SystemExit(f"FAIL identity vectors: {error}")
    print("ok   identity vectors (object_ids, aliases, limits, lookup, capabilities, source_records, redirects, identity_records)")
    raise SystemExit(0)
