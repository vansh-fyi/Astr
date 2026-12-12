#!/usr/bin/env python3
"""Validator and commit guard for the confirmatory test of the two frozen verdict offsets (quick task 261213-1h0).

docs/data/verdict/offset-confirmation-prereg.json fixes the constants, the holdout, the scored quantity, the 0.30
mag gate, the not-validated rule, the aerosol acquisition caps and the reporting, and is committed alone before any
aerosol value is fetched. The acquisition and scoring scripts call require_committed, validate,
verify_inputs_unchanged and check_holdout and refuse to run against an uncommitted, tampered or stale design.

Standard library plus verdict_prereg only: no heavy import at module level.

Usage:
    python3 scripts/offset_confirmation_prereg.py --check            # validate, print the preregistration's commit
    python3 scripts/offset_confirmation_prereg.py --check --inputs   # also require every named input to hash as recorded
"""

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import verdict_prereg  # noqa: E402
from verdict_prereg import PreregError, require_committed  # noqa: E402,F401

ROOT = Path(__file__).resolve().parent.parent
PREREG_RELATIVE = "docs/data/verdict/offset-confirmation-prereg.json"

# The committed numbers. A gate or cap may be tightened by a new preregistration, never loosened.
FROZEN_SQM_OFFSET = 0.3104864043054718
FROZEN_CHART_OFFSET = -0.21063229299089667
GATE_MAX_ABS_BIAS = 0.30
EXPECTED_ROWS = 395
MIN_CELLS = 20
MIN_REGIONS = 3
MAX_HTTP_REQUESTS = 400
MAX_LOCATION_UNITS = 600
SPACING_SECONDS = 0.2
PER_UNIT_SECONDS = 0.15
ALLOWED_HOST = "air-quality-api.open-meteo.com"

REQUIRED_KEYS = frozenset({
    "version", "createdOn", "purpose", "supersedes", "relatedDesign", "frozenConstants", "holdout", "inputs",
    "scoredQuantity", "gate", "notValidatedRule", "statistics", "reporting", "aerosolAcquisition", "rules",
    "priorExposure", "limits", "changeNotes",
})
# A preregistration holds no outcome: any of these keys means a number from the run leaked into the design.
FORBIDDEN_KEYS = frozenset({"results", "result", "candidateResults", "verdictCheck", "score", "measured"})
INPUT_KEYS = ("rawFile", "ruleSource", "regions", "frozenInputs", "earlierAcquisitionReceipts")
FINGERPRINT = re.compile(r"^[0-9a-f]{64}$")


def file_sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def _need(condition, message):
    if not condition:
        raise PreregError(message)


def _number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def validate(document):
    """Raise PreregError unless the document is a complete, outcome-free design with the committed constants,
    gate, caps, host list and rules. Does not modify the document."""
    _need(isinstance(document, dict), "the preregistration must be a JSON object")
    missing = sorted(REQUIRED_KEYS - set(document))
    _need(not missing, f"preregistration is missing required keys: {', '.join(missing)}")
    leaked = sorted(FORBIDDEN_KEYS & set(document))
    _need(not leaked, f"preregistration must hold no result, found: {', '.join(leaked)}")

    try:
        constants = document["frozenConstants"]
        sqm, chart = constants["sqmOffset"]["value"], constants["chartOffset"]["value"]
        threshold = document["gate"]["threshold"]
        rule = document["notValidatedRule"]
        holdout = document["holdout"]
        acquisition = document["aerosolAcquisition"]
        caps, spacing = acquisition["caps"], acquisition["spacing"]
        statement = document["priorExposure"].get("statement")
    except (KeyError, TypeError, AttributeError) as error:
        raise PreregError(f"the preregistration is incomplete: {error!r}") from error

    _need(sqm == FROZEN_SQM_OFFSET, f"frozenConstants.sqmOffset.value {sqm!r} is not {FROZEN_SQM_OFFSET!r}")
    _need(chart == FROZEN_CHART_OFFSET, f"frozenConstants.chartOffset.value {chart!r} is not {FROZEN_CHART_OFFSET!r}")
    _need(_number(threshold) and threshold <= GATE_MAX_ABS_BIAS,
          f"gate.threshold {threshold!r} is looser than {GATE_MAX_ABS_BIAS}")
    _need(rule.get("minCells") == MIN_CELLS, f"notValidatedRule.minCells must be {MIN_CELLS}, found {rule.get('minCells')!r}")
    _need(rule.get("minRegions") == MIN_REGIONS,
          f"notValidatedRule.minRegions must be {MIN_REGIONS}, found {rule.get('minRegions')!r}")
    _need(holdout.get("expectedRows") == EXPECTED_ROWS,
          f"holdout.expectedRows must be {EXPECTED_ROWS}, found {holdout.get('expectedRows')!r}")
    fingerprint = holdout.get("rowIdsSha256")
    _need(isinstance(fingerprint, str) and FINGERPRINT.match(fingerprint),
          f"holdout.rowIdsSha256 is not a lowercase sha256: {fingerprint!r}")

    _need(acquisition.get("allowedHosts") == [ALLOWED_HOST] and acquisition.get("host") == ALLOWED_HOST,
          f"aerosolAcquisition must allow exactly {ALLOWED_HOST}")
    http, units = caps.get("httpRequests"), caps.get("locationUnits")
    _need(_number(http) and 0 < http <= MAX_HTTP_REQUESTS, f"caps.httpRequests {http!r} is above {MAX_HTTP_REQUESTS}")
    _need(_number(units) and 0 < units <= MAX_LOCATION_UNITS, f"caps.locationUnits {units!r} is above {MAX_LOCATION_UNITS}")
    minimum, per_unit = spacing.get("minimumSeconds"), spacing.get("secondsPerLocationUnit")
    _need(_number(minimum) and minimum >= SPACING_SECONDS, f"spacing.minimumSeconds {minimum!r} is below {SPACING_SECONDS}")
    _need(_number(per_unit) and per_unit >= PER_UNIT_SECONDS,
          f"spacing.secondsPerLocationUnit {per_unit!r} is below {PER_UNIT_SECONDS}")

    _need(isinstance(statement, str) and "partial prior exposure" in statement.lower(),
          "priorExposure.statement must disclose the partial prior exposure")
    _need(isinstance(document["changeNotes"], list), "changeNotes must be a list")


