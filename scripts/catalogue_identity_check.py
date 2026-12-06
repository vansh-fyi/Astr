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
from pathlib import Path

ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
OBJECT_ID_LENGTH = 13
FIRST_CHAR_MAX_INDEX = 7
DEVICE_FIRST_INDEX = 4
RANDOM_BITS = 62
VECTORS_PATH = Path(__file__).resolve().parent.parent / "docs/data/catalogue-identity-vectors.json"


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
    assert len(cases) >= 18, "object_ids needs at least 18 cases"
    for case in cases:
        text = resolve_input(case["input"])
        scope = parse_object_id(text)
        if case["valid"]:
            assert scope == case["scope"], f"{text!r}: expected {case['scope']}, got {scope}"
            scope_bit, random62 = decode_object_id(text)
            assert encode_object_id(scope_bit, random62) == text, f"{text!r}: encode round trip failed"
        else:
            assert scope is None, f"{text!r}: expected rejection, got {scope}"
            assert case.get("reason"), f"{text!r}: invalid cases need a reason"
    assert any(resolve_input(c["input"]) == "3ZZZZZZZZZZZZ" for c in cases)
    assert any(resolve_input(c["input"]) == "8000000000000" for c in cases)


def check_vectors(vectors):
    assert vectors["schema"] == 1
    check_object_ids(vectors["object_ids"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="run the offline identity vector checks")
    args = parser.parse_args()
    if not args.check:
        parser.error("--check is required")
    check_vectors(json.loads(VECTORS_PATH.read_text(encoding="utf-8")))
    print("ok   identity vectors (object_ids)")
    raise SystemExit(0)
