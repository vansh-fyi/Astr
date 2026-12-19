#!/usr/bin/env python3
"""Builds Astr's natural-satellite identity snapshot (build tooling, not app code).

Source: the two JPL Solar System Dynamics moon pages as read on 2026-12-19, cleared for
identity distribution and public test data (docs/observing-reference-inputs.md, input
`jpl-satellite-identity`, approval E). Only names and identifiers are taken. The mean
elements on those pages are never read into the snapshot.

The snapshot (docs/data/natural-satellite-directory.json) holds each moon's permanent Astr
ID. An ID is minted once with the ledger tool's `mint_id`, is never derived from a source key
and is kept on every rebuild. These IDs are not yet lines of the owner-approved ledger.

  --build   read the cached pages, then write the snapshot and the generated Dart data
  --check   verify the snapshot and that the Dart data equals it; compare with the cached
            pages when they are present

Standard library only; makes no network request. Run with `python3 -I`.
"""
import argparse
import hashlib
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.append(str(ROOT / "scripts"))

from catalogue_id_ledger import LEDGER_PATH, fixture_ids, mint_id  # noqa: E402
from catalogue_identity_check import parse_object_id  # noqa: E402

SNAPSHOT_PATH = ROOT / "docs/data/natural-satellite-directory.json"
DART_PATH = ROOT / "lib/features/catalog/data/legacy/natural_satellite_data.dart"
CACHE = ROOT / "data/reference-cache"
RELEASE = "2026-12-19"
SOURCES = (
    {"page": "discovery", "url": "https://ssd.jpl.nasa.gov/sats/discovery.html",
     "file": "jpl-satellites-2026-12-19/disc2.html", "retrieved_utc": "2026-12-19T15:38:58Z",
     "sha256": "4836d801269036704bcc685000d198d92a3eb36dc9622b298b3e7c94d8c0daa5"},
    {"page": "elements", "url": "https://ssd.jpl.nasa.gov/sats/elem/",
     "file": "jpl-satellites-2026-12-19/elem2.html", "retrieved_utc": "2026-12-19T15:38:55Z",
     "sha256": "52c7f383c284bc9300fd151758d1df80c43993e3d1b1a1143554430c80032ed5"},
)
PLANETS = ("mars", "jupiter", "saturn", "uranus", "neptune", "pluto")
# The element page spells two IAU names differently. The discovery page's spelling is kept.
ELEMENT_SPELLINGS = {"magaclite": "megaclite", "philophrosyn": "philophrosyne"}
EXPECTED_MOONS = 460
EXPECTED_WITHOUT_CODE = ["S/2009 S1"]
NAME = re.compile(r"[A-Z][A-Za-z' -]{0,40}")
NUMERAL = re.compile(r"[IVXLCDM]{1,12}")
DESIGNATION = re.compile(r"S/\d{4} (?:[JSUNP] ?\d{1,3}|\(\d{1,7}\) \d{1,3})")


def require(condition, message):
    if not condition:
        raise SystemExit(f"FAIL natural satellites: {message}")


def read_page(source):
    path = CACHE / source["file"]
    data = path.read_bytes()
    require(hashlib.sha256(data).hexdigest() == source["sha256"], f"{source['file']} does not match its pinned hash")
    return data.decode("utf-8")


def table_rows(page):
    """Cell texts of every row of the first table on a page."""
    table = re.findall(r"<table.*?</table>", page, re.S)[0]
    return [[html.unescape(re.sub(r"<[^>]+>", "", cell)).strip()
             for cell in re.findall(r"<t[hd].*?</t[hd]>", row, re.S)]
            for row in re.findall(r"<tr.*?</tr>", table, re.S)]


def plain(text):
    """The form in which the two pages' names and designations are compared."""
    key = re.sub(r"[^a-z0-9]", "", text.lower())
    return ELEMENT_SPELLINGS.get(key, key)


