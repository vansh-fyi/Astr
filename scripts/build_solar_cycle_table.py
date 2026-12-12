#!/usr/bin/env python3
"""Build the bundled predicted solar-cycle table (decision D-22) from NOAA SWPC's predicted cycle.

The airglow term of the natural-sky model needs a 10.7 cm solar flux. When the cached NOAA 30-day
flux is missing or too old the app falls back to the predicted monthly value in the table this
script writes, and labels the result "estimated". The app never fetches NOAA's predicted-cycle
file; the table is rebuilt at release time and packaged as assets/data/solar_cycle_predicted.json.

Output schema (read by SolarCycleTable.parse in the app):
    {"issued": "YYYY-MM-DD", "months": [{"f107": number, "month": "YYYY-MM"}, ...],
     "sourceSha256": "<hex of the raw NOAA bytes>", "sourceUrl": "<NOAA url>"}
Keys are sorted, flux values rounded to 3 decimals, and the file ends in one newline, so the same
input and release date give byte-identical output.

The build refuses, writes nothing and exits non-zero when:
  - the file is not a non-empty list of objects carrying the month key "time-tag" and the central
    value key "predicted_f10.7" (both verified against the file actually read, never guessed);
  - a month is malformed, repeated or not ascending, or a value is missing, not a finite number or
    outside F107_MIN to F107_MAX sfu;
  - the last month is less than MIN_MONTHS_AHEAD months after the release month, so the fallback
    always reaches past the release.

Usage:
    python3 scripts/build_solar_cycle_table.py                      # one public GET to NOAA
    python3 scripts/build_solar_cycle_table.py --input saved.json   # no network
    python3 scripts/build_solar_cycle_table.py --check              # validate the committed asset
"""

import argparse
from datetime import date, datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import sys
import tempfile
from urllib.parse import urlparse
from urllib.request import Request, urlopen

SOURCE_URL = "https://services.swpc.noaa.gov/json/solar-cycle/predicted-solar-cycle.json"
SOURCE_HOST = "services.swpc.noaa.gov"
MIN_MONTHS_AHEAD = 12  # RESEARCH proposal (D-22): the table must reach this far past the release
F107_MIN = 50  # sfu; a proposal, matched by SolarCycleTable.fluxMin in the app
F107_MAX = 400  # sfu; a proposal, matched by SolarCycleTable.fluxMax in the app
MONTH_KEY = "time-tag"  # as recorded in the phase research; verified against the file read
VALUE_KEY = "predicted_f10.7"  # central predicted value; verified against the file read
MAX_BYTES = 1_000_000  # the real file is about 17 KB
DEFAULT_OUTPUT = Path(__file__).resolve().parent.parent / "assets" / "data" / "solar_cycle_predicted.json"

_MONTH = re.compile(r"^([0-9]{4})-(0[1-9]|1[0-2])$")
_SHA256 = re.compile(r"^[0-9a-f]{64}$")


class TableError(Exception):
    """The input cannot become a valid table; nothing is written."""


def month_index(key):
    """Return the month number since year 0 for a 'YYYY-MM' key, or None when malformed."""
    if not isinstance(key, str):
        return None
    match = _MONTH.match(key)
    return int(match.group(1)) * 12 + int(match.group(2)) - 1 if match else None


def _is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def build_table(raw, release_date):
    """Validate NOAA's raw predicted-cycle bytes and return the table dict for release_date."""
    try:
        rows = json.loads(raw)
    except (ValueError, UnicodeDecodeError) as error:
        raise TableError(f"NOAA file is not valid JSON: {error}") from error
    if not isinstance(rows, list) or not rows:
        raise TableError("NOAA file is not a non-empty list of rows")
    first = rows[0]
    if not isinstance(first, dict):
        raise TableError("NOAA row 0 is not an object")
    for key in (MONTH_KEY, VALUE_KEY):
        if key not in first:
            raise TableError(f'NOAA file has no "{key}" key in row 0 (found {sorted(first)}); '
                             "the builder will not guess a key")

    months = []
    previous = None
    for position, row in enumerate(rows):
        if not isinstance(row, dict):
            raise TableError(f"NOAA row {position} is not an object")
        key = row.get(MONTH_KEY)
        index = month_index(key)
        if index is None:
            raise TableError(f"NOAA row {position} month {key!r} is not YYYY-MM")
        value = row.get(VALUE_KEY)
        if not _is_number(value):
            raise TableError(f'NOAA row {position} ({key}) "{VALUE_KEY}" is missing or not a finite number: {value!r}')
        if not F107_MIN <= value <= F107_MAX:
            raise TableError(f"NOAA row {position} ({key}) value {value} is outside {F107_MIN} to {F107_MAX} sfu")
        if previous is not None and index <= previous:
            raise TableError(f"NOAA months are not strictly ascending at row {position} ({key})")
        previous = index
        months.append({"month": key, "f107": round(float(value), 3)})

    release_index = release_date.year * 12 + release_date.month - 1
    if previous - release_index < MIN_MONTHS_AHEAD:
        raise TableError(f"last month {months[-1]['month']} is less than {MIN_MONTHS_AHEAD} months after the "
                         f"release date {release_date.isoformat()}; the fallback must reach past the release")
    return {
        "issued": release_date.isoformat(),
        "sourceUrl": SOURCE_URL,
        "sourceSha256": hashlib.sha256(raw).hexdigest(),
        "months": months,
    }


