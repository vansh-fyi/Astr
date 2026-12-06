#!/usr/bin/env python3
"""Prototype check tooling for the Phase 12 catalogue source matrix (not production code).

Reads docs/data/catalogue-source-matrix.json, enforces its vocabularies and rights
invariants, renders the human tables and compares them with the generated blocks in the
docs. Standard library only; it reads local files and makes no network request, so it
never contacts a provider or any production endpoint.

  --write-docs  rewrite only the text between the catalogue-matrix marker comments
  --check       validate the matrix, then fail if any rendered block differs from its doc

Prototype and candidate rows in the matrix are not adopted sources. The shared
conventions follow scripts/astr_catalogue_paths.py (offline --check, one ok line).
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MATRIX = ROOT / "docs/data/catalogue-source-matrix.json"
OK_LINE = "ok   catalogue source matrix and rendered docs agree"
SHA256 = re.compile(r"^[0-9a-f]{64}$")

SOURCE_KEYS = (
    "id", "name", "release", "stated_licence", "evidence", "attribution_text", "obligations",
    "route", "rights_status", "status_label", "request_status", "gate", "note",
)
CELL_KEYS = ("route", "coverage_status", "rights_status", "source_refs", "evidence_ref")
VOCAB_KEYS = (
    "rights_status", "route", "coverage_status", "request_status", "status_label",
    "obligations", "modes",
)


def is_cleared(status):
    return status.startswith("cleared")


def blank_strings(node, path="$"):
    """Yield the path of every blank string in the document (blank values are rejected)."""
    if isinstance(node, str):
        if not node.strip():
            yield path
        elif node != node.strip() or "\n" in node:
            yield path + " (leading/trailing space or newline)"
    elif isinstance(node, dict):
        for key, value in node.items():
            yield from blank_strings(value, f"{path}.{key}")
    elif isinstance(node, list):
        for index, value in enumerate(node):
            yield from blank_strings(value, f"{path}[{index}]")


def validate(matrix):
    """Return a list of problems; an empty list means the matrix satisfies every invariant."""
    problems = []
    for key in ("schema", "as_of", "label", "vocab", "sources", "families", "gates"):
        if key not in matrix:
            problems.append(f"missing top-level key {key}")
    if problems:
        return problems
    if matrix["schema"] != 1:
        problems.append("schema must be 1")
    problems += [f"blank value at {path}" for path in blank_strings(matrix)]

    vocab = matrix["vocab"]
    for key in VOCAB_KEYS:
        if not isinstance(vocab.get(key), list) or not vocab[key]:
            problems.append(f"vocab.{key} must be a non-empty list")
    if problems:
        return problems
    modes = vocab["modes"]

    by_id = {}
    for source in matrix["sources"]:
        sid = source.get("id", "<no id>")
        missing = [key for key in SOURCE_KEYS if key not in source]
        if missing:
            problems.append(f"source {sid}: missing {', '.join(missing)}")
            continue
        if sid in by_id:
            problems.append(f"source {sid}: duplicate id")
        by_id[sid] = source
        for field in ("route", "rights_status", "status_label", "request_status"):
            if source[field] not in vocab[field]:
                problems.append(f"source {sid}: {field} {source[field]!r} is not in the vocabulary")
        if not source["obligations"] or any(o not in vocab["obligations"] for o in source["obligations"]):
            problems.append(f"source {sid}: obligations must be a non-empty subset of the vocabulary")
        if not isinstance(source["evidence"], list):
            problems.append(f"source {sid}: evidence must be a list")
        for item in source["evidence"]:
            if "retrieved" not in item or ("url" not in item and "doc" not in item):
                problems.append(f"source {sid}: each evidence item needs retrieved and url or doc")
        for name, digest in source.get("pins", {}).items():
            if not SHA256.match(digest):
                problems.append(f"source {sid}: pin {name} is not a SHA-256")
        status = source["rights_status"]
        if is_cleared(status):  # D-02: release-specific evidence, licence text and attribution
            if source["stated_licence"].strip().lower() == "none found":
                problems.append(f"source {sid}: cleared row lacks a stated licence")
            if not any("url" in item and "retrieved" in item for item in source["evidence"]):
                problems.append(f"source {sid}: cleared row lacks evidence with url and retrieval date")
        if source["route"] in ("core", "static-blocks") and not is_cleared(status):
            problems.append(f"source {sid}: route {source['route']} requires a cleared rights_status (D-01)")

    seen_families = set()
    for family in matrix["families"]:
        fid = family.get("id", "<no id>")
        if fid in seen_families:
            problems.append(f"family {fid}: duplicate id")
        seen_families.add(fid)
        cells = family.get("cells", {})
        if sorted(cells) != sorted(modes):
            problems.append(f"family {fid}: cells must be exactly {', '.join(modes)}")
            continue
        for mode in modes:
            cell = cells[mode]
            where = f"family {fid} mode {mode}"
            missing = [key for key in CELL_KEYS if key not in cell]
            if missing:
                problems.append(f"{where}: missing {', '.join(missing)}")
                continue
            for field in ("route", "coverage_status", "rights_status"):
                if cell[field] not in vocab[field]:
                    problems.append(f"{where}: {field} {cell[field]!r} is not in the vocabulary")
            unknown = [ref for ref in cell["source_refs"] if ref not in by_id]
            if unknown:
                problems.append(f"{where}: unknown source_refs {', '.join(unknown)}")
                continue
            if is_cleared(cell["rights_status"]):
                refs = [by_id[ref] for ref in cell["source_refs"]]
                if not refs or not all(is_cleared(ref["rights_status"]) for ref in refs):
                    problems.append(f"{where}: claims a cleared rights_status without every source cleared")
            if cell["route"] in ("core", "static-blocks") and cell["rights_status"] in (
                "live-only-uncleared", "candidate-not-adopted"
            ):
                problems.append(f"{where}: an uncleared cell cannot use route {cell['route']} (D-01)")
    return problems


def esc(text):
    return str(text).replace("|", "\\|")


def table(headers, rows):
    lines = ["| " + " | ".join(headers) + " |", "| " + " | ".join("---" for _ in headers) + " |"]
    lines += ["| " + " | ".join(esc(cell) for cell in row) + " |" for row in rows]
    return "\n".join(lines)


def render_rights(matrix):
    rows = []
    for source in matrix["sources"]:
        note = source["note"]
        if source.get("residual_risk"):
            note += " Residual risk: " + source["residual_risk"]
        rows.append([
            f"{source['name']} (`{source['id']}`)", source["release"], source["stated_licence"],
            ", ".join(source["obligations"]), source["route"], source["rights_status"],
            source["status_label"], source["request_status"], source["gate"], note,
        ])
    headers = ["Source", "Release", "Stated licence", "Obligations", "Route", "Rights status",
               "Label", "Request", "Gate", "Note"]
    return table(headers, rows)


def render_coverage(matrix):
    modes = matrix["vocab"]["modes"]
    rows = []
    for family in matrix["families"]:
        row = [f"`{family['id']}`"]
        for mode in modes:
            cell = family["cells"][mode]
            row.append(f"{cell['coverage_status']} / {cell['route']} / {cell['rights_status']}")
        rows.append(row)
    return table(["Family"] + [mode.capitalize() for mode in modes], rows)


def render_gates(matrix):
    rows = [[gate["id"], gate["name"], gate["state_at_phase_12_close"], gate["owner_pending"]]
            for gate in matrix["gates"]]
    return table(["Gate", "Name", "State at Phase 12 close", "Owner pending"], rows)


# block name -> (doc path relative to the repository root, renderer)
BLOCKS = {
    "rights": ("docs/catalogue-d0-report.md", render_rights),
    "coverage": ("docs/catalogue-d0-report.md", render_coverage),
    "gates": ("docs/catalogue-d0-report.md", render_gates),
}


def markers(name):
    return f"<!-- catalogue-matrix:{name}:begin -->", f"<!-- catalogue-matrix:{name}:end -->"


def locate(text, name):
    """Return (start, end) of the text between one marker pair, or raise ValueError."""
    begin, end = markers(name)
    if text.count(begin) != 1 or text.count(end) != 1:
        raise ValueError(f"marker pair catalogue-matrix:{name} must appear exactly once")
    start = text.index(begin) + len(begin)
    stop = text.index(end)
    if stop < start:
        raise ValueError(f"marker pair catalogue-matrix:{name} is out of order")
    return start, stop


def expected_block(matrix, name):
    return "\n" + BLOCKS[name][1](matrix) + "\n"


def write_docs(matrix):
    texts = {}
    for name, (rel, _) in BLOCKS.items():
        path = ROOT / rel
        text = texts.get(rel, path.read_text())
        start, stop = locate(text, name)
        texts[rel] = text[:start] + expected_block(matrix, name) + text[stop:]
    for rel, text in texts.items():
        (ROOT / rel).write_text(text)
    return sorted(texts)


def check_docs(matrix):
    problems = []
    for name, (rel, _) in BLOCKS.items():
        try:
            text = (ROOT / rel).read_text()
            start, stop = locate(text, name)
        except (OSError, ValueError) as error:
            problems.append(f"{rel}: {error}")
            continue
        if text[start:stop] != expected_block(matrix, name):
            problems.append(f"{rel}: block {name} differs from the matrix; run --write-docs")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="validate the matrix and compare rendered docs")
    parser.add_argument("--write-docs", action="store_true", help="rewrite the generated blocks in the docs")
    args = parser.parse_args()
    if not (args.check or args.write_docs):
        parser.error("choose --check or --write-docs")
    matrix = json.loads(MATRIX.read_text())
    problems = validate(matrix)
    if args.write_docs and not problems:
        for rel in write_docs(matrix):
            print(f"wrote {rel}")
    if args.check:
        problems += check_docs(matrix)
    if problems:
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        raise SystemExit(1)
    if args.check:
        print(OK_LINE)


if __name__ == "__main__":
    main()