def verify_inputs_unchanged(document, root=ROOT):
    """Raise PreregError naming the first input, then the first model file, whose sha256 differs from the record."""
    root = Path(root)
    try:
        inputs = document["inputs"]
        entries = [inputs[key] for key in INPUT_KEYS]
    except (KeyError, TypeError) as error:
        raise PreregError(f"the preregistration inputs are incomplete: {error!r}") from error
    for entry in entries:
        target = root / entry["path"]
        if not target.is_file():
            raise PreregError(f"input {entry['path']} is missing; the preregistration recorded it")
        if file_sha256(target) != entry["sha256"]:
            raise PreregError(f"input {entry['path']} changed since the preregistration "
                              f"(recorded {entry['sha256']}, now {file_sha256(target)})")
    verdict_prereg.verify_model_unchanged(document, root)


def row_ids_fingerprint(rows):
    """sha256 of the reading ids sorted ascending, each followed by a newline."""
    ids = sorted(row["readingId"] for row in rows)
    return hashlib.sha256(("\n".join(ids) + "\n").encode()).hexdigest()


def check_holdout(document, rows, counts):
    """Raise PreregError unless an already-built holdout is the preregistered one (rows, fingerprint, counts)."""
    holdout = document["holdout"]
    _need(len(rows) == holdout["expectedRows"], f"the holdout has {len(rows)} rows, not {holdout['expectedRows']}")
    found = row_ids_fingerprint(rows)
    _need(found == holdout["rowIdsSha256"], f"the holdout row-id fingerprint {found} is not {holdout['rowIdsSha256']}")
    if dict(counts) != holdout["expectedCounts"]:
        raise PreregError(f"the holdout counts by reason {dict(counts)} are not {holdout['expectedCounts']}")


def load_document(root=ROOT):
    """The committed, unmodified, valid preregistration and its commit hash, or PreregError. No network."""
    root = Path(root)
    path = root / PREREG_RELATIVE
    commit = require_committed(path, root)
    document = json.loads(path.read_text())
    validate(document)
    return document, commit


def main(argv=None, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="validate the committed preregistration, print its commit hash")
    parser.add_argument("--inputs", action="store_true", help="with --check, also verify every recorded input and model hash")
    args = parser.parse_args(argv)
    if not args.check:
        parser.error("nothing to do; pass --check")
    try:
        document, commit = load_document(root)
        if args.inputs:
            verify_inputs_unchanged(document, root)
    except PreregError as error:
        print(f"offset confirmation preregistration check failed: {error}", file=sys.stderr)
        return 1
    print(commit)
    return 0


if __name__ == "__main__":
    sys.exit(main())
