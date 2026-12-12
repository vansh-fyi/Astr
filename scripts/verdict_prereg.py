#!/usr/bin/env python3
"""Validator and commit guard for the end-to-end verdict preregistration (plan 14.1-15, D-28, D-37).

docs/data/verdict/preregistration.json fixes the sets, outcome, statistics, gates and adoption rule of the
verdict check, and is committed alone before any data is acquired (as Phase 14 D-03b did for the zone
thresholds). Later scripts call require_committed, validate and verify_model_unchanged and refuse to run
against an uncommitted, tampered or stale design. Standard library only: it must not import
calibrate_zones (heavy dependencies), so the small commit check is copied from it.

Usage:
    python3 scripts/verdict_prereg.py --check            # validate, print the preregistration's commit hash
    python3 scripts/verdict_prereg.py --check --models   # also require the recorded model hashes to match
"""

import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PREREG_RELATIVE = "docs/data/verdict/preregistration.json"

REQUIRED_KEYS = frozenset({
    "version", "createdOn", "supersedes", "purpose", "inputs", "sets", "acquisition", "outcome", "statistics",
    "bands", "causes", "observerScatter", "verdictComparison", "pairedComparison", "gates", "adoptionRule",
    "exclusions", "failureTags", "reporting", "changeNotes",
})
# A preregistration holds no result: any of these keys means a number from the run leaked into the design.
FORBIDDEN_KEYS = frozenset({"results", "candidateResults", "verdictCheck"})

# The committed numbers (RESEARCH A11, A10). A gate may be tightened by a new preregistration, never loosened.
GATE_MIN_SHARE_WITHIN_1_MAG = 0.80
GATE_MAX_ABS_BIAS = 0.30
SET_B_SEED = 20261212
SET_B_PER_STRATUM_TARGET = 40
SET_B_STRATA = 48
SET_B_DIMENSION_SIZES = {"cloudClass": 4, "moon": 2, "hemisphere": 2, "zoneBand": 3}


class PreregError(Exception):
    """The preregistration is invalid, uncommitted, modified or stale."""


def file_sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def _need(condition, message):
    if not condition:
        raise PreregError(message)


def validate(document):
    """Raise PreregError unless the document is a complete result-free preregistration with the committed
    gates, seed, per-stratum target and 48 Set B strata. Does not modify the document."""
    _need(isinstance(document, dict), "the preregistration must be a JSON object")
    missing = sorted(REQUIRED_KEYS - set(document))
    _need(not missing, f"preregistration is missing required keys: {', '.join(missing)}")
    leaked = sorted(FORBIDDEN_KEYS & set(document))
    _need(not leaked, f"preregistration must hold no result, found: {', '.join(leaked)}")

    try:
        gate = document["gates"]["setA"]
        share, bias = gate["minShareWithin1Mag"], gate["maxAbsBias"]
    except (KeyError, TypeError) as error:
        raise PreregError(f"gates.setA is incomplete: {error!r}") from error
    _need(isinstance(share, (int, float)) and share >= GATE_MIN_SHARE_WITHIN_1_MAG,
          f"gates.setA.minShareWithin1Mag {share!r} is looser than {GATE_MIN_SHARE_WITHIN_1_MAG}")
    _need(isinstance(bias, (int, float)) and bias <= GATE_MAX_ABS_BIAS,
          f"gates.setA.maxAbsBias {bias!r} is looser than {GATE_MAX_ABS_BIAS}")

    try:
        set_b = document["sets"]["B"]
        strata = set_b["strata"]
        dimensions = strata["dimensions"]
    except (KeyError, TypeError) as error:
        raise PreregError(f"sets.B is incomplete: {error!r}") from error
    _need(set_b.get("seed") == SET_B_SEED, f"sets.B.seed must be {SET_B_SEED}, found {set_b.get('seed')!r}")
    _need(set_b.get("perStratumTarget") == SET_B_PER_STRATUM_TARGET,
          f"sets.B.perStratumTarget must be {SET_B_PER_STRATUM_TARGET}, found {set_b.get('perStratumTarget')!r}")
    _need(strata.get("count") == SET_B_STRATA, f"sets.B.strata.count must be {SET_B_STRATA}, found {strata.get('count')!r}")
    sizes = {name: len(dimensions.get(name, [])) for name in SET_B_DIMENSION_SIZES}
    _need(sizes == SET_B_DIMENSION_SIZES, f"sets.B.strata.dimensions must have sizes {SET_B_DIMENSION_SIZES}, found {sizes}")
    product = 1
    for size in sizes.values():
        product *= size
    _need(product == SET_B_STRATA, f"sets.B strata dimensions give {product} strata, not {SET_B_STRATA}")


def require_committed(path, root=ROOT):
    """Return the commit hash of the last commit that touched path; raise unless the file is committed and
    has no staged or unstaged change against HEAD (mirrors calibrate_zones.require_committed)."""
    path, root = Path(path), Path(root)
    relative = str(path.relative_to(root)) if path.is_absolute() else str(path)
    try:
        commit = subprocess.check_output(["git", "log", "-1", "--format=%H", "--", relative], cwd=root, text=True,
                                         stderr=subprocess.DEVNULL).strip()
    except subprocess.CalledProcessError:
        commit = ""
    if not commit:
        raise PreregError(f"{relative} must be committed and unmodified (no commit found)")
    dirty = subprocess.run(["git", "diff", "--quiet", "HEAD", "--", relative], cwd=root, check=False)
    if dirty.returncode:
        raise PreregError(f"{relative} must be committed and unmodified (it differs from HEAD)")
    return commit


def verify_model_unchanged(document, root=ROOT):
    """Raise PreregError naming the first model file whose recorded sha256 no longer matches (or is gone)."""
    root = Path(root)
    try:
        files = document["inputs"]["modelUnderTest"]["files"]
    except (KeyError, TypeError) as error:
        raise PreregError(f"inputs.modelUnderTest.files is missing: {error!r}") from error
    _need(files, "inputs.modelUnderTest.files is empty")
    for entry in files:
        target = root / entry["path"]
        if not target.is_file():
            raise PreregError(f"model file {entry['path']} is missing; the preregistration recorded it")
        if file_sha256(target) != entry["sha256"]:
            raise PreregError(f"model file {entry['path']} changed since the preregistration "
                              f"(recorded {entry['sha256']}, now {file_sha256(target)})")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="validate the committed preregistration, print its commit hash")
    parser.add_argument("--models", action="store_true", help="with --check, also verify the recorded model hashes")
    args = parser.parse_args(argv)
    if not args.check:
        parser.error("nothing to do; pass --check")
    path = ROOT / PREREG_RELATIVE
    try:
        commit = require_committed(path, ROOT)
        document = json.loads(path.read_text())
        validate(document)
        if args.models:
            verify_model_unchanged(document, ROOT)
    except PreregError as error:
        print(f"preregistration check failed: {error}", file=sys.stderr)
        return 1
    print(commit)
    return 0


if __name__ == "__main__":
    sys.exit(main())
