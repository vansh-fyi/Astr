#!/usr/bin/env python3
"""Score the two frozen verdict offsets once on the preregistered holdout (quick task 261213-1h0).

Everything is taken from docs/data/verdict/offset-confirmation-prereg.json: the two constants (re-derived from frozen
Set A and refused if they differ), the 395 reports (fingerprint checked), the scored quantity, the 0.30 mag gate, the
not-validated rule and the cell-bootstrap settings. There is no option that changes a constant, a row, the seed or a
threshold, and --run refuses to run when the results file already exists. A failure of the gate is published as
measured.

    error = chart - nelm_from_sqm(predicted_sqm - sqm_offset) + aerosol_loss_mag(aod) - chart_offset

Usage:
    python3 scripts/offset_confirmation_score.py --run            # score once, write the results file
    python3 scripts/offset_confirmation_score.py --check          # recompute in memory, compare byte for byte
    python3 scripts/offset_confirmation_score.py --blocks         # print the generated markdown blocks, no recomputation
    python3 scripts/offset_confirmation_score.py --check-report   # the report holds the blocks verbatim and the required phrases
"""

import argparse
import functools
import json
import math
import random
import sys
from pathlib import Path
from types import SimpleNamespace

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "zone_ground"))

import astr_sky  # noqa: E402
import offset_confirmation_inputs as oci  # noqa: E402
import offset_confirmation_prereg as ocp  # noqa: E402
import verdict_bias_diagnostic as diagnostic  # noqa: E402
from astr_zone import nelm_from_sqm  # noqa: E402
from verdict_check import dumps  # noqa: E402
from verdict_prereg import PreregError  # noqa: E402

RESULTS_RELATIVE = "docs/data/verdict/offset-confirmation-results.json"
REPORT_RELATIVE = "docs/offset_confirmation.md"
SCRIPT_RELATIVE = "scripts/offset_confirmation_score.py"
TEST_RELATIVE = "scripts/test_offset_confirmation_score.py"
GUARDED = (ocp.PREREG_RELATIVE, SCRIPT_RELATIVE, TEST_RELATIVE, oci.SCRIPT_RELATIVE, oci.TEST_RELATIVE,
           oci.RECEIPT_RELATIVE)

GATE_THRESHOLD = ocp.GATE_MAX_ABS_BIAS
MIN_CELLS, MIN_REGIONS = ocp.MIN_CELLS, ocp.MIN_REGIONS
BAND_NAMES = ("1-3", "4-6", "7-9")
BOOTSTRAP_SEED = 20261213
BOOTSTRAP_REPLICATES = 10000
REQUIRED_PHRASES = ("partial prior exposure", "same observer population", "same release", "calibration", "drift")


class ScoreError(Exception):
    """The scorer refuses to run or to publish."""


# ------------------------------------------------------------------------------------------------ statistics


def row_error(row, sqm_offset, chart_offset):
    """The preregistered per-report error in mag, positive when the observer's chart is above the prediction."""
    return (row["chart"] - nelm_from_sqm(row["predicted_sqm"] - sqm_offset)
            + astr_sky.aerosol_loss_mag(row["aerosol"]) - chart_offset)


def slice_label(kind, cells, regions):
    """(not_validated, reason) by the preregistered rule: a band or the overall set needs 20 cells and 3 regions; a
    single region needs 20 cells (the 3-regions criterion cannot apply to one region)."""
    if kind == "region":
        if cells < MIN_CELLS:
            return True, f"{cells} cells, fewer than {MIN_CELLS}"
        return False, None
    if cells < MIN_CELLS or regions < MIN_REGIONS:
        return True, f"{cells} cells and {regions} regions; {MIN_CELLS} cells and {MIN_REGIONS} regions are needed"
    return False, None


def gate_verdict(mean, cells, regions):
    """pass, fail or not validated, from the unrounded mean signed error."""
    if slice_label("overall", cells, regions)[0]:
        return "not validated"
    return "pass" if abs(mean) <= GATE_THRESHOLD else "fail"


