#!/usr/bin/env python3
"""Fetch independent reference times for Moon phases and the equinoxes and solstices.

Source: the U.S. Naval Observatory Astronomical Applications API, a service that computes
the same quantities (the Moon's primary phases and the Earth's seasons) with its own
software. It is an independent reference for the same quantity, not an observation.

    python3 scripts/ephemeris/fetch_usno_event_reference.py OUTPUT.json   write mode (network)
    python3 scripts/ephemeris/fetch_usno_event_reference.py --check OUTPUT.json   offline

Rules this script keeps:

* Standard library only. No package is installed.
* Two fixed public URLs per year. No user, device or location value is sent: the
  requests carry a year and nothing else.
* The tolerance is declared in this file (TOLERANCE_SECONDS) and written into the fixture
  before any comparison exists: nothing here compares a computed value with a reference.
* Every response is recorded with its URL, retrieval instant, byte count and SHA-256,
  and the raw body is kept beside them.
* Any network, HTTP or parse error exits non-zero and writes nothing. A reference time is
  never typed by hand.
* --check makes no request. It re-verifies the stored bodies against their hashes and byte
  counts, re-derives every listed time from the stored bodies and checks the declared
  fields and tolerances.
"""

from __future__ import annotations

import hashlib
import json
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

SCHEMA = 'astr-events-usno-moon-seasons-1'
YEARS = (2026, 2027, 2028)
MOON_URL = 'https://aa.usno.navy.mil/api/moon/phases/year?year={year}'
SEASONS_URL = 'https://aa.usno.navy.mil/api/seasons?year={year}'
USER_AGENT = 'astr-event-reference-fetch'
TIMEOUT_SECONDS = 30

# Declared before any comparison. The reference publishes minute-resolution times
# (a rounding of up to 30 s) in UT1, which differs from UTC by under 0.9 s; the remainder
# is allowance for the two programs' different models of the Moon's and Sun's apparent
# place. A value that does not fit is a finding to investigate, not a reason to widen this.
TOLERANCE_SECONDS = 90

PHASE_CYCLE = ('New Moon', 'First Quarter', 'Full Moon', 'Last Quarter')
# Month of each season event in the API's list, in order, and the name the app gives it.
SEASON_NAMES = {
    (3, 'Equinox'): ('March Equinox', 'equinox'),
    (6, 'Solstice'): ('June Solstice', 'solstice'),
    (9, 'Equinox'): ('September Equinox', 'equinox'),
    (12, 'Solstice'): ('December Solstice', 'solstice'),
}

SOURCE = {
    'name': 'U.S. Naval Observatory, Astronomical Applications Department',
    'apiDocumentation': 'https://aa.usno.navy.mil/data/api',
    'timeScale': 'UT1, minute resolution, as published; compared as UTC (|UT1 - UTC| < 0.9 s, inside the tolerance)',
    'independence': 'An independent computation of the same quantity (not an observation).',
    'rights': (
        'Published by an official U.S. Navy website. The API documentation page states no licence or '
        'attribution text on the fetch date. Works of the U.S. Government are not subject to copyright '
        '(17 U.S.C. 105); recorded as U.S. Government data, attributed to the Astronomical Applications '
        'Department, U.S. Naval Observatory. This is a reading of the page on the fetch date, not legal advice.'
    ),
}


class ReferenceError_(Exception):
    pass


def _sha256(text: str) -> str:
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def _fetch(url: str) -> tuple[str, int]:
    request = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
            if response.status != 200:
                raise ReferenceError_(f'{url}: HTTP {response.status}')
            raw = response.read()
    except (urllib.error.URLError, TimeoutError, OSError) as error:
        raise ReferenceError_(f'{url}: {error}') from error
    try:
        text = raw.decode('utf-8')
    except UnicodeDecodeError as error:
        raise ReferenceError_(f'{url}: body is not UTF-8') from error
    if text.encode('utf-8') != raw:
        raise ReferenceError_(f'{url}: body does not round trip')
    return text, len(raw)