def parse_elements(page):
    """(planet, compared name) -> NAIF code, for every planet but Earth."""
    codes = {}
    for row in table_rows(page)[1:]:
        planet, name, code = row[1].lower(), row[2], row[3]
        if planet == "earth":
            continue
        require(planet in PLANETS and code.isdigit(), f"unexpected element row {row[:4]}")
        key = (planet, plain(name))
        # Puck has two element rows with one code.
        require(codes.setdefault(key, int(code)) == int(code), f"two codes for {key}")
    require(len(set(codes.values())) == len(codes), "a NAIF code names two moons")
    return codes


def parse_discovery(page, codes):
    """The listed moons in the discovery page's order, joined to their NAIF codes."""
    moons, planet, announced = [], None, {}
    unused = dict(codes)
    for row in table_rows(page)[1:]:
        if len(row) == 1:
            match = re.fullmatch(r"Satellites of(?: Dwarf Planet)?\s+(\w+):\s+(\d+)", row[0])
            require(match, f"unexpected heading {row[0]!r}")
            planet = match[1].lower()
            require(planet in PLANETS, f"unexpected planet {planet}")
            announced[planet] = int(match[2])
            continue
        require(planet and len(row) == 6, f"unexpected discovery row {row}")
        numeral, name = row[0], row[1]
        designations = [part.strip() for part in row[2].split("=") if part.strip()]
        require(not numeral or NUMERAL.fullmatch(numeral), f"unexpected numeral {numeral!r}")
        require(not name or NAME.fullmatch(name), f"unexpected name {name!r}")
        require(all(DESIGNATION.fullmatch(d) for d in designations), f"unexpected designation {row[2]!r}")
        require(name or designations, f"a moon without a name or designation: {row}")
        matched = {(planet, plain(text)) for text in [name, *designations] if text} & set(codes)
        require(len(matched) <= 1, f"two element rows for {name or designations}")
        code = unused.pop(matched.pop(), None) if matched else None
        moons.append({"planet": planet, "numeral": numeral or None, "name": name or None,
                      "designations": designations, "naif": code})
    require(announced == {p: sum(m["planet"] == p for m in moons) for p in PLANETS}, "heading counts differ")
    require(not unused, f"element rows with no listed moon: {sorted(unused)}")
    require(len(moons) == EXPECTED_MOONS, f"{len(moons)} moons, expected {EXPECTED_MOONS}")
    without = [(m["name"] or m["designations"][0]) for m in moons if m["naif"] is None]
    require(without == EXPECTED_WITHOUT_CODE, f"moons without a NAIF code: {without}")
    return moons


def listed_moons():
    pages = {source["page"]: read_page(source) for source in SOURCES}
    return parse_discovery(pages["discovery"], parse_elements(pages["elements"]))


def identity_keys(moon):
    """What may identify the same moon across two readings of the source."""
    keys = [("naif", moon["naif"])] if moon["naif"] is not None else []
    keys += [(moon["planet"], text) for text in [moon["name"], *moon["designations"]] if text]
    return keys


def ledger_ids():
    lines = LEDGER_PATH.read_text(encoding="utf-8").splitlines()
    return {json.loads(line)["id"] for line in lines if line}


def build():
    previous = {}
    if SNAPSHOT_PATH.exists():
        for moon in json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))["satellites"]:
            for key in identity_keys(moon):
                previous[key] = moon["id"]
    taken = ledger_ids() | fixture_ids() | set(previous.values())
    satellites = []
    for moon in listed_moons():
        kept = {previous[key] for key in identity_keys(moon) if key in previous}
        require(len(kept) <= 1, f"two kept IDs for {moon}")
        object_id = kept.pop() if kept else mint_id(taken)
        taken.add(object_id)
        satellites.append({"id": object_id, **moon})
    lost = set(previous.values()) - {moon["id"] for moon in satellites}
    require(not lost, f"IDs would be dropped, which needs a redirect: {sorted(lost)}")
    head = {"schema": 1, "release": RELEASE, "credit": "NASA/JPL Solar System Dynamics",
            "sources": [dict(source) for source in SOURCES]}
    rows = ",\n".join("    " + json.dumps(moon, ensure_ascii=False) for moon in satellites)
    text = json.dumps(head, indent=2, ensure_ascii=False)[:-2]
    SNAPSHOT_PATH.write_text(f'{text},\n  "satellites": [\n{rows}\n  ]\n}}\n', encoding="utf-8")
    DART_PATH.write_text(render_dart(satellites), encoding="utf-8")
    print(f"wrote {len(satellites)} moons to {SNAPSHOT_PATH.name} and {DART_PATH.name}")