@functools.lru_cache(maxsize=64)
def _bootstrap(pairs):
    count = len(pairs)
    rng = random.Random(BOOTSTRAP_SEED)
    means = []
    for _ in range(BOOTSTRAP_REPLICATES):
        total = number = 0
        for _ in range(count):
            cell_sum, cell_count = pairs[math.floor(rng.random() * count)]
            total += cell_sum
            number += cell_count
        means.append(total / number)
    means.sort()
    return means[math.floor(0.025 * BOOTSTRAP_REPLICATES)], means[math.floor(0.975 * BOOTSTRAP_REPLICATES)]


def bootstrap_interval(groups):
    """The 95 percent cell-bootstrap interval of the mean: cells in ascending order, resampled with replacement, every
    row of a drawn cell kept, 10000 replicates, random.Random(20261213) created afresh for the slice."""
    if not groups:
        return None, None
    return _bootstrap(tuple((sum(groups[cell]), len(groups[cell])) for cell in sorted(groups)))


def block(kind, items):
    """Statistics of one slice from (row, error) pairs."""
    n = len(items)
    if not n:
        return {"n": 0, "cells": 0, "regions": 0, "mean": None, "ciLow": None, "ciHigh": None, "rmse": None,
                "within1": None, "notValidated": True, "notValidatedReason": "no scored reports", "exceeds030": None}
    errors = [error for _, error in items]
    groups = {}
    for row, error in items:
        groups.setdefault(row["cell"], []).append(error)
    cells, regions = len(groups), len({row["region"] for row, _ in items})
    flagged, reason = slice_label(kind, cells, regions)
    mean = sum(errors) / n
    low, high = bootstrap_interval(groups)
    return {"n": n, "cells": cells, "regions": regions, "mean": mean, "ciLow": low, "ciHigh": high,
            "rmse": math.sqrt(sum(e * e for e in errors) / n), "within1": sum(abs(e) <= 1.0 for e in errors) / n,
            "notValidated": flagged, "notValidatedReason": reason,
            "exceeds030": (abs(mean) > GATE_THRESHOLD) if kind == "band" and not flagged else None}


def build_results(inputs):
    """The whole result from already-built, already-verified inputs. Pure: no file, git or network access."""
    scored = [row for row in inputs.rows if row["aerosol"] is not None]
    items = [(row, row_error(row, inputs.sqm_offset, inputs.chart_offset)) for row in scored]
    overall = block("overall", items)
    verdict = gate_verdict(overall["mean"], overall["cells"], overall["regions"]) if overall["n"] else "not validated"
    receipt = inputs.receipt
    excluded_ids = {}
    for entry in receipt.get("rows") or []:
        if entry.get("exclusion"):
            excluded_ids.setdefault(entry["exclusion"], []).append(entry["readingId"])
    return {
        "provenance": dict(inputs.provenance),
        "constants": {"sqmOffset": inputs.sqm_offset, "chartOffset": inputs.chart_offset,
                      "source": "the preregistered values, re-derived from frozen Set A and asserted equal"},
        "holdout": {"rows": len(inputs.rows), "cells": len({row["cell"] for row in inputs.rows}),
                    "regions": len({row["region"] for row in inputs.rows}), "counts": dict(inputs.counts),
                    "rowIdsSha256": ocp.row_ids_fingerprint(inputs.rows)},
        "aerosol": {"matched": receipt["counts"]["matched"], "matchedBySource": receipt["counts"]["matchedBySource"],
                    "excluded": receipt["counts"]["excluded"], "excludedByReason": receipt["counts"]["excludedByReason"],
                    "excludedReadingIds": {reason: sorted(ids) for reason, ids in sorted(excluded_ids.items())},
                    "httpRequests": receipt["requests"]["http"], "locationUnits": receipt["requests"]["units"]},
        "gate": {"statistic": "the absolute value of the mean signed error over all scored rows",
                 "scoredRows": overall["n"], "cells": overall["cells"], "regions": overall["regions"],
                 "meanSigned": overall["mean"], "value": abs(overall["mean"]) if overall["n"] else None,
                 "threshold": GATE_THRESHOLD, "verdict": verdict},
        "overall": overall,
        "bands": {name: block("band", [item for item in items if item[0]["band"] == name]) for name in BAND_NAMES},
        "regions": {rule["id"]: block("region", [item for item in items if item[0]["region"] == rule["id"]])
                    for rule in inputs.regions["rules"]},
        "reference": {
            "noOffsets": block("overall", [(row, row_error(row, 0.0, 0.0)) for row in scored]),
            "excludingPreviouslyViewed": block("overall", [item for item in items if item[0]["source"] != "cache"]),
            "note": "descriptive extras declared in the preregistration; neither is a gate",
        },
    }