def render(table):
    """Return the canonical file text: sorted keys, two-space indent, one trailing newline."""
    return json.dumps(table, indent=2, sort_keys=True, allow_nan=False) + "\n"


def _urlopen_get(url):
    request = Request(url, headers={"User-Agent": "astr-build-solar-cycle-table"})
    with urlopen(request, timeout=30) as response:  # noqa: S310 - https URL checked by fetch()
        body = response.read(MAX_BYTES + 1)
    if len(body) > MAX_BYTES:
        raise TableError(f"NOAA response is larger than {MAX_BYTES} bytes")
    return body


def fetch(url, get=None):
    """Return the bytes at url with one GET. Only the NOAA SWPC host over https is allowed."""
    parsed = urlparse(url)
    if parsed.scheme != "https" or parsed.hostname != SOURCE_HOST:
        raise TableError(f"refusing to fetch {url}: only https://{SOURCE_HOST} is allowed")
    return (get or _urlopen_get)(url)


def check_asset(path, today=None):
    """Return a list of problems with the committed asset at path (empty when it is sound)."""
    today = today or datetime.now(timezone.utc).date()
    path = Path(path)
    try:
        text = path.read_text(encoding="utf-8")
        table = json.loads(text)
    except OSError as error:
        return [f"cannot read {path}: {error}"]
    except ValueError as error:
        return [f"{path} is not valid JSON: {error}"]
    problems = []
    if not isinstance(table, dict):
        return [f"{path} is not an object"]
    if set(table) != {"issued", "sourceUrl", "sourceSha256", "months"}:
        problems.append(f"keys are {sorted(table)}, expected issued, months, sourceSha256, sourceUrl")
    issued = table.get("issued")
    try:
        if not isinstance(issued, str) or date.fromisoformat(issued).isoformat() != issued:
            raise ValueError
    except ValueError:
        problems.append(f"issued {issued!r} is not YYYY-MM-DD")
    if table.get("sourceUrl") != SOURCE_URL:
        problems.append(f"sourceUrl {table.get('sourceUrl')!r} is not {SOURCE_URL}")
    if not isinstance(table.get("sourceSha256"), str) or not _SHA256.match(table["sourceSha256"]):
        problems.append("sourceSha256 is missing or not 64 lowercase hex characters")
    months = table.get("months")
    if not isinstance(months, list) or not months:
        problems.append("months is missing or empty")
        return problems
    previous = None
    for position, row in enumerate(months):
        if not isinstance(row, dict) or set(row) != {"month", "f107"}:
            problems.append(f"months[{position}] is not an object with month and f107")
            return problems
        index = month_index(row["month"])
        if index is None:
            problems.append(f"months[{position}] month {row['month']!r} is not YYYY-MM")
            return problems
        if not _is_number(row["f107"]) or not F107_MIN <= row["f107"] <= F107_MAX:
            problems.append(f"months[{position}] ({row['month']}) f107 {row['f107']!r} is not a number "
                            f"from {F107_MIN} to {F107_MAX}")
        if previous is not None and index <= previous:
            problems.append(f"months[{position}] ({row['month']}) is not strictly ascending")
        previous = index
    today_index = today.year * 12 + today.month - 1
    if previous is not None and previous - today_index < MIN_MONTHS_AHEAD:
        problems.append(f"last month {months[-1]['month']} is less than {MIN_MONTHS_AHEAD} months after "
                        f"{today.isoformat()}; rebuild the table before this release")
    if not problems and text != render(table):
        problems.append("file is not in the canonical rendering (sorted keys, 2-space indent, one trailing newline)")
    return problems


def _write_atomically(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, temp_name = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".", suffix=".tmp")
    try:
        with os.fdopen(handle, "w", encoding="utf-8", newline="\n") as stream:
            stream.write(text)
        os.replace(temp_name, path)
    except BaseException:
        if os.path.exists(temp_name):
            os.unlink(temp_name)
        raise


def _release_date(text):
    try:
        return date.fromisoformat(text)
    except ValueError as error:
        raise argparse.ArgumentTypeError(f"{text!r} is not a YYYY-MM-DD date") from error


def main(argv=None, get=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--input", type=Path, help="use a saved predicted-cycle file instead of fetching")
    parser.add_argument("--release-date", type=_release_date, default=None,
                        help="release date YYYY-MM-DD (default: today, UTC)")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="where to write the table")
    parser.add_argument("--check", action="store_true", help="validate the committed asset and exit")
    args = parser.parse_args(argv)

    if args.check:
        problems = check_asset(args.output, today=args.release_date)
        for problem in problems:
            print(f"ERROR: {problem}", file=sys.stderr)
        if not problems:
            print(f"OK: {args.output} is a valid table reaching at least {MIN_MONTHS_AHEAD} months ahead")
        return 1 if problems else 0

    release_date = args.release_date or datetime.now(timezone.utc).date()
    try:
        raw = args.input.read_bytes() if args.input else fetch(SOURCE_URL, get=get)
        table = build_table(raw, release_date)
    except (TableError, OSError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    _write_atomically(args.output, render(table))
    print(f"wrote {args.output}: issued {table['issued']}, {len(table['months'])} months, "
          f"last month {table['months'][-1]['month']}, sourceSha256 {table['sourceSha256']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
