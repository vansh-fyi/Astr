#!/usr/bin/env python3
"""Prototype check tooling for the Phase 12 catalogue source matrix (not production code).

Reads docs/data/catalogue-source-matrix.json, enforces its vocabularies and rights
invariants, renders the human tables and compares them with the generated blocks in the
docs. Standard library only; it reads local files and makes no network request, so it
never contacts a provider or any production endpoint.

  --write-docs  rewrite only the text between the catalogue-matrix marker comments
  --check       validate the matrix, then fail if any rendered block differs from its doc
  --emit-mdx    print the rights and coverage tables as DocTable JSX for the website page
  --write-mdx   rewrite the marked block of website/content/catalogue-paths.mdx
  --check-mdx   validate the matrix, then fail if the page block differs from the matrix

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
OK_MDX_LINE = "ok   catalogue page tables match the matrix"
PAGE = "website/content/catalogue-paths.mdx"
MDX_BEGIN = "{/* catalogue-matrix:mdx:begin */}"
MDX_END = "{/* catalogue-matrix:mdx:end */}"
SHA256 = re.compile(r"^[0-9a-f]{64}$")
GATE_ID = re.compile(r"^G[1-6]$")
QUESTIONS = "docs/catalogue-source-questions.md"

SOURCE_KEYS = (
    "id", "name", "release", "stated_licence", "evidence", "attribution_text", "obligations",
    "route", "rights_status", "status_label", "request_status", "gate", "note",
)
GATE_KEYS = ("id", "name", "state_at_phase_12_close", "recorded", "owner_pending")
DECLARED_FAMILIES = (
    "stars-bright-core", "stars-deep", "deep-sky-core", "deep-sky-deep",
    "solar-system", "small-bodies", "artificial-satellites", "constellations",
)
CELL_KEYS = ("route", "coverage_status", "rights_status", "source_refs", "evidence_ref")
VOCAB_KEYS = (
    "rights_status", "route", "coverage_status", "request_status", "status_label",
    "obligations", "modes", "gate_states",
)


# Coverage statuses that make no claim about a source, so an empty source_refs is honest.
NO_SOURCE_NEEDED = ("not-measured", "unsupported-by-provider", "no-source-selected")

# Cells whose coverage claim rests on a live provider (SIMBAD) that has no row in the sources
# section. Naming it would mean adding a source row, which decides a new licence and rights claim,
# so it is the owner's decision (the matrix cannot invent it). Listed here so the validator rejects
# every other source-less claim today; remove an entry when its cell names a source.
PENDING_OWNER_SOURCE_REFS = frozenset({
    ("stars-bright-core", "name"),
    ("stars-bright-core", "alias"),
    ("stars-bright-core", "prefix"),
})


def pending_owner_notes(matrix):
    """One line per cell that still awaits an owner decision, for the check output."""
    return [f"family {fid} mode {mode}: coverage claim has no source row (owner decision pending)"
            for fid, mode in sorted(PENDING_OWNER_SOURCE_REFS)]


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
        if is_cleared(status) and "not-established" in source["obligations"]:
            problems.append(f"source {sid}: a cleared row must state its obligations (D-02)")
        if status == "cleared-under-ESA-NC-position" and (
            "NC" not in source["obligations"] or not source.get("residual_risk")
        ):
            problems.append(f"source {sid}: the ESA position needs the NC obligation and a residual_risk note (D-02)")
        if "adopted" in status and not status.startswith("candidate-not-"):
            problems.append(f"source {sid}: rights_status {status!r} relabels a candidate as adopted")
        if source.get("licence_chain_unresolved") and status != "candidate-not-adopted":
            problems.append(f"source {sid}: an unresolved licence chain keeps the row candidate-not-adopted")
        if source["status_label"] == "candidate" and status not in ("candidate-not-adopted", "live-only-uncleared"):
            problems.append(f"source {sid}: a candidate row cannot carry rights_status {status!r}")
        if status == "live-only-uncleared" and source["route"] != "live-only":
            problems.append(f"source {sid}: live-only-uncleared requires route live-only (D-01)")
        request = source["request_status"]
        if status == "live-only-uncleared" and request == "not-needed":
            problems.append(f"source {sid}: an uncleared hosting question needs a request other than not-needed")
        if request != "not-needed" and not source.get("request_ref"):
            problems.append(f"source {sid}: request_status {request} needs a request_ref")
        if source.get("request_ref") and not source.get("request_destination"):
            problems.append(f"source {sid}: request_ref needs a request_destination")
        if request in ("sent", "replied") and not source.get("request_date"):
            problems.append(f"source {sid}: request_status {request} requires a request_date")
        if not GATE_ID.match(source["gate"]):
            problems.append(f"source {sid}: gate {source['gate']!r} is not G1 to G6")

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
            if cell["coverage_status"] == "no-source-selected" and cell["route"] != "not-used":
                problems.append(f"{where}: no-source-selected must have route not-used")
            # A cell must agree with the source rows it cites (a core route needs a rights claim, a
            # coverage claim names a source, the cell route is the route its sources record).
            if cell["route"] in ("core", "static-blocks") and cell["rights_status"] == "not-used":
                problems.append(f"{where}: route {cell['route']} cannot carry rights_status not-used")
            if cell["coverage_status"] not in NO_SOURCE_NEEDED and not cell["source_refs"]:
                if (fid, mode) not in PENDING_OWNER_SOURCE_REFS:
                    problems.append(f"{where}: coverage_status {cell['coverage_status']} names no source (source_refs is empty)")
            elif (fid, mode) in PENDING_OWNER_SOURCE_REFS:
                problems.append(f"{where}: no longer lacks a source; remove it from PENDING_OWNER_SOURCE_REFS")
            mismatched = [ref for ref in cell["source_refs"] if by_id[ref]["route"] != cell["route"]]
            if mismatched:
                problems.append(f"{where}: route {cell['route']} differs from the recorded route of {', '.join(mismatched)}")
    missing_families = [fid for fid in DECLARED_FAMILIES if fid not in seen_families]
    extra_families = [fid for fid in seen_families if fid not in DECLARED_FAMILIES]
    if missing_families or extra_families:
        problems.append(
            f"families must be exactly the declared set; missing {missing_families or 'none'}, extra {extra_families or 'none'}")

    gate_ids = []
    for gate in matrix["gates"]:
        gid = gate.get("id", "<no id>")
        missing = [key for key in GATE_KEYS if key not in gate]
        if missing:
            problems.append(f"gate {gid}: missing {', '.join(missing)}")
            continue
        gate_ids.append(gid)
        if gate["state_at_phase_12_close"] not in vocab["gate_states"]:
            problems.append(
                f"gate {gid}: state {gate['state_at_phase_12_close']!r} must be open or narrowed, never closed")
    if gate_ids != [f"G{n}" for n in range(1, 7)]:
        problems.append(f"gates must be G1 to G6 in order, found {gate_ids}")
    for source in by_id.values():
        if source["gate"] not in gate_ids:
            problems.append(f"source {source['id']}: gate {source['gate']} is not a recorded gate")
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
    rows = [[gate["id"], gate["name"], gate["state_at_phase_12_close"], gate["recorded"],
             gate["owner_pending"]] for gate in matrix["gates"]]
    return table(["Gate", "Name", "State at Phase 12 close", "Phase 12 recorded", "Owner pending"], rows)


def render_requests(matrix):
    rows = [
        [source["request_ref"], source["request_destination"], f"`{source['id']}`",
         source["request_status"], source["gate"], source.get("request_note", "none")]
        for source in matrix["sources"] if source.get("request_ref")
    ]
    return table(["Request", "Destination", "Source", "Request status", "Gate", "Note"], rows)


# block name -> (doc path relative to the repository root, renderer)
BLOCKS = {
    "rights": ("docs/catalogue-d0-report.md", render_rights),
    "coverage": ("docs/catalogue-d0-report.md", render_coverage),
    "gates": ("docs/catalogue-d0-report.md", render_gates),
    "requests": (QUESTIONS, render_requests),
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
    try:
        headings = {line.lstrip("#").strip() for line in (ROOT / QUESTIONS).read_text().splitlines()
                    if line.startswith("#")}
    except OSError as error:
        return problems + [f"{QUESTIONS}: {error}"]
    for source in matrix["sources"]:
        ref = source.get("request_ref")
        if ref and ref not in headings:
            problems.append(f"source {source['id']}: request_ref {ref!r} is not a heading in {QUESTIONS}")
    return problems


# Characters that the page's DocTable cell renderer or MDX would read as markup. The matrix text
# is quoted into cells unchanged, so a value that contains one of these is rejected, not escaped.
# Only the generated code spans around an identifier add backticks.
MDX_UNSAFE = re.compile(r"[<>{}$`*\[\]|]")


def plain(text):
    """Matrix text that goes into a cell as is; markup characters are refused."""
    text = str(text)
    if MDX_UNSAFE.search(text):
        raise ValueError(f"matrix text {text!r} contains markup characters the page cannot quote")
    return text


def jsx_string(text):
    """A JSON string literal, which is also a valid JSX expression string."""
    return json.dumps(str(text), ensure_ascii=False)


def jsx_table(caption, head, rows):
    lines = ["<DocTable", f"  caption={jsx_string(caption)}", "  head={[" + ", ".join(jsx_string(h) for h in head) + "]}",
             "  rows={["]
    for row in rows:
        lines.append("    [" + ", ".join(jsx_string(cell) for cell in row) + "],")
    lines += ["  ]}", "/>"]
    return "\n".join(lines)


def mdx_rights_rows(matrix):
    return [[
        f"{plain(source['name'])} (`{plain(source['id'])}`)", plain(source["release"]), plain(source["stated_licence"]),
        plain(", ".join(source["obligations"])), plain(source["route"]), plain(source["rights_status"]),
        plain(source["status_label"]), plain(source["request_status"]),
    ] for source in matrix["sources"]]


def mdx_coverage_rows(matrix):
    modes = matrix["vocab"]["modes"]
    return [
        [f"`{plain(family['id'])}`"] + [
            plain(f"{family['cells'][mode]['coverage_status']} / {family['cells'][mode]['rights_status']}")
            for mode in modes]
        for family in matrix["families"]
    ]


def render_mdx(matrix):
    """The two DocTable blocks of the page, generated from the matrix only."""
    modes = matrix["vocab"]["modes"]
    rights = jsx_table(
        "Rights register: one row per source, from the matrix.",
        ["Source", "Release", "Stated licence", "Obligations", "Route", "Rights status", "Label", "Request"],
        mdx_rights_rows(matrix))
    coverage = jsx_table(
        "Coverage matrix: one row per family, one column per query mode; each cell is coverage status / rights status.",
        ["Family"] + [mode.capitalize() for mode in modes], mdx_coverage_rows(matrix))
    return rights + "\n\n" + coverage


def expected_mdx_block(matrix):
    return "\n" + render_mdx(matrix) + "\n"


def locate_mdx(text):
    if text.count(MDX_BEGIN) != 1 or text.count(MDX_END) != 1:
        raise ValueError("the catalogue-matrix:mdx marker pair must appear exactly once")
    start = text.index(MDX_BEGIN) + len(MDX_BEGIN)
    stop = text.index(MDX_END)
    if stop < start:
        raise ValueError("the catalogue-matrix:mdx marker pair is out of order")
    return start, stop


def write_mdx(matrix):
    path = ROOT / PAGE
    text = path.read_text()
    start, stop = locate_mdx(text)
    path.write_text(text[:start] + expected_mdx_block(matrix) + text[stop:])


# Residual risks the page quotes by hand beside the generated tables (source id, field). The check
# requires the matrix text to appear in the page verbatim, so a quote cannot drift from its source.
MDX_QUOTES = (("hipparcos-i239", "residual_risk"), ("at-hyg", "note"), ("cds-vi49-constellations", "note"))


def check_mdx(matrix):
    try:
        text = (ROOT / PAGE).read_text()
        start, stop = locate_mdx(text)
        expected = expected_mdx_block(matrix)
    except (OSError, ValueError) as error:
        return [f"{PAGE}: {error}"]
    problems = []
    if text[start:stop] != expected:
        problems.append(f"{PAGE}: the generated tables differ from the matrix; run --write-mdx")
    by_id = {source["id"]: source for source in matrix["sources"]}
    for sid, field in MDX_QUOTES:
        quote = by_id.get(sid, {}).get(field)
        if not quote or quote not in text:
            problems.append(f"{PAGE}: the {field} of {sid} is not quoted verbatim")
    return problems


# Forbidden-claims scan (D0 completion, gate closure, guaranteed zero cost). A match is
# ignored only when its own sentence carries an explicit negator ("does not close", "remains
# open", "cannot", "never"); weak words such as "no", "if", "before" or "until" do not excuse a
# claim. Prose such as "D0 is complete although every gate is open" is still caught only when it
# lacks a negator, so the scan is a tripwire for the plain claims, not a proof of absence.
SCAN_FILES = (
    "docs/catalogue-d0-report.md", "docs/catalogue-spec.md", "docs/catalogue-search-feasibility.md",
    QUESTIONS, "docs/next-steps.md", "website/content/catalogue-paths.mdx",
    "docs/catalogue-owner-gates.md", "docs/session-handoff.md", "docs/runtime-contracts.md",
)
NEGATION = re.compile(
    r"\b(?:not|never|cannot|nor|neither|none|nothing|without|unproved|unproven|isn't|aren't|can't|won't|"
    r"no longer|(?:remains?|stays?|is|are|still)\s+(?:still\s+)?open|"
    r"no\s+(?:[\w-]+\s+){0,3}?(?:guarantee[sd]?|claim))\b", re.I)
FORBIDDEN = (
    ("D0 completion claim", re.compile(
        r"\bD0\b(?:\s+[\w-]+){0,3}?\s+(?:complete|completed|closed|done|finished|passed)\b", re.I)),
    ("gate closure claim", re.compile(
        r"\bG[1-6]\b(?:\s+[\w-]+){0,3}?\s+(?:closed|passed|satisfied)\b", re.I)),
    ("zero-cost guarantee claim", re.compile(
        r"\bguarantee[sd]?\b[^.\n]{0,40}\b(?:zero|\$0)\b[^.\n]{0,20}\b(?:cost|spend|bill|charges?)\b", re.I)),
    ("zero-cost guarantee claim", re.compile(
        r"\b(?:zero|\$0)[- ](?:operating[- ])?(?:cost|spend)\b[^.\n]{0,30}\bguarantee[d]?\b", re.I)),
)
SEEDED_VIOLATIONS = (
    "D0 is now complete.",
    "Gate G1 is closed and the rights passed.",
    "Zero operating cost is guaranteed.",
    "G1 is closed, no further work.",
    "D0 is complete if the owner replies.",
    "Before the next release D0 is complete.",
    "Version v1.0 is out and D0 is complete.",
    "We guarantee a zero cost until launch.",
)
SEEDED_CLEAN = (
    "The D0 release gate remains open.",
    "Phase 12 does not close G1.",
    "A strict zero-spend guarantee remains unproved.",
    "For v1.0 the claim that D0 is complete cannot be made.",
    "G1 is closed is never written here, e.g. in v1.0 notes.",
    "There is no established zero-cost guarantee.",
    "Phase 12 left G1 and G4 open and closed none.",
)

SENTENCE_END = re.compile(r"(?<!\be\.g)(?<!\bi\.e)(?<!\betc)[.!?](?=\s|$)|[;\n]")


def sentence_at(text, index):
    """The sentence around `index`; a dot inside v1.0, 0.5 or e.g. does not end it."""
    start = 0
    for match in SENTENCE_END.finditer(text, 0, index):
        start = match.end()
    end = SENTENCE_END.search(text, index)
    return text[start:end.start() if end else len(text)]


def scan_text(text):
    """Return (label, snippet) for each claim that is not negated in its own sentence."""
    hits = []
    for label, pattern in FORBIDDEN:
        for match in pattern.finditer(text):
            if not NEGATION.search(sentence_at(text, match.start())):
                hits.append((label, match.group(0)))
    return hits


def check_claims():
    problems = []
    for sample in SEEDED_VIOLATIONS:
        if not scan_text(sample):
            problems.append(f"forbidden-claims scan did not flag the seeded sample {sample!r}")
    for sample in SEEDED_CLEAN:
        if scan_text(sample):
            problems.append(f"forbidden-claims scan flagged the negated sample {sample!r}")
    for rel in SCAN_FILES:
        try:
            text = (ROOT / rel).read_text()
        except OSError as error:
            problems.append(f"{rel}: {error}")
            continue
        for label, snippet in scan_text(text):
            problems.append(f"{rel}: {label}: {snippet!r}")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="validate the matrix and compare rendered docs")
    parser.add_argument("--write-docs", action="store_true", help="rewrite the generated blocks in the docs")
    parser.add_argument("--emit-mdx", action="store_true", help="print the page tables as DocTable JSX")
    parser.add_argument("--write-mdx", action="store_true", help="rewrite the generated block in the site page")
    parser.add_argument("--check-mdx", action="store_true", help="validate the matrix and compare the site page")
    args = parser.parse_args()
    if not (args.check or args.write_docs or args.emit_mdx or args.write_mdx or args.check_mdx):
        parser.error("choose --check, --write-docs, --emit-mdx, --write-mdx or --check-mdx")
    matrix = json.loads(MATRIX.read_text())
    problems = validate(matrix)
    if args.write_docs and not problems:
        for rel in write_docs(matrix):
            print(f"wrote {rel}")
    if (args.emit_mdx or args.write_mdx or args.check_mdx) and not problems:
        try:
            if args.emit_mdx:
                print(render_mdx(matrix))
            if args.write_mdx:
                write_mdx(matrix)
                print(f"wrote {PAGE}")
            if args.check_mdx:
                problems += check_mdx(matrix)
        except (OSError, ValueError) as error:
            problems.append(str(error))
    if args.check:
        if not problems:  # rendering needs a valid matrix; report the matrix problems first
            problems += check_docs(matrix)
        problems += check_claims()
    if problems:
        for problem in problems:
            print(f"FAIL {problem}", file=sys.stderr)
        raise SystemExit(1)
    if args.check_mdx:
        print(OK_MDX_LINE)
    if args.check:
        for note in pending_owner_notes(matrix):
            print(f"note {note}", file=sys.stderr)
        print(OK_LINE)


if __name__ == "__main__":
    main()