# ------------------------------------------------------------------------------------------------- the blocks


def _signed(value):
    return "n/a" if value is None else f"{value:+.3f}"


def _plain(value):
    return "n/a" if value is None else f"{value:.3f}"


def _percent(value):
    return "n/a" if value is None else f"{100 * value:.1f}%"


def _status(kind, entry, gate=None):
    if entry["notValidated"]:
        return f"not validated ({entry['notValidatedReason']})"
    if gate is not None:
        return f"gate: {gate}"
    if entry["exceeds030"] is not None:
        return "validated; absolute mean above 0.30" if entry["exceeds030"] else "validated; absolute mean within 0.30"
    return "validated"


def _row(label, entry, status):
    interval = "n/a" if entry["ciLow"] is None else f"{entry['ciLow']:+.3f} to {entry['ciHigh']:+.3f}"
    return (f"| {label} | {entry['n']} | {entry['cells']} | {entry['regions']} | {_signed(entry['mean'])} | {interval} "
            f"| {_plain(entry['rmse'])} | {_percent(entry['within1'])} | {status} |")


_HEAD = ("| {0} | Reports | H3 cells | Regions | Mean signed error (mag) | 95% interval (mag) | RMSE (mag) "
         "| Within 1.0 mag | Status |\n| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |")

_REASON_LABELS = {
    "secondHalfRows": "Reports dated 2025-07-01 or later",
    "notClearWithMeterAndChart": "Not clear sky, no SQM between 14 and 23, or no chart value",
    "position": "Invalid position or 0,0",
    "sunOrMoon": "Sun above -18.5 or Moon above -1 degrees",
    "duplicate": "Exact duplicate of an earlier report",
    "seenReadingOrCell": "Reading or H3 cell already in the frozen reports",
    "kept": "Kept: the holdout",
}


def render_blocks(results):
    """The three markdown blocks, generated only from a results object."""
    gate, overall = results["gate"], results["overall"]
    if overall["n"]:
        headline = (f"Gate result: {gate['verdict']}. The absolute mean signed error is {gate['value']:.3f} mag over "
                    f"{gate['scoredRows']} scored reports ({gate['cells']} H3 cells, {gate['regions']} regions) against "
                    f"the 0.30 mag gate; the mean signed error is {gate['meanSigned']:+.3f} mag with a 95% "
                    f"cell-bootstrap interval of {overall['ciLow']:+.3f} to {overall['ciHigh']:+.3f} mag.")
    else:
        headline = f"Gate result: {gate['verdict']}. No report was scored."
    lines = ["### Overall and zone bands", "", _HEAD.format("Slice"),
             _row("Overall", overall, _status("overall", overall, gate["verdict"]))]
    lines += [_row(f"Zone band {name}", entry, _status("band", entry)) for name, entry in results["bands"].items()]
    lines += ["", "### Regions", "", _HEAD.format("Region")]
    lines += [_row(name, entry, _status("region", entry)) for name, entry in results["regions"].items()]
    reference = results["reference"]
    lines += ["", "### Descriptive extras (not gates)", "", _HEAD.format("Slice"),
              _row("Same reports, neither offset applied", reference["noOffsets"], "descriptive only"),
              _row("Matched reports excluding those whose aerosol had been viewed", reference["excludingPreviouslyViewed"],
                   "descriptive only")]
    tables = "\n".join(lines)

    counts = results["holdout"]["counts"]
    aerosol = results["aerosol"]
    by_source = aerosol["matchedBySource"]
    by_reason = aerosol["excludedByReason"]
    rows = ["### Exclusions", "", "Stage 1, the fixed holdout selection from GaN2025.csv:", "",
            "| Reason | Code | Reports |", "| --- | --- | ---: |"]
    rows += [f"| {_REASON_LABELS.get(code, code)} | {code} | {count} |" for code, count in counts.items()]
    rows += ["", "Stage 2, the CAMS aerosol hour for each kept report:", "", "| Outcome | Code | Reports |",
             "| --- | --- | ---: |",
             f"| Matched from the earlier acquisition cache | cache | {by_source.get('cache', 0)} |",
             f"| Matched from this run's requests | fetched | {by_source.get('fetched', 0)} |",
             f"| Response arrived, no value for the hour | aod-missing | {by_reason.get('aod-missing', 0)} |",
             f"| No response for the report's grid-day key | request-failed | {by_reason.get('request-failed', 0)} |",
             "", f"The acquisition used {aerosol['httpRequests']} HTTP requests (cap 400) and {aerosol['locationUnits']} "
             "location units (cap 600), all against air-quality-api.open-meteo.com."]
    return {"headline": headline, "tables": tables, "exclusions": "\n".join(rows)}