def dart_string(text):
    if text is None:
        return "null"
    escaped = text.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$")
    return f"'{escaped}'"


def render_dart(satellites):
    out = [
        "// GENERATED by scripts/natural_satellite_snapshot.py --build from\n"
        "// docs/data/natural-satellite-directory.json; do not edit.\n"
        "// Names and identifiers: NASA/JPL Solar System Dynamics, satellite discovery and\n"
        "// mean element pages as read on 2026-12-19. No endorsement is implied.\n\n"
        "/// One listed moon. [naif] is null when the element page lists no code.\n"
        "class NaturalSatelliteData {\n"
        "  const NaturalSatelliteData(this.idText, this.planet, this.numeral, this.name, this.designations, this.naif);\n\n"
        "  final String idText;\n\n"
        "  /// The `CelestialBody` name of the body it orbits.\n"
        "  final String planet;\n"
        "  final String? numeral;\n"
        "  final String? name;\n"
        "  final List<String> designations;\n"
        "  final int? naif;\n"
        "}\n\n"
        f"const String naturalSatelliteRelease = '{RELEASE}';\n\n",
    ]
    for source in SOURCES:
        prefix = "naturalSatellite" + source["page"].capitalize()
        out.append(f"const String {prefix}Url = {dart_string(source['url'])};\n")
        out.append(f"const String {prefix}Sha256 = {dart_string(source['sha256'])};\n")
        out.append(f"const String {prefix}RetrievedUtc = {dart_string(source['retrieved_utc'])};\n")
    out.append("\nconst List<NaturalSatelliteData> naturalSatelliteData = <NaturalSatelliteData>[\n")
    for moon in satellites:
        designations = ", ".join(dart_string(d) for d in moon["designations"])
        naif = "null" if moon["naif"] is None else str(moon["naif"])
        out.append(f"  NaturalSatelliteData({dart_string(moon['id'])}, {dart_string(moon['planet'])}, "
                   f"{dart_string(moon['numeral'])}, {dart_string(moon['name'])}, <String>[{designations}], {naif}),\n")
    out.append("];\n")
    return "".join(out)


def check():
    snapshot = json.loads(SNAPSHOT_PATH.read_text(encoding="utf-8"))
    satellites = snapshot["satellites"]
    require(snapshot["release"] == RELEASE and snapshot["sources"] == list(SOURCES), "source pins differ")
    require(len(satellites) == EXPECTED_MOONS, f"{len(satellites)} moons, expected {EXPECTED_MOONS}")
    ids = [moon["id"] for moon in satellites]
    require(len(set(ids)) == len(ids), "an ID is used twice")
    require(all(parse_object_id(i) == "hosted" for i in ids), "an ID is not a hosted ObjectId")
    require(not set(ids) & (ledger_ids() | fixture_ids()), "an ID collides with the ledger or a fixture")
    keys = [key for moon in satellites for key in identity_keys(moon)]
    require(len(set(keys)) == len(keys), "two moons share a code, name or designation")
    require(DART_PATH.read_text(encoding="utf-8") == render_dart(satellites), "Dart data differs; run --build")
    if all((CACHE / source["file"]).exists() for source in SOURCES):
        require(listed_moons() == [{k: v for k, v in moon.items() if k != "id"} for moon in satellites],
                "the snapshot differs from the cached pages")
        print(f"ok   natural satellites ({len(satellites)} moons, matches the cached pages)")
    else:
        print(f"ok   natural satellites ({len(satellites)} moons; cached pages absent, not compared)")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--build", action="store_true")
    mode.add_argument("--check", action="store_true")
    build() if parser.parse_args().build else check()


if __name__ == "__main__":
    main()