def _utc_iso(year: int, month: int, day: int, time: str) -> str:
    hours, minutes = time.split(':')
    return datetime(year, month, day, int(hours), int(minutes), tzinfo=timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def parse_moon(body: str, year: int) -> list[dict]:
    data = json.loads(body)
    if 'error' in data:
        raise ReferenceError_(f'moon phases {year}: the API reported an error')
    rows = []
    for item in data['phasedata']:
        if item['phase'] not in PHASE_CYCLE:
            raise ReferenceError_(f'moon phases {year}: unknown phase {item["phase"]!r}')
        if item['year'] != year:
            raise ReferenceError_(f'moon phases {year}: a row is for year {item["year"]}')
        rows.append({'phase': item['phase'], 'utc': _utc_iso(item['year'], item['month'], item['day'], item['time'])})
    if not rows or data.get('numphases') != len(rows):
        raise ReferenceError_(f'moon phases {year}: the row count does not match numphases')
    return rows


def parse_seasons(body: str, year: int) -> list[dict]:
    data = json.loads(body)
    if 'error' in data:
        raise ReferenceError_(f'seasons {year}: the API reported an error')
    if data.get('tz') != 0 or data.get('year') != year:
        raise ReferenceError_(f'seasons {year}: unexpected tz or year in the response')
    rows = []
    for item in data['data']:
        key = (item['month'], item['phenom'])
        if key not in SEASON_NAMES:
            continue  # perihelion and aphelion are not events the app lists
        name, kind = SEASON_NAMES[key]
        if item['year'] != year:
            raise ReferenceError_(f'seasons {year}: a row is for year {item["year"]}')
        rows.append({'name': name, 'type': kind, 'utc': _utc_iso(item['year'], item['month'], item['day'], item['time'])})
    if [row['name'] for row in rows] != [name for name, _ in SEASON_NAMES.values()]:
        raise ReferenceError_(f'seasons {year}: expected the four seasons in order, got {[r["name"] for r in rows]}')
    return rows


def derive(responses: list[dict]) -> tuple[list[dict], list[dict]]:
    moon: list[dict] = []
    seasons: list[dict] = []
    for index, response in enumerate(responses):
        if response['kind'] == 'moonPhases':
            moon += [dict(row, response=index) for row in parse_moon(response['body'], response['year'])]
        else:
            seasons += [dict(row, response=index) for row in parse_seasons(response['body'], response['year'])]
    moon.sort(key=lambda row: row['utc'])
    seasons.sort(key=lambda row: row['utc'])
    # No phase may be missing or doubled: each follows the previous one in the cycle.
    for previous, current in zip(moon, moon[1:]):
        expected = PHASE_CYCLE[(PHASE_CYCLE.index(previous['phase']) + 1) % 4]
        if current['phase'] != expected:
            raise ReferenceError_(f'moon phases: {current["phase"]} at {current["utc"]} follows {previous["phase"]}')
    return moon, seasons


def build(retrieved_at: datetime) -> dict:
    responses = []
    for kind, template in (('moonPhases', MOON_URL), ('seasons', SEASONS_URL)):
        for year in YEARS:
            url = template.format(year=year)
            body, size = _fetch(url)
            responses.append({
                'kind': kind,
                'year': year,
                'url': url,
                'retrievedAtUtc': retrieved_at.strftime('%Y-%m-%dT%H:%M:%SZ'),
                'retrievalDate': retrieved_at.strftime('%Y-%m-%d'),
                'bytes': size,
                'sha256': _sha256(body),
                'body': body,
            })
    moon, seasons = derive(responses)
    return {
        'schema': SCHEMA,
        'source': SOURCE,
        'tolerances': {
            'moonPhaseSeconds': TOLERANCE_SECONDS,
            'seasonSeconds': TOLERANCE_SECONDS,
            'declaredBeforeComparison': True,
        },
        'responses': responses,
        'moonPhases': moon,
        'seasons': seasons,
    }


def check(path: Path) -> list[str]:
    """Offline verification. Returns a list of problems (empty when the file is sound)."""
    problems: list[str] = []
    data = json.loads(path.read_text(encoding='utf-8'))
    if data.get('schema') != SCHEMA:
        problems.append(f'schema is not {SCHEMA}')
    for field in ('name', 'apiDocumentation', 'timeScale', 'independence', 'rights'):
        if not data.get('source', {}).get(field):
            problems.append(f'source.{field} is missing')
    tolerances = data.get('tolerances', {})
    for field in ('moonPhaseSeconds', 'seasonSeconds'):
        if tolerances.get(field) != TOLERANCE_SECONDS:
            problems.append(f'tolerances.{field} is {tolerances.get(field)!r}, declared {TOLERANCE_SECONDS}')
    if tolerances.get('declaredBeforeComparison') is not True:
        problems.append('tolerances.declaredBeforeComparison is not true')
    responses = data.get('responses', [])
    expected_urls = [t.format(year=y) for t in (MOON_URL, SEASONS_URL) for y in YEARS]
    if [r.get('url') for r in responses] != expected_urls:
        problems.append('the recorded URLs are not the six fixed URLs in order')
    for response in responses:
        for field in ('kind', 'year', 'url', 'retrievedAtUtc', 'retrievalDate', 'bytes', 'sha256', 'body'):
            if field not in response:
                problems.append(f'{response.get("url")}: field {field} is missing')
        body = response.get('body', '')
        if _sha256(body) != response.get('sha256'):
            problems.append(f'{response.get("url")}: the stored body does not match its SHA-256')
        if len(body.encode('utf-8')) != response.get('bytes'):
            problems.append(f'{response.get("url")}: the stored body does not match its byte count')
    if not problems:
        try:
            moon, seasons = derive(responses)
        except (ReferenceError_, KeyError, ValueError) as error:
            problems.append(f'the stored bodies do not parse: {error}')
        else:
            if moon != data.get('moonPhases'):
                problems.append('moonPhases does not match the stored bodies')
            if seasons != data.get('seasons'):
                problems.append('seasons does not match the stored bodies')
            if len(seasons) != 4 * len(YEARS):
                problems.append('expected four seasons per year')
    return problems


def main(argv: list[str]) -> int:
    if len(argv) == 3 and argv[1] == '--check':
        problems = check(Path(argv[2]))
        if problems:
            for problem in problems:
                print(f'FAIL: {problem}', file=sys.stderr)
            return 1
        data = json.loads(Path(argv[2]).read_text(encoding='utf-8'))
        print(f'OK: {len(data["responses"])} responses, {len(data["moonPhases"])} phases, '
              f'{len(data["seasons"])} season events, tolerance {TOLERANCE_SECONDS} s')
        return 0
    if len(argv) == 2 and not argv[1].startswith('-'):
        try:
            data = build(datetime.now(timezone.utc).replace(microsecond=0))
        except (ReferenceError_, KeyError, ValueError) as error:
            print(f'FAIL: {error}', file=sys.stderr)
            return 1
        Path(argv[1]).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
        print(f'wrote {argv[1]}: {len(data["moonPhases"])} phases, {len(data["seasons"])} season events')
        return 0
    print('usage: fetch_usno_event_reference.py [--check] OUTPUT.json', file=sys.stderr)
    return 64


if __name__ == '__main__':
    sys.exit(main(sys.argv))