def check_report(results, report):
    """Problems found in the report text (empty list when it holds the generated blocks verbatim and the phrases)."""
    problems = []
    for name, text in render_blocks(results).items():
        if text not in report:
            problems.append(f"the {name} block is missing or altered")
    lowered = report.lower()
    phrases = list(REQUIRED_PHRASES) + [results["gate"]["verdict"]]
    flagged = [results["overall"], *results["bands"].values(), *results["regions"].values(),
               *(v for v in results["reference"].values() if isinstance(v, dict))]
    if any(entry["notValidated"] for entry in flagged):
        phrases.append("not validated")
    for phrase in phrases:
        if phrase not in lowered:
            problems.append(f"the report does not contain the phrase {phrase!r}")
    return problems


# -------------------------------------------------------------------------------------------------- the guards


def write_once(path, text):
    """Write text to a new file; refuse if it exists, so the result cannot be replaced after it is seen."""
    try:
        with Path(path).open("x", encoding="utf-8") as stream:
            stream.write(text)
    except FileExistsError as error:
        raise ScoreError(f"{path} already exists: the scorer runs once. A corrected re-run after a defect is "
                         "labelled post-hoc and published beside the original, never over it.") from error


def assert_offsets(inputs):
    constants = inputs.document["frozenConstants"]
    for name, found, committed in (("sqmOffset", inputs.sqm_offset, constants["sqmOffset"]["value"]),
                                   ("chartOffset", inputs.chart_offset, constants["chartOffset"]["value"])):
        if abs(found - committed) > 1e-12:
            raise ScoreError(f"the re-derived {name} {found!r} differs from the preregistered {committed!r}")


def assert_rows_match_receipt(rows, receipt):
    entries = {entry["readingId"]: entry for entry in receipt["rows"]}
    if len(entries) != len(rows) or len(receipt["rows"]) != len(rows):
        raise ScoreError(f"the receipt holds {len(receipt['rows'])} rows, the holdout {len(rows)}")
    for row in rows:
        entry = entries.get(row["readingId"])
        if entry is None:
            raise ScoreError(f"{row['readingId']} is not in the receipt")
        if (entry["hour"] != row["hour"] or list(entry["aerosolKey"]) != list(row["aerosol_key"])
                or entry["aod550"] != row["aerosol"]):
            raise ScoreError(f"{row['readingId']} disagrees with the receipt")


def assert_previously_viewed(rows, document):
    viewed = sum(1 for row in rows if row["aerosol"] is not None and row["source"] == "cache")
    expected = document["holdout"]["expectedPreviouslyViewedMatched"]
    if viewed != expected:
        raise ScoreError(f"{viewed} matched reports came from the earlier cache, not the preregistered {expected}")


def require_all_committed(root, relatives):
    """Commit of each path (raising PreregError unless it is committed and unmodified)."""
    return {relative: ocp.require_committed(Path(root) / relative, root) for relative in relatives}


