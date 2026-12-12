#!/usr/bin/env python3
"""EXPLICIT STUB for the RED commit of plan 14.1-17. The implementation replaces this file at GREEN.

Every function raises NotImplementedError except failure_test, which returns a neutral answer, so the
tests fail on their own assertions or on the stub, never on an import error.
"""

import sys
from collections import namedtuple
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = Path(__file__).resolve()
RESULTS_RELATIVE = "docs/data/verdict/verdict-check.json"
AFTER_RELATIVE = "docs/data/verdict/verdict-check-after.json"
COLUMNS = ()
STATES = ()

Variant = namedtuple("Variant", "name natural disabled cloud")
FULL = Variant("full", None, (), "forecast")
BASELINE = Variant("phase13", 1.0, (), "forecast")


class CheckError(Exception):
    """A guard or an input problem stopped the check."""


def _stub(*_args, **_kwargs):
    raise NotImplementedError("verdict_check stub (plan 14.1-17 RED)")


constants = parse_rows = load_rows = runtime_exclusion = observed_state = model_hour = run_variant = _stub
summarize = stat_block = confusion = paired_comparison = identify_switch_off = evaluate_gates = _stub
run_check = dumps = guards = _stub


def failure_test(rmse_full, rmse_base, margin):
    return {"failed": False}


def main(argv=None, root=ROOT, script=SCRIPT):
    return _stub()


if __name__ == "__main__":
    sys.exit(main())