def prepare(root=ROOT):
    """Run every guard and build the verified inputs. No network; raises ScoreError, PreregError or RunError."""
    root = Path(root)
    commits = require_all_committed(root, GUARDED)
    problems = oci.check(root)
    if problems:
        raise ScoreError("the aerosol receipt does not validate: " + " | ".join(problems))
    context = oci.load_holdout_context(root)
    receipt = json.loads((root / oci.RECEIPT_RELATIVE).read_text())
    aerosol = {(tuple(entry["aerosolKey"]), entry["hour"]): entry["aod550"] for entry in receipt["rows"]
               if entry["exclusion"] is None}
    rows, counts = diagnostic.build_holdout(context.paths, context.earlier_document, context.frozen, context.regions,
                                            aerosol)
    ocp.check_holdout(context.document, rows, counts)
    assert_rows_match_receipt(rows, receipt)
    sources = {entry["readingId"]: entry["source"] for entry in receipt["rows"]}
    for row in rows:
        row["source"] = sources[row["readingId"]]
    assert_previously_viewed(rows, context.document)
    inputs_record = context.document["inputs"]
    provenance = {
        "preregistrationCommit": commits[ocp.PREREG_RELATIVE],
        "preregistrationFile": ocp.PREREG_RELATIVE,
        "preregistrationSha256": ocp.file_sha256(root / ocp.PREREG_RELATIVE),
        "scorerCommit": commits[SCRIPT_RELATIVE], "scorerSha256": ocp.file_sha256(root / SCRIPT_RELATIVE),
        "inputsScriptCommit": commits[oci.SCRIPT_RELATIVE],
        "inputsScriptSha256": ocp.file_sha256(root / oci.SCRIPT_RELATIVE),
        "aerosolReceiptCommit": commits[oci.RECEIPT_RELATIVE],
        "aerosolReceiptSha256": ocp.file_sha256(root / oci.RECEIPT_RELATIVE),
        "ground2025Sha256": inputs_record["rawFile"]["sha256"],
        "diagnosticScriptSha256": inputs_record["ruleSource"]["sha256"],
        "regionsSha256": inputs_record["regions"]["sha256"],
    }
    inputs = SimpleNamespace(document=context.document, regions=context.regions, rows=rows, counts=counts,
                             receipt=receipt, sqm_offset=context.sqm_offset, chart_offset=context.chart_offset,
                             provenance=provenance)
    assert_offsets(inputs)
    return inputs


def _results_json(root):
    path = Path(root) / RESULTS_RELATIVE
    if not path.is_file():
        raise ScoreError(f"{RESULTS_RELATIVE} does not exist; run --run first")
    return json.loads(path.read_text())


def main(argv=None, root=ROOT):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--run", action="store_true", help="score once and write the results file")
    group.add_argument("--check", action="store_true", help="recompute in memory and compare byte for byte")
    group.add_argument("--blocks", action="store_true", help="print the generated markdown blocks from the results file")
    group.add_argument("--check-report", action="store_true", help="check the report holds the blocks and the phrases")
    args = parser.parse_args(argv)
    root = Path(root)
    try:
        if args.run:
            if (root / RESULTS_RELATIVE).exists():
                raise ScoreError(f"{RESULTS_RELATIVE} already exists: the scorer runs once")
            text = dumps(build_results(prepare(root)))
            write_once(root / RESULTS_RELATIVE, text)
            print(render_blocks(json.loads(text))["headline"])
        elif args.check:
            expected = dumps(build_results(prepare(root)))
            if not (root / RESULTS_RELATIVE).is_file():
                raise ScoreError(f"{RESULTS_RELATIVE} does not exist; run --run first")
            if (root / RESULTS_RELATIVE).read_text() != expected:
                raise ScoreError(f"{RESULTS_RELATIVE} is not reproduced byte for byte by the scorer")
            print("ok")
        else:
            require_all_committed(root, GUARDED)
            results = _results_json(root)
            if args.blocks:
                print("\n\n".join(render_blocks(results).values()))
            else:
                report = root / REPORT_RELATIVE
                if not report.is_file():
                    raise ScoreError(f"{REPORT_RELATIVE} does not exist")
                problems = check_report(results, report.read_text())
                if problems:
                    raise ScoreError("the report is not sound: " + " | ".join(problems))
                print("ok")
    except (ScoreError, PreregError, oci.RunError) as error:
        print(f"offset confirmation scoring stopped: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
